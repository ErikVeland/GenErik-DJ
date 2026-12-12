"""Generate the tested TDJ1 Key Lock cache records from source PCM."""

import ctypes as C
from dataclasses import dataclass
from itertools import count
from math import ceil, floor, log2

import numpy as np

from key_lock_spectrum import SpectrumResynthesis
from key_lock_synthesis import HermiteResampler, OverlapAdd, inverse_fft_samples, stereo_samples


FFT_FRAMES = 4096
CACHE_HOP = 2200
CACHE_OVERLAP = 255
FLOATS = C.POINTER(C.c_float)


@dataclass(frozen=True)
class RateGeometry:
    analysis_hop: int
    synthesis_hop: int
    active_bins: int
    resample_step: float


def rate_geometry(speed):
    """Return the TDJ1 fixed-rate geometry or None for direct PCM at unity."""
    if not 0.125 <= speed <= 8:
        raise ValueError("Use a speed from 0.125 to 8.")
    speed = np.float32(speed)
    if speed == 1:
        return None
    duration = np.float32(1) / speed
    shift = 2 + sum(float(duration) > threshold for threshold in (1.5, 2.2, 3.2, 4.2))
    analysis_hop = FFT_FRAMES >> shift
    synthesis_hop = int(np.float32(analysis_hop) * duration) & ~1
    active_bins = FFT_FRAMES >> (1 if 0.7 < float(speed) < 1.3 else 2)
    phase_step = np.float32(synthesis_hop / analysis_hop)
    return RateGeometry(analysis_hop, synthesis_hop, active_bins, float(phase_step / duration))


class SplitComplex(C.Structure):
    _fields_ = [("realp", FLOATS), ("imagp", FLOATS)]


class AnalysisFFT:
    """Read the packed real FFT directly from the host Accelerate library."""

    def __init__(self, size):
        self.lib = C.CDLL("/System/Library/Frameworks/Accelerate.framework/Accelerate")
        length, stride, split = C.c_ulong, C.c_long, C.POINTER(SplitComplex)
        self.lib.vDSP_create_fftsetup.argtypes = [length, C.c_int]
        self.lib.vDSP_create_fftsetup.restype = C.c_void_p
        self.lib.vDSP_destroy_fftsetup.argtypes = [C.c_void_p]
        self.lib.vDSP_destroy_fftsetup.restype = None
        self.lib.vDSP_ctoz.argtypes = [FLOATS, stride, split, stride, length]
        self.lib.vDSP_ctoz.restype = None
        self.lib.vDSP_fft_zrip.argtypes = [C.c_void_p, split, stride, length, C.c_int]
        self.lib.vDSP_fft_zrip.restype = None
        self.power = int(log2(size))
        self.setup = self.lib.vDSP_create_fftsetup(self.power, 0)
        assert self.setup
        self.real = np.zeros(size // 2, dtype=np.float32)
        self.imag = np.zeros_like(self.real)
        self.split = SplitComplex(self.real.ctypes.data_as(FLOATS), self.imag.ctypes.data_as(FLOATS))

    def close(self):
        self.lib.vDSP_destroy_fftsetup(self.setup)

    def forward(self, samples):
        data = np.ascontiguousarray(samples, dtype=np.float32)
        self.lib.vDSP_ctoz(data.ctypes.data_as(FLOATS), 2, C.byref(self.split), 1, len(self.real))
        self.lib.vDSP_fft_zrip(self.setup, C.byref(self.split), 1, self.power, 1)
        return self.real + 1j * self.imag


def analysis_windows(pcm, first_source, warmup_blocks, hop, window):
    half = FFT_FRAMES // 2
    silent = np.zeros((2, FFT_FRAMES), dtype=np.float32)
    for _ in range(warmup_blocks):
        yield silent
    for start in count(first_source - half, hop):
        samples = np.zeros((FFT_FRAMES, 2), dtype=np.float32)
        lower, upper = max(start, first_source), min(len(pcm), start + FFT_FRAMES)
        if lower < upper:
            samples[lower - start:upper - start] = pcm[lower:upper]
        left = samples[:, 0] * np.float32(0.6)
        right = samples[:, 1] * np.float32(0.4)
        yield np.roll(np.stack((left + right, left - right)) * window, -half, axis=1)


def raw_analysis_windows(pcm, first_chunk, speed, geometry, window):
    speed = float(np.float32(speed))
    source = floor(first_chunk * CACHE_HOP * speed)
    half = FFT_FRAMES // 2
    hop = geometry.synthesis_hop
    grouped_hops = FFT_FRAMES // 4 // geometry.analysis_hop
    pending = -(half + (half // geometry.analysis_hop - 1) * hop)
    blocks = 0
    # The worker checks its output deficit after each silent block.
    while True:
        required = ceil((128 - pending) / hop) + 1 if pending < 0 else grouped_hops
        if blocks >= required:
            break
        pending += hop
        blocks += 1
    return analysis_windows(pcm, source, blocks, geometry.analysis_hop, window), blocks, max(pending, 0)


def cache_records(pcm, first_chunk, record_count, speed):
    """Yield consecutive stereo integer records with a shared 255-frame tail."""
    assert pcm.ndim == 2 and pcm.shape[1] == 2 and first_chunk >= 0 and record_count > 0
    geometry = rate_geometry(speed)
    if geometry is None:
        raise ValueError("Use a non-unity speed for stretched records.")
    hop, ratio = geometry.synthesis_hop, geometry.resample_step
    skip = floor((FFT_FRAMES // 2) / ratio) + 4

    spectrum = SpectrumResynthesis(FFT_FRAMES, geometry.analysis_hop, hop)
    overlap = OverlapAdd(FFT_FRAMES, hop, geometry.analysis_hop)
    windows, warmup, warmup_tail = raw_analysis_windows(pcm, first_chunk, speed, geometry, overlap.window)
    resampler = HermiteResampler()
    fft = AnalysisFFT(FFT_FRAMES)
    pending = np.empty((2, 0), dtype=np.float32)
    try:
        for block, frame in enumerate(windows):
            _, _, packed = spectrum.render([fft.forward(lane) for lane in frame], geometry.active_bins)
            synthesis = overlap.add(inverse_fft_samples(packed))
            if block < warmup:
                if block == warmup - 1 and warmup_tail:
                    # Keep the early drain's resampler state before discarding its output.
                    resampler.render(stereo_samples(synthesis[:, -warmup_tail:]), ratio)
                continue
            ready = resampler.render(stereo_samples(synthesis), ratio)
            discard = min(skip, ready.shape[1])
            skip -= discard
            pending = np.concatenate((pending, ready[:, discard:]), axis=1)
            while pending.shape[1] >= CACHE_HOP + CACHE_OVERLAP:
                yield np.trunc(pending[:, :CACHE_HOP + CACHE_OVERLAP] * 512).astype(np.int32)
                record_count -= 1
                if record_count == 0:
                    return
                pending = pending[:, CACHE_HOP:]
    finally:
        fft.close()

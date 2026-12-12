"""Generate the tested TDJ1 Key Lock cache records from source PCM."""

import ctypes as C
from itertools import count
from math import ceil, floor, log2

import numpy as np

from key_lock_spectrum import SpectrumResynthesis
from key_lock_synthesis import HermiteResampler, OverlapAdd, inverse_fft_samples, stereo_samples


FFT_FRAMES = 4096
INPUT_HOP = 1024
CACHE_HOP = 2200
CACHE_OVERLAP = 255
GEOMETRY = {0.8: (1280, 2048), 1.25: (818, 2048), 1.5: (682, 1024)}
FLOATS = C.POINTER(C.c_float)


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


def analysis_windows(pcm, first_source, warmup_blocks, window):
    half = FFT_FRAMES // 2
    silent = np.zeros((2, FFT_FRAMES), dtype=np.float32)
    for _ in range(warmup_blocks):
        yield silent
    for start in count(first_source - half, INPUT_HOP):
        samples = np.zeros((FFT_FRAMES, 2), dtype=np.float32)
        lower, upper = max(start, first_source), min(len(pcm), start + FFT_FRAMES)
        if lower < upper:
            samples[lower - start:upper - start] = pcm[lower:upper]
        left = samples[:, 0] * np.float32(0.6)
        right = samples[:, 1] * np.float32(0.4)
        yield np.roll(np.stack((left + right, left - right)) * window, -half, axis=1)


def raw_analysis_windows(pcm, first_chunk, speed, window):
    speed = float(np.float32(speed))
    source = floor(first_chunk * CACHE_HOP * speed)
    warmup = ceil((FFT_FRAMES // 2) * speed / INPUT_HOP)
    return analysis_windows(pcm, source, warmup, window), warmup


def cache_records(pcm, first_chunk, record_count, speed):
    """Yield consecutive stereo integer records with a shared 255-frame tail."""
    assert pcm.ndim == 2 and pcm.shape[1] == 2 and first_chunk >= 0 and record_count > 0
    hop, active_bins = GEOMETRY[speed]
    speed = float(np.float32(speed))
    ratio = float(np.float32(hop) * np.float32(speed) / np.float32(INPUT_HOP))
    skip = floor((FFT_FRAMES // 2) / ratio) + 4

    spectrum = SpectrumResynthesis(FFT_FRAMES, INPUT_HOP, hop)
    overlap = OverlapAdd(FFT_FRAMES, hop)
    windows, warmup = raw_analysis_windows(pcm, first_chunk, speed, overlap.window)
    resampler = HermiteResampler()
    fft = AnalysisFFT(FFT_FRAMES)
    pending = np.empty((2, 0), dtype=np.float32)
    try:
        for block, frame in enumerate(windows):
            _, _, packed = spectrum.render([fft.forward(lane) for lane in frame], active_bins)
            synthesis = overlap.add(inverse_fft_samples(packed))
            if block < warmup:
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

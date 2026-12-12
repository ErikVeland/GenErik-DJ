"""Offline TDJ1 synthesis window, overlap-add and fractional resampling."""

import numpy as np


def synthesis_weights(size, hop, analysis_hop):
    angle = (np.float32(np.pi) / np.float32(size - 1)) * np.arange(0, size, 2, dtype=np.float32)
    cosine = np.cos(angle.astype(np.float64)).astype(np.float32)
    half = (0.53836 - 0.46164 * cosine.astype(np.float64)).astype(np.float32)
    window = np.concatenate((half, half[::-1]))
    squared = window * window
    window = squared if analysis_hop == size // 4 else squared * window
    energy = np.zeros(hop, dtype=np.float32)
    for offset in range(0, size + 1, hop):
        # TDJ1 includes the endpoint, using the first weight again when the index wraps.
        positions = np.arange(offset, min(offset + hop, size + 1)) % size
        energy[:len(positions)] += window[positions] ** 2
    return window, np.float32(1) / energy


def inverse_fft_samples(packed):
    size = packed.shape[1] * 2
    bins = np.column_stack((packed[:, 0].real, packed[:, 1:], packed[:, 0].imag))
    return (np.fft.irfft(bins.astype(np.complex128), axis=1) * size).astype(np.float32)


def stereo_samples(lanes):
    primary, side = lanes
    return np.stack(((primary + side) / np.float32(1.2), (primary - side) / np.float32(0.8)))


class OverlapAdd:
    """Combine successive inverse FFT blocks on a fixed synthesis hop."""

    def __init__(self, size, hop, analysis_hop):
        self.hop = hop
        self.window, self.normalisation = synthesis_weights(size, hop, analysis_hop)
        self.pending = np.zeros((2, size), dtype=np.float32)

    def add(self, inverse_pcm):
        self.pending += np.roll(inverse_pcm * np.float32(0.5), len(self.window) // 2, axis=1) * self.window
        ready = self.pending[:, :self.hop] * self.normalisation
        self.pending[:, :-self.hop] = self.pending[:, self.hop:]
        self.pending[:, -self.hop:] = 0
        return ready


class HermiteResampler:
    """Retain three input samples and a fractional cursor across output requests."""

    def __init__(self):
        self.previous = np.zeros((2, 3), dtype=np.float32)
        self.position = 0.0

    def render(self, source, ratio):
        count = source.shape[1]
        samples = int(np.ceil((count - self.position) / ratio))
        positions = self.position + np.arange(samples, dtype=np.float64) * ratio
        indices = positions.astype(np.int32)
        t = (positions - indices).astype(np.float32)
        squared = t * t
        cubed = t * squared
        left = ((cubed + cubed) - np.float32(3) * squared) + np.float32(1)
        right = np.float32(3) * squared + cubed * np.float32(-2)
        outgoing = t + (cubed - (squared + squared))
        incoming = cubed - squared

        history = np.concatenate((self.previous, source), axis=1)
        a, b, c, d = (history[:, indices + offset] for offset in range(4))
        left_tangent = (((b - a) + c) - b) * np.float32(0.5)
        right_tangent = (((c - b) + d) - c) * np.float32(0.5)
        output = ((b * left + left_tangent * outgoing) + right_tangent * incoming) + c * right
        self.position += samples * ratio - count
        self.previous = history[:, -3:]
        return output

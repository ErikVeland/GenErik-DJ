"""Model TDJ1 peak selection and inverse FFT inputs from forward FFT blocks."""

from bisect import bisect_left
from dataclasses import dataclass

import numpy as np


TAU = np.float32(2 * np.pi)
PI = TAU / np.float32(2)
NEGATIVE_INVERSE_TAU = np.float32(-1 / (2 * np.pi))


def principal_phase(phase):
    shifted = phase + PI
    return (shifted + np.floor(shifted * NEGATIVE_INVERSE_TAU) * TAU) + PI


def frequency_bins(analysis_advance, fft_size, input_hop):
    scale = np.float32(fft_size) / (TAU * np.float32(input_hop))
    rounded = np.floor(analysis_advance * scale + np.float32(0.5)).astype(np.int32)
    return np.where(rounded <= 0, np.arange(len(rounded)), np.minimum(rounded, fft_size // 2 - 1))


def frequency_candidates(frequency, first_scan_bin, preceding_displacement):
    displacement = frequency - np.arange(len(frequency))
    rising = np.r_[preceding_displacement, displacement[first_scan_bin:-1]] > 0
    crossings = np.flatnonzero(rising & (displacement[first_scan_bin:] <= 0)) + first_scan_bin
    return list(range(1, first_scan_bin)) + crossings.tolist()


def select_peaks(frequency, magnitude, candidates, count, fft_size):
    middle_start = bisect_left(candidates, fft_size // 64, 0, count)
    upper_start = bisect_left(candidates, fft_size // 8, middle_start, count)
    selected = candidates[:middle_start].tolist()
    if middle_start < upper_start:
        first = candidates[middle_start]
        previous = candidates[middle_start - 1]
        left = first
        while left > 0 and abs(frequency[left] - first) < abs(frequency[left] - previous):
            left -= 1
        left_inside = left + 1
        for index in range(middle_start, upper_start):
            peak, following = candidates[index:index + 2]
            right = peak
            while right < len(frequency) - 1 and abs(frequency[right] - peak) < abs(frequency[right] - following):
                right += 1
            if magnitude[peak] >= max(magnitude[left_inside], magnitude[right - 1]):
                selected.append(int(peak))
            left_inside = right

    for index in range(upper_start, count):
        previous, peak, following = candidates[index - 1:index + 2]
        if magnitude[peak] >= max(magnitude[previous], magnitude[following]):
            selected.append(int(peak))

    selected[-1] = len(frequency) - 1
    return np.asarray(selected, dtype=np.int32)


def group_around_peaks(frequency, peaks):
    groups = []
    peak = 0
    for bin_index in frequency.tolist():
        while peak + 1 < len(peaks) and abs(bin_index - peaks[peak]) > abs(bin_index - peaks[peak + 1]):
            peak += 1
        groups.append(peaks[peak])
        peak = max(0, peak - 1)
    return np.asarray(groups, dtype=np.int32)


def reset_scores(previous, current, anchor_map, peaks):
    difference = np.abs(current - previous)
    scores = []
    for index, peak in enumerate(peaks):
        start = peaks[max(index - 1, 0)]
        outside = np.flatnonzero(anchor_map[start:] > peak)
        end = start + outside[0] if outside.size else len(anchor_map)
        changed = difference[start:end].astype(np.float64) > 1e-7
        old = previous[start:end][changed]
        delta = difference[start:end][changed]
        if delta.size:
            prior_energy = np.cumsum(old * old)[-1]
            changed_energy = np.cumsum(delta * delta)[-1]
            scores.append(changed_energy / (prior_energy + np.float32(1e-24)))
        else:
            scores.append(0)
    return np.array(scores)


@dataclass(frozen=True)
class PeakAnalysis:
    peaks: np.ndarray
    groups: np.ndarray
    phase: np.ndarray
    advance: np.ndarray
    magnitude: np.ndarray


class PeakSelector:
    """Carry the phase and candidate buffers across an uninterrupted FFT sequence."""

    def __init__(self, fft_size, input_hop):
        self.fft_size = fft_size
        self.input_hop = input_hop
        bins = fft_size // 2
        self.nominal_advance = np.arange(bins, dtype=np.float32) * (TAU * np.float32(input_hop) / np.float32(fft_size))
        self.first_scan_bin = fft_size // 256
        self.previous_phase = np.zeros(bins, dtype=np.float32)
        self.candidate_buffer = np.zeros(bins, dtype=np.int32)
        self.preceding_displacement = 0

    def analyse(self, spectrum, active_bins):
        assert self.first_scan_bin >= 2 and len(spectrum) == len(self.previous_phase)
        packed = spectrum / np.float32(self.fft_size)
        phase = np.angle(packed[:active_bins])
        phase[0] = PI if packed[0].real < 0 else 0
        nominal = self.nominal_advance[:active_bins]
        advance = nominal + principal_phase(phase - (self.previous_phase[:active_bins] + nominal))
        # TDJ1 fixes the DC frequency at zero before it assigns bins to peaks.
        advance[0] = 0
        self.previous_phase[:active_bins] = phase

        magnitude = np.maximum(np.abs(packed), np.float32(1e-8))
        magnitude[0] = max(abs(packed[0].real), np.float32(1e-8)) * np.float32(0.5)
        frequency = frequency_bins(advance, self.fft_size, self.input_hop)
        candidates = frequency_candidates(frequency, self.first_scan_bin, self.preceding_displacement)
        count = len(candidates)
        self.candidate_buffer[:count] = candidates
        # The last candidate compares against the next retained slot in the buffer.
        peaks = select_peaks(frequency, magnitude, self.candidate_buffer, count, self.fft_size)
        self.candidate_buffer[:len(peaks)] = peaks
        if len(peaks) >= self.first_scan_bin:
            self.preceding_displacement = int(peaks[self.first_scan_bin - 1])
        return PeakAnalysis(peaks, group_around_peaks(frequency, peaks.tolist()), phase, advance, magnitude)


class SpectrumResynthesis:
    """Render inverse FFT inputs with local phase and magnitude histories."""

    def __init__(self, fft_size, input_hop, synthesis_hop):
        self.selector = PeakSelector(fft_size, input_hop)
        self.synthesis_phase = np.zeros(fft_size // 2, dtype=np.float32)
        self.last_magnitude = np.zeros_like(self.synthesis_phase)
        self.older_magnitude = np.zeros_like(self.synthesis_phase)
        self.phase_ratio = np.float32(1)
        self.continuing_ratio = np.float32(synthesis_hop / input_hop)

    def render(self, forward, active_bins):
        primary, side = forward
        analysed = self.selector.analyse(primary, active_bins)
        peaks, groups = analysed.peaks, analysed.groups
        size = self.selector.fft_size
        ratio = self.phase_ratio
        use_last = ratio > 1 and self.selector.input_hop == size // 4
        prior_magnitude = self.last_magnitude if use_last else self.older_magnitude
        bin_map = np.pad(groups, (0, size // 2 - active_bins))
        reset = reset_scores(prior_magnitude, analysed.magnitude, bin_map, peaks) > 1

        prior = self.synthesis_phase[peaks]
        current = analysed.phase[peaks]
        nominal = self.selector.nominal_advance[peaks]
        continued = principal_phase(prior + analysed.advance[peaks] * ratio)
        restarted = principal_phase(prior + (nominal + principal_phase(current - prior - nominal)))
        primary_rotation = np.zeros_like(self.synthesis_phase)
        primary_rotation[peaks] = np.where(reset, restarted, continued) - current
        self.synthesis_phase[:active_bins] = analysed.phase + primary_rotation[groups]

        side_phase = np.angle(side[peaks])
        side_rotation = np.zeros_like(self.synthesis_phase)
        side_rotation[peaks] = (self.synthesis_phase[peaks] + (side_phase - current)) - side_phase
        self.older_magnitude, self.last_magnitude = self.last_magnitude, analysed.magnitude
        self.phase_ratio = self.continuing_ratio

        # The real FFT packs DC and Nyquist at index zero.
        bins = slice(1, active_bins)
        packed_edges = np.asarray([primary[0], side[0]]) / np.float32(size)
        inverse = np.zeros((2, size // 2), dtype=np.complex64)
        inverse[:, 0] = np.maximum(abs(packed_edges.real), np.float32(1e-8)) + 1j * abs(packed_edges.imag)
        inverse[0, bins] = primary[bins] * np.exp(1j * primary_rotation[groups[bins]]) / size
        inverse[1, bins] = side[bins] * np.exp(1j * side_rotation[groups[bins]]) / size
        return peaks, groups, inverse

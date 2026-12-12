#include "TDJKeylockCache.h"
#include "TDJPackedLoopPCM.h"

#include <Accelerate/Accelerate.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <limits>
#include <new>

#pragma clang fp contract(off)

namespace {
constexpr int fftPower = 12;
constexpr int fftFrames = 1 << fftPower;
constexpr int fftBins = fftFrames / 2;
constexpr int normalHop = fftFrames / 4;
constexpr int firstScannedBin = fftFrames / 256;
constexpr double fullTurn = 6.28318530717958647692;
constexpr float tau = static_cast<float>(fullTurn);
constexpr float halfTurn = tau / 2;
constexpr float negativeInverseTau = static_cast<float>(-1 / fullTurn);
constexpr float minimumMagnitude = 1e-8f;

using Band = std::array<float, fftBins>;
using Block = std::array<float, fftFrames>;

struct Geometry {
    int analysisHop, synthesisHop, bins;
    float phaseStep, resampleStep;
};

Geometry makeGeometry(float speed) {
    float duration = 1 / speed;
    int shift = 2 + (duration > 1.5) + (duration > 2.2) + (duration > 3.2) + (duration > 4.2);
    int input = fftFrames >> shift;
    int output = static_cast<int>(input * duration) & ~1;
    int bins = speed > 0.7 && speed < 1.3 ? fftBins : fftBins / 2;
    float step = static_cast<float>(output) / input;
    return {input, output, bins, step, step / duration};
}

float wrapPhase(float phase) {
    float shifted = phase + halfTurn;
    return (shifted + std::floor(shifted * negativeInverseTau) * tau) + halfTurn;
}

// Aligned FFT buffers keep the rounding consistent at peak-selection boundaries.
struct alignas(64) SplitBand {
    Band real{}, imag{};

    DSPSplitComplex view() { return {real.data(), imag.data()}; }
};

struct PhaseHistory {
    explicit PhaseHistory(Geometry geometry) : geometry(geometry) {
        float advance = tau * geometry.analysisHop / fftFrames;
        for (int bin = 0; bin < fftBins; ++bin)
            nominal[bin] = bin * advance;
    }

    void process(SplitBand &primary, SplitBand &side) {
        analyse(primary);
        int count = selectPeaks();
        assignGroups(count);
        rotate(primary, side, count);
        magnitudeSlot = (magnitudeSlot + 1) % magnitudes.size();
        phaseStep = geometry.phaseStep;
    }

  private:
    void analyse(SplitBand &primary) {
        auto data = primary.view();
        auto &magnitude = magnitudes[magnitudeSlot];
        vDSP_zvphas(&data, 1, phase.data(), 1, geometry.bins);
        vDSP_zvabs(&data, 1, magnitude.data(), 1, fftBins);
        phase[0] = primary.real[0] < 0 ? halfTurn : 0;
        magnitude[0] = std::abs(primary.real[0]);
        for (float &value : magnitude)
            value = std::max(value / fftFrames, minimumMagnitude);
        magnitude[0] *= 0.5f;

        float scale = fftFrames / (tau * geometry.analysisHop);
        for (int bin = 0; bin < geometry.bins; ++bin) {
            advance[bin] = nominal[bin] + wrapPhase(phase[bin] - (priorAnalysis[bin] + nominal[bin]));
            priorAnalysis[bin] = phase[bin];
            int rounded = static_cast<int>(std::floor(advance[bin] * scale + 0.5f));
            frequency[bin] = rounded > 0 ? std::min(rounded, fftBins - 1) : bin;
        }
        advance[0] = 0;
        frequency[0] = 0;
    }

    int selectPeaks() {
        int candidates = 0;
        for (int bin = 1; bin < firstScannedBin; ++bin)
            candidate[candidates++] = bin;
        int displacement = precedingDisplacement;
        for (int bin = firstScannedBin; bin < geometry.bins; ++bin) {
            int next = frequency[bin] - bin;
            if (displacement > 0 && next <= 0)
                candidate[candidates++] = bin;
            displacement = next;
        }
        const auto &magnitude = magnitudes[magnitudeSlot];
        auto end = candidate.begin() + candidates;
        auto middleStart = std::lower_bound(candidate.begin(), end, fftFrames / 64);
        int middle = static_cast<int>(middleStart - candidate.begin());
        int upper = static_cast<int>(std::lower_bound(middleStart, end, fftFrames / 8) - candidate.begin());
        std::copy_n(candidate.begin(), middle, peak.begin());
        int selected = middle;
        if (middle < upper) {
            int first = candidate[middle];
            int previous = candidate[middle - 1];
            int left = first;
            while (left > 0 && std::abs(frequency[left] - first) < std::abs(frequency[left] - previous))
                --left;
            int leftInside = left + 1;
            for (int index = middle; index < upper; ++index) {
                int anchor = candidate[index];
                int following = candidate[index + 1];
                int right = anchor;
                while (right < geometry.bins - 1 &&
                       std::abs(frequency[right] - anchor) < std::abs(frequency[right] - following))
                    ++right;
                if (magnitude[anchor] >= std::max(magnitude[leftInside], magnitude[right - 1]))
                    peak[selected++] = anchor;
                leftInside = right;
            }
        }
        for (int index = upper; index < candidates; ++index) {
            int anchor = candidate[index];
            if (magnitude[anchor] >= std::max(magnitude[candidate[index - 1]], magnitude[candidate[index + 1]]))
                peak[selected++] = anchor;
        }
        peak[selected - 1] = geometry.bins - 1;
        // The final candidate compares with a slot retained from the preceding block.
        std::copy_n(peak.begin(), selected, candidate.begin());
        if (selected >= firstScannedBin)
            precedingDisplacement = peak[firstScannedBin - 1];
        return selected;
    }

    void assignGroups(int count) {
        int index = 0;
        for (int bin = 0; bin < geometry.bins; ++bin) {
            int frequencyBin = frequency[bin];
            while (index + 1 < count && std::abs(frequencyBin - peak[index]) > std::abs(frequencyBin - peak[index + 1]))
                ++index;
            group[bin] = peak[index];
            index = std::max(0, index - 1);
        }
    }

    void rotate(SplitBand &primary, SplitBand &side, int count) {
        const auto &magnitude = magnitudes[magnitudeSlot];
        bool useLast = phaseStep > 1 && geometry.analysisHop == normalHop;
        const auto &old = magnitudes[(magnitudeSlot + (useLast ? 2 : 1)) % magnitudes.size()];
        for (int index = 0; index < count; ++index) {
            int anchor = peak[index];
            float priorEnergy = 0, changedEnergy = 0;
            for (int bin = peak[std::max(index - 1, 0)]; bin < fftBins && group[bin] <= anchor; ++bin) {
                float delta = magnitude[bin] - old[bin];
                if (std::abs(delta) > 1e-7) {
                    priorEnergy += old[bin] * old[bin];
                    changedEnergy += delta * delta;
                }
            }
            float prior = synthesis[anchor];
            float current = phase[anchor];
            float next = changedEnergy / (priorEnergy + 1e-24f) > 1
                ? wrapPhase(prior + (nominal[anchor] + wrapPhase(current - prior - nominal[anchor])))
                : wrapPhase(prior + advance[anchor] * phaseStep);
            primaryRotation[anchor] = next - current;
        }
        for (int bin = 0; bin < geometry.bins; ++bin)
            synthesis[bin] = phase[bin] + primaryRotation[group[bin]];
        for (int index = 0; index < count; ++index) {
            int anchor = peak[index];
            float phaseSide = std::atan2(side.imag[anchor], side.real[anchor]);
            sideRotation[anchor] = (synthesis[anchor] + (phaseSide - phase[anchor])) - phaseSide;
        }
        pack(primary, primaryRotation);
        pack(side, sideRotation);
    }

    void pack(SplitBand &band, const Band &rotation) {
        band.real[0] = std::max(std::abs(band.real[0]) / fftFrames, minimumMagnitude);
        band.imag[0] = std::abs(band.imag[0]) / fftFrames;
        for (int bin = 1; bin < geometry.bins; ++bin) {
            float angle = rotation[group[bin]];
            float cosine = std::cos(angle), sine = std::sin(angle);
            float real = band.real[bin], imag = band.imag[bin];
            band.real[bin] = (real * cosine - imag * sine) / fftFrames;
            band.imag[bin] = (real * sine + imag * cosine) / fftFrames;
        }
        std::fill(band.real.begin() + geometry.bins, band.real.end(), 0);
        std::fill(band.imag.begin() + geometry.bins, band.imag.end(), 0);
    }

    Geometry geometry;
    Band nominal{}, phase{}, priorAnalysis{}, advance{}, synthesis{}, primaryRotation{}, sideRotation{};
    std::array<Band, 3> magnitudes{};
    size_t magnitudeSlot = 0;
    std::array<int, fftBins> frequency{}, group{}, peak{};
    std::array<int, fftBins + 1> candidate{};
    int precedingDisplacement = 0;
    float phaseStep = 1;
};

float hermite(const float *samples, float t) {
    float a = samples[0], b = samples[1], c = samples[2], d = samples[3];
    float squared = t * t, cubed = t * squared;
    float outgoing = t + (cubed - (squared + squared));
    float incoming = cubed - squared;
    float left = ((cubed + cubed) - 3 * squared) + 1;
    float right = 3 * squared + cubed * -2;
    float leftTangent = (((b - a) + c) - b) * 0.5f;
    float rightTangent = (((c - b) + d) - c) * 0.5f;
    return ((b * left + leftTangent * outgoing) + rightTangent * incoming) + c * right;
}
} // namespace

struct tdj_keylock_cache {
    tdj_keylock_cache(uint64_t sourceFrames, uint64_t firstChunk, float speed)
        : geometry(makeGeometry(speed)), phase(geometry), totalFrames(sourceFrames), nextChunk(firstChunk), rate(speed),
          readHead(static_cast<uint64_t>(sourcePosition(firstChunk, speed))),
          trim(static_cast<int>(fftBins / static_cast<double>(geometry.resampleStep)) + 4) {
        for (int i = 0; i < fftBins; ++i) {
            float angle = (halfTurn / (fftFrames - 1)) * (2 * i);
            float cosine = static_cast<float>(std::cos(static_cast<double>(angle)));
            float weight = static_cast<float>(0.53836 - 0.46164 * cosine);
            float squared = weight * weight;
            window[i] = window[fftFrames - 1 - i] = geometry.analysisHop == normalHop ? squared : squared * weight;
        }
        for (int offset = 0; offset < geometry.synthesisHop; ++offset) {
            float energy = 0;
            for (int i = offset; i <= fftFrames; i += geometry.synthesisHop) {
                float weight = window[i % fftFrames];
                energy += weight * weight;
            }
            gain[offset] = 1 / energy;
        }
        int hop = geometry.synthesisHop;
        int queued = -(fftBins + (fftBins / geometry.analysisHop - 1) * hop);
        int group = normalHop / geometry.analysisHop;
        while (silentBlocks < (queued < 0 ? (128 - queued + hop - 1) / hop + 1 : group)) {
            queued += hop;
            ++silentBlocks;
        }
        warmupTail = std::max(queued, 0);
    }

    static double sourcePosition(uint64_t chunk, float speed) {
        return static_cast<double>(chunk) * TDJ_KEYLOCK_CACHE_HOP * speed;
    }

    bool appendSource(tdj_grid_reset_read_frames read, void *context) {
        int count = firstWindow ? fftBins : geometry.analysisHop;
        auto available = static_cast<uint32_t>(std::min<uint64_t>(count, totalFrames - readHead));
        if (available && !read(context, readHead, available, readBuffer.data()))
            return false;
        auto end = readBuffer.begin() + 2 * available;
        if (!std::all_of(readBuffer.begin(), end, [](float sample) { return std::isfinite(sample); }))
            return false;
        std::fill(end, readBuffer.begin() + 2 * count, 0);
        int keep = fftFrames - count;
        for (auto &lane : input)
            std::memmove(lane.data(), lane.data() + count, keep * sizeof(float));
        for (int i = 0; i < count; ++i) {
            float left = (readBuffer[2 * i] * 32768) * 0.6f;
            float right = (readBuffer[2 * i + 1] * 32768) * 0.4f;
            input[0][keep + i] = left + right;
            input[1][keep + i] = left - right;
        }
        readHead += available;
        firstWindow = false;
        return true;
    }

    void transform() {
        for (int lane = 0; lane < 2; ++lane) {
            for (int i = 0; i < fftFrames; ++i) {
                int at = (i + fftBins) % fftFrames;
                time[i] = input[lane][at] * window[at];
            }
            auto band = bands[lane].view();
            vDSP_ctoz(reinterpret_cast<const DSPComplex *>(time.data()), 2, &band, 1, fftBins);
            vDSP_fft_zrip(fft, &band, 1, fftPower, FFT_FORWARD);
        }
        phase.process(bands[0], bands[1]);
        for (int lane = 0; lane < 2; ++lane) {
            auto band = bands[lane].view();
            vDSP_fft_zrip(fft, &band, 1, fftPower, FFT_INVERSE);
            vDSP_ztoc(&band, 1, reinterpret_cast<DSPComplex *>(time.data()), 2, fftBins);
            for (int i = 0; i < fftFrames; ++i)
                overlap[lane][i] += (time[(i + fftBins) % fftFrames] * 0.5f) * window[i];
        }
    }

    void resample(int first, int count, bool discard) {
        for (int i = 0; i < count; ++i) {
            float primary = overlap[0][first + i] * gain[first + i];
            float side = overlap[1][first + i] * gain[first + i];
            history[0][i + 3] = (primary + side) / 1.2f;
            history[1][i + 3] = (primary - side) / 0.8f;
        }
        double step = geometry.resampleStep;
        int frames = static_cast<int>(std::ceil((count - resamplePosition) / step));
        for (int i = 0; i < frames && !discard; ++i) {
            if (trim > 0) {
                --trim;
                continue;
            }
            double position = resamplePosition + i * step;
            int index = static_cast<int>(position);
            float fraction = static_cast<float>(position - index);
            for (int lane = 0; lane < 2; ++lane) {
                float sample = hermite(history[lane].data() + index, fraction);
                queue[2 * queuedFrames + lane] = std::trunc(sample * 512) * 0x1p-24f;
            }
            ++queuedFrames;
        }
        resamplePosition += frames * step - count;
        for (auto &lane : history)
            std::copy_n(lane.begin() + count, 3, lane.begin());
    }

    template<typename WriteRecord>
    tdj_keylock_cache_status step(tdj_grid_reset_read_frames read, void *context, WriteRecord writeRecord) {
        double postrollEnd = std::ceil(static_cast<double>(totalFrames) / rate) + TDJ_KEYLOCK_CACHE_POSTROLL;
        if (static_cast<double>(nextChunk) * TDJ_KEYLOCK_CACHE_HOP >= postrollEnd)
            return TDJ_KEYLOCK_CACHE_END;
        if (silentBlocks == 0 && !appendSource(read, context))
            return TDJ_KEYLOCK_CACHE_RETRY;
        transform();
        int hop = geometry.synthesisHop;
        if (silentBlocks == 0)
            resample(0, hop, false);
        else if (--silentBlocks == 0 && warmupTail > 0)
            resample(hop - warmupTail, warmupTail, true);
        for (auto &lane : overlap) {
            std::memmove(lane.data(), lane.data() + hop, (fftFrames - hop) * sizeof(float));
            std::fill(lane.end() - hop, lane.end(), 0);
        }
        if (queuedFrames < TDJ_KEYLOCK_CACHE_RECORD)
            return TDJ_KEYLOCK_CACHE_WORK;
        if (!writeRecord(queue.data()))
            return TDJ_KEYLOCK_CACHE_INVALID;
        queuedFrames -= TDJ_KEYLOCK_CACHE_HOP;
        std::memmove(queue.data(), queue.data() + TDJ_KEYLOCK_CACHE_HOP * 2, queuedFrames * 2 * sizeof(float));
        ++nextChunk;
        return TDJ_KEYLOCK_CACHE_READY;
    }

    Geometry geometry;
    PhaseHistory phase;
    uint64_t totalFrames, nextChunk;
    float rate;
    uint64_t readHead;
    int trim, silentBlocks = 0, warmupTail = 0, queuedFrames = 0;
    bool firstWindow = true;
    FFTSetup fft = nullptr;
    double resamplePosition = 0;
    Block window{}, gain{}, readBuffer{};
    alignas(64) Block time{};
    std::array<SplitBand, 2> bands{};
    std::array<Block, 2> input{}, overlap{};
    std::array<std::array<float, 3 + fftFrames>, 2> history{};
    std::array<float, 2 * (TDJ_KEYLOCK_CACHE_RECORD + fftFrames)> queue{};
};

tdj_keylock_cache *tdj_keylock_cache_create(uint64_t source_frames, uint64_t first_chunk, double speed) {
    float rate = static_cast<float>(speed);
    if (!(speed >= 0.125 && speed <= 8) || rate == 1 ||
        tdj_keylock_cache::sourcePosition(first_chunk, rate) >= source_frames)
        return nullptr;
    auto *cache = new (std::nothrow) tdj_keylock_cache(source_frames, first_chunk, rate);
    if (cache && (cache->fft = vDSP_create_fftsetup(fftPower, kFFTRadix2)))
        return cache;
    delete cache;
    return nullptr;
}

void tdj_keylock_cache_destroy(tdj_keylock_cache *cache) {
    if (cache)
        vDSP_destroy_fftsetup(cache->fft);
    delete cache;
}

tdj_keylock_cache_status tdj_keylock_cache_step(tdj_keylock_cache *cache, tdj_grid_reset_read_frames read,
                                               void *context, float *output) {
    if (!cache || !read || !output)
        return TDJ_KEYLOCK_CACHE_RETRY;
    return cache->step(read, context, [output](const float *pcm) {
        std::copy_n(pcm, TDJ_KEYLOCK_CACHE_RECORD * 2, output);
        return true;
    });
}

tdj_keylock_cache_status tdj_keylock_cache_step_packed(tdj_keylock_cache *cache, tdj_grid_reset_read_frames read,
                                                      void *context, uint8_t *output, size_t size,
                                                      unsigned format) {
    size_t recordSize = tdj_keylock_cache_packed_size(TDJ_KEYLOCK_CACHE_RECORD, format);
    if (!cache || !read || !output || !recordSize || size < recordSize)
        return TDJ_KEYLOCK_CACHE_INVALID;
    return cache->step(read, context, [output, format](const float *pcm) {
        constexpr unsigned samples = 2 * TDJ_KEYLOCK_CACHE_RECORD;
        float peak = 0;
        for (unsigned i = 0; i < samples; ++i) {
            if (!std::isfinite(pcm[i]))
                return false;
            peak = std::max(peak, std::abs(pcm[i]));
        }
        const float range = tdj_packed_loop_sample_limit(format);
        const float limit = range - 1;
        const float scale = std::min(std::max(peak, 0x1p-20f) / limit, std::numeric_limits<float>::max() / range);
        std::memcpy(output, &scale, sizeof(scale));
        auto *bytes = output + sizeof(scale);
        const auto encode = [scale, limit](float value) {
            return static_cast<uint32_t>(std::lrint(std::clamp(value / scale, -limit, limit)));
        };
        if (format == TDJ_KEYLOCK_CACHE_PACKED_12) {
            for (unsigned i = 0; i < samples; i += 2, bytes += 3) {
                const auto left = encode(pcm[i]);
                const auto right = encode(pcm[i + 1]);
                bytes[0] = static_cast<uint8_t>(left);
                bytes[1] = static_cast<uint8_t>(((left >> 8) & 15) | (right << 4));
                bytes[2] = static_cast<uint8_t>(right >> 4);
            }
            return true;
        }
        for (unsigned i = 0; i < samples; ++i, bytes += format) {
            const auto sample = encode(pcm[i]);
            bytes[0] = static_cast<uint8_t>(sample);
            bytes[1] = static_cast<uint8_t>(sample >> 8);
            if (format == 3)
                bytes[2] = static_cast<uint8_t>(sample >> 16);
        }
        return true;
    });
}

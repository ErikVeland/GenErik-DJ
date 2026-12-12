#pragma once

// Linked only into the offline saved-loop comparison probe.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>

namespace {

struct SavedLoopCache {
    std::vector<int32_t> stereo;
    int64_t first = 0;

    SavedLoopCache() {
        const char *path = std::getenv("GENERIK_FIDELITY_CACHE_PCM32");
        if (!path || !*path)
            return;
        FILE *file = std::fopen(path, "rb");
        if (!file || std::fseek(file, 0, SEEK_END))
            std::abort();
        long bytes = std::ftell(file);
        if (bytes <= 0 || bytes % (2 * sizeof(int32_t)) || std::fseek(file, 0, SEEK_SET))
            std::abort();
        stereo.resize(bytes / sizeof(int32_t));
        if (std::fread(stereo.data(), sizeof(int32_t), stereo.size(), file) != stereo.size())
            std::abort();
        std::fclose(file);
        const char *start = std::getenv("GENERIK_FIDELITY_CACHE_FIRST");
        if (!start)
            std::abort();
        first = std::strtoll(start, nullptr, 10);
    }

    void read(int64_t frame, float &left, float &right) const {
        const auto offset = frame - first;
        if (offset < 0 || size_t(offset) >= stereo.size() / 2)
            std::abort();
        left = stereo[2 * offset] / 16777216.f;
        right = stereo[2 * offset + 1] / 16777216.f;
    }
};

const SavedLoopCache &savedLoopCacheFixture() {
    static const SavedLoopCache cache;
    return cache;
}

struct SavedLoopCacheCursor {
    int64_t frame = -1, loopIn = -1, loopOut = -1;

    void reset() { frame = -1; }

    void replace(double source, double speed, double start, double end, float &left, float &right) {
        const auto &cache = savedLoopCacheFixture();
        if (cache.stereo.empty())
            return;
        frame = std::llround(source / speed);
        loopIn = end > start ? std::llround(start / speed) : -1;
        loopOut = end > start ? std::llround(end / speed) : -1;
        cache.read(frame, left, right);
    }

    void replaceTail(unsigned count, float *left, float *right) const {
        if (frame < 0)
            return;
        auto next = frame + 1;
        for (unsigned index = 0; index < count; ++index, ++next) {
            if (next == loopOut)
                next = loopIn;
            savedLoopCacheFixture().read(next, left[index], right[index]);
        }
    }
};

} // namespace

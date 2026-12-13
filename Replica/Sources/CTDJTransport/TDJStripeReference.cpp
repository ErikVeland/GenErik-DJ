#include "TDJKeylockCache.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <memory>

namespace {
struct ReferenceSource {
    tdj_engine *engine;
    unsigned deck;
    tdj_grid_reset_voice_request request;
    uint64_t frames;
    double rate;
    tdj_grid_reset_read_frames read;
    void *reader;
};

bool prepareReference(void *context, uint64_t first, uint32_t count, float *output) {
    const auto &source = *static_cast<const ReferenceSource *>(context);
    constexpr unsigned hop = TDJ_KEYLOCK_CACHE_HOP;
    uint64_t wantedChunk = first / hop;
    uint64_t chunk = wantedChunk > 3 ? wantedChunk - 3 : 0;
    double stretch = tdj_saved_loop_cache_rate(source.request.speed, source.rate);
    std::unique_ptr<tdj_keylock_cache, decltype(&tdj_keylock_cache_destroy)> cache(
        tdj_keylock_cache_create(source.frames, chunk, stretch), tdj_keylock_cache_destroy);
    if (!cache)
        return false;
    std::array<float, 2 * TDJ_KEYLOCK_CACHE_RECORD> record;
    while (count && tdj_grid_reset_preparation_current(source.engine, source.deck, source.request)) {
        auto result = tdj_keylock_cache_step(cache.get(), source.read, source.reader, record.data());
        if (result == TDJ_KEYLOCK_CACHE_WORK)
            continue;
        if (result != TDJ_KEYLOCK_CACHE_READY)
            return false;
        if (chunk++ < wantedChunk)
            continue;
        unsigned offset = first % hop;
        unsigned frames = std::min(count, hop - offset);
        // The next record supplies the overlap at its own start.
        const float *start = record.data() + 2 * offset;
        if (!std::all_of(start, start + 2 * frames, [](float sample) { return std::isfinite(sample); }))
            return false;
        std::copy_n(start, 2 * frames, output);
        first += frames;
        count -= frames;
        output += 2 * frames;
    }
    return count == 0;
}
}

bool tdj_prepare_stripe_reset_voice(tdj_engine *engine, unsigned deck, const tdj_asset *asset,
    tdj_grid_reset_voice_request request, tdj_grid_reset_read_frames read, void *reader,
    uint64_t reference_frames, double reference_rate, tdj_grid_reset_read_frames read_reference, void *reference_reader) {
    ReferenceSource source{engine, deck, request, reference_frames, reference_rate, read_reference, reference_reader};
    return tdj_prepare_grid_reset_voice_with_reference(engine, deck, asset, request, read, reader,
        read_reference && reference_frames ? prepareReference : nullptr, &source);
}

extern "C" {
#include "TDJTransport.h"
}
#include <algorithm>
#include <array>
#include <cassert>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <new>
#include <time.h>
#include <tuple>
#include <unistd.h>
#include <vector>

static thread_local bool checking = false;
static thread_local size_t allocations = 0;
void *operator new(size_t size) {
    if (checking)
        ++allocations;
    if (void *p = std::malloc(size ? size : 1))
        return p;
    throw std::bad_alloc();
}
void *operator new[](size_t size) {
    return ::operator new(size);
}
void operator delete(void *p) noexcept {
    std::free(p);
}
void operator delete[](void *p) noexcept {
    std::free(p);
}
void operator delete(void *p, size_t) noexcept {
    std::free(p);
}
void operator delete[](void *p, size_t) noexcept {
    std::free(p);
}

enum class SavedLoopCase { cold, ready, cancelled, staleGeneration, shortSpan, staleRate, late, lateShortSpan, staleTicket, wrongBounds };
enum class FluxChange { none, tempo, jump, load };

struct LateFluxPublication {
    unsigned block = 0;
    unsigned slot = 0;
    double output_rate = 44100;
    FluxChange change = FluxChange::none;
    tdj_asset *replacement = nullptr;
};

static std::vector<float> saved_loop_preview(tdj_asset *asset, SavedLoopCase test, bool promote = false,
                                             bool preview_only_span = false, bool chunked = false,
                                             LateFluxPublication delivery = {}) {
    constexpr unsigned block = 128;
    const uint32_t cache_frames = chunked ? 11255 : preview_only_span ? 650 : 20000;
    const double loop_end = preview_only_span ? 8980 : 13230;
    auto *engine = tdj_engine_create(delivery.output_rate, 1);
    assert(engine);
    tdj_command load{};
    load.kind = TDJ_LOAD;
    load.asset = asset;
    load.generation = 1;
    load.flag = 8;
    load.value2 = 120;
    load.load_loop_start = 8820;
    load.load_loop_end = loop_end;
    assert(tdj_submit(engine, load));
    tdj_command speed{};
    speed.kind = TDJ_FREE_RATE;
    speed.generation = 1;
    speed.value = 0.8;
    assert(tdj_submit(engine, speed));
    float left[block], right[block];
    tdj_render(engine, block, left, right);

    tdj_saved_loop_cache_request request{};
    request.ticket = 7;
    request.generation = test == SavedLoopCase::staleGeneration ? 2 : 1;
    const bool short_span = test == SavedLoopCase::shortSpan || test == SavedLoopCase::lateShortSpan;
    request.first_frame = chunked ? 8800 : short_span ? 12500 : preview_only_span ? 10600 : 8000;
    request.speed = test == SavedLoopCase::staleRate ? 0.9 : 0.8;
    request.loop_start = 8820;
    request.loop_end = loop_end + (test == SavedLoopCase::wrongBounds ? 2 : 0);
    std::vector<float> cache(cache_frames * 2, 0.6f);
    tdj_saved_loop_cache_expect_at(engine, 0, delivery.slot, 7);
    auto publish = [&] {
        return tdj_publish_saved_loop_cache_at(engine, 0, delivery.slot, request, cache.data(), cache_frames);
    };
    if (test == SavedLoopCase::cancelled) {
        tdj_saved_loop_cache_expect_at(engine, 0, delivery.slot, 8);
        assert(!publish());
    } else if (test != SavedLoopCase::cold && test != SavedLoopCase::late && test != SavedLoopCase::lateShortSpan) {
        assert(publish());
    }
    if (test == SavedLoopCase::staleTicket)
        tdj_saved_loop_cache_expect_at(engine, 0, delivery.slot, 8);
    if (test == SavedLoopCase::ready)
        std::fill(cache.begin(), cache.end(), -0.6f);
    tdj_command preview{};
    preview.kind = TDJ_CUE_RECALL;
    preview.flag = TDJ_CUE_RECALL_PREVIEW;
    preview.generation = 1;
    preview.value = 8820;
    if (delivery.slot == TDJ_SAVED_LOOP_ALTERNATE_SLOT)
        preview.saved_loop_alternate_ticket = 7;
    else
        preview.saved_loop_cache_ticket = 7;
    assert(tdj_submit(engine, preview));

    std::vector<float> audio;
    for (unsigned call = 0; call < 60; ++call) {
        checking = true;
        tdj_render(engine, block, left, right);
        checking = false;
        audio.insert(audio.end(), left, left + block);
        if ((test == SavedLoopCase::late && call == 0 && !delivery.block) ||
            (test == SavedLoopCase::lateShortSpan && call == 24))
            assert(publish());
    }
    tdj_snapshot snapshot{};
    assert(tdj_read_snapshot(engine, &snapshot));
    assert(snapshot.a.state == TDJ_PLAYING && snapshot.a.loop_enabled && snapshot.a.last_start_frame == block);
    if (test == SavedLoopCase::ready)
        assert(audio.back() > 0.4f);
    if (promote) {
        tdj_command flux{};
        flux.kind = TDJ_FLUX;
        flux.flag = 1;
        flux.generation = 1;
        assert(tdj_submit(engine, flux));
        tdj_command play{};
        play.kind = TDJ_PLAY;
        play.flag = TDJ_PLAY_PROMOTE_HOTCUE;
        play.generation = 1;
        play.value = 8820;
        assert(tdj_submit(engine, play));
        tdj_command lift{};
        lift.kind = TDJ_LOOP;
        lift.flag = TDJ_LOOP_RELEASE_PROMOTED_HOTCUE;
        lift.generation = 1;
        lift.value = 8820;
        lift.value2 = loop_end;
        assert(tdj_submit(engine, lift));
        audio.clear();
        for (unsigned call = 0; call < 160; ++call) {
            if (delivery.change == FluxChange::tempo && (call == 8 || call == 16)) {
                speed.value = call == 8 ? 0.9 : 0.8;
                speed.id = call;
                assert(tdj_submit(engine, speed));
            } else if (delivery.change == FluxChange::jump && call == 8) {
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_JUMP, .flag = TDJ_JUMP_HOTCUE,
                                                      .id = 8, .generation = 1, .value = 10000}));
            } else if (delivery.change == FluxChange::load && call == 8) {
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .flag = TDJ_PLAY_STOP,
                                                      .id = 4, .generation = 1}));
                load.id = 8;
                load.generation = 2;
                load.asset = delivery.replacement;
                load.load_loop_start = load.load_loop_end = 0;
                assert(tdj_submit(engine, load));
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .id = 16, .generation = 2}));
            }
            if (test == SavedLoopCase::late && delivery.block && call == delivery.block)
                assert(publish());
            checking = true;
            tdj_render(engine, block, left, right);
            checking = false;
            audio.insert(audio.end(), left, left + block);
        }
        assert(tdj_read_snapshot(engine, &snapshot));
        assert(snapshot.a.state == TDJ_PLAYING && !snapshot.a.loop_enabled);
        if (delivery.change != FluxChange::none) {
            tdj_message message;
            unsigned applied = 0;
            while (tdj_read_message(engine, &message)) {
                if (message.command_id == 4 || message.command_id == 8 || message.command_id == 16) {
                    assert(message.status == TDJ_OK);
                    ++applied;
                }
            }
            const unsigned expected = delivery.change == FluxChange::load ? 3 : delivery.change == FluxChange::tempo ? 2 : 1;
            assert(applied == expected);
            assert(snapshot.a.generation == (delivery.change == FluxChange::load ? 2u : 1u));
        }
        if (test == SavedLoopCase::ready)
            assert(snapshot.a.source_frame > (request.first_frame + cache_frames) * request.speed);
    }
    if (test == SavedLoopCase::ready) {
        tdj_saved_loop_cache_expect_at(engine, 0, delivery.slot, 8);
        request.ticket = 8;
        assert(publish() == promote);
        tdj_command stop{};
        stop.kind = TDJ_PLAY;
        stop.flag = TDJ_PLAY_STOP;
        stop.generation = 1;
        assert(tdj_submit(engine, stop));
        tdj_render(engine, block, left, right);
        assert(publish());
    }
    tdj_engine_destroy(engine);
    return audio;
}

static void check_saved_loop_cache() {
    std::vector<float> source(44100 * 2, 0.05f);
    auto *asset = tdj_asset_create(source.data(), 44100, 44100);
    assert(asset);
    auto cold = saved_loop_preview(asset, SavedLoopCase::cold);
    auto prepared = saved_loop_preview(asset, SavedLoopCase::ready);
    for (auto fallback : {SavedLoopCase::cancelled, SavedLoopCase::staleGeneration, SavedLoopCase::shortSpan,
                          SavedLoopCase::staleRate, SavedLoopCase::staleTicket,
                          SavedLoopCase::wrongBounds})
        assert(saved_loop_preview(asset, fallback) == cold);
    auto late_held = saved_loop_preview(asset, SavedLoopCase::late);
    assert(std::equal(late_held.begin(), late_held.begin() + 129, cold.begin()));
    assert(late_held[2048] == prepared[2048]);
    assert(saved_loop_preview(asset, SavedLoopCase::lateShortSpan) == cold);
    assert(prepared[2048] > cold[2048] + 0.2f);
    assert(prepared.back() > cold.back() + 0.2f);
    const auto chunked = saved_loop_preview(asset, SavedLoopCase::ready, false, false, true);
    assert(std::abs(chunked[512] - prepared[512] * (255.0f / 256)) < 1e-6f);
    assert(std::abs(chunked[550] - prepared[550] * (255.0f / 256)) < 1e-6f);
    assert(chunked[640] == prepared[640]);
    auto release = saved_loop_preview(asset, SavedLoopCase::ready, true);
    assert(release[2048] > cold[2048] + 0.2f);
    assert(std::abs(release.back()) < 0.1f);
    for (size_t frame = 1; frame < release.size(); ++frame)
        assert(std::abs(release[frame] - release[frame - 1]) < 0.03f);
    auto short_release = saved_loop_preview(asset, SavedLoopCase::ready, true, true);
    assert(std::abs(short_release[2048]) < 0.1f);
    const auto cold_release = saved_loop_preview(asset, SavedLoopCase::cold, true);
    const auto late_release = saved_loop_preview(asset, SavedLoopCase::late, true, false, false, {1});
    assert(late_release[2048] > cold_release[2048] + 0.2f);
    assert(late_release.front() == cold_release.front());
    for (size_t frame = 1; frame < late_release.size(); ++frame)
        assert(std::abs(late_release[frame] - late_release[frame - 1]) < 0.03f);
    for (auto delivery : {LateFluxPublication{3}, LateFluxPublication{8, TDJ_SAVED_LOOP_ALTERNATE_SLOT},
                          LateFluxPublication{8, 0, 48000}, LateFluxPublication{16, 0, 96000}}) {
        const auto reference = saved_loop_preview(asset, SavedLoopCase::cold, true, false, false, delivery);
        const auto delayed = saved_loop_preview(asset, SavedLoopCase::late, true, false, false, delivery);
        const unsigned first = delivery.block * 128;
        assert(std::equal(delayed.begin(), delayed.begin() + first + 1, reference.begin()));
        assert(delayed[first + 256] > reference[first + 256] + 0.2f);
        for (unsigned frame = first + 1; frame <= first + 256; ++frame)
            assert(std::abs(delayed[frame] - delayed[frame - 1]) < 0.03f);
    }
    std::fill(source.begin(), source.end(), 0.15f);
    auto *replacement = tdj_asset_create(source.data(), 44100, 44100);
    assert(replacement);
    for (auto change : {FluxChange::tempo, FluxChange::jump, FluxChange::load}) {
        const LateFluxPublication delivery{24, 0, 44100, change, replacement};
        auto delayed = saved_loop_preview(asset, SavedLoopCase::late, true, false, false, delivery);
        auto reference = saved_loop_preview(asset, SavedLoopCase::cold, true, false, false, delivery);
        auto [first, expected] = std::mismatch(delayed.begin(), delayed.end(), reference.begin());
        if (first != delayed.end())
            std::fprintf(stderr, "Flux change %d admitted the old cache at frame %td: %.9f / %.9f\n",
                         static_cast<int>(change), first - delayed.begin(), *first, *expected);
        assert(first == delayed.end());
    }
    tdj_asset_destroy(replacement);
    assert(saved_loop_preview(asset, SavedLoopCase::staleTicket, true) == cold_release);
    assert(saved_loop_preview(asset, SavedLoopCase::wrongBounds, true) == cold_release);
    assert(allocations == 0);
    tdj_asset_destroy(asset);
    std::puts("Prepared audio stayed immutable through wrap. Short and stale caches left the live audio in place.");
    std::puts("The promoted release retained its prepared PCM and blended back to live Key Lock.");
    std::puts("A preview-only span used live Key Lock for the incoming release.");
}

static void check_parked_loop_play_cache(unsigned output_rate) {
    constexpr unsigned rate = 44100, block = 128, capture = 16 * block, cache_frames = 32000, delivery = 8 * block;
    constexpr double speed = 0.8, tempo = 96, loop_in = rate, loop_out = 3 * rate / 2;
    const unsigned entry_fade = std::lround(255.0 * output_rate / rate) + 1;
    const unsigned late_blend = std::ceil(0.002 * output_rate);
    std::vector<float> source(4 * rate * 2, 0.05f), peer(source.size()), cache(cache_frames * 2, 0.6f);
    for (size_t i = 1; i < peer.size(); i += 2)
        peer[i] = 0.125f;
    auto *asset = tdj_asset_create(source.data(), 4 * rate, rate);
    auto *reference = tdj_asset_create(peer.data(), 4 * rate, rate);
    assert(asset && reference);

    auto render = [&](bool queued, unsigned slot, SavedLoopCase preparation, bool delayed = false) {
        auto *engine = tdj_engine_create(output_rate, 1);
        assert(engine);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_TEMPO, .value = tempo}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .flag = queued ? 9 : 8, .generation = 1,
            .value2 = 120, .asset = asset}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = speed}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PARK_MEMORY,
            .generation = 1, .value = loop_in, .value2 = loop_out}));
        if (queued) {
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .deck = 1, .flag = 1, .generation = 2,
                .value2 = tempo, .asset = reference}));
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_SEEK, .deck = 1, .generation = 2,
                .value = 4 * 60 * rate / tempo - 512}));
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .deck = 1, .generation = 2}));
        }
        std::array<float, capture> left{}, right{};
        assert(tdj_render(engine, block, left.data(), right.data()));
        tdj_saved_loop_cache_request request{7, 1, 52800, speed, loop_in, loop_out};
        if (preparation == SavedLoopCase::wrongBounds)
            request.loop_end += 2;
        tdj_saved_loop_cache_expect_at(engine, 0, slot, request.ticket);
        if (!delayed && preparation != SavedLoopCase::cold)
            assert(tdj_publish_saved_loop_cache_at(engine, 0, slot, request, cache.data(), cache_frames));
        if (preparation == SavedLoopCase::cancelled)
            tdj_saved_loop_cache_expect_at(engine, 0, slot, 0);

        assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .flag = TDJ_PLAY_ALIGN_ENTRY, .generation = 1}));
        tdj_snapshot snapshot{};
        assert(tdj_render(engine, 0, nullptr, nullptr));
        assert(tdj_read_snapshot(engine, &snapshot));
        assert(snapshot.a.state == (queued ? TDJ_QUEUED : TDJ_PLAYING));
        assert(snapshot.a.source_frame == loop_in);
        const auto play_frame = snapshot.output_frame;
        for (unsigned at = 0; at < capture; at += block) {
            if (delayed && at == delivery)
                assert(tdj_publish_saved_loop_cache_at(engine, 0, slot, request, cache.data(), cache_frames));
            checking = true;
            assert(tdj_render(engine, block, left.data() + at, right.data() + at));
            checking = false;
        }
        assert(tdj_read_snapshot(engine, &snapshot));
        assert(snapshot.a.state == TDJ_PLAYING && snapshot.a.loop_start == loop_in && snapshot.a.loop_end == loop_out);
        if (queued)
            assert(std::all_of(right.begin(), right.end(), [](float sample) { return sample > 0; }));
        tdj_engine_destroy(engine);
        return std::tuple{left, snapshot.a.last_start_frame - play_frame, snapshot.a.source_frame};
    };

    for (bool queued : {false, true}) {
        for (unsigned slot : {0u, unsigned(TDJ_SAVED_LOOP_ALTERNATE_SLOT)}) {
            const auto cold = render(queued, slot, SavedLoopCase::cold);
            const auto [ready, start, position] = render(queued, slot, SavedLoopCase::ready);
            assert(start == std::get<1>(cold) && position == std::get<2>(cold) && start + entry_fade < capture);
            assert(std::abs(position - (loop_in + (capture - start) * speed * rate / output_rate)) < 1e-6);
            assert(ready[start + entry_fade] > std::get<0>(cold)[start + entry_fade] + 0.2f);
            assert(ready[start] == 0 && ready[start + 1] > 0);
            assert(std::abs(ready[start + 32] / ready[start + entry_fade] - 32.0f / entry_fade) < 1e-6f);
            assert(render(queued, slot, SavedLoopCase::cancelled) == cold);
            assert(render(queued, slot, SavedLoopCase::wrongBounds) == cold);
            const auto [late, late_start, late_position] = render(queued, slot, SavedLoopCase::ready, true);
            const auto &fallback = std::get<0>(cold);
            assert(late_start == start && late_position == position);
            assert(std::equal(late.begin(), late.begin() + delivery + 1, fallback.begin()));
            assert(late[delivery + late_blend] == ready[start + entry_fade]);
            for (unsigned frame = delivery + 1; frame <= delivery + late_blend; ++frame) {
                assert(late[frame] > 0);
                assert(std::abs(late[frame] - late[frame - 1]) < 0.012f);
            }
            assert(render(queued, slot, SavedLoopCase::wrongBounds, true) == cold);
        }
    }
    assert(allocations == 0);
    tdj_asset_destroy(reference);
    tdj_asset_destroy(asset);
    std::printf("Parked loop Play used the matching prepared audio on the existing start frame at %u Hz.\n", output_rate);
}

static void check_parked_loop_reference_reads(bool prefix) {
    constexpr unsigned source_rate = 44100, block = 128, reference_frames = 6144;
    constexpr double speed = 1.25, loop_in = 44100;
    constexpr unsigned first_cache_frame = 35200;
    const unsigned cache_frames = prefix ? 5120 : 2048;
    const double loop_out = prefix ? 65000.375 : 45100.375;
    const double selected = prefix ? 44103.375 : 45086.75;
    std::vector<float> source(2 * source_rate * 2, 0.04f), cache(cache_frames * 2);
    for (unsigned i = 0; i < cache_frames; ++i) {
        cache[2 * i] = 0.31f + 0.17f * std::sin(0.27 * i);
        cache[2 * i + 1] = 0.28f + 0.14f * std::cos(0.39 * i);
    }
    auto *asset = tdj_asset_create(source.data(), 2 * source_rate, source_rate);
    assert(asset);

    auto render = [&](unsigned output_rate, unsigned delivery) {
        unsigned size = std::ceil(reference_frames * double(output_rate) / source_rate);
        std::vector<float> left(size), right(size);
        auto *engine = tdj_engine_create(output_rate, 1);
        assert(engine);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .flag = 8, .generation = 1, .value = selected,
            .value2 = 120, .load_loop_start = loop_in, .load_loop_end = loop_out, .asset = asset}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = speed}));
        assert(tdj_render(engine, 0, nullptr, nullptr));
        tdj_saved_loop_cache_request request{7, 1, first_cache_frame, speed, loop_in, loop_out};
        request.loop_prefix = prefix;
        tdj_saved_loop_cache_expect_at(engine, 0, 0, request.ticket);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .generation = 1}));
        for (unsigned at = 0; at < size; at += block) {
            if (at == delivery)
                assert(tdj_publish_saved_loop_cache_at(engine, 0, 0, request, cache.data(), cache_frames));
            checking = true;
            assert(tdj_render(engine, std::min(block, size - at), left.data() + at, right.data() + at));
            checking = false;
        }
        tdj_snapshot snapshot{};
        assert(tdj_read_snapshot(engine, &snapshot));
        const double elapsed = size * double(source_rate) / output_rate;
        const double expected = tdj_loop_wrap_position(selected + elapsed * speed, loop_in, loop_out);
        assert(snapshot.a.state == TDJ_PLAYING && snapshot.a.last_start_frame == 0);
        assert(std::abs(snapshot.a.source_frame - expected) < 1e-6);
        tdj_engine_destroy(engine);
        return std::array{left, right};
    };

    const auto reference = render(source_rate, 0);
    for (unsigned output_rate : {48000u, 96000u}) {
        const auto ready = render(output_rate, 0);
        const auto late = render(output_rate, 1024);
        unsigned first = std::ceil(1400.0 * output_rate / source_rate);
        unsigned end = prefix ? std::floor(3400.0 * output_rate / source_rate) : ready[0].size() - 3;
        for (unsigned i = first; i < end; ++i) {
            const double frame = i * double(source_rate) / output_rate;
            const auto lower = static_cast<unsigned>(frame);
            const double phase = frame - lower;
            for (unsigned channel = 0; channel < ready.size(); ++channel) {
                const float start = reference[channel][lower], end = reference[channel][lower + 1];
                const float expected = start + (end - start) * phase;
                if (std::abs(ready[channel][i] - expected) >= 3e-6f)
                    std::fprintf(stderr, "Parked loop %u Hz frame %u reference %.12f channel %u expected %.8f, got %.8f.\n",
                                 output_rate, i, frame, channel, expected, ready[channel][i]);
                assert(std::abs(ready[channel][i] - expected) < 3e-6f);
                assert(ready[channel][i] == late[channel][i]);
            }
        }
        if (prefix) {
            const double tail = first_cache_frame + cache_frames - 1 - selected / speed;
            const unsigned handoff = std::ceil(tail * output_rate / source_rate);
            for (const auto *output : {&ready, &late}) {
                for (const auto &channel : *output) {
                    assert(channel[first] > 0.10f);
                    for (unsigned i = end; i <= handoff + block; ++i) {
                        assert(channel[i] > 0.01f && std::abs(channel[i] - channel[i - 1]) < 0.10f);
                    }
                    assert(channel[handoff - 16] < 0.08f && channel[handoff + block] < 0.08f);
                }
            }
        }
    }
    assert(allocations == 0);
    tdj_asset_destroy(asset);
    std::puts(prefix ? "The prepared loop opening followed the Play clock and faded into live Key Lock."
                     : "Parked loop cache reads followed the Play clock through repeated fractional wraps.");
}

static void check_parked_play_waits_for_cache_pages() {
    constexpr unsigned rate = 44100, block = 128, frames = 560000;
    constexpr double speed = 0.8, loop_in = rate, loop_out = 10 * rate, position = 4 * rate;
    std::vector<float> source(2 * frames, 0.05f), cache(2 * frames, 0.6f);
    auto *asset = tdj_asset_create(source.data(), frames, rate);
    auto *engine = tdj_engine_create(rate, 1);
    assert(asset && engine);
    char path[] = "/tmp/generik-parked-loop-XXXXXX";
    const int descriptor = mkstemp(path);
    assert(descriptor >= 0);
    FILE *file = fdopen(descriptor, "wb");
    assert(file && fwrite(cache.data(), sizeof(float), cache.size(), file) == cache.size());
    assert(fclose(file) == 0);
    assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .flag = 8, .generation = 1, .value = position,
        .value2 = 120, .load_loop_start = loop_in, .load_loop_end = loop_out, .asset = asset}));
    assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = speed}));
    assert(tdj_render(engine, 0, nullptr, nullptr));
    tdj_saved_loop_cache_request request{7, 1, 0, speed, loop_in, loop_out};
    tdj_saved_loop_cache_expect_at(engine, 0, 0, request.ticket);
    const bool published = tdj_publish_saved_loop_file_at(engine, 0, 0, request, path, frames);
    assert(unlink(path) == 0);
    assert(published);
    assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .generation = 1}));
    std::array<float, block> left{}, right{};
    for (unsigned i = 0; i < 8; ++i) {
        assert(tdj_render(engine, block, left.data(), right.data()));
        assert(left.back() > 0.01f && left.back() < 0.1f);
    }
    for (unsigned i = 0; i < 8; ++i)
        tdj_service_saved_loop_files(engine);
    assert(tdj_render(engine, block, left.data(), right.data()));
    assert(left.front() > 0.01f && left.front() < 0.1f && left.back() > 0.5f);
    assert(std::all_of(left.begin(), left.end(), [](float sample) { return sample > 0.01f; }));
    tdj_snapshot snapshot{};
    assert(tdj_read_snapshot(engine, &snapshot));
    assert(snapshot.a.last_start_frame == 0 && std::abs(snapshot.a.source_frame - (position + 9 * block * speed)) < 1e-6);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
    std::puts("A parked start inside a long loop read missing cache pages while live Key Lock stayed audible.");
}

static void check_queued_saved_loop_cache() {
    constexpr unsigned rate = 44100, block = 128, capture = 16 * block;
    constexpr double speed = 0.8, tempo = 120 * speed, loop_in = rate, loop_out = 3 * rate / 2;
    constexpr unsigned cache_frames = 32000;
    std::vector<float> source(4 * rate * 2), peer(source.size()), prepared(cache_frames * 2);
    for (size_t i = 0; i < source.size(); i += 2) {
        source[i] = 0.05f;
        peer[i + 1] = 0.125f;
    }
    for (unsigned i = 0; i < cache_frames; ++i)
        prepared[2 * i] = 0.4f + i * 0x1p-20f;
    auto *asset = tdj_asset_create(source.data(), 4 * rate, rate);
    auto *reference = tdj_asset_create(peer.data(), 4 * rate, rate);
    assert(asset && reference);

    enum class Arrival { ready, cold, before_lead, cancelled, replaced, after_lead };
    auto render_preview = [&](Arrival arrival, unsigned slot, double output_rate, bool alternate = false) {
        const unsigned beat = std::lround(55125 * output_rate / rate);
        const unsigned wait = std::lround(512 * output_rate / rate);
        auto *engine = tdj_engine_create(output_rate, 1);
        assert(engine);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_TEMPO, .value = tempo}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .flag = 1 | 8, .generation = 1,
            .value2 = 120, .load_loop_start = loop_in, .load_loop_end = loop_out, .asset = asset}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .deck = 1, .generation = 2,
            .value2 = tempo, .asset = reference}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .deck = 1, .generation = 2}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_MIXER, .flag = TDJ_MIX_CUE_BLEND, .value = 0}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_MIXER, .flag = TDJ_MIX_MONITOR, .value = 1}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_MIXER, .deck = 1, .flag = TDJ_MIX_CUE, .value = 1}));
        std::array<float, capture> left{}, right{}, cue_left{}, cue_right{};
        for (unsigned remaining = beat - wait; remaining;) {
            unsigned count = std::min(remaining, block);
            tdj_render_buses(engine, count, left.data(), right.data(), cue_left.data(), cue_right.data());
            remaining -= count;
        }
        tdj_saved_loop_cache_request request{7, 1, 52800, speed, loop_in, loop_out};
        tdj_saved_loop_cache_expect_at(engine, 0, slot, request.ticket);
        auto publish = [&] {
            assert(tdj_publish_saved_loop_cache_at(engine, 0, slot, request, prepared.data(), cache_frames));
        };
        if (arrival == Arrival::ready)
            publish();
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW,
            .generation = 1, .value = loop_in, .value3 = 1,
            .saved_loop_cache_ticket = alternate ? request.ticket + 2 : request.ticket,
            .saved_loop_alternate_ticket = alternate ? request.ticket : 0}));

        for (unsigned at = 0; at < capture; at += block) {
            if ((at == block && (arrival == Arrival::before_lead || arrival == Arrival::cancelled)) ||
                (at >= wait && at < wait + block && arrival == Arrival::after_lead))
                publish();
            if (at == block && arrival == Arrival::cancelled)
                tdj_saved_loop_cache_expect_at(engine, 0, slot, 0);
            if (at == block && arrival == Arrival::replaced) {
                tdj_saved_loop_cache_expect_at(engine, 0, slot, ++request.ticket);
                publish();
            }
            checking = true;
            tdj_render_buses(engine, block, left.data() + at, right.data() + at, cue_left.data() + at, cue_right.data() + at);
            checking = false;
        }
        tdj_snapshot snapshot{};
        assert(tdj_read_snapshot(engine, &snapshot));
        assert(snapshot.a.state == TDJ_PLAYING && snapshot.a.loop_enabled && snapshot.a.last_start_frame == beat);
        for (float sample : cue_right)
            assert(sample == cue_right.front() && sample > 0);
        tdj_engine_destroy(engine);
        return left;
    };

    for (double output_rate : {44100.0, 48000.0, 96000.0}) {
        for (unsigned slot : {0u, unsigned(TDJ_SAVED_LOOP_ALTERNATE_SLOT)}) {
            const auto ready = render_preview(Arrival::ready, slot, output_rate);
            const auto cold = render_preview(Arrival::cold, slot, output_rate);
            assert(ready != cold);
            assert(render_preview(Arrival::before_lead, slot, output_rate) == ready);
            assert(render_preview(Arrival::cancelled, slot, output_rate) == cold);
            assert(render_preview(Arrival::before_lead, slot, output_rate, true) == ready);
            assert(render_preview(Arrival::cancelled, slot, output_rate, true) == cold);
            assert(render_preview(Arrival::replaced, slot, output_rate, true) == cold);
            const unsigned wait = std::lround(512 * output_rate / rate);
            const unsigned arrival = (wait + block - 1) / block * block;
            for (bool alternate : {false, true}) {
                auto late = render_preview(Arrival::after_lead, slot, output_rate, alternate);
                assert(std::equal(late.begin(), late.begin() + arrival + 1, cold.begin()));
                assert(std::equal(late.begin() + arrival + 256, late.end(), ready.begin() + arrival + 256));
            }
        }
    }
    assert(allocations == 0);
    tdj_asset_destroy(asset);
    tdj_asset_destroy(reference);
    std::puts("Saved loops retain live audio until the matching cache can take over at the current phase.");
}

static void check_early_freeze_pad_fade(double speed) {
    constexpr unsigned rate = 44100, fade = 256, cache_frames = 6855;
    constexpr double wave_cue = 22050, pad_cue = 132300;
    const unsigned seam = speed < 1 ? 1356 : 164;
    std::vector<float> source(4 * rate * 2);
    auto *asset = tdj_asset_create(source.data(), 4 * rate, rate);
    assert(asset);
    for (unsigned lead : {64u, 128u, 192u, 256u}) {
        auto *engine = tdj_engine_create(rate, 1);
        assert(engine);
        tdj_command load{};
        load.kind = TDJ_LOAD;
        load.generation = 1;
        load.asset = asset;
        load.flag = 8;
        load.value2 = 120;
        assert(tdj_submit(engine, load));
        tdj_command set_rate{};
        set_rate.kind = TDJ_FREE_RATE;
        set_rate.generation = 1;
        set_rate.value = speed;
        assert(tdj_submit(engine, set_rate));
        tdj_render(engine, 0, nullptr, nullptr);

        std::vector<float> wave(cache_frames * 2), pad(cache_frames * 2);
        for (unsigned i = 0; i < cache_frames; ++i) {
            wave[2 * i] = 0.5f;
            pad[2 * i + 1] = 0.5f;
        }
        constexpr unsigned wave_slot = TDJ_FREEZE_PAD_CACHE_COUNT + 1;
        tdj_saved_loop_cache_request wave_request{1, 1, speed < 1 ? 26400u : 15400u, speed, wave_cue, 0};
        tdj_saved_loop_cache_request pad_request{2, 1, speed < 1 ? 165000u : 105600u, speed, pad_cue, 0};
        tdj_saved_loop_cache_expect_at(engine, 0, wave_slot, wave_request.ticket);
        tdj_saved_loop_cache_expect_at(engine, 0, 1, pad_request.ticket);
        assert(tdj_publish_saved_loop_cache_at(engine, 0, wave_slot, wave_request, wave.data(), cache_frames));
        assert(tdj_publish_saved_loop_cache_at(engine, 0, 1, pad_request, pad.data(), cache_frames));

        tdj_command waveform{};
        waveform.kind = TDJ_TOUCH;
        waveform.flag = TDJ_TOUCH_ORDINARY_FREEZE;
        waveform.generation = 1;
        waveform.value = wave_cue;
        assert(tdj_submit(engine, waveform));
        float left[fade], right[fade];
        checking = true;
        tdj_render(engine, lead, left, right);
        checking = false;
        float entry_gain = lead > seam ? 255.0f / 256 : 1;
        assert(left[lead - 1] == 0.5f * (lead - 1) / fade * entry_gain);

        tdj_command recall{};
        recall.kind = TDJ_CUE_RECALL;
        recall.flag = TDJ_CUE_RECALL_PREVIEW;
        recall.generation = 1;
        recall.value = pad_cue;
        assert(tdj_submit(engine, recall));
        checking = true;
        tdj_render(engine, fade, left, right);
        checking = false;
        int old_gain = static_cast<int>(std::min(lead, fade - 1));
        for (unsigned i = 0; i < fade; ++i) {
            bool overlap = lead + i >= seam && lead + i / 128 * 128 < seam + 255;
            assert(left[i] == 0.5f * std::max(0, old_gain - static_cast<int>(i)) / fade * (overlap ? 255.0f / 256 : 1));
            assert(right[i] == 0.5f * i / fade);
        }
        assert(allocations == 0);
        tdj_engine_destroy(engine);
    }
    tdj_asset_destroy(asset);
}

static void check_freeze_drag_at_file_start() {
    constexpr unsigned rate = 44100, initial_frames = 16, drag_frames = 512, cache_frames = 6855;
    std::vector<float> source(rate * 2), reference(rate * 2), prepared(cache_frames * 2);
    for (unsigned i = 0; i < rate; ++i) {
        source[2 * i] = i < 200 ? 0.25f : 0.5f;
        reference[2 * i + 1] = 0.125f;
    }
    for (unsigned i = 0; i < cache_frames; ++i)
        prepared[2 * i] = 0.5f;
    auto *asset = tdj_asset_create(source.data(), rate, rate);
    auto *peer = tdj_asset_create(reference.data(), rate, rate);
    assert(asset && peer);
    struct Case { double speed, report; bool keylock; double at_64, at_128; unsigned settled_frame; };
    for (auto test : {Case{0.8, 151, false, 313.2, 309.2, 256}, Case{0.8, 215, true, 373.4, 373.2, 256},
                      Case{0.5, 97, true, 118, 110, 512}}) {
        for (unsigned block : {64u, 128u}) {
            for (bool early_lift : {false, true}) {
                auto *engine = tdj_engine_create(rate, 1);
                assert(engine);
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .deck = 1, .generation = 1,
                                                       .value2 = 120, .asset = peer}));
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .deck = 1, .generation = 1}));
                float left[128], right[128];
                tdj_render(engine, 128, left, right);
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .generation = 1,
                                                       .value2 = 120, .asset = asset}));
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = test.speed}));
                if (test.keylock)
                    assert(tdj_submit(engine, tdj_command{.kind = TDJ_KEYLOCK, .flag = 1, .generation = 1}));
                double cue = test.report - initial_frames * test.speed + (test.keylock ? 0 : test.speed - 1);
                if (test.keylock) {
                    tdj_saved_loop_cache_expect_at(engine, 0, 1, 1);
                    assert(tdj_publish_saved_loop_cache_at(engine, 0, 1, {1, 1, 0, test.speed, cue, 0},
                                                          prepared.data(), cache_frames));
                }
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW,
                                                       .generation = 1, .value = cue}));
                tdj_render(engine, initial_frames, left, right);
                assert(tdj_submit(engine, tdj_command{.kind = TDJ_TOUCH, .generation = 1,
                                                       .value = TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG}));
                for (unsigned frame = 0; frame < drag_frames; frame += block) {
                    checking = true;
                    tdj_render(engine, block, left, right);
                    checking = false;
                    assert(std::all_of(left, left + block, [](float sample) { return sample > 0.01f; }));
                    assert(std::all_of(right, right + block, [](float sample) { return sample == 0.125f; }));
                    if (!early_lift && frame + block == test.settled_frame)
                        assert(std::abs(left[block - 1] - 0.25f) < 0.01f);
                    if (early_lift && frame == 0) {
                        assert(tdj_submit(engine, tdj_command{.kind = TDJ_TOUCH, .generation = 1,
                                                               .value = TDJ_TOUCH_RESTART_PAD_PREVIEW}));
                        tdj_render(engine, 0, nullptr, nullptr);
                        tdj_snapshot scheduled{};
                        assert(tdj_read_snapshot(engine, &scheduled));
                        assert(scheduled.a.jump_pending);
                        double signed_read = test.report - 255 + std::round(static_cast<float>(test.speed) * block) + 4;
                        double remaining = std::round((scheduled.a.jump_beat - scheduled.master_beat) * rate / 2);
                        double speed = test.keylock ? static_cast<float>(test.speed) : test.speed;
                        double tick = std::round((signed_read + remaining * speed) * 4096 / (rate / 2));
                        double expected = std::round(tick * (rate / 2) / 4096);
                        if (test.keylock) {
                            float rate = static_cast<float>(speed);
                            double first = (std::trunc(static_cast<float>(expected) / rate) - std::trunc(255 / rate)) * speed;
                            expected = std::max(0.0, first + 255 * speed);
                        }
                        assert(std::abs(scheduled.a.jump_frame - expected) < 0.001);
                    }
                }
                tdj_snapshot at_lift{};
                assert(tdj_read_snapshot(engine, &at_lift));
                double expected = block == 64 ? test.at_64 : test.at_128;
                if (!early_lift)
                    assert(std::abs(at_lift.a.source_frame - expected) < 0.001);
                else {
                    assert(at_lift.a.jump_pending);
                    tdj_render(engine, block, left, right);
                    assert(std::all_of(left, left + block, [](float sample) { return sample > 0.01f; }));
                    assert(std::all_of(right, right + block, [](float sample) { return sample == 0.125f; }));
                    assert(tdj_read_snapshot(engine, &at_lift) && !at_lift.a.jump_pending);
                }
                assert(at_lift.a.touch_active && at_lift.b.state == TDJ_PLAYING);
                tdj_engine_destroy(engine);
            }
        }
    }
    assert(allocations == 0);
    tdj_asset_destroy(peer);
    tdj_asset_destroy(asset);
    std::puts("Twelve file-start Freeze drags checked the signed scratch clock and early lift with both decks audible.");
}

static void check_freeze_file_start_source_clock() {
    constexpr unsigned reference_rate = 44100, lead = 16, file_frames = 24000;
    std::vector<float> source(file_frames * 2, 0.25f);
    struct Case { unsigned block, first_readable; double lift, target; };
    for (double source_rate : {48000.0, 192000.0}) {
        double scale = source_rate / reference_rate;
        auto *asset = tdj_asset_create(source.data(), file_frames, source_rate);
        assert(asset);
        for (auto test : {Case{64, 128, 313.2, 721}, Case{128, 128, 309.2, 716}}) {
            auto *engine = tdj_engine_create(reference_rate, 1);
            assert(engine);
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .generation = 1, .value2 = 120, .asset = asset}));
            constexpr double speed = 0.8;
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = speed}));
            double cue = (151 - lead * speed + speed - 1) * scale;
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW,
                                                   .generation = 1, .value = cue}));
            float left[128], right[128];
            tdj_render(engine, lead, left, right);
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_TOUCH, .generation = 1,
                                                   .value = TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG}));
            tdj_snapshot state{};
            unsigned first_readable = 512;
            double previous = 151 * scale;
            for (unsigned frame = 0; frame < 512; frame += test.block) {
                tdj_render(engine, test.block, left, right);
                assert(tdj_read_snapshot(engine, &state));
                if (first_readable == 512 && state.a.source_frame < previous)
                    first_readable = frame;
                previous = state.a.source_frame;
                assert(std::all_of(left, left + test.block, [](float sample) { return sample > 0.01f; }));
            }
            assert(first_readable == test.first_readable);
            assert(std::abs(state.a.source_frame / scale - test.lift) < 0.001);
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_TOUCH, .generation = 1,
                                                   .value = TDJ_TOUCH_RESTART_PAD_PREVIEW}));
            tdj_render(engine, 0, nullptr, nullptr);
            assert(tdj_read_snapshot(engine, &state) && state.a.jump_pending);
            assert(std::abs(state.a.jump_frame / scale - test.target) < 0.001);
            tdj_engine_destroy(engine);
        }
        tdj_asset_destroy(asset);
    }
    std::puts("48 and 192 kHz Freeze sources use the same signed lead-in and return clock as 44.1 kHz sources.");
}

enum class FreezeEof { scratch, clippedRaw, clippedPrepared, settledRaw, settledPrepared };

static void check_freeze_drag_at_file_end(FreezeEof kind, unsigned output_rate = 44100, bool split_tail = false) {
    constexpr unsigned rate = 44100, drag_frames = 512, capture_frames = 1792, lead = 16;
    constexpr double speed = 0.8;
    constexpr float cache_slope = 0x1p-18f;
    const double scale = static_cast<double>(output_rate) / rate;
    auto output_frame = [scale](unsigned frame) { return static_cast<unsigned>(std::lround(frame * scale)); };
    constexpr unsigned press = 128 + lead, lift = press + drag_frames;
    bool prepared = kind == FreezeEof::clippedPrepared || kind == FreezeEof::settledPrepared;
    bool settled = kind == FreezeEof::settledRaw || kind == FreezeEof::settledPrepared;
    const bool clipped_reference = kind == FreezeEof::clippedPrepared && output_rate != rate;
    const bool check_scratch_delay = clipped_reference && output_rate < rate;
    constexpr double ramp_centre = 132500, ramp_slope = 1.0 / 4096;
    unsigned file_frames = 132650;
    if (kind == FreezeEof::scratch)
        file_frames = 132610;
    else if (kind == FreezeEof::settledRaw || clipped_reference)
        file_frames = 132850;
    else if (kind == FreezeEof::settledPrepared)
        file_frames = 133400;
    double report = prepared ? 132354 : 132289;
    std::vector<float> source(file_frames * 2), reference(rate * 2);
    for (unsigned frame = 0; frame < file_frames; ++frame) {
        source[2 * frame] = check_scratch_delay
            ? std::clamp(0.25 + (frame - ramp_centre) * ramp_slope, -0.5, 0.5)
            : 0.25;
        // Tag the returning read. The outgoing scratch passes this range before the lift fade.
        if (!prepared && frame >= 132515 && frame < 132560)
            source[2 * frame + 1] = 0.125f;
    }
    for (unsigned frame = 0; frame < rate; ++frame)
        reference[2 * frame + 1] = 0.125f;
    auto *asset = tdj_asset_create(source.data(), file_frames, rate);
    auto *peer = tdj_asset_create(reference.data(), rate, rate);
    assert(asset && peer);

    const unsigned first_block = clipped_reference && output_rate < rate ? 32 : 64;
    for (unsigned block = first_block; block <= 128; block *= 2) {
        bool clipped_return = kind == FreezeEof::clippedRaw || (kind == FreezeEof::clippedPrepared && block == 128);
        auto *engine = tdj_engine_create(output_rate, 1);
        assert(engine);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .deck = 1, .generation = 1,
                                               .value2 = 120, .asset = peer}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .deck = 1, .generation = 1}));
        const unsigned output_frames = output_frame(lift + capture_frames) - output_frame(lift);
        std::vector<float> left(output_frames), right(output_frames);
        tdj_render(engine, output_frame(128), left.data(), right.data());
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .generation = 1,
                                               .value2 = 120, .asset = asset}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = speed}));
        const unsigned held = output_frame(press) - output_frame(128);
        double cue = report - held * speed / scale + (prepared ? 0 : speed - 1);
        if (prepared) {
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_KEYLOCK, .flag = 1, .generation = 1}));
            std::vector<float> cache(2 * 6855);
            for (size_t frame = 0; frame < cache.size() / 2; ++frame)
                cache[2 * frame + 1] = 0.125f + (output_rate == rate ? 0 : cache_slope * frame);
            tdj_saved_loop_cache_expect_at(engine, 0, 1, 1);
            assert(tdj_publish_saved_loop_cache_at(engine, 0, 1, {1, 1, 165000, speed, cue, 0},
                                                  cache.data(), static_cast<uint32_t>(cache.size() / 2)));
        }
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW,
                                               .generation = 1, .value = cue}));
        tdj_render(engine, held, left.data(), right.data());
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_TOUCH, .generation = 1,
                                               .value = TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG}));
        for (unsigned frame = 0; frame < drag_frames; frame += block)
            tdj_render(engine, output_frame(press + frame + block) - output_frame(press + frame), left.data(), right.data());
        tdj_snapshot at_lift{};
        assert(tdj_read_snapshot(engine, &at_lift));
        const double contact = output_rate > rate ? press : output_frame(press) / scale;
        const double lift_position = report - 255 + (output_frame(lift) / scale - contact) * speed;
        assert(std::abs(at_lift.a.source_frame - lift_position) < 0.001 && at_lift.a.touch_active);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_TOUCH, .generation = 1,
                                               .value = TDJ_TOUCH_RESTART_PAD_PREVIEW}));
        for (unsigned frame = 0; frame < capture_frames; frame += block) {
            const unsigned start = output_frame(lift + frame);
            const unsigned count = output_frame(lift + frame + block) - start;
            const unsigned offset = start - output_frame(lift);
            checking = true;
            const unsigned split = output_frame(lift + 508);
            if (split_tail && split > start && split < start + count) {
                const unsigned first = split - start;
                tdj_render(engine, first, left.data() + offset, right.data() + offset);
                tdj_render(engine, count - first, left.data() + offset + first, right.data() + offset + first);
            } else {
                tdj_render(engine, count, left.data() + offset, right.data() + offset);
            }
            checking = false;
            if (!settled && !clipped_reference && frame + block == 384) {
                tdj_snapshot fading{};
                assert(tdj_read_snapshot(engine, &fading));
                assert(fading.a.state == (clipped_return ? TDJ_PLAYING : TDJ_ENDED) && fading.a.source_frame == file_frames);
            }
        }
        if (check_scratch_delay) {
            // TDJ1's left scratch sample at reference offset 96 in the linear ramp.
            constexpr double archived = 0.2703273296356201;
            constexpr double archived_position = 132508.6 + 96 * speed;
            const unsigned offset = output_frame(lift + 96) - output_frame(lift);
            const double position = lift_position + offset * speed / scale;
            assert(std::abs(left[offset] - (archived + (position - archived_position) * ramp_slope)) < 0.000002);
        }
        if (clipped_reference) {
            for (unsigned frame = output_frame(lift + 248); frame < output_frame(lift + 264); ++frame) {
                const double reference_frame = frame / scale;
                const double gain = std::max(0.0, 5 - std::abs(reference_frame - lift - 256)) / 256;
                const double cache_frame = 165824 - 165000 + reference_frame - 907;
                const double expected = 0.125 + (0.125 + cache_slope * cache_frame) * gain;
                assert(std::abs(right[frame - output_frame(lift)] - expected) < 1e-7);
            }
        } else if (output_rate != rate) {
            // TDJ1 reads cache frame 165,824 at reference frame 907.
            const unsigned check_frame = output_frame(lift + 640);
            const double offset = 165824 - 165000 + check_frame / scale - 907;
            assert(std::abs(right[check_frame - output_frame(lift)] - (0.25 + cache_slope * offset)) < 1e-7);
            const unsigned poll = lift + (block == 64 ? 1216 : 1280);
            const unsigned stop = static_cast<unsigned>(std::ceil((poll + 255) * scale));
            for (unsigned frame : {output_frame(poll), output_frame(poll + 128), stop - 1}) {
                const double reference_frame = frame / scale;
                const double gain = (255 - std::max(0.0, reference_frame - poll)) / 256;
                const double cache_frame = 165824 - 165000 + reference_frame - 907;
                const double expected = 0.125 + (0.125 + cache_slope * cache_frame) * gain;
                assert(std::abs(right[frame - output_frame(lift)] - expected) < 1e-7);
            }
            assert(right[stop - output_frame(lift)] == 0.125f);
        } else if (kind == FreezeEof::settledRaw) {
            assert(std::abs(left[649] - 0.15f) < 0.001f && left[650] == 0);
        } else if (kind == FreezeEof::settledPrepared) {
            unsigned poll = block == 64 ? 1216 : 1280;
            assert(right[poll - 1] == 0.25f);
            for (unsigned age = 0; age < 256; ++age) {
                float expected = 0.125f + 0.125f * (255 - age) / 256;
                assert(right[poll + age] == expected);
            }
        } else {
            for (unsigned frame = 200; frame < 600; ++frame) {
                // The archive retires the replacement at the callback boundary at output frame 256.
                int gain = clipped_return ? std::max(0, 5 - std::abs(256 - static_cast<int>(frame))) : 0;
                float expected = 0.125f + 0.125f * gain / 256;
                assert(std::abs(right[frame] - expected) < 0.00001f);
            }
            if (prepared) {
                assert(left[170] > 0.24f && std::abs(left[220]) < 0.00001f);
            } else if (clipped_return) {
                assert(left[245] > 0.24f);
                // At EOF the scratch interpolation taps run into zero before the filter settles.
                assert(std::abs(left[260] - 0.1034f) < 0.006f);
            } else {
                assert(left[200] > 0.24f && std::abs(left[232]) < 0.00001f);
            }
            assert(std::abs(left[300]) < 0.00001f);
        }
        if (kind == FreezeEof::settledPrepared) {
            const unsigned tail_end = output_frame(lift + (split_tail ? 508 : 512)) - output_frame(lift);
            const unsigned decay = output_frame(lift + 506) - output_frame(lift);
            assert(left[decay] > 0.0001f && left[tail_end - 1] > 0.00001f);
            assert(left[tail_end] == 0 && left[tail_end + 1] == 0);
        }
        assert(std::all_of(right.begin() + output_frame(lift + 1664) - output_frame(lift),
                           right.begin() + output_frame(lift + capture_frames) - output_frame(lift),
                           [](float sample) { return sample == 0.125f; }));
        tdj_snapshot ended{};
        assert(tdj_read_snapshot(engine, &ended));
        assert(ended.a.state == TDJ_ENDED && ended.a.source_frame == file_frames && !ended.a.jump_pending);
        assert(ended.b.state == TDJ_PLAYING && allocations == 0);
        tdj_engine_destroy(engine);
    }
    tdj_asset_destroy(peer);
    tdj_asset_destroy(asset);
}

static void check_queued_freeze_waveform() {
    constexpr unsigned rate = 44100, fade = 256, deadline = 5513, cache_frames = 6855;
    std::vector<float> source(4 * rate * 2), peer(source.size()), prepared(cache_frames * 2);
    for (unsigned i = 0; i < peer.size() / 2; ++i) {
        source[2 * i] = 0.25f;
        peer[2 * i + 1] = 0.125f;
    }
    for (unsigned i = 0; i < cache_frames; ++i) {
        prepared[2 * i] = 0.5f;
        prepared[2 * i + 1] = 0.25f + i * 0x1p-16f;
    }
    auto *asset = tdj_asset_create(source.data(), 4 * rate, rate);
    auto *reference = tdj_asset_create(peer.data(), 4 * rate, rate);
    assert(asset && reference);
    for (double local_bpm : {150.0, 96.0}) {
        const double speed = 120 / local_bpm;
        const double cue = 2 * 60 * rate / local_bpm;
        const double read = speed < 1 ? 35025.600522 : 54870.0;
        const unsigned seam = speed < 1 ? 218 : 104;
        const unsigned first_cache_frame = std::lround(read / speed) - 41800;
        std::array<std::vector<float>, 4> cold_left, cold_right;
        enum CacheTiming { Warm, Cold, BeforeLead, Stale, AfterLead, AfterCancel, OnBeat, AfterBeat };
        for (unsigned test = 0; test < 32; ++test) {
            const auto timing = static_cast<CacheTiming>(test / 4);
            // A short wait starts the archived lead on the press itself.
            const bool cache_ready = timing != Cold && timing != Stale && timing != AfterBeat;
            const unsigned waits[] = {64, 128, 255, 512};
            const unsigned wait = waits[test % 4];
            auto *engine = tdj_engine_create(rate, 1);
            assert(engine);
            tdj_command load{};
            load.kind = TDJ_LOAD;
            load.asset = asset;
            load.generation = 1;
            load.flag = 1 | 8;
            load.value2 = local_bpm;
            assert(tdj_submit(engine, load));
            load.deck = 1;
            load.asset = reference;
            load.flag = 0;
            load.value2 = 120;
            assert(tdj_submit(engine, load));
            tdj_command mix{};
            mix.kind = TDJ_MIXER;
            mix.flag = TDJ_MIX_VOLUME;
            assert(tdj_submit(engine, mix));
            mix.flag = TDJ_MIX_CUE;
            mix.value = 1;
            assert(tdj_submit(engine, mix));
            tdj_command play{};
            play.kind = TDJ_PLAY;
            play.deck = 1;
            play.generation = 1;
            assert(tdj_submit(engine, play));
            std::vector<float> left(deadline), right(deadline), cue_left(deadline), cue_right(deadline);
            tdj_render_buses(engine, deadline - wait, left.data(), right.data(), cue_left.data(), cue_right.data());

            constexpr unsigned slot = TDJ_FREEZE_PAD_CACHE_COUNT + 1;
            tdj_saved_loop_cache_request cache{1, 1, 41800, speed, cue, 0};
            if (timing != Cold)
                tdj_saved_loop_cache_expect_at(engine, 0, slot, cache.ticket);
            if (timing == Warm || timing == AfterCancel) {
                assert(tdj_publish_saved_loop_cache_at(engine, 0, slot, cache, prepared.data(), cache_frames));
            }
            tdj_command press{};
            press.kind = TDJ_TOUCH;
            press.flag = TDJ_TOUCH_ORDINARY_FREEZE;
            press.generation = 1;
            press.value = cue;
            press.value3 = 0.25;
            if (timing == AfterCancel) {
                assert(tdj_submit(engine, press));
                tdj_render(engine, 0, nullptr, nullptr);
                tdj_command release = press;
                release.flag = 0;
                release.value = 0;
                assert(tdj_submit(engine, release));
                tdj_render(engine, 0, nullptr, nullptr);
                tdj_saved_loop_cache_expect_at(engine, 0, slot, ++cache.ticket);
            }
            assert(tdj_submit(engine, press));
            tdj_render(engine, 0, nullptr, nullptr);
            tdj_snapshot snapshot{};
            assert(tdj_read_snapshot(engine, &snapshot));
            assert(snapshot.a.state == TDJ_QUEUED && snapshot.a.target_beat == 0.25 && snapshot.a.source_frame == cue);
            if (wait == 128 || wait == 512) {
                play.deck = 0;
                assert(tdj_submit(engine, play));
                press.flag = 0;
                press.value = 0;
                assert(tdj_submit(engine, press));
                tdj_render(engine, 0, nullptr, nullptr);
                assert(tdj_read_snapshot(engine, &snapshot));
                assert(snapshot.a.state == TDJ_QUEUED && snapshot.a.target_beat == 0.25 && !snapshot.a.touch_active);
            }

            // The archive rounds the audio deadline down from 5512.5 while the app queues the beat at 5513.
            const unsigned start = wait > fade ? wait - fade : 0;
            const unsigned delays[] = {20, 84, 148, 148};
            unsigned rendered = 0;
            if (timing == AfterLead || timing == OnBeat) {
                rendered = timing == OnBeat ? wait : start + delays[test % 4];
                checking = true;
                tdj_render_buses(engine, rendered, left.data(), right.data(), cue_left.data(), cue_right.data());
                checking = false;
                assert(tdj_read_snapshot(engine, &snapshot) && snapshot.a.state == TDJ_QUEUED);
                assert(snapshot.a.source_frame == cue);
            }
            if (timing != Warm && timing != Cold && timing != AfterBeat)
                assert(tdj_publish_saved_loop_cache_at(engine, 0, slot, cache, prepared.data(), cache_frames));
            if (timing == Stale)
                tdj_saved_loop_cache_expect_at(engine, 0, slot, cache.ticket + 1);
            checking = true;
            tdj_render_buses(engine, wait - rendered, left.data() + rendered, right.data() + rendered,
                             cue_left.data() + rendered, cue_right.data() + rendered);
            checking = false;
            assert(tdj_read_snapshot(engine, &snapshot) && snapshot.a.state == TDJ_QUEUED);
            const unsigned fade_start = std::max(start, rendered);
            for (unsigned i = 0; i < wait; ++i) {
                double gain = 0;
                if (cache_ready && i >= fade_start) {
                    const unsigned age = i - fade_start;
                    const unsigned segment_start = fade_start - start + age / 128 * 128;
                    bool overlap = i - start >= seam && segment_start < seam + 255;
                    gain = double(age) / fade * (overlap ? 255.0 / 256 : 1);
                }
                assert(std::abs(cue_left[i] - 0.5 * 0.85 * 0.5 * gain) < 1e-7);
                if (cache_ready && i >= fade_start)
                    assert(std::abs(cue_right[i] - prepared[2 * (first_cache_frame + i - start) + 1] * 0.85 * 0.5 * gain)
                           < 1e-7);
                assert(right[i] == 0.125f);
            }
            const double at_deadline = read + (wait - start) * speed;
            assert(std::abs(snapshot.a.source_frame - (cache_ready && timing != OnBeat ? at_deadline : cue)) < 1e-6);
            const bool check_report = cache_ready && timing != AfterLead && timing != OnBeat && wait == 128;
            const unsigned played = check_report ? 32 : cache_ready ? fade : 128;
            unsigned first_played = 0;
            if (timing == Cold || timing == AfterBeat) {
                first_played = 16;
                checking = true;
                tdj_render_buses(engine, first_played, left.data(), right.data(), cue_left.data(), cue_right.data());
                checking = false;
                assert(tdj_read_snapshot(engine, &snapshot) && snapshot.a.state == TDJ_PLAYING);
                if (timing == AfterBeat)
                    assert(tdj_publish_saved_loop_cache_at(engine, 0, slot, cache, prepared.data(), cache_frames));
            }
            checking = true;
            tdj_render_buses(engine, played - first_played, left.data() + first_played, right.data() + first_played,
                             cue_left.data() + first_played, cue_right.data() + first_played);
            checking = false;
            if (cache_ready) {
                for (unsigned i = 0; i < played; ++i) {
                    const unsigned age = wait - fade_start + i;
                    const unsigned segment_start = i / 128 * 128;
                    const double gain = wait - fade_start + segment_start < fade ? std::min(age, fade - 1) / double(fade) : 1;
                    const double overlap_gain = wait - start + i >= seam && wait - start + segment_start < seam + 255
                        ? 255.0 / 256 : 1;
                    assert(std::abs(cue_left[i] - 0.5 * 0.85 * 0.5 * gain * overlap_gain) < 1e-7);
                    assert(std::abs(cue_right[i] - prepared[2 * (first_cache_frame + wait - start + i) + 1] *
                                   0.85 * 0.5 * gain * overlap_gain) < 1e-7);
                }
            } else
                assert(cue_left[0] == 0);
            if (timing == Cold) {
                cold_left[test % 4].assign(cue_left.begin(), cue_left.begin() + played);
                cold_right[test % 4].assign(cue_right.begin(), cue_right.begin() + played);
            }
            if (timing == AfterBeat) {
                assert(std::equal(cue_left.begin(), cue_left.begin() + played, cold_left[test % 4].begin()));
                assert(std::equal(cue_right.begin(), cue_right.begin() + played, cold_right[test % 4].begin()));
            }
            assert(cue_left[played - 1] > 0.01f);
            assert(tdj_read_snapshot(engine, &snapshot) && snapshot.a.state == TDJ_PLAYING);
            assert(snapshot.a.last_start_frame == deadline);
            assert(std::abs(snapshot.a.source_frame - (at_deadline + played * speed)) < 1e-6);
            if (check_report) {
                double frame, rate_per_second;
                assert(tdj_read_waveform_position(engine, 0, 1, &frame, &rate_per_second));
                assert(frame == (speed < 1 ? 35249 : 55165));
                assert(std::abs(rate_per_second - (speed - 1) * rate) < 1e-6);
            }
            assert(std::all_of(right.begin(), right.begin() + played, [](float sample) { return sample == 0.125f; }));
            tdj_engine_destroy(engine);
        }
    }
    assert(allocations == 0);
    tdj_asset_destroy(reference);
    tdj_asset_destroy(asset);
    std::puts("Sixty-four queued Freeze cases checked cache arrival, the source clock and continuous reference audio.");
}

static void check_saved_loop_release_during_file_preroll() {
    constexpr unsigned block = 64;
    std::vector<float> source(44100 * 2, 0.05f);
    auto *asset = tdj_asset_create(source.data(), 44100, 44100);
    assert(asset);
    std::vector<float> cache(60000 * 2, 0.6f);

    struct PreviewCase {
        double loop_start;
        double speed;
        unsigned held_frames;
        bool signed_entry;
        bool audible_handoff;
        unsigned output_rate = 44100;
        bool audible_preview = false;
        double release_position = 0;
    };
    const PreviewCase cases[] = {
        {0, 0.5, 64, false, false}, {86, 0.5, 64, false, false},
        {86, 0.5, 256, true, false}, {86, 0.8, 256, false, true},
        {22050, 0.8, 2048, false, false, 48000, true},
        {22050, 0.8, 2048, false, false, 96000, true},
        {86, 0.625, 279, false, false, 48000, false, 307},
        {258, 0.8, 1115, false, false, 48000, false, 1227},
        {258, 0.625, 2229, false, false, 96000, false, 964},
    };
    for (const auto &test : cases) {
        auto *engine = tdj_engine_create(test.output_rate, 1);
        assert(engine);
        double loop_start = test.loop_start;
        double loop_end = loop_start + 22050;
        tdj_command load{};
        load.kind = TDJ_LOAD;
        load.generation = 1;
        load.flag = 8;
        load.asset = asset;
        load.value2 = 120;
        load.load_loop_start = loop_start;
        load.load_loop_end = loop_end;
        assert(tdj_submit(engine, load));
        tdj_command rate{};
        rate.kind = TDJ_FREE_RATE;
        rate.generation = 1;
        rate.value = test.speed;
        assert(tdj_submit(engine, rate));
        tdj_command flux{};
        flux.kind = TDJ_FLUX;
        flux.generation = 1;
        flux.flag = 1;
        assert(tdj_submit(engine, flux));
        tdj_render(engine, 0, nullptr, nullptr);
        float left[block], right[block];
        if (test.release_position) {
            load.deck = 1;
            load.load_loop_start = load.load_loop_end = 0;
            assert(tdj_submit(engine, load));
            tdj_command reference{};
            reference.kind = TDJ_PLAY;
            reference.deck = 1;
            reference.generation = 1;
            assert(tdj_submit(engine, reference));
            for (unsigned remaining = test.output_rate / 2; remaining;) {
                unsigned count = std::min(block, remaining);
                tdj_render(engine, count, left, right);
                remaining -= count;
            }
        }

        tdj_saved_loop_cache_request request{7, 1, 0, test.speed, loop_start, loop_end};
        tdj_saved_loop_cache_expect(engine, 0, request.ticket);
        assert(tdj_publish_saved_loop_cache(engine, 0, request, cache.data(), 60000));
        tdj_command preview{};
        preview.kind = TDJ_CUE_RECALL;
        preview.flag = TDJ_CUE_RECALL_PREVIEW;
        preview.value = loop_start;
        preview.generation = 1;
        preview.saved_loop_cache_ticket = request.ticket;
        assert(tdj_submit(engine, preview));
        for (unsigned frame = 0; frame < test.held_frames; frame += block) {
            unsigned count = std::min(block, test.held_frames - frame);
            tdj_render(engine, count, left, right);
            if (!test.audible_preview && !test.release_position)
                assert(std::all_of(left, left + count, [](float sample) { return sample == 0; }));
        }
        if (test.audible_preview)
            assert(std::all_of(left, left + block, [](float sample) { return sample > 0.4f; }));

        tdj_command play{};
        play.kind = TDJ_PLAY;
        play.flag = TDJ_PLAY_PROMOTE_HOTCUE;
        play.generation = 1;
        play.value = loop_start;
        assert(tdj_submit(engine, play));
        tdj_command lift{};
        lift.kind = TDJ_LOOP;
        lift.flag = TDJ_LOOP_RELEASE_PROMOTED_HOTCUE;
        lift.generation = 1;
        lift.value = loop_start;
        lift.value2 = loop_end;
        assert(tdj_submit(engine, lift));
        if (test.release_position) {
            tdj_render(engine, 0, nullptr, nullptr);
            tdj_snapshot snapshot{};
            assert(tdj_read_snapshot(engine, &snapshot));
            assert(snapshot.a.jump_pending && snapshot.a.pending_loop_position == test.release_position);
        }
        for (unsigned call = 0; call < 24; ++call) {
            checking = true;
            tdj_render(engine, block, left, right);
            checking = false;
            if (test.audible_handoff && call == 3) {
                assert(left[29] < left[0] && left[29] > 0);
            }
        }
        tdj_snapshot snapshot{};
        assert(tdj_read_snapshot(engine, &snapshot));
        assert(snapshot.a.state == TDJ_PLAYING && !snapshot.a.loop_enabled);
        assert(std::all_of(left, left + block, [](float sample) { return sample > 0.4f; }));
        if (test.signed_entry) {
            assert(snapshot.a.source_frame > 590 && snapshot.a.source_frame < 620);
        }
        tdj_engine_destroy(engine);
    }

    tdj_asset_destroy(asset);
    assert(allocations == 0);
    std::puts("Prepared file-start and audible lifts kept their audio, source clock and fade.");
}

static void check_saved_loop_release_phase() {
    constexpr unsigned reference_rate = 44100, source_frames = 3 * reference_rate;
    constexpr unsigned late_release = 35792;
    constexpr float peer_level = 0.03125f;
    std::vector<float> source(source_frames * 2, peer_level);
    auto *asset = tdj_asset_create(source.data(), source_frames, reference_rate);
    assert(asset);
    struct PhaseCase {
        bool synced;
        bool check_gain;
        double speed;
        unsigned release;
        bool partial_gain = false;
        bool chunked = false;
        unsigned output_rate = 48000;
        bool interior = false;
        bool late = false;
    };
    for (const PhaseCase &test :
         {PhaseCase{false, false, 0.5, 570}, {true, false, 1.5, 15212},
          {false, false, 0.8, 3709, false, false, 22050, true},
          {true, true, 0.8, 28074}, {false, true, 0.625, 764, true},
          {true, true, 0.5, 44612, false, true},
          {.synced = true, .check_gain = false, .speed = 0.625, .release = late_release, .output_rate = 22050, .late = true},
          {.synced = true, .check_gain = false, .speed = 0.625, .release = late_release, .output_rate = 32000, .late = true},
          {.synced = true, .check_gain = false, .speed = 0.625, .release = late_release, .late = true},
          {.synced = true, .check_gain = false, .speed = 0.625, .release = late_release, .output_rate = 96000, .late = true}}) {
        bool synced = test.synced, check_gain = test.check_gain;
        double speed = test.speed;
        unsigned release = test.release;
        double bpm = synced ? 120 * speed : 120;
        double loop_start = test.chunked ? 258 : (synced || test.partial_gain ? 86 : 0);
        double loop_end = loop_start + 22050;
        unsigned press = synced ? (unsigned)std::lround(reference_rate / speed) - 512 : 22050;
        unsigned lift = synced ? 1536 : test.partial_gain ? 256 : 64;
        if (test.interior) {
            loop_start = press = reference_rate;
            loop_end = loop_start + 22050;
            lift = 3200;
        }
        if (test.late) {
            loop_start = reference_rate;
            loop_end = loop_start + 22050;
            lift = release - 96;
        }
        unsigned cache_frames = test.late ? 120000 : test.interior ? 100000 : test.chunked ? 27 * 2200 + 255 : 60000;
        std::vector<float> cache(cache_frames * 2);
        if (check_gain) {
            // The incoming and outgoing reads have distinct levels in the measured window.
            for (unsigned frame = 0; frame < cache.size() / 2; ++frame) {
                bool incoming = frame >= 27244 && frame < 27344;
                if (test.partial_gain)
                    incoming = frame < 200;
                if (test.chunked)
                    incoming = frame < 43800;
                cache[frame * 2] = incoming ? 0.5f : 0.1f;
                cache[frame * 2 + 1] = incoming ? 0.1f : 0.5f;
            }
        } else {
            for (unsigned frame = 0; frame < cache_frames; ++frame) {
                cache[frame * 2] = 0.25f + 0.16f * std::sin(0.38 * frame);
                cache[frame * 2 + 1] = 0.25f + 0.16f * std::cos(0.38 * frame);
            }
        }
        auto capture = [&](unsigned rate) {
            auto *engine = tdj_engine_create(rate, 1);
            assert(engine);
            auto submit = [&](tdj_command command) {
                command.generation = 1;
                assert(tdj_submit(engine, command));
            };
            submit({.kind = TDJ_TEMPO, .value = bpm});
            submit({.kind = TDJ_LOAD, .flag = synced ? 9 : 8, .value2 = 120,
                    .load_loop_start = loop_start, .load_loop_end = loop_end, .asset = asset});
            submit({.kind = TDJ_LOAD, .deck = 1, .value2 = bpm, .asset = asset});
            submit({.kind = TDJ_PLAY, .deck = 1});
            if (!synced)
                submit({.kind = TDJ_FREE_RATE, .value = speed});
            submit({.kind = TDJ_FLUX, .flag = 1});
            tdj_render(engine, 0, nullptr, nullptr);

            double scale = (double)rate / reference_rate;
            auto output_frame = [scale](unsigned reference) { return (unsigned)std::lround(reference * scale); };
            unsigned frame = 0;
            std::vector<std::array<float, 2>> output;
            auto render_to = [&](unsigned end, bool retain) {
                while (frame < end) {
                    unsigned next = output_frame((unsigned)std::lround(frame / scale) + 64);
                    unsigned count = std::min(end, next) - frame;
                    float left[144], right[144];
                    assert(count && count <= 144);
                    tdj_render(engine, count, left, right);
                    if (retain)
                        for (unsigned i = 0; i < count; ++i)
                            output.push_back({left[i] - peer_level, right[i] - peer_level});
                    frame += count;
                }
            };
            render_to(output_frame(press), false);
            tdj_saved_loop_cache_request request{7, 1, 0, speed, loop_start, loop_end};
            tdj_saved_loop_cache_expect(engine, 0, request.ticket);
            assert(tdj_publish_saved_loop_cache(engine, 0, request, cache.data(), (uint32_t)(cache.size() / 2)));
            double quantum = synced ? 1 : 0;
            const double cue = test.late ? loop_start : 88200;
            submit({.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW, .value = cue,
                    .value3 = quantum, .saved_loop_cache_ticket = request.ticket});
            render_to(output_frame(press + lift), true);
            submit({.kind = TDJ_PLAY, .flag = TDJ_PLAY_PROMOTE_HOTCUE, .value = cue, .value3 = quantum});
            submit({.kind = TDJ_LOOP, .flag = TDJ_LOOP_RELEASE_PROMOTED_HOTCUE,
                    .value = loop_start, .value2 = loop_end});
            render_to(output_frame(press + release + 512), true);
            tdj_engine_destroy(engine);
            return output;
        };

        auto reference = capture(reference_rate);
        auto actual = capture(test.output_rate);
        double scale = (double)test.output_rate / reference_rate;
        const bool during_fade = (synced && !test.late) || test.interior;
        unsigned begin = during_fade ? release - 240 : release + 160;
        unsigned end = during_fade ? release - 12 : release + 380;
        if (test.partial_gain) {
            begin = release - 246;
            end = release - 194;
        } else if (check_gain) {
            end = release - 183;
        }
        unsigned first = (unsigned)std::lround((press + begin) * scale);
        unsigned last = (unsigned)std::lround((press + end) * scale);
        unsigned start = (unsigned)std::lround(press * scale);
        double squared_error = 0, squared_signal = 0;
        for (unsigned frame = first; frame < last; ++frame) {
            double time = frame / scale - press;
            unsigned index = (unsigned)time;
            double fraction = time - index;
            for (unsigned channel = 0; channel < 2; ++channel) {
                double expected = (1 - fraction) * reference[index][channel] + fraction * reference[index + 1][channel];
                double delta = actual[frame - start][channel] - expected;
                squared_error += delta * delta;
                squared_signal += expected * expected;
            }
        }
        double tolerance = check_gain ? 0.0002 : 0.012;
        assert(squared_signal > 0 && std::sqrt(squared_error / squared_signal) < tolerance);
    }
    tdj_asset_destroy(asset);
    std::puts("Prepared previews and releases kept their stereo phase at 22.05 and 48 kHz.");
}

static void check_saved_loop_release_at_file_end() {
    constexpr unsigned rate = 44100, loop_end = 66150;
    struct ReleaseCase {
        bool synced;
        unsigned file_frames;
        unsigned lift;
        unsigned destination;
        unsigned deadline;
        double speed = 1;
        unsigned last_audible = 0;
        bool prepared = true;
        unsigned tempo_edit = 0;
        double next_rate = 0;
        bool cancel_alternate = false;
        unsigned callback_frames = 0;
        unsigned checked_frame = 0;
        float checked_left = 0;
        unsigned marked_cache_frame = 0;
        unsigned file_rate = rate;
        unsigned output_rate = rate;
    };
    constexpr unsigned subrate_stop = 15088;
    const ReleaseCase cases[] = {
        {false, loop_end, 22272, 66629, 22782},
        {false, loop_end + 256, 22144, 66495, 22652},
        {false, loop_end + 256, 22080, 66435, 22588},
        {false, loop_end, 21696, 66053, 22206, 1, 22302},
        {true, loop_end, 22208, loop_end, 22562, 1, 22561},
        {false, loop_end, 17664, 66565, 18174, 1.25, 18173},
        {false, loop_end, 17152, 65924, 17662, 1.25, 18174},
        {true, loop_end, 15104, loop_end, 15212, 1.5, 15359},
        {false, loop_end, 17664, 66565, 18174, 1.25, 18173, false},
        {true, loop_end, 17664, loop_end, 18152, 1.25, 0, false},
        {true, loop_end, 44416, loop_end, 44612, 0.5, 0, false},
        {true, loop_end, 3200, loop_end, 28074, 0.8, 28408, true, 27514, 1.25},
        {true, loop_end, 3200, loop_end, 28074, 0.8, 28456, true, 27690, 1.25, true},
        {true, loop_end, 3200, loop_end, 28074, 0.8, 28200, true, 27690, 1.25,
         false, 128, 28010, 0.25f * 190 / 256},
        {true, loop_end, 3200, loop_end, 28074, 0.8, 28073, true, 27690, 1.25, false, 64},
        {true, loop_end, 3200, loop_end, 28074, 0.8, 28393, true, 27882, 1.25,
         false, 64, 28139, 0.252f * 255 / 256, 82689},
        {true, loop_end + 256, 3200, loop_end, 28074, 0.8, 28649, true, 28138, 1.25},
        {true, loop_end, 3200, loop_end, 28074, 0.8, 28520, true, 28138, 1.25},
        {true, loop_end, 18176, loop_end, 35792, 1.25, 0, false, 0, 0, false, 0, 0, 0, 0, 48000},
        {false, loop_end, 17664, 66565, 18174, 1.25, 0, false, 0, 0, false, 0, 0, 0, 0, 96000},
        {true, loop_end, 18176, loop_end, 35792, 1.25, 0, false, 0, 0, false, 0, 0, 0, 0, 32000},
        {false, loop_end, 17664, 66565, 18174, 1.25, 0, false, 0, 0, false, 0, 0, 0, 0, 88200},
        {true, loop_end, 18176, loop_end, 35792, 1.25, 0, false, 0, 0, false, 0, 0, 0, 0, 176400},
        {false, loop_end, 17664, 66565, 18174, 1.25, 0, false, 0, 0, false, 0, 0, 0, 0, 192000},
        {false, loop_end + 1764, 1600, 46813, 1855, 0.8, subrate_stop + 127, true, 0, 0, false,
         48, subrate_stop + 64, 0.25f * 127 / 256, 0, rate, 22050},
    };
    std::vector<float> peer_pcm(4 * rate * 2, 0);
    for (size_t frame = 0; frame < peer_pcm.size() / 2; ++frame)
        peer_pcm[2 * frame + 1] = 0.0625f;
    auto *peer = tdj_asset_create(peer_pcm.data(), peer_pcm.size() / 2, rate);
    assert(peer);

    for (const auto &test : cases) {
        const double source_scale = static_cast<double>(test.file_rate) / rate;
        const auto file_frames = static_cast<unsigned>(std::lround(test.file_frames * source_scale));
        const double native_loop_end = loop_end * source_scale;
        const std::vector<float> source(2 * file_frames, 0.25f);
        auto *asset = tdj_asset_create(source.data(), file_frames, test.file_rate);
        auto *engine = tdj_engine_create(test.output_rate, 1);
        assert(asset && engine);
        auto command = [](int kind) {
            tdj_command value{};
            value.kind = kind;
            value.generation = 1;
            return value;
        };
        const double clock_bpm = test.synced ? 120 * test.speed : 120;
        const double beat_frames = 60 * test.output_rate / clock_bpm;
        if (clock_bpm != 120) {
            auto tempo = command(TDJ_TEMPO);
            tempo.value = clock_bpm;
            assert(tdj_submit(engine, tempo));
        }
        auto load = command(TDJ_LOAD);
        load.asset = asset;
        load.flag = test.synced;
        load.value2 = 120;
        load.load_loop_start = test.file_rate;
        load.load_loop_end = native_loop_end;
        assert(tdj_submit(engine, load));
        load.deck = 1;
        load.generation = 2;
        load.flag = 0;
        load.asset = peer;
        load.value2 = clock_bpm;
        load.load_loop_start = load.load_loop_end = 0;
        assert(tdj_submit(engine, load));
        auto play = command(TDJ_PLAY);
        play.deck = 1;
        play.generation = 2;
        assert(tdj_submit(engine, play));
        auto keylock = command(TDJ_KEYLOCK);
        keylock.flag = 1;
        assert(tdj_submit(engine, keylock));
        auto flux = command(TDJ_FLUX);
        flux.flag = 1;
        assert(tdj_submit(engine, flux));
        if (test.speed != 1) {
            auto speed = command(TDJ_FREE_RATE);
            speed.value = test.speed;
            assert(tdj_submit(engine, speed));
        }

        const unsigned block = test.callback_frames ? test.callback_frames : (test.speed == 1 ? 64 : 128);
        float left[128], right[128];
        auto render = [&](unsigned frames) {
            while (frames) {
                const auto count = std::min(frames, block);
                tdj_render(engine, count, left, right);
                frames -= count;
            }
        };
        const unsigned press = std::lround((test.synced ? 2 : 1) * beat_frames) - (test.synced ? 512 : 0);
        render(press);
        auto preview = command(TDJ_CUE_RECALL);
        preview.flag = TDJ_CUE_RECALL_PREVIEW;
        preview.value = test.file_rate;
        preview.value3 = test.synced;
        if (test.speed != 1 && test.prepared) {
            const unsigned cache_frames = test.speed < 1 ? 40000 : 25000;
            std::vector<float> cache(2 * cache_frames, 0.25f);
            const auto first = static_cast<uint64_t>(tdj_prepared_hotcue_preroll(rate, rate, test.speed, true) /
                                                     test.speed / 2200) * 2200;
            if (test.marked_cache_frame) {
                assert(test.marked_cache_frame >= first && test.marked_cache_frame - first < cache_frames);
                cache[2 * (test.marked_cache_frame - first)] = 0.252f;
            }
            tdj_saved_loop_cache_request request{7, 1, first, test.speed, rate, loop_end};
            tdj_saved_loop_cache_expect(engine, 0, request.ticket);
            assert(tdj_publish_saved_loop_cache(engine, 0, request, cache.data(), cache_frames));
            preview.saved_loop_cache_ticket = request.ticket;
            if (test.tempo_edit) {
                if (test.marked_cache_frame)
                    cache[2 * (test.marked_cache_frame - first)] = 0.25f;
                const auto alternate_first = static_cast<uint64_t>(tdj_prepared_hotcue_preroll(
                    rate, rate, test.next_rate, true) / test.next_rate / 2200) * 2200;
                tdj_saved_loop_cache_request alternate{8, 1, alternate_first, test.next_rate, rate, loop_end};
                tdj_saved_loop_cache_expect_at(engine, 0, TDJ_SAVED_LOOP_ALTERNATE_SLOT, alternate.ticket);
                assert(tdj_publish_saved_loop_cache_at(engine, 0, TDJ_SAVED_LOOP_ALTERNATE_SLOT, alternate,
                                                       cache.data(), cache_frames));
            }
        }
        assert(tdj_submit(engine, preview));
        render(test.lift);
        play = command(TDJ_PLAY);
        play.flag = TDJ_PLAY_PROMOTE_HOTCUE;
        play.value = test.file_rate;
        play.value3 = test.synced;
        assert(tdj_submit(engine, play));
        auto lift = command(TDJ_LOOP);
        lift.flag = TDJ_LOOP_RELEASE_PROMOTED_HOTCUE;
        lift.value = test.file_rate;
        lift.value2 = native_loop_end;
        assert(tdj_submit(engine, lift));
        tdj_render(engine, 0, nullptr, nullptr);

        tdj_snapshot snapshot{};
        assert(tdj_read_snapshot(engine, &snapshot));
        assert(snapshot.a.jump_pending);
        assert(std::abs(snapshot.a.pending_loop_position - test.destination * source_scale) < 1e-6);
        if (!test.tempo_edit)
            assert(std::lround(snapshot.a.jump_beat * beat_frames) == press + test.deadline);
        if (test.last_audible) {
            unsigned last_audible = 0;
            float previous = 0;
            float largest_end_step = 0;
            const unsigned check_from = test.tempo_edit ? test.tempo_edit : test.last_audible - 88;
            for (unsigned frame = test.lift; frame < test.last_audible + 2 * block;) {
                if (frame == test.tempo_edit) {
                    auto tempo = command(TDJ_TEMPO);
                    tempo.value = 120 * test.next_rate;
                    assert(tdj_submit(engine, tempo));
                    if (test.cancel_alternate) {
                        tdj_render(engine, 0, nullptr, nullptr);
                        tdj_saved_loop_cache_expect_at(engine, 0, TDJ_SAVED_LOOP_ALTERNATE_SLOT, 0);
                    }
                }
                const unsigned count = test.tempo_edit > frame ? std::min(block, test.tempo_edit - frame) : block;
                render(count);
                for (unsigned i = 0; i < count; ++i) {
                    if (frame + i == test.checked_frame)
                        assert(std::abs(left[i] - test.checked_left) < 1e-6f);
                    if (std::abs(left[i]) > 1e-7f)
                        last_audible = frame + i;
                    if (frame + i >= check_from && frame + i <= test.last_audible + 1)
                        largest_end_step = std::max(largest_end_step, std::abs(left[i] - previous));
                    previous = left[i];
                }
                frame += count;
            }
            if (test.speed == 1 || test.tempo_edit)
                assert(largest_end_step < 0.006f);
            assert(last_audible == test.last_audible);
        } else {
            const unsigned handoff_wait = test.deadline - test.lift;
            if (handoff_wait > 256) {
                render(handoff_wait - 256);
                assert(left[0] > 0.2f);
            }
            render(std::min(handoff_wait, 256u) + 4 * block);
        }
        assert(tdj_read_snapshot(engine, &snapshot));
        assert(snapshot.a.state == TDJ_ENDED && !snapshot.a.loop_enabled && !snapshot.a.jump_pending);
        assert(snapshot.a.source_frame == file_frames && snapshot.a.continuing_frame == file_frames);
        assert(snapshot.b.state == TDJ_PLAYING);
        render(2 * block);
        assert(std::all_of(left, left + block, [](float sample) { return sample == 0; }));
        tdj_engine_destroy(engine);
        tdj_asset_destroy(asset);
    }

    tdj_asset_destroy(peer);
    std::puts("Prepared and cold saved-loop releases kept the scheduled handoff and ended at EOF.");
}

static void check_saved_loop_tempo_edit() {
    constexpr unsigned rate = 44100, lift_frame = 3200, lead = 512;
    constexpr float source_left = 0.25f, source_right = -0.125f, peer_level = 0.0625f;
    struct Burst {
        std::vector<unsigned> later_edits;
        unsigned check_frame;
        double source_frame;
        double last_cache_offset = -1;
        float checked_left = 0;
        double preview_cache_offset = -1;
        bool near_file_end = false;
    };
    const Burst three{{64, 128}, 1920, 45753.75};
    const Burst dense{{16, 32, 48}, 1840, 45268.75};
    const Burst same_frame{{0, 0, 0}, 1856, 45995};
    const Burst six{{64, 128, 192, 256, 320}, 2112, 45301.25};
    const Burst twenty{{8, 16, 24, 32, 40, 48, 56, 64, 72, 80, 88, 96, 104, 112, 120, 128, 136, 144, 152},
                       1944, 46332};
    Burst saturated{{}, 1982, 46380.8};
    for (unsigned offset = 2; offset < 192; offset += 2)
        saturated.later_edits.push_back(offset);
    const Burst after_release{{64, 128}, 4031, 46962.5};
    const Burst after_synced_release{{64, 128}, 18474, 66671.2};
    const Burst after_release_48{{}, 4387, 49003.13573, 9158.2375};
    const Burst after_release_96{{}, 8774, 49002.76823, -1, 0.4f * 555 / 556};
    const Burst after_synced_release_96{{140, 279}, 62093, 66405.57422};
    const Burst across_release_96{{140, 279, 418, 558, 697}, 8635, 47360.36821};
    const Burst after_synced_preview_48{{70, 139}, 31045, 66406.14844, -1, 0, 4949.34375};
    const Burst across_fade_end{{3, 14}, 3730, 46973.75};
    const Burst across_file_end_cache{{3, 15}, 4340, 47296.59375, 5541.05625, 0, -1, true};
    const Burst synced_file_end_32{{3, 10}, 13184, 66534.810991, 31425.559375, 0, -1, true};
    const Burst synced_interior_32{{3, 10}, 13184, 66534.810991, 31425.559375};
    const Burst synced_replacement_36{{27, 49}, 22938, 66186.59375, 20888.575, 0, -1, true};
    // The first edit retires the old voice at reference frame 52,872, even when the next edit takes over.
    constexpr double retiring_end = 52872;
    constexpr double read_48 = 57544.0 * rate / 48000;
    constexpr double read_96 = 115089.0 * rate / 96000;
    constexpr float gain_48 = (0.4 * (retiring_end - read_48) + 0.3 * (read_48 - 52677)) / 256;
    constexpr float gain_96 = 0.4 * (retiring_end - read_96) / 256 + 0.3 * 0.75;
    const Burst wrap_release_48{{35, 66}, 19702, 65909.92969, -1, gain_48};
    const Burst wrap_release_96{{70, 131}, 39405, 65740.02734, -1, gain_96};
    struct TempoCase {
        double old_speed, new_speed;
        unsigned block;
        int deck;
        bool prepared;
        double archive_report;
        bool held = false, synced = true;
        double archive_release = 0;
        unsigned archive_deadline = 0;
        unsigned held_edit_frame = 1536;
        unsigned exact_lift_frame = 0;
        unsigned repeat_after = 0;
        unsigned release_edit_frame = 0;
        const Burst *burst = nullptr;
        double prepared_return_frame = 0;
        bool compare_prepared_fade = false;
        bool compare_prepared_release = false;
        unsigned file_rate = rate;
        unsigned output_rate = rate;
    };
    const TempoCase cases[] = {
        {0.8, 1.25, 64, 0, true, 46800}, {0.8, 1.25, 128, 1, false, 46929},
        {1.25, 0.8, 64, 1, true, 48239}, {1.25, 0.8, 128, 0, false, 48366},
        {1, 1.25, 64, 0, false, 47500}, {1.25, 1, 128, 1, true, 48443},
        {0.8, 1.25, 64, 0, true, 45416, true, true, 66150, 18522},
        {1.25, 0.8, 128, 1, false, 46126, true, true, 66150, 27504},
        {0.8, 1.25, 128, 1, true, 45706, true, false, 47621, 3709},
        {1.25, 0.8, 64, 0, false, 46403, true, false, 47680, 3709},
        {1, 1.25, 64, 0, false, 45773, true, true, 66150, 18358},
        {1.25, 1, 128, 1, true, 46531, true, false, 48062, 3709},
        {0.8, 1.25, 64, 0, true, 44420, true, false, 46415, 29882, 27712},
        {0.8, 1.25, 128, 1, false, 44544, true, false, 46463, 29823, 27648},
        {0.8, 1.25, 128, 0, true, 44420, true, true, 66150, 45703, 28032},
        {1.25, 0.8, 128, 0, true, 44404, true, false, 45629, 19708, 17536},
        {1.25, 0.8, 128, 1, true, 44305, true, false, 45532, 19837, 17664},
        {1.25, 1, 128, 1, false, 44356, true, false, 45887, 19837, 17664},
        {1.25, 0.8, 96, 0, false, 45422, true, true, 66150, 45506, 18528, 20256},
        {1.25, 0.8, 96, 0, true, 45422, true, true, 66150, 45506, 18528, 20256},
        {1.25, 0.8, 96, 1, false, 45422, true, true, 66150, 45506, 18528, 20256},
        {1.25, 0.8, 96, 1, true, 45422, true, true, 66150, 45506, 18528, 20256},
        {1.25, 0.8, 64, 0, true, 46613, true, true, 66150, 18273, 1536, 0, 320},
        {1.25, 0.8, 64, 1, false, 46585, true, true, 66150, 18320, 1536, 0, 448},
        {0.8, 1.25, 64, 1, true, 45919, true, true, 66150, 27898, 1536, 0, 320},
        {0.8, 1.25, 64, 0, false, 45951, true, true, 66150, 27831, 1536, 0, 448},
        {1.25, 0.8, 64, 0, false, 46940, true, false, 48536, 3709, 1536, 0, 320},
        {0.8, 1.25, 64, 1, true, 46167, true, false, 47088, 3709, 1536, 0, 448},
        {1.25, 0.8, 64, 0, true, 46154, true, true, 66150, 18206, 1536, 0, 128},
        {1.25, 0.8, 64, 1, false, 46154, true, true, 66150, 18206, 1536, 0, 128},
        {0.8, 1.25, 64, 1, true, 45602, true, true, 66150, 28009, 1536, 0, 128},
        {0.8, 1.25, 64, 0, false, 45602, true, true, 66150, 28009, 1536, 0, 128},
        {1.25, 0.8, 64, 0, false, 46478, true, false, 48315, 3709, 1536, 0, 128},
        {0.8, 1.25, 64, 1, true, 45818, true, false, 46991, 3709, 1536, 0, 128},
        {1.25, 0.8, 64, 0, true, 66955, false, true, 66150, 18152, 1536, 0, 0, 17984},
        {0.8, 1.25, 64, 1, false, 66920, false, true, 66150, 28074, 1536, 0, 0, 27904},
        {1.25, 1, 64, 1, true, 49389, false, false, 48482, 3709, 1536, 0, 0, 3520},
        {1, 1.25, 64, 0, false, 48446, false, false, 47556, 3709, 1536, 0, 0, 3520},
        {1.25, 0.8, 64, 1, true, 67030, false, true, 66150, 18152, 1536, 0, 0, 18176},
        {0.8, 1.25, 64, 0, false, 47558, false, false, 46813, 3709, 1536, 0, 0, 3712},
        {1.25, 0.8, 64, 0, true, 66309, false, true, 66150, 18112, 1536, 0, 0, 17600},
        {0.8, 1.25, 64, 1, false, 66495, false, true, 66150, 28074, 1536, 0, 0, 27584},
        {1.25, 0.8, 64, 1, true, 66632, false, true, 66150, 18152, 1536, 0, 0, 17856},
        {0.8, 1.25, 64, 0, true, 47353, false, false, 46813, 3709, 1536, 0, 0, 3392},
        {1, 1.25, 64, 1, false, 48134, false, false, 47556, 3709, 1536, 0, 0, 3392},
        {1.25, 1, 64, 0, true, 49373, false, false, 48482, 3709, 1536, 0, 0, 3456},
        {1.25, 0.8, 64, 0, true, 66363, false, true, 66150, 18153, 1536, 0, 0, 17641},
        {1.25, 0.8, 64, 1, false, 66363, false, true, 66150, 18152, 1536, 0, 0, 17642},
        {1.25, 0.8, 64, 0, true, 47006, true, true, 66150, 27477, 1536, 0, 0, 0, &three},
        {0.8, 1.25, 64, 1, false, 46584, true, false, 46991, 3709, 1536, 0, 0, 0, &dense},
        {1.25, 0.8, 64, 1, true, 47675, true, false, 48310, 3709, 1536, 0, 0, 0, &same_frame},
        {0.8, 1.25, 64, 0, false, 46534, true, true, 66150, 27992, 1536, 0, 0, 0, &six},
        {1.25, 0.8, 64, 0, false, 47674, true, false, 48310, 3709, 1536, 0, 0, 0, &twenty},
        {1.25, 0.8, 64, 0, false, 47675, true, false, 48310, 3709, 1536, 0, 0, 0, &saturated},
        {1.25, 0.8, 64, 0, true, 46623, true, true, 66150, 18366, 1536, 0, 576, 0, nullptr, 46223.75},
        {0.8, 1.25, 64, 1, true, 46263, true, false, 47082, 3709, 1536, 0, 576, 0, nullptr, 46008},
        {1.25, 0.8, 64, 0, true, 0, true, false, 0, 0, 1536, 0, 128, 0, nullptr, 0, true},
        {0.8, 1.25, 64, 1, true, 0, true, true, 0, 0, 1536, 0, 128, 0, nullptr, 0, true},
        {1.25, 0.8, 96, 0, true, 0, true, false, 0, 0, 1536, 0, 128, 0, nullptr, 0, true},
        {0.8, 1.25, 128, 1, true, 0, true, true, 0, 0, 1536, 0, 128, 0, nullptr, 0, true},
        {0.8, 1.25, 64, 0, true, 0, true, true, 66150, 28096, 1536, 0, 0, 0, nullptr, 0, false, true},
        {0.8, 1.25, 96, 1, true, 0, true, true, 66150, 28096, 1536, 0, 0, 0, nullptr, 0, false, true},
        {0.8, 1.25, 64, 0, true, 0, false, false, 46813, 3709, 1536, 0, 0, 3773, &after_release},
        {1.25, 0.8, 96, 1, false, 0, false, true, 66150, 18152, 1536, 0, 0, 18216, &after_synced_release},
        {1.25, 0.8, 96, 1, true, 0, false, true, 66150, 18152, 1536, 0, 0, 18216, &after_synced_release},
        {0.8, 1.25, 64, 0, true, 0, false, false, 46813, 3709, 1536, 0, 0, 3773, &after_release, 0, false, false, 48000},
        {1.25, 0.8, 96, 1, true, 0, false, true, 66150, 18152, 1536, 0, 0, 18216, &after_synced_release, 0, false, false, 96000},
        {1.25, 0.8, 70, 0, true, 0, false, false, 48482, 4037, 1536, 0, 0, 4107, &after_release_48, 0, false, false, rate, 48000},
        {1.25, 0.8, 128, 0, true, 0, false, false, 48482, 8074, 1536, 0, 0, 8213, &after_release_96, 0, false, false, rate, 96000},
        {0.8, 1.25, 128, 0, true, 0, false, true, 66150, 61114, 1536, 0, 0, 61253, &after_synced_release_96, 0, false, false, rate, 96000},
        {0.8, 1.25, 128, 0, true, 0, false, false, 46813, 8074, 1536, 0, 0, 7377, &across_release_96, 0, false, false, rate, 96000},
        {0.8, 1.25, 70, 0, true, 0, false, true, 66150, 30556, 1536, 0, 0, 30626, &after_synced_preview_48, 0, false, false, rate, 48000},
        {0.8, 1.25, 96, 0, true, 0, false, false, 46813, 3709, 1536, 0, 0, 3449, &across_fade_end},
        {1.25, 0.8, 70, 0, true, 0, false, true, 66150, 19770, 1536, 0, 0, 19147, &wrap_release_48, 0, false, true, rate, 48000},
        {1.25, 0.8, 128, 1, true, 0, false, true, 66150, 39481, 1536, 0, 0, 38296, &wrap_release_96, 0, false, true, rate, 96000},
        {1.25, 0.8, 70, 0, true, 0, false, true, 66150, 19770, 1536, 0, 0, 19147, &wrap_release_48, 0, false, true, 48000, 48000},
        {0.8, 1.25, 105, 0, true, 0, false, false, 46813, 4037, 1536, 0, 0, 3754, &across_file_end_cache, 0, false, false, 96000, 48000},
        {1.25, 0.8, 70, 0, true, 0, false, true, 66150, 13172, 1536, 0, 0, 12983, &synced_file_end_32, 0, false, false, 96000, 32000},
        {1.25, 0.8, 70, 0, true, 0, false, true, 66150, 13172, 1536, 0, 0, 12983, &synced_interior_32, 0, false, false, 96000, 32000},
        {0.8, 1.25, 78, 0, true, 0, false, true, 66150, 22927, 1536, 0, 0, 22460, &synced_replacement_36, 0, false, false, 96000, 36000},
    };
    std::vector<float> pcm(3 * 96000 * 2);
    for (size_t frame = 0; frame < pcm.size(); frame += 2) {
        pcm[frame] = source_left;
        pcm[frame + 1] = source_right;
    }
    auto *asset = tdj_asset_create(pcm.data(), 3 * rate, rate);
    auto *asset48 = tdj_asset_create(pcm.data(), 3 * 48000, 48000);
    auto *asset96 = tdj_asset_create(pcm.data(), 3 * 96000, 96000);
    auto *asset96_near_end = tdj_asset_create(pcm.data(), 147840, 96000);
    for (size_t frame = 0; frame < pcm.size(); frame += 2) {
        pcm[frame] = 0;
        pcm[frame + 1] = peer_level;
    }
    auto *peer = tdj_asset_create(pcm.data(), 3 * rate, rate);
    assert(asset && asset48 && asset96 && asset96_near_end && peer);

    for (auto test : cases) {
        const bool near_file_end = test.burst && test.burst->near_file_end;
        const double loop_end = 1.5 * test.file_rate;
        const double source_scale = static_cast<double>(test.file_rate) / rate;
        const double output_scale = static_cast<double>(test.output_rate) / rate;
        auto *engine = tdj_engine_create(test.output_rate, 1);
        assert(engine);
        auto command = [&](int kind) {
            tdj_command value{};
            value.kind = kind;
            value.deck = test.deck;
            value.generation = 1;
            return value;
        };
        auto tempo = command(test.synced ? TDJ_TEMPO : TDJ_FREE_RATE);
        tempo.value = 120 * test.old_speed;
        if (test.synced)
            assert(tdj_submit(engine, tempo));
        auto load = command(TDJ_LOAD);
        load.asset = near_file_end ? asset96_near_end : test.file_rate == 48000 ? asset48
                                                                  : test.file_rate == 96000 ? asset96 : asset;
        load.flag = test.synced;
        load.value2 = 120;
        load.load_loop_start = test.file_rate;
        load.load_loop_end = loop_end;
        assert(tdj_submit(engine, load));
        if (!test.synced) {
            tempo.value = test.old_speed;
            assert(tdj_submit(engine, tempo));
        }
        load.deck = 1 - test.deck;
        load.generation = 2;
        load.asset = peer;
        load.flag = 0;
        load.load_loop_start = load.load_loop_end = 0;
        assert(tdj_submit(engine, load));
        auto play_peer = command(TDJ_PLAY);
        play_peer.deck = load.deck;
        play_peer.generation = 2;
        assert(tdj_submit(engine, play_peer));
        auto keylock = command(TDJ_KEYLOCK);
        keylock.flag = 1;
        assert(tdj_submit(engine, keylock));
        auto flux = command(TDJ_FLUX);
        flux.flag = 1;
        assert(tdj_submit(engine, flux));

        const bool prepared_release_burst = test.prepared && test.release_edit_frame && test.burst;
        const bool check_cache_phase = prepared_release_burst && test.burst->last_cache_offset >= 0;
        const bool check_preview_phase = prepared_release_burst && test.burst->preview_cache_offset >= 0;
        constexpr float cache_left_step = 0x1p-18f, cache_right_step = -0x1p-19f;
        float left[128], right[128];
        float last_left = 0, last_right = 0;
        auto render = [&](unsigned frames, bool verify_audio = false) {
            while (frames) {
                const auto count = std::min(frames, test.block);
                checking = true;
                tdj_render(engine, count, left, right);
                checking = false;
                if (verify_audio)
                    for (unsigned i = 0; i < count; ++i) {
                        if (prepared_release_burst) {
                            // Independent ramps can fall to one gain step before the next voice fades in.
                            assert(left[i] >= 0.3f / 256 && right[i] <= peer_level - 0.16f / 256);
                        } else {
                            assert(left[i] > 0.15f && right[i] < -0.015f);
                        }
                        assert(std::abs(left[i] - last_left) < 0.015f && std::abs(right[i] - last_right) < 0.015f);
                        last_left = left[i];
                        last_right = right[i];
                    }
                last_left = left[count - 1];
                last_right = right[count - 1];
                frames -= count;
            }
        };
        auto snapshot = [&] {
            tdj_snapshot state{};
            assert(tdj_read_snapshot(engine, &state));
            auto other = test.deck == 0 ? state.b : state.a;
            assert(other.state == TDJ_PLAYING);
            return test.deck == 0 ? state.a : state.b;
        };
        const bool align_archive_clock = test.release_edit_frame || test.burst ||
            test.prepared_return_frame || test.compare_prepared_fade;
        const auto press = test.synced ? std::lround(2 * 22050 / test.old_speed) - lead
                                       : 2 * 22050 + (align_archive_clock ? 0 : 11130);
        render(static_cast<unsigned>(std::lround(press * output_scale)));
        auto preview = command(TDJ_CUE_RECALL);
        preview.flag = TDJ_CUE_RECALL_PREVIEW;
        preview.value = test.file_rate;
        preview.value3 = test.synced;
        if (test.prepared) {
            const auto first = static_cast<uint64_t>(tdj_prepared_hotcue_preroll(rate, rate, test.old_speed, true) /
                                                     test.old_speed / 2200) * 2200;
            const bool extended_cache = (near_file_end && test.output_rate <= 36000) || test.burst == &synced_interior_32;
            const unsigned cache_frames = extended_cache ? 36000 : 32000;
            std::vector<float> cache(2 * cache_frames);
            for (size_t frame = 0; frame < cache.size(); frame += 2) {
                cache[frame] = 0.4f + (check_preview_phase ? cache_left_step * (frame / 2) : 0);
                cache[frame + 1] = -0.2f + (check_preview_phase ? cache_right_step * (frame / 2) : 0);
            }
            if (test.compare_prepared_release) {
                const float cache_rate = static_cast<float>(static_cast<float>(test.old_speed) * source_scale);
                const auto excluded = static_cast<uint64_t>(static_cast<float>(loop_end) / cache_rate) - first;
                assert(excluded < cache_frames);
                cache[2 * excluded] = 0.9f;
            }
            tdj_saved_loop_cache_request request{7, 1, first, test.old_speed, static_cast<double>(test.file_rate), loop_end};
            request.source_rate = test.file_rate;
            tdj_saved_loop_cache_expect(engine, test.deck, request.ticket);
            assert(tdj_publish_saved_loop_cache(engine, test.deck, request, cache.data(), cache_frames));
            if (test.compare_prepared_fade || prepared_release_burst) {
                constexpr unsigned alternate = TDJ_SAVED_LOOP_ALTERNATE_SLOT;
                for (size_t frame = 0; frame < cache.size(); frame += 2) {
                    cache[frame] = 0.3f + (check_cache_phase ? cache_left_step * (frame / 2) : 0);
                    cache[frame + 1] = -0.16f + (check_cache_phase ? cache_right_step * (frame / 2) : 0);
                }
                const auto alternate_first = static_cast<uint64_t>(tdj_prepared_hotcue_preroll(
                    rate, rate, test.new_speed, true) / test.new_speed / 2200) * 2200;
                tdj_saved_loop_cache_request alternate_request{8, 1, alternate_first, test.new_speed,
                                                                static_cast<double>(test.file_rate), loop_end};
                alternate_request.source_rate = test.file_rate;
                tdj_saved_loop_cache_expect_at(engine, test.deck, alternate, alternate_request.ticket);
                assert(tdj_publish_saved_loop_cache_at(engine, test.deck, alternate, alternate_request,
                                                       cache.data(), cache_frames));
            }
            preview.saved_loop_cache_ticket = request.ticket;
        }
        assert(tdj_submit(engine, preview));
        auto release = [&] {
            auto play = command(TDJ_PLAY);
            play.flag = TDJ_PLAY_PROMOTE_HOTCUE;
            play.value = test.file_rate;
            play.value3 = test.synced;
            assert(tdj_submit(engine, play));
            auto lift = command(TDJ_LOOP);
            lift.flag = TDJ_LOOP_RELEASE_PROMOTED_HOTCUE;
            lift.value = test.file_rate;
            lift.value2 = loop_end;
            assert(tdj_submit(engine, lift));
        };
        if (test.release_edit_frame) {
            const auto lift_output_frame = static_cast<unsigned>(std::lround(lift_frame * output_scale));
            render(lift_output_frame);
            if (check_preview_phase) {
                const double offset = test.burst->preview_cache_offset;
                assert(std::abs(last_left - (0.4f + cache_left_step * offset)) < 1e-7);
                assert(std::abs(last_right - (-0.2f + cache_right_step * offset + peer_level)) < 1e-7);
            }
            release();
            unsigned elapsed = test.release_edit_frame;
            render(elapsed - lift_output_frame, true);
            tempo.value = (test.synced ? 120 : 1) * test.new_speed;
            assert(tdj_submit(engine, tempo));
            if (test.burst) {
                const auto initial = snapshot();
                const bool released = elapsed > test.archive_deadline;
                assert(initial.jump_pending != released && initial.loop_enabled != released && !initial.touch_active);
                double next_speed = test.old_speed;
                for (unsigned offset : test.burst->later_edits) {
                    render(test.release_edit_frame + offset - elapsed, true);
                    if (released && elapsed == test.release_edit_frame) {
                        const double expected = initial.source_frame + offset * test.old_speed * source_scale / output_scale;
                        assert(std::abs(snapshot().source_frame - expected) < 1e-5);
                    }
                    elapsed = test.release_edit_frame + offset;
                    tempo.value = (test.synced ? 120 : 1) * next_speed;
                    assert(tdj_submit(engine, tempo));
                    next_speed = next_speed == test.old_speed ? test.new_speed : test.old_speed;
                }
                render(test.burst->check_frame - elapsed, true);
                assert(std::abs(snapshot().source_frame / source_scale - test.burst->source_frame) < 0.002);
                if (test.burst->checked_left)
                    assert(std::abs(last_left - test.burst->checked_left) < 1e-7f);
                render(768, true);
                if (prepared_release_burst) {
                    const bool original_rate = test.burst->later_edits.size() % 2 != 0;
                    const float settled_left = original_rate ? 0.4f : 0.3f;
                    const float settled_right = original_rate ? -0.2f : -0.16f;
                    const double offset = check_cache_phase ? test.burst->last_cache_offset : 0;
                    const double gain = near_file_end ? 255.0 / 256 : 1;
                    assert(std::abs(last_left - (settled_left + cache_left_step * offset) * gain) < 1e-7);
                    assert(std::abs(last_right - ((settled_right + cache_right_step * offset) * gain + peer_level)) < 1e-7);
                    if (test.burst == &across_file_end_cache) {
                        constexpr unsigned stop_frame = 70328;
                        const auto output_start = static_cast<unsigned>(std::lround(press * output_scale));
                        render(stop_frame - output_start - test.burst->check_frame - 768);
                        const double reference_start = stop_frame / output_scale;
                        const double sample_age = reference_start - std::round(reference_start) +
                                                  (test.block - 1) / output_scale;
                        const double stop_gain = (255 - sample_age) / 256;
                        const double cache_step = test.block / output_scale;
                        const double expected_left = (last_left / gain + cache_left_step * cache_step) * stop_gain;
                        const double expected_right = ((last_right - peer_level) / gain + cache_right_step * cache_step) *
                                                      stop_gain + peer_level;
                        render(test.block);
                        assert(std::abs(last_left - expected_left) < 1e-7 && std::abs(last_right - expected_right) < 1e-7);
                        render(2 * test.block);
                        const auto first_silent = std::lround(255 * output_scale) - 2 * test.block;
                        assert(left[first_silent - 1] > 0 && left[first_silent] == 0 && right[first_silent] == peer_level);
                        assert(snapshot().state == TDJ_ENDED);
                    }
                }
                assert(!snapshot().jump_pending && !snapshot().loop_enabled);
                tdj_engine_destroy(engine);
                continue;
            }
            const unsigned release_deadline = test.archive_deadline;
            if (elapsed < release_deadline) {
                assert(snapshot().jump_pending);
                render(release_deadline - elapsed, true);
                assert(snapshot().jump_pending);
                render(1, true);
                elapsed = release_deadline + 1;
            }
            const auto exiting = snapshot();
            assert(!exiting.jump_pending && !exiting.loop_enabled && !exiting.touch_active);
            const unsigned fade_start = test.release_edit_frame + lead - 255;
            constexpr unsigned rate_check_frames = 16;
            if (fade_start >= elapsed + rate_check_frames) {
                render(fade_start - elapsed - rate_check_frames, true);
                const auto before_fade = snapshot();
                render(rate_check_frames, true);
                const auto outgoing = snapshot();
                assert(std::abs(outgoing.source_frame - before_fade.source_frame - rate_check_frames * test.old_speed) < 1e-5);
                render(1, true);
                assert(std::abs(snapshot().source_frame - outgoing.source_frame - test.old_speed) > 1);
                elapsed = fade_start + 1;
            }
            render(test.release_edit_frame + lead + 4 * test.block - elapsed, true);
            const auto after = snapshot();
            assert(std::abs(after.source_frame - test.archive_report) <= 16);
            assert(std::abs(after.continuing_frame - after.source_frame) <= test.new_speed + 1e-6);
            assert(!after.jump_pending && !after.loop_enabled);
            tdj_engine_destroy(engine);
            continue;
        }
        const bool crosses_loop_out = test.held_edit_frame != 1536;
        const unsigned edit_frame = test.held ? test.held_edit_frame : lift_frame + test.block;
        if (test.held) {
            render(edit_frame);
        } else {
            render(lift_frame);
            release();
            render(test.block);
        }
        auto before = snapshot();
        assert(before.jump_pending != test.held && before.loop_enabled && before.touch_active == test.held);
        if (!test.held)
            assert(before.pending_loop_position == loop_end);
        tempo.value = (test.synced ? 120 : 1) * test.new_speed;
        assert(tdj_submit(engine, tempo));
        if (test.compare_prepared_release) {
            for (double speed : {test.old_speed, test.new_speed, test.old_speed}) {
                tempo.value = 120 * speed;
                assert(tdj_submit(engine, tempo));
            }
            render(lift_frame - edit_frame, true);
            release();
            render(test.archive_deadline - lift_frame - 255, true);
            for (unsigned left_to_render = 255; left_to_render;) {
                const unsigned count = std::min(left_to_render, test.block);
                checking = true;
                tdj_render(engine, count, left, right);
                checking = false;
                for (unsigned i = 0; i < count; ++i)
                    assert(left[i] > 0.38f && left[i] < 0.42f);
                left_to_render -= count;
            }
            assert(snapshot().jump_pending);
            render(1);
            assert(!snapshot().jump_pending && !snapshot().loop_enabled);
            tdj_engine_destroy(engine);
            continue;
        }
        if (test.compare_prepared_fade) {
            render(test.repeat_after, true);
            tempo.value = (test.synced ? 120 : 1) * test.old_speed;
            assert(tdj_submit(engine, tempo));
            constexpr int start = lead - 255;
            const int retire = test.repeat_after + start / static_cast<int>(test.block) * test.block - start;
            for (unsigned elapsed = test.repeat_after; elapsed < start + test.repeat_after + 384; elapsed += test.block) {
                checking = true;
                tdj_render(engine, test.block, left, right);
                checking = false;
                const int segment = static_cast<int>(elapsed) - start;
                for (unsigned i = 0; i < test.block; ++i) {
                    const int frame = segment + static_cast<int>(i);
                    const double first = frame < 0 ? 1 : std::max(0, 255 - frame) / 256.0;
                    const double middle = std::max(0, frame < retire ? frame : 2 * retire - frame) / 256.0;
                    const int age = frame - static_cast<int>(test.repeat_after);
                    const double last = segment >= static_cast<int>(test.repeat_after) + 255
                        ? 1 : std::clamp(age, 0, 255) / 256.0;
                    assert(std::abs(left[i] - (0.4 * (first + last) + 0.3 * middle)) < 1e-5);
                    assert(std::abs(right[i] - (-0.2 * (first + last) - 0.16 * middle + peer_level)) < 1e-5);
                }
            }
            tdj_engine_destroy(engine);
            continue;
        }
        if (test.burst) {
            unsigned elapsed = edit_frame;
            double next_speed = test.old_speed;
            for (unsigned offset : test.burst->later_edits) {
                render(edit_frame + offset - elapsed, true);
                elapsed = edit_frame + offset;
                tempo.value = (test.synced ? 120 : 1) * next_speed;
                assert(tdj_submit(engine, tempo));
                next_speed = next_speed == test.old_speed ? test.new_speed : test.old_speed;
            }
            render(test.burst->check_frame - elapsed, true);
            assert(std::abs(snapshot().source_frame - test.burst->source_frame) <= 16);
            render(lift_frame - test.burst->check_frame, true);
            const auto held = snapshot();
            assert(held.loop_enabled && held.touch_active && held.continuing_frame == before.continuing_frame);
            assert(std::abs(held.source_frame - test.archive_report) <= 16);
            release();
            tdj_render(engine, 0, nullptr, nullptr);
            assert(!snapshot().touch_active && snapshot().jump_pending);
            assert(std::abs(snapshot().pending_loop_position - test.archive_release) <= 16);
            render(test.archive_deadline - lift_frame, true);
            assert(snapshot().jump_pending);
            render(1, true);
            assert(!snapshot().jump_pending && !snapshot().loop_enabled);
            tdj_engine_destroy(engine);
            continue;
        }
        if (test.repeat_after) {
            const float prepared_left = last_left;
            const float prepared_right = last_right;
            render(test.repeat_after, true);
            if (test.prepared_return_frame) {
                assert(std::abs(last_left - prepared_left) > 0.05f);
                /**
                 * The controller can cancel preparation while the admitted cache is still in use.
                 */
                tdj_saved_loop_cache_expect(engine, test.deck, 0);
            }
            const auto before_repeat = snapshot();
            assert(before_repeat.loop_enabled && before_repeat.touch_active && !before_repeat.jump_pending);
            tempo.value = (test.synced ? 120 : 1) * test.old_speed;
            assert(tdj_submit(engine, tempo));
            constexpr unsigned until_fade = lead - 255;
            auto middle = before_repeat;
            unsigned middle_frames = until_fade;
            if (test.repeat_after < until_fade) {
                const unsigned until_first = until_fade - test.repeat_after;
                render(until_first, true);
                const auto before_first = snapshot();
                assert(std::abs(before_first.source_frame - before_repeat.source_frame - until_first * test.old_speed) < 1e-5);
                render(1, true);
                middle = snapshot();
                assert(std::abs(middle.source_frame - before_first.source_frame - test.old_speed) > 1);
                middle_frames = test.repeat_after - 1;
            }
            render(middle_frames, true);
            const auto before_fade = snapshot();
            assert(std::abs(before_fade.source_frame - middle.source_frame - middle_frames * test.new_speed) < 1e-5);
            render(1, true);
            assert(std::abs(snapshot().source_frame - before_fade.source_frame - test.new_speed) > 1);
            if (test.prepared_return_frame)
                assert(std::abs(snapshot().source_frame - test.prepared_return_frame - test.old_speed) < 0.001);
            render(lead + test.block - until_fade - 1, true);
            assert(std::abs(snapshot().source_frame - test.archive_report) <= 16);
            render(lift_frame - edit_frame - test.repeat_after - lead - test.block, true);
            if (test.prepared_return_frame) {
                assert(std::abs(last_left - prepared_left) < 1e-4f);
                assert(std::abs(last_right - prepared_right) < 1e-4f);
            }
            const auto held = snapshot();
            assert(held.loop_start == rate && held.loop_end == loop_end && held.continuing_frame == before.continuing_frame);
            release();
            tdj_render(engine, 0, nullptr, nullptr);
            const auto released = snapshot();
            assert(!released.touch_active && released.jump_pending);
            assert(std::abs(released.pending_loop_position - test.archive_release) <= 16);
            render(test.archive_deadline - lift_frame, true);
            assert(snapshot().jump_pending);
            const unsigned remaining = test.synced ? 1 : test.block - test.archive_deadline % test.block;
            render(remaining, true);
            assert(!snapshot().jump_pending && !snapshot().loop_enabled);
            tdj_engine_destroy(engine);
            continue;
        }
        const unsigned outgoing_frames = test.exact_lift_frame ? 2 * test.block : crosses_loop_out ? 256 : lead - 255;
        const unsigned handoff_report = test.exact_lift_frame
            ? ((lead + test.block - 1) / test.block + 2) * test.block : lead + test.block;
        render(outgoing_frames, true);
        auto waiting = snapshot();
        assert(waiting.jump_pending != test.held && waiting.loop_enabled);
        const double old_head = tdj_loop_wrap_position(before.source_frame + outgoing_frames * test.old_speed,
                                                       rate, loop_end);
        assert(std::abs(waiting.source_frame - old_head) < 1e-6);
        if (crosses_loop_out) {
            render(handoff_report - outgoing_frames, true);
        } else {
            render(255, true);
            assert(snapshot().jump_pending != test.held);
            render(1, true);
        }
        auto after = snapshot();
        assert(!after.jump_pending && after.loop_enabled == test.held && after.touch_active == test.held);
        if (!test.held)
            assert(std::abs(after.continuing_frame - after.source_frame) <= test.new_speed + 1e-6);
        if (!crosses_loop_out)
            render(test.block - 1, true);
        assert(std::abs(snapshot().source_frame - test.archive_report) <= 12);
        if (test.held) {
            const unsigned release_frame = test.exact_lift_frame ? test.exact_lift_frame : edit_frame + (lift_frame - 1536);
            render(release_frame - edit_frame - handoff_report, true);
            auto held = snapshot();
            assert(held.loop_start == rate && held.loop_end == loop_end && held.continuing_frame == before.continuing_frame);
            release();
            tdj_render(engine, 0, nullptr, nullptr);
            auto released = snapshot();
            assert(!released.touch_active && released.jump_pending);
            assert(std::abs(released.pending_loop_position - test.archive_release) <= 12);
            if (test.exact_lift_frame) {
                render(test.archive_deadline - release_frame, true);
                assert(snapshot().jump_pending);
                render(1, true);
                assert(!snapshot().jump_pending && !snapshot().loop_enabled);
            } else {
                tdj_snapshot clock{};
                assert(tdj_read_snapshot(engine, &clock));
                double remaining = (released.jump_beat - clock.master_beat) * (60 * rate / clock.master_bpm);
                assert(std::abs(remaining + release_frame - test.archive_deadline) <= 6);
            }
        }
        render(2048, true);
        tdj_engine_destroy(engine);
    }
    assert(allocations == 0);
    tdj_asset_destroy(asset96_near_end);
    tdj_asset_destroy(asset96);
    tdj_asset_destroy(asset48);
    tdj_asset_destroy(asset);
    tdj_asset_destroy(peer);
    std::puts("Saved-loop tempo edits preserved the held loop or replaced the queued Flux exit.");
}

static void check_prepared_tempo_reference_gain() {
    constexpr unsigned rate = 44100, edit = 2048, cache_frames = 50000;
    constexpr double loop_in = rate, loop_out = 1.5 * rate;
    std::vector<float> source(3 * rate * 2);
    std::vector<float> prior(cache_frames * 2), next(prior.size());
    for (unsigned i = 0; i < cache_frames; ++i) {
        prior[2 * i] = 0.25f;
        next[2 * i + 1] = 0.25f;
    }
    auto *asset = tdj_asset_create(source.data(), 3 * rate, rate);
    assert(asset);

    auto prepare_engine = [&](unsigned output_rate) {
        auto *engine = tdj_engine_create(output_rate, 1);
        assert(engine);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .flag = 8, .generation = 1, .value2 = 120,
            .load_loop_start = loop_in, .load_loop_end = loop_out, .asset = asset}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = 0.5}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_KEYLOCK, .flag = 1, .generation = 1}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_FLUX, .flag = 1, .generation = 1}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .deck = 1, .generation = 2, .value2 = 120, .asset = asset}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .deck = 1, .generation = 2}));
        tdj_render(engine, 0, nullptr, nullptr);

        constexpr unsigned alternate = TDJ_SAVED_LOOP_ALTERNATE_SLOT;
        tdj_saved_loop_cache_expect_at(engine, 0, 0, 10);
        assert(tdj_publish_saved_loop_cache_at(engine, 0, 0, {10, 1, 85800, 0.5, loop_in, loop_out},
                                               prior.data(), cache_frames));
        tdj_saved_loop_cache_expect_at(engine, 0, alternate, 11);
        assert(tdj_publish_saved_loop_cache_at(engine, 0, alternate, {11, 1, 68200, 0.625, loop_in, loop_out},
                                               next.data(), cache_frames));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW,
            .generation = 1, .value = loop_in, .saved_loop_cache_ticket = 10, .saved_loop_alternate_ticket = 11}));
        return engine;
    };

    for (unsigned step : {2u, 4u}) {
        auto *engine = prepare_engine(rate / step);
        unsigned rendered = 0;
        auto advance = [&](unsigned frame) {
            while (rendered < frame) {
                float left[128], right[128];
                const unsigned count = std::min(128u, frame - rendered);
                tdj_render(engine, count, left, right);
                rendered += count;
            }
        };
        advance(edit / step);
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = 0.625}));
        // TDJ1 retires the old voice one reference frame before the new voice enters.
        advance((edit + 384) / step);
        float left, right;
        tdj_render(engine, 1, &left, &right);
        ++rendered;
        assert(std::abs(left - 128.0 / 1024) < 1e-5 && std::abs(right - 127.0 / 1024) < 1e-5);

        advance((edit + 512) / step);
        tdj_render(engine, 1, &left, &right);
        assert(std::abs(left) < 1e-5 && std::abs(right - 0.25f) < 1e-5);
        tdj_engine_destroy(engine);
    }

    constexpr unsigned output_rate = 32000, block = 128, overlap_edit = 4096;
    auto output_frame = [](unsigned reference) { return (reference * output_rate + rate / 2) / rate; };
    auto render_overlap = [&](bool mapped) {
        auto *engine = prepare_engine(output_rate);
        const unsigned end = output_frame(overlap_edit + 8 * block);
        std::vector<float> left(end), right(end);
        unsigned frame = 0, reference = 0;
        auto advance = [&](unsigned reference_end) {
            const unsigned target = output_frame(reference_end);
            for (unsigned next = reference + block; frame < target; next += block) {
                const unsigned boundary = mapped ? output_frame(next) : frame + block;
                const unsigned count = std::min(boundary, target) - frame;
                tdj_render(engine, count, left.data() + frame, right.data() + frame);
                frame += count;
            }
            reference = reference_end;
        };
        auto set_rate = [&](double speed) {
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = speed}));
            tdj_render(engine, 0, nullptr, nullptr);
        };
        advance(overlap_edit);
        set_rate(0.625);
        advance(overlap_edit + block);
        set_rate(0.5);
        advance(overlap_edit + 8 * block);
        tdj_engine_destroy(engine);
        assert(*std::max_element(right.begin(), right.end()) > 0.025f);
        assert(std::abs(left.back() - 0.25f) < 1e-5 && std::abs(right.back()) < 1e-5);
        return right;
    };
    const auto mapped = render_overlap(true);
    const auto fixed = render_overlap(false);
    for (unsigned frame = 0; frame < mapped.size(); ++frame)
        assert(std::abs(mapped[frame] - fixed[frame]) < 1e-5);

    tdj_asset_destroy(asset);
}

static void check_saved_loop_release_clock_anchor() {
    constexpr unsigned rate = 44100, block = 128, launch = 70560;
    constexpr double loop_start = rate;
    struct Case {
        bool reanchor;
        unsigned beats, lift, deadline;
    };
    const Case cases[] = {
        {false, 4, 141696, 246959}, {true, 4, 141696, 246960},
        {false, 6, 212224, 317520}, {true, 6, 212224, 317519},
    };
    std::vector<float> pcm(2 * 8 * rate, 0.125f);
    auto *asset = tdj_asset_create(pcm.data(), 8 * rate, rate);
    assert(asset);
    for (const auto &test : cases) {
        const double loop_end = loop_start + test.beats * rate / 2;
        const unsigned lift_frame = launch - 512 + test.lift;
        auto *engine = tdj_engine_create(rate, 1);
        assert(engine);
        uint64_t next_id = 1;
        auto submit = [&](tdj_command command) {
            command.id = next_id++;
            command.generation = command.deck + 1;
            assert(tdj_submit(engine, command));
            tdj_render(engine, 0, nullptr, nullptr);
            tdj_message message{};
            bool accepted = false;
            while (tdj_read_message(engine, &message))
                if (message.command_id == command.id) {
                    assert(message.status == TDJ_OK);
                    accepted = true;
                }
            assert(accepted);
        };
        auto render = [&](unsigned frames) {
            float left[block], right[block];
            while (frames) {
                const auto count = std::min(frames, block);
                tdj_render(engine, count, left, right);
                frames -= count;
            }
        };
        auto snapshot = [&] {
            tdj_snapshot state{};
            assert(tdj_read_snapshot(engine, &state));
            return state;
        };
        tdj_command tempo{};
        tempo.kind = TDJ_TEMPO;
        tempo.value = 75;
        submit(tempo);
        tdj_command load{};
        load.kind = TDJ_LOAD;
        load.asset = asset;
        load.flag = 1;
        load.value2 = 120;
        load.load_loop_start = loop_start;
        load.load_loop_end = loop_end;
        submit(load);
        load.deck = 1;
        load.flag = 0;
        load.value2 = 75;
        load.load_loop_start = load.load_loop_end = 0;
        submit(load);
        tdj_command play{};
        play.kind = TDJ_PLAY;
        play.deck = 1;
        submit(play);
        tdj_command lock{};
        lock.kind = TDJ_KEYLOCK;
        lock.flag = 1;
        submit(lock);
        tdj_command flux{};
        flux.kind = TDJ_FLUX;
        flux.flag = 1;
        submit(flux);
        render(launch - 512);
        tdj_command cue{};
        cue.kind = TDJ_CUE_RECALL;
        cue.flag = TDJ_CUE_RECALL_PREVIEW;
        cue.value = loop_start;
        cue.value3 = 1;
        submit(cue);
        render(512);
        if (test.reanchor)
            submit(tempo);
        assert(snapshot().clock_anchor_frame == (test.reanchor ? launch : 0));
        render(lift_frame - launch);
        assert(snapshot().a.last_start_frame == launch);
        play.deck = 0;
        play.flag = TDJ_PLAY_PROMOTE_HOTCUE;
        play.value = loop_start;
        play.value3 = 1;
        submit(play);
        tdj_command lift{};
        lift.kind = TDJ_LOOP;
        lift.flag = TDJ_LOOP_RELEASE_PROMOTED_HOTCUE;
        lift.value = loop_start;
        lift.value2 = loop_end;
        submit(lift);
        assert(snapshot().a.jump_pending && snapshot().a.pending_loop_position == loop_end);
        render(test.deadline - lift_frame);
        assert(snapshot().output_frame == test.deadline && snapshot().a.jump_pending);
        render(1);
        assert(!snapshot().a.jump_pending && !snapshot().a.loop_enabled);
        tdj_engine_destroy(engine);
    }
    tdj_asset_destroy(asset);
}

static void check_resampled_saved_loop_seam() {
    constexpr unsigned rate = 44100, block = 128, cache_frames = 43000;
    constexpr double speed = 0.625, loop_start = rate, loop_end = 1.5 * rate;
    constexpr unsigned first_frame = 68200, loop_in = unsigned(loop_start / speed) - first_frame;
    constexpr unsigned seam = unsigned((loop_end - loop_start) / speed) + 408;
    std::vector<float> source(2 * 3 * rate, 0.05f), cache(2 * cache_frames, 0.125f);
    cache[2 * (loop_in - 1)] = -0.5f;
    for (unsigned index = 0; index < 16; ++index)
        cache[2 * (loop_in + index)] = 0.625f;
    auto *asset = tdj_asset_create(source.data(), 3 * rate, rate);
    assert(asset);

    auto render_seam = [&](unsigned output_rate, bool synced = false) {
        constexpr unsigned synced_press = 70048;
        const double scale = double(output_rate) / rate;
        auto *engine = tdj_engine_create(output_rate, 1);
        assert(engine);
        if (synced)
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_TEMPO, .value = 75}));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .flag = synced ? 9 : 8, .generation = 1, .value2 = 120,
            .load_loop_start = loop_start, .load_loop_end = loop_end, .asset = asset}));
        if (synced) {
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_LOAD, .deck = 1, .generation = 2, .value2 = 75, .asset = asset}));
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_PLAY, .deck = 1, .generation = 2}));
        } else {
            assert(tdj_submit(engine, tdj_command{.kind = TDJ_FREE_RATE, .generation = 1, .value = speed}));
        }
        tdj_render(engine, 0, nullptr, nullptr);
        unsigned rendered = 0;
        auto advance = [&](unsigned until) {
            while (rendered < until) {
                float discard_l[block], discard_r[block];
                const unsigned length = std::min(block, until - rendered);
                tdj_render(engine, length, discard_l, discard_r);
                rendered += length;
            }
        };
        if (synced)
            advance(std::lround(synced_press * scale));
        tdj_saved_loop_cache_expect(engine, 0, 7);
        assert(tdj_publish_saved_loop_cache(engine, 0, {7, 1, first_frame, speed, loop_start, loop_end},
                                            cache.data(), cache_frames));
        assert(tdj_submit(engine, tdj_command{.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW,
            .generation = 1, .value = loop_start, .value3 = synced ? 1.0 : 0.0, .saved_loop_cache_ticket = 7}));
        const unsigned wrap = seam + (synced ? synced_press + 256 : 0);
        const unsigned start = std::floor((wrap - 8) * scale);
        const unsigned stop = std::ceil((wrap + 8) * scale);
        std::vector<float> left(stop - start), right(stop - start);
        advance(start);
        tdj_render(engine, stop - start, left.data(), right.data());
        tdj_engine_destroy(engine);
        return std::pair{start, left};
    };

    const auto [start, reference] = render_seam(rate);
    assert(reference[7] < 0.2f && reference[8] > 0.5f);
    for (unsigned output_rate : {32000u, 48000u, 96000u}) {
        const auto [first, audio] = render_seam(output_rate);
        for (unsigned at = 1; at + 1 < audio.size(); ++at) {
            const double offset = double(first + at) * rate / output_rate - start;
            const unsigned index = (unsigned)offset;
            if (index + 1 >= reference.size())
                break;
            const double fraction = offset - index;
            const double expected = reference[index] + (reference[index + 1] - reference[index]) * fraction;
            assert(std::abs(audio[at] - expected) < 2e-5);
        }
    }
    const auto [synced_start, synced_reference] = render_seam(rate, true);
    assert(synced_reference.front() < 0.2f && synced_reference.back() > 0.5f);
    for (unsigned reference_step : {2u, 4u}) {
        const auto [first, audio] = render_seam(rate / reference_step, true);
        for (unsigned at = 0; at < audio.size(); ++at) {
            const unsigned index = (first + at) * reference_step - synced_start;
            assert(index < synced_reference.size());
            assert(std::abs(audio[at] - synced_reference[index]) < 2e-5);
        }
    }
    tdj_asset_destroy(asset);
}

int main() {
    for (unsigned output_rate : {44100u, 48000u, 96000u})
        check_parked_loop_play_cache(output_rate);
    check_parked_loop_reference_reads(true);
    check_parked_loop_reference_reads(false);
    check_parked_play_waits_for_cache_pages();
    check_resampled_saved_loop_seam();
    check_saved_loop_release_clock_anchor();
    check_saved_loop_cache();
    check_queued_saved_loop_cache();
    check_early_freeze_pad_fade(0.8);
    check_early_freeze_pad_fade(1.25);
    std::puts("Eight Freeze pad handoffs matched the outgoing and incoming stereo gains.");
    check_freeze_drag_at_file_start();
    check_freeze_file_start_source_clock();
    for (auto kind : {FreezeEof::scratch, FreezeEof::clippedRaw, FreezeEof::clippedPrepared,
                      FreezeEof::settledRaw, FreezeEof::settledPrepared})
        check_freeze_drag_at_file_end(kind);
    for (unsigned output_rate : {48000u, 96000u})
        check_freeze_drag_at_file_end(FreezeEof::settledPrepared, output_rate);
    for (unsigned output_rate : {16000u, 22050u, 24000u, 32000u, 48000u, 96000u, 192000u})
        check_freeze_drag_at_file_end(FreezeEof::clippedPrepared, output_rate);
    check_freeze_drag_at_file_end(FreezeEof::settledPrepared, 44100, true);
    std::puts("File-end Freeze lifts complete the scratch fade with the peer audible, including the bounded return.");
    check_queued_freeze_waveform();
    check_saved_loop_release_during_file_preroll();
    check_saved_loop_release_phase();
    check_saved_loop_release_at_file_end();
    check_saved_loop_tempo_edit();
    check_prepared_tempo_reference_gain();
    constexpr int rate = 48000, block = 128, calls = 3000;
    std::vector<float> samples(rate * 16 * 2), timings(calls);
    unsigned random = 61;
    for (size_t i = 0; i < samples.size() / 2; ++i) {
        random = random * 1664525u + 1013904223u;
        float noise = (double(random) / 4294967295.0 - 0.5) * 0.01;
        samples[i * 2] = 0.15 * std::sin(i * 2 * 3.141592653589793 * 440 / rate) + noise;
        samples[i * 2 + 1] = 0.15 * std::sin(i * 2 * 3.141592653589793 * 660 / rate) - noise;
    }
    tdj_asset *asset = tdj_asset_create(samples.data(), rate * 16, rate);
    tdj_engine *core = tdj_engine_create(rate, 0.5);
    if (!asset || !core)
        return 2;
    tdj_command load{};
    load.kind = TDJ_LOAD;
    load.asset = asset;
    load.value2 = 120;
    load.flag = 9;
    load.deck = 0;
    load.generation = 1;
    tdj_submit(core, load);
    load.deck = 1;
    load.generation = 2;
    tdj_submit(core, load);
    tdj_command tempo{};
    tempo.kind = TDJ_TEMPO;
    tempo.value = 150;
    tdj_submit(core, tempo);
    tdj_command play{};
    play.kind = TDJ_PLAY;
    play.deck = 0;
    play.generation = 1;
    tdj_submit(core, play);
    float l[block], r[block];
    double maximum = 0, maximumCPU = 0, first = 0, queued = 0;
    int wallOverruns = 0;
    bool finite = true;
    for (int call = 0; call < calls; ++call) {
        if (call == 200) {
            play.deck = 1;
            play.generation = 2;
            tdj_submit(core, play);
        }
        if (call == 1200) {
            tempo.value = 108;
            tdj_submit(core, tempo);
        }
        if (call == 1800 || call == 2100) {
            tdj_command lock{};
            lock.kind = TDJ_KEYLOCK;
            lock.deck = 0;
            lock.generation = 1;
            lock.flag = (call == 2100);
            tdj_submit(core, lock);
        }
        auto start = std::chrono::steady_clock::now();
        timespec cpuStart, cpuEnd;
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &cpuStart);
        checking = true;
        tdj_render(core, block, l, r);
        checking = false;
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &cpuEnd);
        double cpuMicros = (cpuEnd.tv_sec - cpuStart.tv_sec) * 1000000.0 + (cpuEnd.tv_nsec - cpuStart.tv_nsec) / 1000.0;
        maximumCPU = std::max(maximumCPU, cpuMicros);
        double micros = std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - start).count();
        timings[call] = micros;
        maximum = std::max(maximum, micros);
        if (micros > block * 1000000.0 / rate)
            ++wallOverruns;
        if (call == 0)
            first = micros;
        if (call == 600)
            queued = micros;
        for (int i = 0; i < block; ++i)
            finite = finite && std::isfinite(l[i]) && std::isfinite(r[i]);
        tdj_message message;
        while (tdj_read_message(core, &message)) {
        }
    }
    std::sort(timings.begin(), timings.end());
    std::printf("{\"kind\":\"local synthetic C++ allocation and render timing "
                "probe\",\"sampleRate\":48000,\"blockFrames\":128,\"calls\":3000,\"cppAllocationsDuringRender\":%zu,"
                "\"finite\":%s,\"deadlineMicroseconds\":%.3f,\"medianMicroseconds\":%.3f,\"p99Microseconds\":%.3f,"
                "\"maximumMicroseconds\":%.3f,\"maximumThreadCPUMicroseconds\":%.3f,\"wallDeadlineOverruns\":%d,"
                "\"firstPlayMicroseconds\":%.3f,\"queuedStartMicroseconds\":%.3f}\n",
                allocations, finite ? "true" : "false", block * 1000000.0 / rate, timings[calls / 2],
                timings[calls * 99 / 100], maximum, maximumCPU, wallOverruns, first, queued);
    tdj_engine_destroy(core);
    tdj_asset_destroy(asset);
    return allocations || !finite ? 1 : 0;
}

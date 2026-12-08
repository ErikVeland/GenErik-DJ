#include "TDJTransport.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { sample_rate = 44100, block_frames = 128, source_frames = 300000, fade_capture_frames = 384 };

static int apply_status(tdj_engine *engine, tdj_command command) {
    static uint64_t id;
    command.id = ++id;
    command.generation = 1;
    assert(tdj_submit(engine, command));
    assert(tdj_render(engine, 0, NULL, NULL));
    tdj_message reply;
    while (tdj_read_message(engine, &reply)) {
        if (reply.command_id == command.id)
            return reply.status;
    }
    abort();
}

static void submit(tdj_engine *engine, tdj_command command) {
    assert(apply_status(engine, command) == TDJ_OK);
}

static tdj_snapshot snapshot(tdj_engine *engine) {
    tdj_snapshot state;
    assert(tdj_read_snapshot(engine, &state));
    return state;
}

static void measure(tdj_asset *asset, double speed, bool sync, bool flux, bool lock, unsigned command_frame,
                    double scratch_source, bool projected) {
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(engine);
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value2 = sync ? 120 / speed : 120,
                                 .flag = sync | (lock ? 8 : 0)});
    submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = 120});
    if (!sync)
        submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = speed});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[block_frames], right[block_frames];
    for (unsigned rendered = 0; rendered < command_frame;) {
        unsigned count = command_frame - rendered;
        if (count > block_frames)
            count = block_frames;
        assert(tdj_render(engine, count, left, right));
        rendered += count;
    }
    submit(engine, (tdj_command){.kind = TDJ_FLUX, .flag = flux});
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = scratch_source,
                                 .touch_rate = 1.5 / speed});
    tdj_snapshot before = snapshot(engine);
    assert(before.output_frame == command_frame && before.a.source_frame == scratch_source && before.a.touch_was_playing);
    double entry = tdj_controller_scratch_resume_frame(scratch_source, sample_rate, speed, lock);
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = projected ? TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME : 0,
                                 .value2 = -0.5, .value3 = projected ? entry : 0});
    tdj_snapshot release = snapshot(engine);
    bool terminal = projected && !sync && entry >= source_frames;
    assert(release.output_frame == command_frame && release.a.state == (terminal ? TDJ_ENDED : TDJ_PLAYING) &&
           !release.a.touch_active);
    assert(tdj_render(engine, block_frames, left, right));
    tdj_snapshot after = snapshot(engine);
    if (release.a.source_frame + block_frames * speed < source_frames)
        assert(fabs(after.a.source_frame - release.a.source_frame - block_frames * speed) < 1e-6);
    if (projected && !sync) {
        assert(release.a.source_frame == fmin(entry, source_frames));
        assert(release.a.continuing_frame == release.a.source_frame);
    } else if (!sync && !flux) {
        assert(release.a.source_frame == scratch_source);
    }
    printf("{\"sync\":%s,\"flux\":%s,\"key_lock\":%s,\"rate\":%.2f,\"output_frame\":%u,"
           "\"master_beat\":%.9f,\"scratch_source\":%.9f,\"continuing_source\":%.9f,\"resume_source\":%.9f}\n",
           sync ? "true" : "false", flux ? "true" : "false", lock ? "true" : "false", speed, command_frame,
           release.master_beat, before.a.source_frame, before.a.continuing_frame, release.a.source_frame);
    tdj_engine_destroy(engine);
}

static void capture_fade(tdj_asset *asset, bool streamed, double output_rate, double motion, float *output) {
    tdj_engine *engine = tdj_engine_create(output_rate, 1);
    assert(engine);
    uint64_t ticket = 0;
    if (streamed) {
        static uint64_t request_id;
        tdj_stream_request request = {.request_id = ++request_id, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 43000, .end = 59000, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 48000, .value2 = 120,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[block_frames], right[block_frames];
    assert(tdj_render(engine, block_frames, left, right));
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = 50000,
                                 .touch_rate = 1.5});
    assert(tdj_render(engine, block_frames, left, right));
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_CONTROLLER_SCRATCH_RELEASE,
                                 .value2 = motion});
    assert(!snapshot(engine).a.touch_active);
    for (unsigned offset = 0; offset < fade_capture_frames; offset += block_frames) {
        assert(tdj_render(engine, block_frames, left, right));
        memcpy(output + offset, left, sizeof(left));
    }
    tdj_engine_destroy(engine);
}

static int32_t decode(void *context, uint64_t first, uint32_t count, float *stereo) {
    const float *input = context;
    memcpy(stereo, input + 2 * first, 2 * count * sizeof(*stereo));
    return TDJ_STREAM_READY;
}

static void keep_fixture_pcm(void *context) { (void)context; }

static void check_fade(tdj_asset *asset, bool streamed, double rate, float samples[3][fade_capture_frames]) {
    for (unsigned motion = 0; motion < 3; ++motion)
        capture_fade(asset, streamed, rate, 0.5 * ((int)motion - 1), samples[motion]);
    unsigned length = (unsigned)round(256 * rate / sample_rate);
    double peak = 0;
    for (unsigned i = 0; i < fade_capture_frames; ++i) {
        assert(samples[0][i] > 0 && samples[1][i] > 0 && samples[2][i] > 0);
        if (i > 4 && i < length - 12) {
            assert(samples[0][i] < samples[1][i] && samples[2][i] > samples[1][i]);
            peak = fmax(peak, samples[2][i] - samples[0][i]);
        }
        if (i >= length)
            assert(samples[0][i] == samples[1][i] && samples[1][i] == samples[2][i]);
    }
    printf("rate %.0f, %u fade frames, peak signed-motion difference %.9f\n", rate, length, peak);
}

static void measure_fade(float *pcm) {
    for (unsigned i = 0; i < source_frames; ++i)
        pcm[2 * i] = pcm[2 * i + 1] = 0.02f + i * 0.000001f;
    tdj_asset *resident = tdj_asset_create(pcm, source_frames, sample_rate);
    assert(resident);
    float normal[3][fade_capture_frames], other_rate[3][fade_capture_frames], streamed[3][fade_capture_frames];
    check_fade(resident, false, 44100, normal);
    check_fade(resident, false, 48000, other_rate);
    tdj_asset_destroy(resident);

    tdj_stream_config config = {.output_rate = 44100, .forward_seconds = 1, .backward_seconds = 0.25,
                                .max_output_frames = block_frames, .reserved = TDJ_STREAM_COMPACT_POOL};
    int32_t status;
    tdj_asset *stream = tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, pcm, &status);
    assert(stream);
    check_fade(stream, true, 44100, streamed);
    assert(!memcmp(normal, streamed, sizeof(normal)));
    tdj_asset_destroy(stream);
    puts("Streamed fade matches the resident fade.");
}

static void measure_projected_stream(float *pcm, bool late, bool synced) {
    tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                .max_output_frames = block_frames, .reserved = TDJ_STREAM_COMPACT_POOL};
    int32_t status;
    tdj_asset *asset = tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, pcm, &status);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(engine && asset);
    tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                  .ranges = {{.first = 42000, .end = 62000, .priority = 1}}};
    uint64_t ticket = tdj_asset_request_prepare(asset, &request);
    assert(ticket && tdj_asset_service(asset, 64) >= 0);
    assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 50000, .value2 = 120,
                                 .flag = synced, .preparation_ticket = ticket});
    tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = 50000, .touch_rate = 0.5});

    double entry = synced ? tdj_controller_synced_scratch_resume_frame(130000, sample_rate, 120, 0, 1, false)
                          : tdj_controller_scratch_resume_frame(130000, sample_rate, 1, false);
    uint64_t deadline = snapshot(engine).output_frame + 64;
    tdj_command release = {.kind = TDJ_TOUCH,
                           .value = synced ? TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME : TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                           .value2 = -0.5,
                           .value3 = entry, .scratch_resume_output_frame = deadline};
    assert(apply_status(engine, release) == TDJ_SOURCE_COLD);
    assert(snapshot(engine).a.touch_active);
    float left[block_frames], right[block_frames];
    if (late) {
        assert(tdj_render(engine, block_frames, left, right));
        assert(snapshot(engine).a.source_frame == 50000 + block_frames * 0.5);
    }

    request.request_id = 2;
    request.count = 2;
    request.ranges[1] = (tdj_stream_range){.first = 125000, .end = 140000, .priority = 1};
    ticket = tdj_asset_request_prepare(asset, &request);
    assert(ticket && tdj_asset_service(asset, 64) >= 0);
    assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    release.preparation_ticket = ticket;
    submit(engine, release);
    tdj_asset_release_preparation(asset, ticket);
    if (!late) {
        assert(snapshot(engine).a.touch_active);
        assert(tdj_render(engine, (unsigned)(deadline - snapshot(engine).output_frame), left, right));
        assert(snapshot(engine).a.touch_active && snapshot(engine).a.source_frame == 50000 - 32);
        assert(tdj_render(engine, 1, left, right));
    }
    tdj_snapshot after = snapshot(engine);
    assert(!after.a.touch_active && after.a.source_frame == entry + !late && after.a.continuing_frame == entry &&
           after.a.synced == synced);
    assert(tdj_render(engine, block_frames, left, right));
    tdj_stream_telemetry telemetry;
    tdj_asset_stream_telemetry(asset, &telemetry);
    assert(telemetry.missing_output_frames == 0);
    printf("Retried the cold %srelease %s the deadline at %.0f with continuous output.\n",
           synced ? "synced " : "", late ? "after" : "before", entry);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

static void measure_deadline(tdj_asset *asset, unsigned block, int delta, unsigned superseding_command) {
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(engine);
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value2 = 120});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[256], right[256];
    assert(tdj_render(engine, 256, left, right));
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = 50000, .touch_rate = 1.5});
    assert(tdj_render(engine, 256, left, right));
    tdj_snapshot old = snapshot(engine);
    const double entry = tdj_controller_scratch_resume_frame(old.a.source_frame, sample_rate, 1, false);
    uint64_t deadline = (uint64_t)((int64_t)old.output_frame + delta);
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME, .value2 = -0.5,
                                 .value3 = entry, .scratch_resume_output_frame = deadline});
    if (delta <= 0) {
        assert(!snapshot(engine).a.touch_active && snapshot(engine).a.source_frame == entry);
    } else if (superseding_command) {
        tdj_command control = {.kind = (int)superseding_command};
        if (superseding_command == TDJ_TOUCH) {
            control.value = TDJ_TOUCH_WAVEFORM_DROP;
            control.value2 = 51000;
        } else if (superseding_command == TDJ_JUMP) {
            control.value = 51000;
        } else if (superseding_command == TDJ_BRAKE) {
            control.flag = 1;
            control.value = 1;
        }
        submit(engine, control);
        for (unsigned i = 0; i < 512 / block; ++i)
            assert(tdj_render(engine, block, left, right));
        tdj_deck_snapshot after = snapshot(engine).a;
        assert(!after.touch_active);
        if (superseding_command == TDJ_PLAY)
            assert(after.state == TDJ_PAUSED && after.source_frame == old.a.source_frame);
        else if (superseding_command == TDJ_BRAKE)
            assert(after.state == TDJ_PLAYING && after.braking);
        else
            assert(after.state == TDJ_PLAYING && after.source_frame == 51512);
    } else {
        assert(snapshot(engine).a.touch_active);
        for (unsigned remaining = (unsigned)delta; remaining;) {
            unsigned count = remaining > block ? block : remaining;
            assert(tdj_render(engine, count, left, right));
            for (unsigned i = 0; i < count; ++i)
                assert(left[i] > 0 && right[i] > 0);
            remaining -= count;
        }
        tdj_snapshot before_handoff = snapshot(engine);
        assert(before_handoff.output_frame == deadline && before_handoff.a.touch_active);
        assert(before_handoff.a.source_frame == old.a.source_frame - delta * 0.5);
        assert(tdj_render(engine, 1, left, right));
        tdj_snapshot after = snapshot(engine);
        assert(!after.a.touch_active && after.a.source_frame == entry + 1);
        assert(left[0] > 0 && right[0] > 0);
    }
    printf("block %u, deadline offset %+d, superseding command %u\n", block, delta, superseding_command);
    tdj_engine_destroy(engine);
}

static void measure_file_start(tdj_asset *asset, unsigned block, double rate, bool lock, bool streamed, int deadline_offset) {
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(engine);
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 0, .end = 16000, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value2 = 120 / rate,
                                 .flag = 1 | (lock ? 8 : 0), .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = 120});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[512], right[512];
    assert(tdj_render(engine, 256, left, right));
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = 100, .touch_rate = 0.5});
    uint64_t first = snapshot(engine).output_frame;
    double entry = tdj_controller_synced_scratch_resume_frame(0, sample_rate, 120 / rate, 0, rate, lock);
    assert(entry < 0);
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME,
                                 .value2 = -0.5, .value3 = entry,
                                 .scratch_resume_output_frame = (uint64_t)((int64_t)first + deadline_offset)});
    assert(snapshot(engine).a.touch_active);

    unsigned start = deadline_offset > 0 ? (unsigned)deadline_offset : 0;
    unsigned handoff = start;
    while (entry + (handoff - start) * rate < 0) {
        unsigned in_callback = handoff % block;
        unsigned remaining = block - in_callback;
        unsigned until_segment = 128 - in_callback % 128;
        handoff += remaining < until_segment ? remaining : until_segment;
    }
    for (unsigned rendered = 0; rendered < handoff;) {
        unsigned count = handoff - rendered < block ? handoff - rendered : block;
        assert(tdj_render(engine, count, left, right));
        for (unsigned i = 0; i < count; ++i)
            assert(left[i] > 0 && right[i] > 0);
        rendered += count;
    }
    tdj_snapshot before = snapshot(engine);
    assert(before.output_frame == first + handoff && before.a.touch_active);
    assert(tdj_render(engine, 1, left, right));
    tdj_deck_snapshot after = snapshot(engine).a;
    assert(!after.touch_active && after.synced && after.state == TDJ_PLAYING && left[0] > 0 && right[0] > 0);
    assert(fabs(after.source_frame - rate - (entry + (handoff - start) * rate)) < 1e-9);
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        assert(telemetry.missing_output_frames == 0);
    }
    printf("{\"block\":%u,\"rate\":%.2f,\"keylock\":%d,\"lead_in\":%u,\"entry\":%.9f,\"streamed\":%d,\"ahead\":%u}\n",
           block, rate, lock, handoff - start, after.source_frame - rate, streamed, start);
    tdj_engine_destroy(engine);
}

static void measure_file_end(tdj_asset *asset, unsigned block, bool sync, bool lock, bool streamed, int deadline_offset,
                             unsigned playable) {
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(engine);
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = source_frames - 16000, .end = source_frames, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = source_frames - 2000, .value2 = 120,
                                 .flag = sync | (lock ? 8 : 0), .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[256], right[256];
    assert(tdj_render(engine, block, left, right));
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = source_frames - 100,
                                 .touch_rate = 0.5});
    uint64_t first = snapshot(engine).output_frame;
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value2 = -0.5, .value3 = source_frames - playable,
                                 .value = sync ? TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME : TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                 .scratch_resume_output_frame = (uint64_t)((int64_t)first + deadline_offset)});
    if (deadline_offset > 0) {
        assert(snapshot(engine).a.touch_active);
        assert(tdj_render(engine, (unsigned)deadline_offset, left, right));
        assert(snapshot(engine).a.touch_active);
    }
    for (unsigned rendered = 0; rendered < 256 + block;) {
        unsigned count = 256 + block - rendered < block ? 256 + block - rendered : block;
        assert(tdj_render(engine, count, left, right));
        tdj_deck_snapshot after = snapshot(engine).a;
        bool ended = rendered + count >= playable;
        assert(after.state == (ended ? TDJ_ENDED : TDJ_PLAYING) && !after.touch_active && after.synced == sync);
        assert(after.source_frame == (ended ? source_frames : source_frames - playable + rendered + count));
        if (ended)
            assert(after.continuing_frame == source_frames);
        for (unsigned i = 0; i < count; ++i) {
            bool fading = rendered + i < 255;
            assert((left[i] > 0) == fading && (right[i] > 0) == fading);
        }
        rendered += count;
    }
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        assert(telemetry.missing_output_frames == 0);
    }
    printf("{\"block\":%u,\"sync\":%d,\"keylock\":%d,\"streamed\":%d,\"offset\":%d,\"playable\":%u}\n",
           block, sync, lock, streamed, deadline_offset, playable);
    tdj_engine_destroy(engine);
}

static void measure_scratch_gain(float *pcm, double output_rate, unsigned ahead, unsigned block, bool incoming) {
    for (unsigned i = 0; i < source_frames; ++i)
        pcm[2 * i] = pcm[2 * i + 1] = (i >= 60000) == incoming ? 0.25f : 0;
    tdj_asset *asset = tdj_asset_create(pcm, source_frames, sample_rate);
    tdj_engine *engine = tdj_engine_create(output_rate, 1);
    assert(asset && engine);
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 48000, .value2 = 120});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[128], right[512];
    assert(tdj_render(engine, 128, left, right));
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = 50000, .touch_rate = 0.5});
    assert(tdj_render(engine, 128, left, right));
    double plateau = left[127];
    uint64_t start = snapshot(engine).output_frame;
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                 .value2 = -0.5, .value3 = 61000, .scratch_resume_output_frame = start + ahead});
    float samples[4 * 128];
    for (unsigned offset = 0; offset < sizeof(samples) / sizeof(*samples); offset += block)
        assert(tdj_render(engine, block, samples + offset, right));
    if (incoming)
        plateau = samples[4 * 128 - 1];
    assert(plateau > 0);
    unsigned duration = (unsigned)round(256 * output_rate / sample_rate);
    double largest = 0;
    for (unsigned frame = 0; frame < duration; ++frame) {
        double reference = incoming ? (double)frame / duration : 1 - (double)(frame + 1) / duration;
        largest = fmax(largest, fabs(samples[ahead + frame] / plateau - reference));
    }
    unsigned final_step = ahead + duration;
    unsigned segment = (unsigned)round(128 * output_rate / sample_rate);
    unsigned in_callback = final_step % block;
    unsigned next_segment = ((in_callback + segment - 1) / segment) * segment;
    unsigned full_gain = final_step - in_callback + (next_segment < block ? next_segment : block);
    for (unsigned frame = final_step; frame <= full_gain; ++frame) {
        double reference = incoming ? (frame < full_gain ? 1 - 1.0 / duration : 1) : 0;
        largest = fmax(largest, fabs(samples[frame] / plateau - reference));
    }
    printf("rate %.0f, block %u, lead %u, incoming %d, hold %u, maximum gain error %.9g\n",
           output_rate, block, ahead, incoming, full_gain - final_step, largest);
    fflush(stdout);
    assert(largest < 1e-6);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

typedef struct {
    int64_t x1, x2, y1, y2;
} reference_scratch_channel;

static double reference_scratch(reference_scratch_channel *state, const int32_t c[5], double input) {
    const double scale = 16777216;
    int64_t x = (int64_t)(input * scale);
    int64_t sum = c[0] * x + c[1] * state->x1 + c[2] * state->x2 - c[3] * state->y1 - c[4] * state->y2;
    int64_t y = (int64_t)floor((double)sum / scale);
    *state = (reference_scratch_channel){x, state->x1, y, state->y1};
    return y / scale;
}

static void measure_scratch_filter(float *pcm, bool streamed, int direction, unsigned lead) {
    const float old_l = 0.25f, old_r = -0.125f, new_l = 0.125f, new_r = 0.375f;
    for (unsigned i = 0; i < source_frames; ++i) {
        pcm[2 * i] = i < 60000 ? old_l : new_l;
        pcm[2 * i + 1] = i < 60000 ? old_r : new_r;
    }
    int32_t status;
    tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                .max_output_frames = 512, .reserved = TDJ_STREAM_COMPACT_POOL};
    tdj_asset *asset = streamed
        ? tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, pcm, &status)
        : tdj_asset_create(pcm, source_frames, sample_rate);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(asset && engine);
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 35000, .end = 116000, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 48000, .value2 = 120,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[512], right[512];
    assert(tdj_render(engine, 512, left, right));
    double level = left[511] / old_l;
    assert(level > 0 && fabs(right[511] / old_r - level) < 1e-6);

    // The archived mixer emits these coefficients at 44.1 kHz for this rate sweep.
    const int32_t coefficients[][5] = {
        {31223, 62447, 31223, -30659333, 14007012},
        {115207, 230415, 115207, -27993326, 11676942},
        {398491, 796982, 398491, -23211840, 8028589},
        {1257110, 2514220, 1257110, -15184538, 3435764},
        {2129750, 4259501, 2129750, -9644171, 1385957},
        {706907, 1413814, 706907, -19779130, 5829543},
        {213221, 426443, 213221, -25988964, 10064635},
        {59413, 118827, 59413, -29560834, 13021274},
    };
    const unsigned sweep[] = {0, 1, 2, 3, 4, 5, 6, 7, 0, 0};
    reference_scratch_channel l = {0}, r = {0};
    double held_error = 0;
    for (unsigned block = 0; block < sizeof(sweep) / sizeof(*sweep); ++block) {
        double rate = (block >= 1 && block <= 4) ? 0.85 : 0.5;
        submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_RATE,
                                     .value = block ? snapshot(engine).a.source_frame : 50000,
                                     .touch_rate = direction * rate});
        assert(tdj_render(engine, 128, left, right));
        for (unsigned frame = 0; frame < 128; ++frame) {
            double gate = block ? 1 : frame * (32767 / 128) / 32768.0;
            double expected_l = reference_scratch(&l, coefficients[sweep[block]], old_l * gate);
            double expected_r = reference_scratch(&r, coefficients[sweep[block]], old_r * gate);
            if (block || frame >= 96) {
                held_error = fmax(held_error, fabs(left[frame] / level - expected_l));
                held_error = fmax(held_error, fabs(right[frame] / level - expected_r));
            }
        }
    }
    uint64_t output = snapshot(engine).output_frame;
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                 .value2 = direction * 0.5, .value3 = 61000, .scratch_resume_output_frame = output + lead});
    assert(tdj_render(engine, 512, left, right));
    unsigned end = lead + 256, next_segment = (end + 127) / 128 * 128;
    double release_error = 0;
    for (unsigned frame = 0; frame < 512; ++frame) {
        double incoming = 0, outgoing = 1;
        if (frame >= lead && frame < end) {
            incoming = (frame - lead) / 256.0;
            outgoing = 1 - incoming - 1.0 / 256;
        } else if (frame >= end) {
            incoming = frame < next_segment ? 255.0 / 256 : 1;
            outgoing = 0;
        }
        double expected_l = incoming * new_l;
        double expected_r = incoming * new_r;
        if (frame < next_segment) {
            expected_l += reference_scratch(&l, coefficients[0], old_l * outgoing);
            expected_r += reference_scratch(&r, coefficients[0], old_r * outgoing);
        }
        release_error = fmax(release_error, fabs(left[frame] / level - expected_l));
        release_error = fmax(release_error, fabs(right[frame] / level - expected_r));
    }
    printf("streamed %d, direction %+d, lead %u, held error %.9g, release error %.9g\n",
           streamed, direction, lead, held_error, release_error);
    fflush(stdout);
    assert(held_error < 1e-6 && release_error < 1e-6);
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        assert(telemetry.missing_output_frames == 0);
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

static void measure_scratch_gate(float *pcm) {
    for (unsigned i = 0; i < source_frames; ++i) {
        pcm[2 * i] = 0.25f;
        pcm[2 * i + 1] = -0.125f;
    }
    tdj_asset *asset = tdj_asset_create(pcm, source_frames, sample_rate);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(asset && engine);
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 48000, .value2 = 120});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[128], right[128];
    assert(tdj_render(engine, 128, left, right));
    double level = left[127] / 0.25;
    assert(level > 0 && fabs(right[127] / -0.125 - level) < 1e-6);

    const int32_t coefficients[][5] = {
        {31223, 62447, 31223, -30659333, 14007012},
        {115207, 230415, 115207, -27993326, 11676942},
        {8145, 16291, 8145, -32075704, 15331072},
        {2081, 4163, 2081, -32806925, 16038035},
    };
    const unsigned select[] = {0, 0, 1, 0, 2, 3, 2};
    const double rates[] = {0.5, 0.5, 1, 0, 0.029, 0.031, 0.5};
    const int targets[] = {32767, 32767, 32767, 0, 0, 32767, 32767};
    reference_scratch_channel l = {0}, r = {0};
    double max_error = 0;
    int previous = 0;
    for (unsigned block = 0; block < sizeof(rates) / sizeof(*rates); ++block) {
        submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_RATE,
                                     .value = snapshot(engine).a.source_frame, .touch_rate = rates[block]});
        assert(tdj_render(engine, 128, left, right));
        int increment = (targets[block] - previous) / 128;
        for (unsigned frame = 0; frame < 128; ++frame) {
            double gain = previous == 32767 && !increment ? 1 : (previous + (int)frame * increment) / 32768.0;
            double expected_l = reference_scratch(&l, coefficients[select[block]], 0.25 * gain);
            double expected_r = reference_scratch(&r, coefficients[select[block]], -0.125 * gain);
            if (block || frame >= 96) {
                max_error = fmax(max_error, fabs(left[frame] / level - expected_l));
                max_error = fmax(max_error, fabs(right[frame] / level - expected_r));
            }
        }
        previous = targets[block];
    }
    printf("Unity and near-zero gate, maximum sample error %.9g\n", max_error);
    assert(max_error < 1e-6);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

static void check_bidirectional_scratch_reserve(tdj_asset *asset) {
    for (int rate = -3; rate <= 3; rate += 3) {
        tdj_stream_target target = {.position = 49152, .source_speed = 1, .performance_rate = rate,
                                    .bidirectional_scratch = true};
        tdj_stream_request request;
        assert(tdj_asset_plan_minimum(asset, &target, 1, 1, &request) > 0);
        assert(request.count == 1);
        assert(request.ranges[0].first <= target.position - 512 * 4);
        assert(request.ranges[0].end >= target.position + 512 * 4);
    }
}

static void capture_held_motion(tdj_asset *asset, unsigned block, bool with_counts, bool streamed) {
    const double rates[] = {0.5, 0.5, 1, 2, 0.029, 0.031, 0, -0.5, 1, -1, -2, -0.03, -0.031, 1,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.5, -0.5, -0.75, 0.75, 1};
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(engine);
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 24576, .end = 98304, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 48900 - block, .value2 = 120,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[512], right[512];
    assert(tdj_render(engine, block, left, right));
    double origin = snapshot(engine).a.source_frame;
    int64_t encoder = 0;
    for (unsigned i = 0; i < sizeof(rates) / sizeof(*rates); ++i) {
        int counts = with_counts && i % 2 ? (int)(rates[i] * 4) : 0;
        tdj_command motion = {.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_RATE, .touch_rate = rates[i],
                              .value = snapshot(engine).a.source_frame, .scratch_encoder_position_valid = true};
        if (counts > 1 || counts < -1) {
            motion.scratch_encoder_position = encoder + counts / 2;
            submit(engine, motion);
        }
        encoder += counts;
        motion.scratch_encoder_position = encoder;
        submit(engine, motion);
        assert(tdj_render(engine, block, left, right));
        if (streamed)
            assert(tdj_asset_service(asset, 64) >= 0);
        printf("%u,%d,%d,%u,%.3f,%d,%.12f\n", block, with_counts, streamed, i, rates[i], counts,
               snapshot(engine).a.source_frame - origin);
    }
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        assert(telemetry.missing_output_frames == 0 && telemetry.source_read_misses == 0);
    }
    tdj_engine_destroy(engine);
}

static void capture_interpolation(float *pcm, unsigned case_id, unsigned block, const double *rates, unsigned count,
                                  bool streamed, bool release) {
    tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                .max_output_frames = 512, .reserved = TDJ_STREAM_COMPACT_POOL};
    int32_t status;
    tdj_asset *asset = streamed
        ? tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, pcm, &status)
        : tdj_asset_create(pcm, source_frames, sample_rate);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(asset && engine);
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 24576, .end = release ? 152000 : 81920, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 35025 - block, .value2 = 120,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[512], right[512];
    assert(tdj_render(engine, block, left, right));
    assert(snapshot(engine).a.source_frame == 35025);
    for (unsigned i = 0; i < count; ++i) {
        tdj_snapshot before = snapshot(engine);
        if (!release || i < 6) {
            submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_RATE,
                                         .value = before.a.source_frame, .touch_rate = rates[i]});
        } else if (i == 6) {
            submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                         .value2 = 0.5, .value3 = 95256,
                                         .scratch_resume_output_frame = before.output_frame + 56});
        }
        assert(tdj_render(engine, block, left, right));
        for (unsigned frame = 0; frame < block; ++frame)
            printf("%u,%d,%u,%.9g,%.9g\n", case_id, streamed, i * block + frame, left[frame], right[frame]);
    }
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        assert(telemetry.missing_output_frames == 0 && telemetry.source_read_misses == 0);
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

static void capture_playing_press(float *pcm, unsigned block, double rate, bool lock, bool streamed, int motion_callback) {
    tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                .max_output_frames = 512, .reserved = TDJ_STREAM_COMPACT_POOL};
    int32_t status;
    tdj_asset *asset = streamed
        ? tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, pcm, &status)
        : tdj_asset_create(pcm, source_frames, sample_rate);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(engine && asset);
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 32768, .end = 98304, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = 48000, .value2 = 120,
                                 .flag = lock ? 8 : 0, .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = rate});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    float left[512], right[512];
    for (unsigned offset = 0; offset < 4096; offset += block)
        assert(tdj_render(engine, block, left, right));
    float warm = left[block - 1];
    assert(warm > 0);
    double report = snapshot(engine).a.source_frame;
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_CONTACT, .value = report,
                                 .touch_rate = motion_callback == 0 ? 0.5 / rate : 0,
                                 .scratch_encoder_position_valid = true});
    tdj_snapshot pressed = snapshot(engine);
    assert(pressed.a.touch_active && pressed.a.touch_was_playing);
    for (unsigned offset = 0; offset < 1024; offset += block) {
        if (motion_callback == 1 && offset == block) {
            tdj_snapshot before_motion = snapshot(engine);
            submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_CONTACT,
                                         .value = before_motion.a.source_frame, .touch_rate = 0.5 / rate});
            assert(snapshot(engine).a.source_frame == before_motion.a.source_frame);
        }
        assert(tdj_render(engine, block, left, right));
        for (unsigned frame = 0; frame < block; ++frame)
            printf("%u,%u,%.9g,%.9g,%.2f,%d,%d,%d,%.10f\n", block, offset + frame, left[frame] / warm,
                   report - pressed.a.source_frame, rate, lock, streamed, motion_callback, report);
    }
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        assert(telemetry.missing_output_frames == 0 && telemetry.source_read_misses == 0);
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

enum { scratch_loop_start = 44100, scratch_loop_end = 66150 };

static bool request_contains(const tdj_stream_request *request, uint64_t frame) {
    for (unsigned i = 0; i < request->count; ++i)
        if (request->ranges[i].first <= frame && frame < request->ranges[i].end)
            return true;
    return false;
}

typedef struct {
    unsigned frame;
    int kind;
    double value;
} flux_tempo_edit;

static void capture_press_at_file_start(float *pcm, unsigned position, unsigned block, double rate, bool streamed,
                                        unsigned lift, int delay, double entry, unsigned window, bool project,
                                        double bpm, double anchor, bool loop, bool synced, bool flux, double speed, bool keylock,
                                        const flux_tempo_edit *edit, bool fast_scratch) {
    tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                .max_output_frames = block > 128 ? block : 128, .reserved = TDJ_STREAM_COMPACT_POOL};
    int32_t status;
    tdj_asset *asset = streamed
        ? tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, pcm, &status)
        : tdj_asset_create(pcm, source_frames, sample_rate);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    assert(asset && engine);
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = loop ? 32768 : 0, .end = loop ? 77824 : 24576, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0);
        assert(tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
        if (loop) {
            tdj_stream_target target = {.position = scratch_loop_start - 255, .source_speed = 1, .performance_rate = rate,
                                        .loop_start = scratch_loop_start, .loop_end = scratch_loop_end,
                                        .bidirectional_scratch = true};
            if (fast_scratch) {
                target.performance_rate = 1;
                target.scratch_reserve_rate = tdj_controller_scratch_reserve_rate(rate);
            }
            assert(tdj_asset_plan_minimum(asset, &target, 2, 1, &request) > 0);
            assert(request_contains(&request, scratch_loop_start - 256));
            target.position = scratch_loop_end - 1;
            assert(tdj_asset_plan_minimum(asset, &target, 3, 1, &request) > 0);
            assert(request_contains(&request, scratch_loop_end + 64));
            if (fast_scratch)
                assert(request_contains(&request, scratch_loop_end + 128 * (unsigned)fabs(rate)));
            assert(request_contains(&request, scratch_loop_start));
        }
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = loop ? scratch_loop_start : 0,
                                 .value2 = bpm, .value3 = anchor, .flag = keylock ? 8 : 0,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    if (speed != 1)
        submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = speed});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    if (synced && speed != 1)
        submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = bpm * speed});
    if (loop)
        submit(engine, (tdj_command){.kind = TDJ_LOOP, .flag = 1, .value = scratch_loop_start, .value2 = scratch_loop_end});
    float left[512], right[512];
    for (unsigned offset = 0; offset < 1024; offset += block)
        assert(tdj_render(engine, block, left, right));
    float warm = loop ? 61728.0f / 16777216 : left[block - 1];
    assert(warm > 0);
    submit(engine, (tdj_command){.kind = TDJ_JUMP, .value = position});
    assert(snapshot(engine).a.source_frame == position);
    if (synced)
        submit(engine, (tdj_command){.kind = TDJ_SYNC, .flag = 1});
    if (flux)
        submit(engine, (tdj_command){.kind = TDJ_FLUX, .flag = 1});
    submit(engine, (tdj_command){.kind = TDJ_TOUCH,
                                 .flag = fast_scratch ? TDJ_TOUCH_S2MK2_ABSOLUTE_RATE : TDJ_TOUCH_S2MK2_CONTACT,
                                 .value = position, .touch_rate = fast_scratch ? rate : rate / speed,
                                 .scratch_encoder_position_valid = true});
    assert(snapshot(engine).a.touch_active && snapshot(engine).a.touch_was_playing);
    double release_rate = fast_scratch ? copysign(0.5, rate) : rate;
    int64_t flux_delay = 0;
    unsigned callbacks = delay || flux ? lift + (window + block - 1) / block : 8;
    for (unsigned callback = 0; callback < callbacks; ++callback) {
        if (edit && callback == edit->frame) {
            submit(engine, (tdj_command){.kind = edit->kind, .value = edit->value});
            speed = snapshot(engine).a.source_rate;
        }
        if (fast_scratch && callback == lift - 4)
            submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_ABSOLUTE_RATE,
                                         .value = position, .touch_rate = release_rate,
                                         .scratch_encoder_position_valid = true});
        if (callback == lift) {
            tdj_snapshot before = snapshot(engine);
            uint64_t deadline = (uint64_t)fmax(0, (double)before.output_frame + delay);
            if (flux) {
                assert(isfinite(before.a.scratch_flux_entry));
                entry = before.a.scratch_flux_entry;
                deadline = before.a.scratch_flux_deadline;
                flux_delay = (int64_t)deadline - (int64_t)before.output_frame;
            } else if (project) {
                assert(isfinite(before.a.scratch_report_frame));
                if (loop)
                    entry = tdj_controller_loop_scratch_resume_frame(before.a.scratch_report_frame, sample_rate, 120, 0,
                                                                     1, false, synced, scratch_loop_start, scratch_loop_end);
                else
                    entry = tdj_controller_unsynced_scratch_resume_frame(
                        before.a.scratch_report_frame, sample_rate, 120, 0, 1, false);
                double projected_delay = synced
                    ? tdj_controller_synced_scratch_resume_delay(before.master_beat, before.master_bpm, sample_rate)
                    : tdj_controller_unsynced_scratch_resume_delay(before.master_beat, before.master_bpm, sample_rate);
                assert(projected_delay == delay);
                deadline = (uint64_t)fmax(0, (double)before.output_frame + projected_delay);
            }
            uint64_t release_ticket = 0;
            if (streamed && flux && speed != 1) {
                tdj_stream_target incoming = {.position = entry, .source_speed = speed, .performance_rate = 1,
                    .loop_start = before.a.loop_start, .loop_end = before.a.loop_end, .keylock = keylock,
                    .continuing_position = before.a.continuing_frame, .reserve_continuing = true};
                tdj_stream_target outgoing = {.position = before.a.source_frame, .source_speed = speed,
                    .performance_rate = rate < 0 ? -1 : 1, .bidirectional_scratch = true,
                    .scratch_reserve_rate = before.a.scratch_reserve_rate,
                    .loop_start = before.a.loop_start, .loop_end = before.a.loop_end};
                tdj_stream_request plan, tail;
                assert(tdj_asset_plan_minimum(asset, &incoming, 2, 1, &plan) > 0);
                assert(tdj_asset_plan_minimum(asset, &outgoing, 2, 1, &tail) > 0);
                assert(plan.count + tail.count <= TDJ_STREAM_MAX_RANGES);
                memcpy(plan.ranges + plan.count, tail.ranges, tail.count * sizeof(tail.ranges[0]));
                plan.count += tail.count;
                release_ticket = tdj_asset_request_prepare(asset, &plan);
                assert(release_ticket);
                for (unsigned attempt = 0; attempt < 3 &&
                     tdj_asset_prepare_status(asset, release_ticket) == TDJ_STREAM_PENDING; ++attempt) {
                    assert(tdj_render(engine, 0, NULL, NULL));
                    assert(tdj_asset_service(asset, 64) >= 0);
                }
                assert(tdj_asset_prepare_status(asset, release_ticket) == TDJ_STREAM_READY);
            }
            submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = synced ? TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME
                                                                           : TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                         .value2 = release_rate, .value3 = entry, .scratch_resume_output_frame = deadline,
                                         .preparation_ticket = release_ticket});
            if (release_ticket)
                tdj_asset_release_preparation(asset, release_ticket);
        }
        assert(tdj_render(engine, block, left, right));
        if (flux && streamed)
            assert(tdj_asset_service(asset, 64) >= 0);
        tdj_deck_snapshot state = snapshot(engine).a;
        if (loop)
            assert(state.loop_enabled && state.loop_start == scratch_loop_start && state.loop_end == scratch_loop_end);
        for (unsigned frame = 0; frame < block; ++frame) {
            printf("%u,%u,%.2f,%d,%u,%u,%.9g,%.9g,%.10g",
                   position, block, rate, streamed, callback, frame, left[frame] / warm, right[frame] / warm,
                   state.source_frame);
            if (project)
                printf(",%.10g,%.10g", state.scratch_report_frame, entry);
            else if (loop)
                printf(",%.10g", state.scratch_report_frame);
            if (flux)
                printf(",%lld", (long long)flux_delay);
            putchar('\n');
        }
    }
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        assert(telemetry.missing_output_frames == 0 && telemetry.source_read_misses == 0);
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

static void capture_flux_loop_geometry(float *pcm, double rate, double bpm, double master, double anchor, double speed,
                                       bool synced, bool keylock, double start, double end, double report,
                                       unsigned first, unsigned hold, const flux_tempo_edit *edits,
                                       unsigned edit_count) {
    tdj_asset *asset = tdj_asset_create(pcm, source_frames, rate);
    tdj_engine *engine = tdj_engine_create(rate, 1);
    assert(asset && engine);
    double clock_origin = anchor + 4 * (60 * rate / bpm);
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = clock_origin,
                                 .value2 = bpm, .value3 = anchor, .flag = keylock ? 8 : 0});
    if (!synced)
        submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = speed});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = master});
    submit(engine, (tdj_command){.kind = TDJ_LOOP, .flag = 1, .value = start, .value2 = end});
    float left[128], right[128];
    for (unsigned frame = 0; frame < first;) {
        unsigned samples = (unsigned)fmin(first - frame, 128);
        assert(tdj_render(engine, samples, left, right));
        frame += samples;
    }
    submit(engine, (tdj_command){.kind = TDJ_JUMP, .value = report});
    if (synced)
        submit(engine, (tdj_command){.kind = TDJ_SYNC, .flag = 1});
    submit(engine, (tdj_command){.kind = TDJ_FLUX, .flag = 1});
    tdj_snapshot before = snapshot(engine);
    assert(before.a.source_frame == report && before.output_frame == first && before.master_bpm == master);
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_S2MK2_CONTACT,
                                 .value = report, .touch_rate = 0, .scratch_encoder_position_valid = true});
    tdj_snapshot pressed = snapshot(engine);
    assert(pressed.a.touch_active && pressed.a.keylock == keylock && pressed.a.synced == synced);
    unsigned frame = 0;
    for (unsigned i = 0; i <= edit_count; ++i) {
        unsigned next = i < edit_count ? edits[i].frame : hold;
        assert(next >= frame && next <= hold);
        while (frame < next) {
            unsigned samples = (unsigned)fmin(next - frame, 128);
            assert(tdj_render(engine, samples, left, right));
            frame += samples;
        }
        if (i < edit_count)
            submit(engine, (tdj_command){.kind = edits[i].kind, .value = edits[i].value});
    }
    tdj_snapshot held = snapshot(engine);
    double entry = held.a.scratch_flux_entry;
    uint64_t deadline = held.a.scratch_flux_deadline;
    assert(isfinite(entry) && deadline <= held.output_frame);
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = synced ? TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME
                                                                   : TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                 .value3 = entry, .scratch_resume_output_frame = deadline});
    tdj_snapshot resumed = snapshot(engine);
    assert(resumed.a.loop_enabled && resumed.a.loop_start == start && resumed.a.loop_end == end &&
           resumed.a.keylock == keylock && resumed.a.synced == synced && !resumed.a.touch_active &&
           resumed.a.source_frame == entry);
    printf("{\"press\":%.12g,\"entry\":%.12g,\"delay\":%lld,\"speed\":%.12g}\n",
           pressed.a.source_frame, entry, (long long)deadline - (long long)held.output_frame, resumed.a.source_rate);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

int main(int argc, char **argv) {
    float *samples = malloc(2 * source_frames * sizeof(*samples));
    assert(samples);
    if (argc >= 14 && (argc - 14) % 3 == 0 && !strcmp(argv[1], "--scratch-flux-geometry")) {
        flux_tempo_edit edits[2];
        unsigned count = (unsigned)(argc - 14) / 3;
        assert(count <= sizeof(edits) / sizeof(edits[0]));
        for (unsigned i = 0; i < count; ++i) {
            int input = 14 + 3 * i;
            assert(!strcmp(argv[input], "master") || !strcmp(argv[input], "local"));
            edits[i] = (flux_tempo_edit){.kind = !strcmp(argv[input], "master") ? TDJ_TEMPO : TDJ_FREE_RATE,
                .frame = (unsigned)atoi(argv[input + 1]), .value = atof(argv[input + 2])};
        }
        for (unsigned i = 0; i < source_frames * 2; ++i)
            samples[i] = 0.2f;
        capture_flux_loop_geometry(samples, atof(argv[2]), atof(argv[3]), atof(argv[4]), atof(argv[5]), atof(argv[6]),
                                   atoi(argv[7]) != 0, atoi(argv[8]) != 0, atof(argv[9]), atof(argv[10]), atof(argv[11]),
                                   (unsigned)atoi(argv[12]), (unsigned)atoi(argv[13]), edits, count);
        free(samples);
        return 0;
    }
    bool project = argc >= 2 && !strcmp(argv[1], "--scratch-release-using-report");
    bool loop_release = argc == 8 && !strcmp(argv[1], "--scratch-release-loop");
    bool edited_pcm = (argc == 14 || argc == 15) && !strcmp(argv[1], "--scratch-release-flux-pcm-tempo");
    bool external_pcm = edited_pcm || (argc == 11 && !strcmp(argv[1], "--scratch-release-flux-pcm"));
    bool fast_scratch = argc == 14 && !strcmp(argv[1], "--scratch-release-fast-scratch");
    bool live_tempo = edited_pcm || fast_scratch || (argc == 14 && !strcmp(argv[1], "--scratch-release-moving-tempo"));
    bool flux_loop_release = external_pcm || live_tempo ||
        ((argc == 8 || argc == 11) && !strcmp(argv[1], "--scratch-release-flux-loop"));
    if ((argc == 6 && !strcmp(argv[1], "--scratch-press-loop")) || loop_release || flux_loop_release) {
        if (external_pcm) {
            FILE *pcm = fopen(argv[10], "rb");
            assert(pcm);
            for (unsigned i = 0; i < source_frames * 2; ++i) {
                int16_t sample;
                assert(fread(&sample, sizeof(sample), 1, pcm) == 1);
                samples[i] = sample / 32768.0f;
            }
            assert(fgetc(pcm) == EOF);
            fclose(pcm);
        } else {
            bool constant_pcm = argc >= 11 && atoi(argv[10]);
            for (unsigned i = 0; i < source_frames; ++i)
                samples[2 * i] = samples[2 * i + 1] = (constant_pcm ? 61728 : 44000 + i / 4) / 16777216.0f;
        }
        unsigned block = (unsigned)atoi(argv[3]);
        assert(block > 0 && block <= 512);
        if (flux_loop_release)
            puts("position,block,rate,streamed,callback,frame,gain,gain_r,cursor,report,entry,deadline");
        else
            puts(loop_release ? "position,block,rate,streamed,callback,frame,gain,gain_r,cursor,report,entry"
                              : "position,block,rate,streamed,callback,frame,gain,gain_r,cursor,report");
        unsigned lift = flux_loop_release ? (unsigned)atoi(argv[6]) : 8;
        unsigned window = edited_pcm && argc == 15 ? (unsigned)atoi(argv[14]) : 8 * block;
        assert(window >= block && window <= sample_rate);
        flux_tempo_edit edit = {0};
        if (live_tempo) {
            assert(!strcmp(argv[11], "master") || !strcmp(argv[11], "local"));
            edit = (flux_tempo_edit){.kind = !strcmp(argv[11], "master") ? TDJ_TEMPO : TDJ_FREE_RATE,
                                    .frame = (unsigned)atoi(argv[12]), .value = atof(argv[13])};
        }
        capture_press_at_file_start(samples, (unsigned)atoi(argv[2]), block, atof(argv[4]), atoi(argv[5]) != 0,
                                    lift, loop_release ? atoi(argv[6]) : 0, 0, window,
                                    loop_release || flux_loop_release, 120, 0, true,
                                    (loop_release || flux_loop_release) && atoi(argv[7]), flux_loop_release,
                                    argc >= 11 ? atof(argv[8]) : 1, argc >= 11 && atoi(argv[9]), live_tempo ? &edit : NULL, fast_scratch);
        free(samples);
        return 0;
    }
    if (argc == 8 && !strcmp(argv[1], "--scratch-press-grid")) {
        for (unsigned i = 0; i < source_frames * 2; ++i)
            samples[i] = 61728.0f / 16777216;
        unsigned block = (unsigned)atoi(argv[3]);
        assert(block > 0 && block <= 512);
        puts("position,block,rate,streamed,callback,frame,gain,gain_r,cursor");
        capture_press_at_file_start(samples, (unsigned)atoi(argv[2]), block, atof(argv[4]), atoi(argv[5]) != 0,
                                    8, 0, 0, 0, false, atof(argv[6]), atof(argv[7]), false, false, false, 1, false, NULL, false);
        free(samples);
        return 0;
    }
    if ((argc == 9 || argc == 10) && (project || !strcmp(argv[1], "--scratch-release-file-start"))) {
        for (unsigned i = 0; i < source_frames * 2; ++i)
            samples[i] = 61728.0f / 16777216;
        unsigned block = (unsigned)atoi(argv[3]);
        assert(block > 0 && block <= 512);
        puts(project ? "position,block,rate,streamed,callback,frame,gain,gain_r,cursor,report,entry"
                     : "position,block,rate,streamed,callback,frame,gain,gain_r,cursor");
        capture_press_at_file_start(samples, (unsigned)atoi(argv[2]), block, atof(argv[4]), atoi(argv[8]) != 0,
                                    (unsigned)atoi(argv[5]), atoi(argv[6]), atof(argv[7]),
                                    argc == 10 ? (unsigned)atoi(argv[9]) : 640, project, 120, 0, false, false, false, 1, false, NULL, false);
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--scratch-press-file-start")) {
        for (unsigned i = 0; i < source_frames * 2; ++i)
            samples[i] = 61728.0f / 16777216;
        const unsigned positions[] = {0, 1, 10, 100, 254, 255, 256};
        const unsigned blocks[] = {64, 96, 128};
        const double rates[] = {-0.5, 0, 0.5, 1.5};
        puts("position,block,rate,streamed,callback,frame,gain,gain_r,cursor");
        for (unsigned p = 0; p < sizeof(positions) / sizeof(*positions); ++p)
            for (unsigned b = 0; b < sizeof(blocks) / sizeof(*blocks); ++b)
                for (unsigned r = 0; r < sizeof(rates) / sizeof(*rates); ++r)
                    for (unsigned stream = 0; stream < 2; ++stream)
                        capture_press_at_file_start(samples, positions[p], blocks[b], rates[r], stream,
                                                    8, 0, 0, 0, false, 120, 0, false, false, false, 1, false, NULL, false);
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--scratch-press")) {
        for (unsigned i = 0; i < source_frames * 2; ++i)
            samples[i] = 61728.0f / 16777216;
        const unsigned blocks[] = {64, 96, 128, 512};
        const double rates[] = {0.8, 1, 1.25};
        puts("block,frame,gain,preroll,rate,key_lock,streamed,motion_callback,source_report");
        for (unsigned b = 0; b < sizeof(blocks) / sizeof(*blocks); ++b)
            for (unsigned r = 0; r < sizeof(rates) / sizeof(*rates); ++r)
                for (unsigned lock = 0; lock < 2; ++lock)
                    for (unsigned stream = 0; stream < 2; ++stream)
                        for (int motion = -1; motion <= 1; ++motion)
                            capture_playing_press(samples, blocks[b], rates[r], lock, stream, motion);
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--scratch-interpolation")) {
        for (uint64_t frame = 0; frame < source_frames; ++frame) {
            int sample = (int)((frame * 412237 + frame * frame * 651023) % 1048576) - 524288;
            samples[2 * frame] = samples[2 * frame + 1] = frame < 60000 ? (float)sample / 16777216 : 0;
        }
        const double positive[] = {0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5};
        const double negative[] = {-0.5, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5};
        const double reversals[] = {0.5, 0.5, -0.5, -0.5, -1, -1, 1, 1, 1, 0, -1, -0.25};
        const double fast_reverse[] = {-1.5, -1.5, -1.5, -1.5, -1.5};
        const double release[] = {0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0, 0, 0, 0, 0};
        puts("case,streamed,frame,left,right");
        for (unsigned streamed = 0; streamed < 2; ++streamed) {
            capture_interpolation(samples, 0, 64, positive, sizeof(positive) / sizeof(*positive), streamed, false);
            capture_interpolation(samples, 1, 128, negative, sizeof(negative) / sizeof(*negative), streamed, false);
            capture_interpolation(samples, 2, 128, reversals, sizeof(reversals) / sizeof(*reversals), streamed, false);
            capture_interpolation(samples, 3, 512, fast_reverse, sizeof(fast_reverse) / sizeof(*fast_reverse), streamed, false);
            capture_interpolation(samples, 4, 128, release, sizeof(release) / sizeof(*release), streamed, true);
        }
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--held-motion")) {
        for (unsigned i = 0; i < 2 * source_frames; ++i)
            samples[i] = 0.25f;
        tdj_asset *asset = tdj_asset_create(samples, source_frames, sample_rate);
        assert(asset);
        tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = 512, .reserved = TDJ_STREAM_COMPACT_POOL};
        int32_t status;
        tdj_asset *stream = tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm,
                                                    samples, &status);
        assert(stream);
        check_bidirectional_scratch_reserve(stream);
        const unsigned blocks[] = {64, 96, 128, 256, 512};
        puts("block,with_counts,streamed,index,rate,counts,cursor");
        for (unsigned i = 0; i < sizeof(blocks) / sizeof(*blocks); ++i)
            for (unsigned counts = 0; counts < 2; ++counts) {
                capture_held_motion(asset, blocks[i], counts, false);
                capture_held_motion(stream, blocks[i], counts, true);
            }
        tdj_asset_destroy(stream);
        tdj_asset_destroy(asset);
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--scratch-filter")) {
        measure_scratch_gate(samples);
        for (unsigned streamed = 0; streamed < 2; ++streamed)
            for (int direction = -1; direction <= 1; direction += 2) {
                measure_scratch_filter(samples, streamed, direction, 0);
                measure_scratch_filter(samples, streamed, direction, 25);
            }
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--scratch-gain")) {
        const double rates[] = {44100, 48000};
        const unsigned leads[] = {0, 25, 56};
        for (unsigned r = 0; r < sizeof(rates) / sizeof(*rates); ++r)
            for (unsigned n = 0; n < sizeof(leads) / sizeof(*leads); ++n) {
                measure_scratch_gain(samples, rates[r], leads[n], 128, false);
                measure_scratch_gain(samples, rates[r], leads[n], 128, true);
                measure_scratch_gain(samples, rates[r], leads[n], 512, false);
                measure_scratch_gain(samples, rates[r], leads[n], 512, true);
            }
        free(samples);
        return 0;
    }
    if (argc == 2 && (!strcmp(argv[1], "--file-end") || !strcmp(argv[1], "--cross-file-end"))) {
        bool cross_end = !strcmp(argv[1], "--cross-file-end");
        for (unsigned i = 0; i < 2 * source_frames; ++i)
            samples[i] = 0.2f;
        tdj_asset *asset = tdj_asset_create(samples, source_frames, sample_rate);
        assert(asset);
        for (unsigned block = 64; block <= 256; block *= 2)
            for (unsigned flags = 0; flags < 4; ++flags) {
                measure_file_end(asset, block, flags & 1, flags & 2, false, -1, cross_end ? 24 : 0);
                measure_file_end(asset, block, flags & 1, flags & 2, false, 25, cross_end ? 193 : 0);
            }
        tdj_asset_destroy(asset);
        tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = 256, .reserved = TDJ_STREAM_COMPACT_POOL};
        int32_t status;
        asset = tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, samples, &status);
        assert(asset);
        measure_file_end(asset, 128, true, true, true, 25, cross_end ? 97 : 0);
        tdj_asset_destroy(asset);
        free(samples);
        return 0;
    }
    if (argc == 2 && (!strcmp(argv[1], "--file-start") || !strcmp(argv[1], "--mixer-file-start"))) {
        for (unsigned i = 0; i < 2 * source_frames; ++i)
            samples[i] = 0.2f;
        const unsigned blocks[] = {64, 96, 127, 160, 192, 256};
        const unsigned early_blocks[] = {64, 128, 160, 256};
        const double rates[] = {0.8, 1, 1.25};
        tdj_asset *asset = tdj_asset_create(samples, source_frames, sample_rate);
        assert(asset);
        if (!strcmp(argv[1], "--mixer-file-start")) {
            for (unsigned r = 0; r < sizeof(rates) / sizeof(*rates); ++r)
                for (unsigned k = 0; k < 2; ++k)
                    measure_file_start(asset, 512, rates[r], k, false, 25);
            tdj_asset_destroy(asset);
            free(samples);
            return 0;
        }
        for (unsigned n = 0; n < sizeof(blocks) / sizeof(*blocks); ++n)
            for (unsigned r = 0; r < sizeof(rates) / sizeof(*rates); ++r)
                for (unsigned k = 0; k < 2; ++k)
                    measure_file_start(asset, blocks[n], rates[r], k, false, -1);
        for (unsigned n = 0; n < sizeof(early_blocks) / sizeof(*early_blocks); ++n)
            for (unsigned r = 0; r < sizeof(rates) / sizeof(*rates); ++r)
                for (unsigned k = 0; k < 2; ++k)
                    measure_file_start(asset, early_blocks[n], rates[r], k, false, 25);
        tdj_asset_destroy(asset);
        tdj_stream_config config = {.output_rate = sample_rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = 256, .reserved = TDJ_STREAM_COMPACT_POOL};
        int32_t status;
        asset = tdj_asset_open_decoder(source_frames, sample_rate, &config, decode, keep_fixture_pcm, samples, &status);
        assert(asset);
        measure_file_start(asset, 160, 0.8, false, true, -1);
        tdj_asset_destroy(asset);
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--fade")) {
        measure_fade(samples);
        free(samples);
        return 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--deadline")) {
        for (unsigned i = 0; i < 2 * source_frames; ++i)
            samples[i] = 0.2f;
        tdj_asset *asset = tdj_asset_create(samples, source_frames, sample_rate);
        assert(asset);
        const unsigned blocks[] = {64, 128, 256};
        for (unsigned i = 0; i < 3; ++i) {
            measure_deadline(asset, blocks[i], 255, 0);
            measure_deadline(asset, blocks[i], 1, 0);
            measure_deadline(asset, blocks[i], -127, 0);
        }
        measure_deadline(asset, 128, 255, TDJ_TOUCH);
        measure_deadline(asset, 128, 255, TDJ_JUMP);
        measure_deadline(asset, 128, 255, TDJ_PLAY);
        measure_deadline(asset, 128, 255, TDJ_BRAKE);
        tdj_asset_destroy(asset);
        measure_projected_stream(samples, false, false);
        measure_projected_stream(samples, true, false);
        measure_projected_stream(samples, false, true);
        measure_projected_stream(samples, true, true);
        free(samples);
        return 0;
    }
    for (unsigned i = 0; i < source_frames; ++i)
        samples[2 * i] = samples[2 * i + 1] = (float)(0.1 * sin(2 * M_PI * 440 * i / sample_rate));
    tdj_asset *asset = tdj_asset_create(samples, source_frames, sample_rate);
    assert(asset);
    const double speeds[] = {0.8, 1, 1.25};
    const unsigned frames[] = {88100, 88400, 92000};
    const bool projected = argc == 2 && !strcmp(argv[1], "--projected");
    assert(argc == 1 || projected);
    for (unsigned s = 0; s < sizeof(speeds) / sizeof(*speeds); ++s)
        for (unsigned f = 0; f < sizeof(frames) / sizeof(*frames); ++f)
            for (unsigned flags = 0; flags < 8; ++flags)
                measure(asset, speeds[s], flags & 1, flags & 2, flags & 4, frames[f], 50000, projected);
    if (projected) {
        for (unsigned s = 0; s < sizeof(speeds) / sizeof(*speeds); ++s)
            for (unsigned flags = 0; flags < 4; ++flags) {
                measure(asset, speeds[s], false, flags & 1, flags & 2, 88400, 0, true);
                measure(asset, speeds[s], false, flags & 1, flags & 2, 88400, source_frames - 100, true);
            }
    }
    tdj_asset_destroy(asset);
    if (projected)
        measure_projected_stream(samples, true, false);
    free(samples);
}

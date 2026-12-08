#include "TDJTransport.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { sample_rate = 44100, block_frames = 128, source_frames = 300000, fade_capture_frames = 384 };

static void submit(tdj_engine *engine, tdj_command command) {
    static uint64_t id;
    command.id = ++id;
    command.generation = 1;
    assert(tdj_submit(engine, command));
    assert(tdj_render(engine, 0, NULL, NULL));
    tdj_message reply;
    while (tdj_read_message(engine, &reply)) {
        if (reply.command_id == command.id) {
            assert(reply.status == TDJ_OK);
            return;
        }
    }
    abort();
}

static tdj_snapshot snapshot(tdj_engine *engine) {
    tdj_snapshot state;
    assert(tdj_read_snapshot(engine, &state));
    return state;
}

static void measure(tdj_asset *asset, double speed, bool sync, bool flux, bool lock, unsigned command_frame) {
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
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .flag = TDJ_TOUCH_WITH_RATE, .value = 50000, .touch_rate = 1.5 / speed});
    tdj_snapshot before = snapshot(engine);
    assert(before.output_frame == command_frame && before.a.source_frame == 50000 && before.a.touch_was_playing);
    submit(engine, (tdj_command){.kind = TDJ_TOUCH});
    tdj_snapshot release = snapshot(engine);
    assert(release.output_frame == command_frame && release.a.state == TDJ_PLAYING && !release.a.touch_active);
    assert(tdj_render(engine, block_frames, left, right));
    tdj_snapshot after = snapshot(engine);
    assert(fabs(after.a.source_frame - release.a.source_frame - block_frames * speed) < 1e-6);
    if (!sync && !flux)
        assert(release.a.source_frame == 50000);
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

int main(int argc, char **argv) {
    float *samples = malloc(2 * source_frames * sizeof(*samples));
    assert(samples);
    if (argc == 2 && !strcmp(argv[1], "--fade")) {
        measure_fade(samples);
        free(samples);
        return 0;
    }
    assert(argc == 1);
    for (unsigned i = 0; i < source_frames; ++i)
        samples[2 * i] = samples[2 * i + 1] = (float)(0.1 * sin(2 * M_PI * 440 * i / sample_rate));
    tdj_asset *asset = tdj_asset_create(samples, source_frames, sample_rate);
    free(samples);
    assert(asset);
    const double speeds[] = {0.8, 1, 1.25};
    const unsigned frames[] = {88100, 88400, 92000};
    for (unsigned s = 0; s < sizeof(speeds) / sizeof(*speeds); ++s)
        for (unsigned f = 0; f < sizeof(frames) / sizeof(*frames); ++f)
            for (unsigned flags = 0; flags < 8; ++flags)
                measure(asset, speeds[s], flags & 1, flags & 2, flags & 4, frames[f]);
    tdj_asset_destroy(asset);
}

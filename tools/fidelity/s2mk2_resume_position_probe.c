#include "TDJTransport.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

enum { sample_rate = 44100, block_frames = 128, source_frames = 300000 };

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

int main(void) {
    float *samples = malloc(2 * source_frames * sizeof(*samples));
    assert(samples);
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

#include "TDJTransport.h"
#include "TDJKeylock.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { source_frames = 160000, maximum_block = 512 };
enum {
    fixture_cue, volume_only, crossfade_a, crossfade_b, crossfade_b_with_cue,
    crossfade_b_master_blend, crossfade_b_moving, crossfade_b_without_monitor, crossfade_b_muted_cue, both_master,
    crossfade_b_sharp, crossfade_b_bypass_a
};

static unsigned prime_mask;
static unsigned prime_count;
static double prime_frames[2];
static uint64_t command_id;

static uint64_t trace_clock(void) { return 0; }
static bool trace_cpu(uint64_t *time) {
    *time = 0;
    return false;
}
static void trace_prime(tdj_callback_metrics *context, const tdj_keylock_prime_measurement *event) {
    (void)context;
    assert(event->deck < 2);
    prime_mask |= 1u << event->deck;
    prime_count++;
    prime_frames[event->deck] = event->source_frame;
}

static void send(tdj_engine *engine, tdj_command command) {
    command.id = ++command_id;
    command.generation = command.deck + 1;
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

static int32_t decode(void *context, uint64_t first, uint32_t count, float *pcm) {
    const float *source = context;
    memcpy(pcm, source + 2 * first, 2 * count * sizeof(*pcm));
    return TDJ_STREAM_READY;
}

static tdj_asset *load(tdj_engine *engine, double rate, double speed, unsigned deck, bool streamed) {
    float *pcm = calloc(2 * source_frames, sizeof(*pcm));
    assert(pcm);
    double frequency = deck == 0 ? 440 : 880;
    for (unsigned i = 0; i < source_frames; i++)
        pcm[2 * i + deck] = (float)(0.12 * sin(2 * M_PI * frequency * i / rate));
    tdj_asset *asset;
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_config config = {.output_rate = rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = maximum_block, .reserved = TDJ_STREAM_COMPACT_POOL};
        int32_t status;
        asset = tdj_asset_open_decoder(source_frames, rate, &config, decode, free, pcm, &status);
        assert(asset);
        tdj_stream_request request = {.request_id = 1, .deck_generation = deck + 1, .count = 1,
                                      .ranges = {{.first = 24576, .end = 98304, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        assert(ticket && tdj_asset_service(asset, 64) >= 0 && tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY);
    } else {
        asset = tdj_asset_create(pcm, source_frames, rate);
        free(pcm);
        assert(asset);
    }
    send(engine, (tdj_command){.kind = TDJ_LOAD, .deck = deck, .asset = asset, .flag = 8,
                              .value = rate, .value2 = 120, .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    send(engine, (tdj_command){.kind = TDJ_FREE_RATE, .deck = deck, .value = speed});
    send(engine, (tdj_command){.kind = TDJ_PLAY, .deck = deck});
    send(engine, (tdj_command){.kind = TDJ_LOOP, .deck = deck, .flag = 1, .value = rate, .value2 = rate * 1.5});
    return asset;
}

int main(int argc, char **argv) {
    assert(argc >= 7 && argc <= 9);
    unsigned rate = (unsigned)atoi(argv[1]), block = (unsigned)atoi(argv[2]), locked = (unsigned)atoi(argv[3]);
    bool streamed = atoi(argv[4]) != 0;
    unsigned delay = (unsigned)atoi(argv[5]), audible = (unsigned)atoi(argv[6]);
    unsigned change = argc >= 8 ? (unsigned)atoi(argv[7]) : 0;
    unsigned route = argc == 9 ? (unsigned)atoi(argv[8]) : fixture_cue;
    assert(route <= crossfade_b_bypass_a);
    assert((rate == 44100 || rate == 48000) && block && block <= maximum_block && locked < 4 && delay < 4 * block);
    assert(change <= 3 && (!change || (change == 3 ? !delay : delay > block)));
    tdj_engine *engine = tdj_engine_create(rate, 1);
    assert(engine);
    const tdj_keylock_trace trace = {(tdj_callback_metrics *)engine, trace_clock, trace_cpu, trace_prime};
    tdj_engine_attach_keylock_trace(engine, &trace);
    tdj_asset *assets[2] = {load(engine, rate, 0.75, 0, streamed),
                           load(engine, rate, 1.25, 1, streamed)};
    for (unsigned deck = 0; deck < 2; deck++)
        if (!(audible & (1u << deck)))
            send(engine, (tdj_command){.kind = TDJ_MIXER, .deck = deck, .flag = TDJ_MIX_VOLUME, .value = 0});
    bool cue_a = route == fixture_cue || route == crossfade_b_with_cue ||
                 route == crossfade_b_master_blend || route == crossfade_b_without_monitor ||
                 route == crossfade_b_muted_cue;
    if (cue_a)
        send(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CUE, .value = 1});
    if (route == fixture_cue)
        send(engine, (tdj_command){.kind = TDJ_MIXER, .deck = 1, .flag = TDJ_MIX_CUE, .value = 1});
    if (route == crossfade_b_master_blend)
        send(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CUE_BLEND, .value = 1});
    if (route == crossfade_b_muted_cue)
        send(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_MONITOR, .value = 0});
    if (route == crossfade_b_sharp)
        tdj_mixer_set_sharp_crossfader(engine, true);
    if (route == crossfade_b_bypass_a)
        send(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CROSSFADE_ASSIGNMENT, .value = 0});
    if (route >= crossfade_a && route != crossfade_b_moving && route != both_master)
        send(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CROSSFADE, .value = route == crossfade_a ? 0 : 1});
    float left[maximum_block], right[maximum_block], cue_left[maximum_block], cue_right[maximum_block];
    bool render_cue = cue_a && route != crossfade_b_without_monitor;
    for (unsigned i = 0; i < 1024; i += block)
        assert(tdj_render(engine, block, left, right));
    for (unsigned deck = 0; deck < 2; deck++) {
        double position = rate + 5000 + 2500 * deck;
        send(engine, (tdj_command){.kind = TDJ_JUMP, .deck = deck, .value = position});
        send(engine, (tdj_command){.kind = TDJ_FLUX, .deck = deck, .flag = 1});
        send(engine, (tdj_command){.kind = TDJ_TOUCH, .deck = deck, .flag = TDJ_TOUCH_S2MK2_ABSOLUTE_RATE,
                                  .value = position, .scratch_encoder_position_valid = true});
    }
    for (unsigned i = 0; i < 1024; i += block)
        assert(tdj_render(engine, block, left, right));
    tdj_snapshot held;
    assert(tdj_read_snapshot(engine, &held));
    double entry[] = {held.a.scratch_flux_entry, held.b.scratch_flux_entry};
    assert(isfinite(entry[0]) && isfinite(entry[1]));
    for (unsigned deck = 0; deck < 2; deck++) {
        if (!(locked & (1u << deck)))
            send(engine, (tdj_command){.kind = TDJ_KEYLOCK, .deck = deck});
        send(engine, (tdj_command){.kind = TDJ_TOUCH, .deck = deck, .value = TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                  .value3 = entry[deck], .scratch_resume_output_frame = held.output_frame + delay});
    }

    if (route == crossfade_b_moving)
        send(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CROSSFADE, .value = 1});

    puts("callback,frame,left,right,prime_mask,prime_count,prime_a,prime_b,source_a,source_b,cue_left,cue_right");
    for (unsigned callback = 0; callback < 8; callback++) {
        if (callback == 1 && change == 1)
            send(engine, (tdj_command){.kind = TDJ_FREE_RATE, .deck = 1, .value = 1.125});
        if (callback == 1 && change == 2)
            send(engine, (tdj_command){.kind = TDJ_TOUCH, .deck = 1, .flag = TDJ_TOUCH_S2MK2_ABSOLUTE_RATE,
                                      .value = held.b.source_frame});
        if (callback == 1 && change == 3) {
            tdj_snapshot before;
            assert(tdj_read_snapshot(engine, &before));
            send(engine, (tdj_command){.kind = TDJ_TOUCH, .deck = 1, .flag = TDJ_TOUCH_S2MK2_ABSOLUTE_RATE,
                                      .value = before.b.source_frame});
            send(engine, (tdj_command){.kind = TDJ_TOUCH, .deck = 1, .value = TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                      .value3 = entry[1]});
        }
        prime_mask = prime_count = 0;
        prime_frames[0] = prime_frames[1] = -1;
        assert(tdj_render_buses(engine, block, left, right, render_cue ? cue_left : NULL,
                                render_cue ? cue_right : NULL));
        for (unsigned deck = 0; deck < 2; deck++)
            if (streamed)
                assert(tdj_asset_service(assets[deck], 64) >= 0);
        tdj_snapshot state;
        assert(tdj_read_snapshot(engine, &state));
        bool waiting = (callback + 1) * block <= delay;
        assert(state.a.touch_active == waiting && state.b.touch_active == (waiting || change == 2));
        for (unsigned frame = 0; frame < block; frame++)
            printf("%u,%u,%.9g,%.9g,%u,%u,%.10g,%.10g,%.10g,%.10g,%.9g,%.9g\n", callback, frame,
                   left[frame], right[frame], prime_mask, prime_count, prime_frames[0], prime_frames[1],
                   state.a.source_frame, state.b.source_frame, render_cue ? cue_left[frame] : 0,
                   render_cue ? cue_right[frame] : 0);
    }
    tdj_engine_destroy(engine);
    for (unsigned deck = 0; deck < 2; deck++) {
        if (streamed) {
            tdj_stream_telemetry telemetry = {0};
            tdj_asset_stream_telemetry(assets[deck], &telemetry);
            assert(!telemetry.missing_output_frames && !telemetry.source_read_misses);
        }
        tdj_asset_destroy(assets[deck]);
    }
}

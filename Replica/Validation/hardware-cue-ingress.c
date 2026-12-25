/* Standalone native ingress regression. The main thread waits while the worker
   submits the real command and renders both independent engines. */
#include "TDJTransport.h"
#include <assert.h>
#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define FRAMES 512
#define SOURCE_FRAMES 48000
typedef struct {
    tdj_engine *candidate;
    tdj_engine *control;
} Fixture;

static void clear_messages(tdj_engine *engine) {
    tdj_message m;
    while (tdj_read_message(engine, &m)) assert(m.status == TDJ_OK);
}

static void setup(tdj_engine *engine, tdj_asset *asset) {
    tdj_command load = {0};
    load.id = 1; load.kind = TDJ_LOAD; load.deck = 1; load.generation = 1;
    load.asset = asset;
    assert(tdj_submit(engine, load));
    tdj_command play = {0};
    play.id = 2; play.kind = TDJ_PLAY; play.deck = 1; play.generation = 1;
    assert(tdj_submit(engine, play));
    tdj_command blend = {0};
    blend.id = 3; blend.kind = TDJ_MIXER; blend.deck = 0; blend.flag = TDJ_MIX_CUE_BLEND;
    blend.value = 0;
    assert(tdj_submit(engine, blend));
    float l[FRAMES], r[FRAMES], cl[FRAMES], cr[FRAMES];
    assert(tdj_render_buses(engine, FRAMES, l, r, cl, cr));
    clear_messages(engine);
}

static void compare(Fixture *fixture, bool cued) {
    float l[FRAMES], r[FRAMES], cl[FRAMES], cr[FRAMES];
    float rl[FRAMES], rr[FRAMES], rcl[FRAMES], rcr[FRAMES];
    assert(tdj_render_buses(fixture->candidate, FRAMES, l, r, cl, cr));
    assert(tdj_render_buses(fixture->control, FRAMES, rl, rr, rcl, rcr));
    assert(memcmp(l, rl, sizeof l) == 0 && memcmp(r, rr, sizeof r) == 0);
    assert(memcmp(cl, rcl, sizeof cl) == 0 && memcmp(cr, rcr, sizeof cr) == 0);
    // The first buffer includes the native cue gain ramp. Verify one fully settled block too.
    assert(tdj_render_buses(fixture->candidate, FRAMES, l, r, cl, cr));
    assert(tdj_render_buses(fixture->control, FRAMES, rl, rr, rcl, rcr));
    assert(memcmp(l, rl, sizeof l) == 0 && memcmp(r, rr, sizeof r) == 0);
    assert(memcmp(cl, rcl, sizeof cl) == 0 && memcmp(cr, rcr, sizeof cr) == 0);
    float peak = 0;
    for (size_t i = FRAMES / 2; i < FRAMES; ++i) peak = fmaxf(peak, fabsf(cl[i]));
    fprintf(stderr, "settled cue %d peak %.9f\n", cued, peak);
    assert(cued ? peak > 0.01f : peak < 0.000001f);
}

static void *worker(void *context) {
    Fixture *fixture = context;
    uint64_t prior = UINT64_C(1) << 63;
    for (int index = 0; index < 8; ++index) {
        bool selected = index % 2 == 0;
        uint64_t id = tdj_submit_hardware_mixer(fixture->candidate, 1, TDJ_MIX_CUE_TOGGLE, 0);
        assert(id == prior + 1); prior = id;
        tdj_command control = {0};
        control.id = 10 + index;
        control.kind = TDJ_MIXER; control.deck = 1; control.flag = TDJ_MIX_CUE_TOGGLE;
        assert(tdj_submit(fixture->control, control));
        compare(fixture, selected);
        tdj_message ack;
        assert(tdj_read_message(fixture->candidate, &ack));
        assert(ack.command_id == id && ack.status == TDJ_OK);
        assert(!tdj_read_message(fixture->candidate, &ack));
        clear_messages(fixture->control);
    }
    assert(!tdj_submit_hardware_mixer(fixture->candidate, 1, TDJ_MIX_VOLUME, 0));
    puts("8 ordered hardware toggles and acknowledgements; 8192 stereo master frames and cue buffers exact");
    return NULL;
}

static void *concurrent_hardware(void *context) {
    tdj_engine *engine = context;
    for (int i = 0; i < 32; ++i)
        assert(tdj_submit_hardware_mixer(engine, 1, TDJ_MIX_CUE_TOGGLE, 0) != 0);
    return NULL;
}

static void verify_two_producers(tdj_engine *engine) {
    pthread_t producer;
    assert(pthread_create(&producer, NULL, concurrent_hardware, engine) == 0);
    for (uint64_t i = 100; i < 132; ++i) {
        tdj_command ordinary = {0};
        ordinary.id = i; ordinary.kind = TDJ_MIXER; ordinary.deck = 0;
        ordinary.flag = TDJ_MIX_CUE; ordinary.value = i % 2;
        assert(tdj_submit(engine, ordinary));
    }
    assert(pthread_join(producer, NULL) == 0);
    assert(tdj_render(engine, 0, NULL, NULL));
    tdj_message msg;
    uint64_t next_hardware = (UINT64_C(1) << 63) + 9;
    uint64_t next_ordinary = 100;
    unsigned count = 0;
    while (tdj_read_message(engine, &msg)) {
        assert(msg.status == TDJ_OK);
        if (msg.command_id >> 63) assert(msg.command_id == next_hardware++);
        else assert(msg.command_id == next_ordinary++);
        ++count;
    }
    assert(count == 64 && next_ordinary == 132 && next_hardware == (UINT64_C(1) << 63) + 41);
    puts("64 concurrent ordinary/hardware producer acknowledgements ordered, distinct and complete");
}

int main(void) {
    float samples[SOURCE_FRAMES * 2];
    for (size_t i = 0; i < SOURCE_FRAMES; ++i) {
        samples[i * 2] = 0.2f * sinf(2 * 3.14159265f * 220 * i / 48000);
        samples[i * 2 + 1] = 0.2f * sinf(2 * 3.14159265f * 330 * i / 48000);
    }
    tdj_asset *a = tdj_asset_create(samples, SOURCE_FRAMES, 48000);
    tdj_asset *b = tdj_asset_create(samples, SOURCE_FRAMES, 48000);
    assert(a && b);
    Fixture f = {tdj_engine_create(48000, 0.5), tdj_engine_create(48000, 0.5)};
    assert(f.candidate && f.control);
    setup(f.candidate, a); setup(f.control, b);
    pthread_t thread;
    assert(pthread_create(&thread, NULL, worker, &f) == 0);
    /* UI/main is deliberately blocked until all eight native audio events complete. */
    assert(pthread_join(thread, NULL) == 0);
    verify_two_producers(f.candidate);
    tdj_engine_destroy(f.candidate); tdj_engine_destroy(f.control);
    tdj_asset_destroy(a); tdj_asset_destroy(b);
    return 0;
}

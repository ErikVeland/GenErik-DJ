#include "TDJTransport.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>

static tdj_snapshot snapshot(tdj_engine *engine) {
    tdj_snapshot state;
    assert(tdj_read_snapshot(engine, &state));
    return state;
}

static void submit(tdj_engine *engine, tdj_command command) {
    tdj_message message;
    assert(tdj_submit(engine, command));
    assert(tdj_render(engine, 0, NULL, NULL));
    assert(tdj_read_message(engine, &message) && message.status == TDJ_OK);
}

#include <string.h>

struct edit {
    const char *name;
    int type, downbeat;
    double bpm, anchor;
};

static void check_copy(struct edit change, bool playing, int edited_deck, bool grouped) {
    static float source[128000];
    for (int i = 0; i < 64000; ++i) {
        source[2*i] = 0.2f * sinf(i * 0.019f);
        source[2*i+1] = source[2*i];
    }
    tdj_asset *asset = tdj_asset_create(source, 64000, 8000);
    tdj_engine *engine = tdj_engine_create(8000, 1);
    assert(asset && engine);
    tdj_sync_set_beat_lock(engine, true);
    int other_deck = 1 - edited_deck;
    unsigned first = edited_deck + 1;
    unsigned second = other_deck + 1;
    submit(engine, (tdj_command){.kind=TDJ_LOAD, .deck=edited_deck, .generation=first,
        .asset=asset, .flag=1, .value=20000, .value2=120});
    submit(engine, (tdj_command){.kind=TDJ_PLAY, .deck=edited_deck, .generation=first,
        .flag=TDJ_PLAY_ALIGN_ENTRY});
    submit(engine, (tdj_command){.kind=TDJ_LOAD, .deck=other_deck, .generation=second,
        .asset=asset, .flag=1, .value=playing ? 36000 : 16500, .value2=120});
    if (playing)
        submit(engine, (tdj_command){.kind=TDJ_PLAY, .deck=other_deck, .generation=second,
            .flag=TDJ_PLAY_ALIGN_ENTRY});
    float left[512], right[512];
    assert(tdj_render(engine, 500, left, right));
    tdj_snapshot before = snapshot(engine);
    tdj_deck_snapshot other = other_deck ? before.b : before.a;
    assert(other.state == (playing ? TDJ_PLAYING : TDJ_READY));
    tdj_command edit = {.kind=grouped ? TDJ_GRID_GROUP : TDJ_GRID, .deck=edited_deck,
        .generation=first, .flag=change.downbeat, .value=change.bpm, .value2=change.anchor, .value3=change.type};
    if (grouped)
        edit.grid_peer_generations[other_deck] = second;
    submit(engine, edit);
    tdj_snapshot after = snapshot(engine);
    tdj_deck_snapshot edited = edited_deck ? after.b : after.a;
    tdj_deck_snapshot copy = other_deck ? after.b : after.a;
    assert(edited.source_bpm == change.bpm && edited.grid_anchor == change.anchor && edited.grid_downbeat == change.downbeat);
    if (grouped) {
        assert(copy.source_bpm == change.bpm && copy.grid_anchor == change.anchor && copy.grid_downbeat == change.downbeat);
        assert(!playing || fabs(copy.source_rate - 120 / change.bpm) < 1e-7);
        assert(playing || copy.source_frame == other.source_frame);
    } else {
        assert(copy.source_bpm == other.source_bpm && copy.grid_anchor == other.grid_anchor
            && copy.grid_downbeat == other.grid_downbeat);
        assert(copy.source_frame == other.source_frame && copy.source_rate == other.source_rate);
    }
    assert(copy.state == other.state && after.master_bpm == 120);
    printf("%c edit, copy %s, %-9s copy grid %.0f/%.0f/%d, frame %.0f, rate %.3f, clock %.3f",
        'A' + edited_deck, playing ? "playing" : "parked ", change.name, copy.source_bpm,
        copy.grid_anchor, copy.grid_downbeat, copy.source_frame, copy.source_rate, after.master_beat);
    if (!playing) {
        submit(engine, (tdj_command){.kind=TDJ_PLAY, .deck=other_deck, .generation=second,
            .flag=TDJ_PLAY_ALIGN_ENTRY});
        tdj_snapshot play = snapshot(engine);
        tdj_deck_snapshot started = other_deck ? play.b : play.a;
        for (int i = 0; started.state == TDJ_QUEUED && i < 64000; ++i) {
            assert(tdj_render(engine, 1, left, right));
            play = snapshot(engine);
            started = other_deck ? play.b : play.a;
        }
        assert(started.state == TDJ_PLAYING);
        printf(", next Play: output %llu, source %.0f",
            (unsigned long long)started.last_start_frame, started.source_frame);
    }
    puts("");
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

int main(int argc, char **argv) {
    bool grouped = argc == 2 && !strcmp(argv[1], "--group");
    struct edit changes[] = {
        {"phase", TDJ_GRID_EDIT_PHASE, 0, 120, 800},
        {"downbeat", TDJ_GRID_EDIT_PHASE, 1, 120, 0},
        {"tempo fit", TDJ_GRID_EDIT_TEMPO, 0, 150, 0},
    };
    for (int deck = 0; deck < 2; ++deck)
        for (int playing = 0; playing < 2; ++playing)
            for (unsigned i = 0; i < sizeof(changes) / sizeof(*changes); ++i)
                check_copy(changes[i], playing, deck, grouped);
}

#include "TDJTransport.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { sample_rate = 44100, source_frames = 180000, warmup = 1024, max_block = 128 };
static const double source_positions[] = {52920, 60180};
static const double source_bpms[] = {120, 128};

static void require(bool condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "%s\n", message);
        exit(2);
    }
}

static void queue(tdj_engine *engine, tdj_command command) {
    static uint64_t next_id = 1;
    command.id = next_id++;
    command.generation = command.deck + 1;
    require(tdj_submit(engine, command), "Cannot queue the probe command.");
}

static void accept(tdj_engine *engine, unsigned expected) {
    require(tdj_render(engine, 0, NULL, NULL), "Cannot accept the probe commands.");
    for (unsigned index = 0; index < expected; index++) {
        tdj_message message;
        require(tdj_read_message(engine, &message), "Cannot read the probe acknowledgement.");
        if (message.status != TDJ_OK) {
            fprintf(stderr, "Probe command %llu returned %d.\n",
                    (unsigned long long)message.command_id, message.status);
            exit(2);
        }
    }
}

static void render(tdj_engine *engine, unsigned frames, unsigned block) {
    float left[max_block], right[max_block];
    for (unsigned offset = 0; offset < frames; offset += block) {
        unsigned count = frames - offset < block ? frames - offset : block;
        require(tdj_render(engine, count, left, right), "Cannot warm the mixer.");
    }
}

int main(int argc, char **argv) {
    const bool parked_peer = argc == 9;
    require(argc == 6 || argc == 8 || parked_peer,
            "Use live-sync TEMPO KEY_LOCK BLOCK FRAMES ACTION [DECK MUSIC_PCM | DECK --parked TICKS]");
    const double tempo = strtod(argv[1], NULL);
    const bool key_lock = strtoul(argv[2], NULL, 10) != 0;
    const unsigned block = strtoul(argv[3], NULL, 10);
    const unsigned frames = strtoul(argv[4], NULL, 10);
    const unsigned action = strtoul(argv[5], NULL, 10);
    const int selected = argc >= 8 ? (int)strtol(argv[6], NULL, 10) : -1;
    require((tempo == 96 || tempo == 150) && (block == 64 || block == max_block) && frames && action <= 2 &&
            (argc == 6 || selected == 0 || selected == 1),
            "Invalid Sync probe parameters.");

    const int peer = selected == 1 ? 0 : 1;
    const bool settle_peer = selected >= 0 && key_lock && !parked_peer;
    const double parked_beat = parked_peer ? strtod(argv[8], NULL) / 4096 : 0;
    const double parked_frame = parked_beat * (60 * sample_rate / source_bpms[peer]);
    require(!parked_peer || (strcmp(argv[7], "--parked") == 0 && action == 2 &&
                             parked_frame > 0 && parked_frame < source_frames),
            "Invalid stopped-peer Sync probe parameters.");

    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    float *pcm = malloc(2 * source_frames * sizeof(*pcm));
    require(engine && pcm, "Cannot allocate the two-deck probe.");
    tdj_asset *assets[2];
    for (int deck = 0; deck < 2; deck++) {
        if (deck == selected && !parked_peer) {
            FILE *music = fopen(argv[7], "rb");
            require(music != NULL, "Cannot open the stereo input.");
            int16_t *samples = calloc(source_frames * 2, sizeof(*samples));
            require(samples != NULL, "Cannot allocate the music buffer.");
            const size_t read = fread(samples, sizeof(*samples), source_frames * 2, music);
            require(read >= 2 * (2 * sample_rate + frames) && read % 2 == 0 && !ferror(music),
                    "Invalid stereo input.");
            fclose(music);
            for (unsigned index = 0; index < source_frames * 2; ++index)
                pcm[index] = samples[index] / 32768.0f;
            free(samples);
        } else {
            for (unsigned frame = 0; frame < source_frames; frame++) {
                pcm[frame * 2] = frame / 1048576.0f;
                pcm[frame * 2 + 1] = deck == 0 ? 0.0625f : 0.125f;
            }
        }
        assets[deck] = tdj_asset_create(pcm, source_frames, sample_rate);
        require(assets[deck] != NULL, "Cannot create the tagged source.");
        queue(engine, (tdj_command){.kind = TDJ_LOAD, .deck = deck, .asset = assets[deck],
                                   .flag = key_lock ? 8 : 0, .value2 = source_bpms[deck]});
    }
    free(pcm);
    queue(engine, (tdj_command){.kind = TDJ_TEMPO, .value = tempo});
    queue(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CROSSFADE, .value = selected == 1 ? 1 : 0});
    queue(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CUE_BLEND, .value = 0});
    queue(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_MONITOR, .value = 1});
    queue(engine, (tdj_command){.kind = TDJ_MIXER, .deck = peer, .flag = TDJ_MIX_CUE, .value = 1});
    if (parked_peer) {
        tdj_sync_set_beat_lock(engine, false);
        queue(engine, (tdj_command){.kind = TDJ_PLAY, .deck = selected});
    } else {
        queue(engine, (tdj_command){.kind = TDJ_PLAY});
        queue(engine, (tdj_command){.kind = TDJ_PLAY, .deck = 1});
    }
    accept(engine, parked_peer ? 8 : 9);
    const unsigned event = (unsigned)(4 * 60 * sample_rate / tempo);
    render(engine, event - warmup, block);
    for (int deck = 0; deck < 2; deck++) {
        const double travel = settle_peer && deck == peer ? warmup * tempo / source_bpms[deck] : warmup;
        queue(engine, (tdj_command){.kind = TDJ_JUMP, .deck = deck,
                                   .value = parked_peer && deck == peer ? parked_frame : source_positions[deck] - travel});
    }
    if (settle_peer)
        queue(engine, (tdj_command){.kind = TDJ_SYNC, .deck = peer, .flag = 1});
    accept(engine, settle_peer ? 3 : 2);
    render(engine, warmup, block);
    tdj_snapshot before, after;
    const double a_start = parked_peer && peer == 0 ? parked_frame : source_positions[0];
    const double b_start = parked_peer && peer == 1 ? parked_frame : source_positions[1];
    require(tdj_read_snapshot(engine, &before) && before.output_frame == event &&
            fabs(before.master_beat - 4) < 1e-8 &&
            fabs(before.a.source_frame - a_start) < 1e-6 && fabs(before.b.source_frame - b_start) < 1e-6,
            "The starting positions do not match the archive fixture.");
    if (selected >= 0 && !settle_peer) {
        queue(engine, (tdj_command){.kind = TDJ_SYNC, .deck = peer, .flag = 1});
        accept(engine, 1);
    }
    if (action) {
        for (int deck = 0; deck < 2; deck++) {
            if (selected >= 0 && deck != selected)
                continue;
            queue(engine, (tdj_command){.kind = action == 1 ? TDJ_SYNC : TDJ_SYNC_RESTORE, .deck = deck, .flag = 1});
        }
        accept(engine, selected >= 0 ? 1 : 2);
    }
    require(tdj_read_snapshot(engine, &after), "Cannot read the accepted Sync commands.");
    if (parked_peer) {
        const tdj_deck_snapshot target = selected == 0 ? after.a : after.b;
        const tdj_deck_snapshot parked = peer == 0 ? after.a : after.b;
        require(target.synced && parked.source_frame == parked_frame && parked.state != TDJ_PLAYING,
                "Sync moved the parked deck or failed to enable Sync.");
        tdj_sync_set_beat_lock(engine, true);
        queue(engine, (tdj_command){.kind = TDJ_PLAY, .deck = peer});
        accept(engine, 1);
        tdj_snapshot playing;
        require(tdj_read_snapshot(engine, &playing), "Cannot read the follower's accepted Play command.");
        const tdj_deck_snapshot follower = peer == 0 ? playing.a : playing.b;
        printf("%.12f %.12f %.12f %.12f %d %.12f %.12f\n",
               after.master_bpm, after.master_beat, target.source_frame, target.source_rate,
               follower.state, follower.source_frame * 4096 / (60 * sample_rate / source_bpms[peer]),
               follower.target_beat * 4096);
        tdj_engine_destroy(engine);
        for (int deck = 0; deck < 2; deck++) tdj_asset_destroy(assets[deck]);
        return 0;
    }
    printf("%.12f %.12f %.12f %.12f\n", after.a.source_frame, after.b.source_frame,
           after.a.source_rate, after.b.source_rate);

    float left[max_block], right[max_block], cue_left[max_block], cue_right[max_block];
    for (unsigned offset = 0; offset < frames; offset += block) {
        const unsigned count = frames - offset < block ? frames - offset : block;
        require(tdj_render_buses(engine, count, left, right, cue_left, cue_right), "Cannot render both buses.");
        for (unsigned index = 0; index < count; index++)
            printf("%.9g %.9g %.9g %.9g\n", left[index], right[index], cue_left[index], cue_right[index]);
    }
    tdj_engine_destroy(engine);
    for (int deck = 0; deck < 2; deck++)
        tdj_asset_destroy(assets[deck]);
}

#include "TDJTransport.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>

enum { sample_rate = 44100, source_frames = 88200, max_block = 128 };
static const double ticks_per_beat = 4096;
static const double frames_per_beat = 22050;

static void require(bool condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "%s\n", message);
        exit(2);
    }
}

static void submit(tdj_engine *engine, tdj_command command) {
    static uint64_t next_id = 1;
    command.id = next_id++;
    command.generation = command.deck + 1;
    require(tdj_submit(engine, command) && tdj_render(engine, 0, NULL, NULL), "Cannot submit the probe command.");
    tdj_message ack;
    require(tdj_read_message(engine, &ack) && ack.command_id == command.id && ack.status == TDJ_OK,
            "The probe command did not succeed.");
}

static double expand(double length, double minimum) {
    while (length < minimum)
        length *= 2;
    return length;
}

static tdj_stutter_sequence make_sequence(unsigned divisor, unsigned columns, unsigned ticks, double speed) {
    const double frames_per_tick = frames_per_beat / ticks_per_beat;
    const double length = (double)ticks / divisor;
    const double cadence = expand(length, 650 * speed / frames_per_tick);
    const double period = expand(floor(length * columns), 650 * speed * columns / frames_per_tick);
    tdj_stutter_sequence sequence = {.count = columns};
    for (unsigned index = 0; index < columns; ++index) {
        const double begin_tick = floor(index * cadence);
        const double end_tick = index + 1 == columns ? period : floor((index + 1) * cadence);
        const double source = (2 * ticks_per_beat + (index + 1) * ticks) * frames_per_tick;
        sequence.slices[index] = (tdj_stutter_slice){source, source + (end_tick - begin_tick) * frames_per_tick};
    }
    return sequence;
}

static void hold(tdj_engine *engine, unsigned deck, tdj_stutter_sequence sequence) {
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .deck = deck, .flag = TDJ_TOUCH_WITH_RATE, .stutter = sequence,
                                 .value = sequence.slices[0].start, .value2 = sequence.slices[sequence.count - 1].end,
                                 .touch_rate = 1});
}

int main(int argc, char **argv) {
    require(argc == 6 || argc == 9 || argc == 11,
            "Use stutter-render DIVISOR COLUMNS TICKS BLOCK OUTPUT_FRAMES "
            "[SPEED PEER_COLUMNS LEAD_POLARITY [EDIT_FRAME NEW_SPEED]]");
    const unsigned divisor = strtoul(argv[1], NULL, 10);
    const unsigned columns = strtoul(argv[2], NULL, 10);
    const unsigned ticks = strtoul(argv[3], NULL, 10);
    const unsigned block = strtoul(argv[4], NULL, 10);
    const unsigned frames = strtoul(argv[5], NULL, 10);
    const bool dual = argc >= 9;
    const double speed = dual ? strtod(argv[6], NULL) : 1;
    const unsigned peer_columns = dual ? strtoul(argv[7], NULL, 10) : 0;
    const float lead_polarity = dual ? strtof(argv[8], NULL) : 1;
    const unsigned edit_frame = argc == 11 ? strtoul(argv[9], NULL, 10) : frames;
    const double new_speed = argc == 11 ? strtod(argv[10], NULL) : speed;
    require((divisor == 2 || divisor == 3) && columns >= 2 && columns <= TDJ_STUTTER_MAX_SLICES &&
            ticks && block && block <= max_block && frames && edit_frame <= frames && new_speed > 0 && (!dual ||
            ((speed == 0.75 || speed == 1 || speed == 1.25) && fabsf(lead_polarity) == 1 && (!peer_columns ||
              (peer_columns >= 2 && peer_columns <= TDJ_STUTTER_MAX_SLICES)))),
            "Invalid Stutter geometry.");
    float *samples = malloc(2 * source_frames * sizeof(*samples));
    require(samples != NULL, "Cannot allocate the tagged source.");
    for (unsigned frame = 0; frame < source_frames; ++frame) {
        samples[2 * frame] = lead_polarity * frame / 1048576.0f;
        samples[2 * frame + 1] = lead_polarity * 0.0625f;
    }
    tdj_asset *source = tdj_asset_create(samples, source_frames, sample_rate);
    for (unsigned frame = 0; frame < source_frames; ++frame) {
        samples[2 * frame] = dual ? frame / 524288.0f : 0;
        samples[2 * frame + 1] = 0.125f;
    }
    tdj_asset *peer = tdj_asset_create(samples, source_frames, sample_rate);
    free(samples);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    require(source && peer && engine, "Cannot create the two-deck transport.");
    if (dual)
        submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = 120 * speed});
    tdj_sync_set_beat_lock(engine, false);
    const int load_flags = dual ? 9 : 0;
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = source, .flag = load_flags, .value = 22050, .value2 = 120});
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .deck = 1, .asset = peer, .flag = load_flags, .value2 = 120});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CROSSFADE, .value = 0});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CUE_BLEND, .value = 0});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_MONITOR, .value = 1});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .deck = 1, .flag = TDJ_MIX_CUE, .value = 1});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    submit(engine, (tdj_command){.kind = TDJ_PLAY, .deck = 1});
    float left[max_block], right[max_block], cue_left[max_block], cue_right[max_block];
    for (unsigned index = 0; index < 8; ++index)
        require(tdj_render_buses(engine, block, left, right, cue_left, cue_right), "Cannot warm the mixer.");
    hold(engine, 0, make_sequence(divisor, columns, ticks, speed));
    if (peer_columns)
        hold(engine, 1, make_sequence(divisor, peer_columns, ticks, speed));
    for (unsigned offset = 0; offset < frames;) {
        if (offset == edit_frame)
            submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = 120 * new_speed});
        const double expected_speed = offset < edit_frame ? speed : new_speed;
        const unsigned limit = offset < edit_frame ? edit_frame : frames;
        const unsigned count = limit - offset < block ? limit - offset : block;
        require(tdj_render_buses(engine, count, left, right, cue_left, cue_right), "Cannot render both buses.");
        if (dual && peer_columns) {
            tdj_snapshot state;
            require(tdj_read_snapshot(engine, &state) && state.a.source_rate == expected_speed &&
                    state.b.source_rate == expected_speed && state.a.touch_active &&
                    state.b.touch_active, "The two decks lost the shared Stutter clock.");
            fprintf(stderr, "%u %.12f %.12f\n", offset + count,
                    state.a.source_frame, state.b.source_frame);
        }
        for (unsigned index = 0; index < count; ++index) {
            const float sample[] = {left[index], right[index], cue_left[index], cue_right[index]};
            require(fwrite(sample, sizeof(float), 4, stdout) == 4, "Cannot save rendered audio.");
        }
        offset += count;
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(source);
    tdj_asset_destroy(peer);
}

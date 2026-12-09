#include "TDJTransport.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

enum { sample_rate = 44100, max_block = 512 };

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
    require(tdj_submit(engine, command), "Cannot queue the probe command.");
    require(tdj_render(engine, 0, NULL, NULL), "Cannot process the probe command.");
    tdj_message ack;
    require(tdj_read_message(engine, &ack) && ack.command_id == command.id && ack.status == TDJ_OK,
            "The probe command did not succeed.");
}

int main(int argc, char **argv) {
    require(argc == 10, "Usage: keylock-toggle PCM source-frames start speed enable toggle block output-frames loop");
    const unsigned frames = strtoul(argv[2], NULL, 10);
    const double start = strtod(argv[3], NULL);
    const double speed = strtod(argv[4], NULL);
    const bool enable = atoi(argv[5]);
    const bool toggle = atoi(argv[6]);
    const unsigned block = strtoul(argv[7], NULL, 10);
    const unsigned output = strtoul(argv[8], NULL, 10);
    const bool loop = atoi(argv[9]);
    require(frames && block && block <= max_block && output % block == 0 && output >= block * 6,
            "Invalid probe frame counts.");
    FILE *file = fopen(argv[1], "rb");
    require(file != NULL, "Cannot open the input PCM.");
    int16_t *pcm = malloc(frames * 2 * sizeof(*pcm));
    float *samples = malloc(frames * 2 * sizeof(*samples));
    require(pcm && samples, "Cannot allocate the input buffers.");
    require(fread(pcm, sizeof(*pcm), frames * 2, file) == frames * 2, "Input PCM is incomplete.");
    fclose(file);
    for (unsigned index = 0; index < frames * 2; ++index)
        samples[index] = pcm[index] / 32768.0f;
    free(pcm);
    tdj_asset *source = tdj_asset_create(samples, frames, sample_rate);
    for (unsigned index = 0; index < frames; ++index) {
        samples[2 * index] = 0;
        samples[2 * index + 1] = 0.0625f;
    }
    tdj_asset *peer = tdj_asset_create(samples, frames, sample_rate);
    free(samples);
    tdj_engine *engine = tdj_engine_create(sample_rate, 1);
    require(source && peer && engine, "Cannot create the two-deck transport.");
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = source, .value = start, .value2 = 120,
                                 .load_loop_start = loop ? sample_rate : 0, .load_loop_end = loop ? sample_rate * 1.5 : 0});
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .deck = 1, .asset = peer, .value2 = 120});
    submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = speed});
    submit(engine, (tdj_command){.kind = TDJ_KEYLOCK, .flag = !enable});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CROSSFADE, .value = 0});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CUE_BLEND, .value = 0});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_MONITOR, .value = 1});
    submit(engine, (tdj_command){.kind = TDJ_MIXER, .deck = 1, .flag = TDJ_MIX_CUE, .value = 1});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    submit(engine, (tdj_command){.kind = TDJ_PLAY, .deck = 1});
    float left[max_block], right[max_block], cue_left[max_block], cue_right[max_block];
    for (unsigned offset = 0; offset < output; offset += block) {
        if (offset == block * 6) {
            tdj_snapshot snapshot;
            require(tdj_read_snapshot(engine, &snapshot) && snapshot.a.state == TDJ_PLAYING,
                    "The toggle source is not playing.");
            fprintf(stderr, "%.9f\n", snapshot.a.source_frame);
            if (toggle)
                submit(engine, (tdj_command){.kind = TDJ_KEYLOCK, .flag = enable});
        }
        require(tdj_render_buses(engine, block, left, right, cue_left, cue_right), "Cannot render both buses.");
        for (unsigned index = 0; index < block; ++index) {
            const float sample[] = {left[index], right[index], cue_left[index], cue_right[index]};
            require(fwrite(sample, sizeof(float), 4, stdout) == 4, "Cannot save rendered PCM.");
        }
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(source);
    tdj_asset_destroy(peer);
}

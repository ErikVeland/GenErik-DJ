#include "TDJTransport.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { buffer_frames = 128 };

static void require(bool condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "%s\n", message);
        exit(1);
    }
}

static void submit(tdj_engine *engine, tdj_command command) {
    static uint64_t next_id = 1;
    command.id = next_id++;
    command.generation = 1;
    require(tdj_submit(engine, command), "Command queue rejected the input.");
    require(tdj_render(engine, 0, NULL, NULL), "Command render failed.");
    tdj_message message;
    while (tdj_read_message(engine, &message)) {
        if (message.command_id == command.id) {
            require(message.status == TDJ_OK, "Command did not succeed.");
            return;
        }
    }
    require(false, "Command acknowledgement is missing.");
}

static void render(tdj_engine *engine, unsigned length, unsigned block, bool capture) {
    while (length) {
        float left[buffer_frames], right[buffer_frames];
        unsigned count = length < block ? length : block;
        require(tdj_render(engine, count, left, right), "Audio render failed.");
        if (capture) {
            for (unsigned frame = 0; frame < count; ++frame) {
                float stereo[] = {left[frame], right[frame]};
                require(fwrite(stereo, sizeof(float), 2, stdout) == 2, "Cannot write the stereo capture.");
            }
        }
        length -= count;
    }
}

static int32_t decode(void *context, uint64_t first, uint32_t count, float *stereo) {
    const float *input = context;
    memcpy(stereo, input + 2 * first, 2 * count * sizeof(*stereo));
    return TDJ_STREAM_READY;
}

int main(int argc, char **argv) {
    require(argc == 7, "Pass sample rate, playback ratio, warm frames, block size, jump and stream flags.");
    unsigned rate = (unsigned)strtoul(argv[1], NULL, 10);
    double ratio = atof(argv[2]);
    unsigned warm = (unsigned)strtoul(argv[3], NULL, 10);
    unsigned block = (unsigned)strtoul(argv[4], NULL, 10);
    bool jump = atoi(argv[5]);
    bool streamed = atoi(argv[6]);
    require(rate >= 44100 && rate <= 96000 && warm > 0 && warm < rate && block > 0 && block <= buffer_frames,
            "Fixture dimensions are out of range.");
    unsigned frames = rate * 7;
    float *input = calloc(2 * frames, sizeof(*input));
    require(input != NULL, "Cannot allocate the input fixture.");
    for (unsigned frame = 0; frame < rate * 3; ++frame) {
        double time = frame / (double)rate;
        double amplitude = 0.7 + 0.3 * sin(2 * M_PI * 7 * time);
        input[2 * frame] = (float)(amplitude * (0.09 * sin(2 * M_PI * 440 * time) + 0.05 * sin(2 * M_PI * 907 * time)));
        input[2 * frame + 1] = (float)(amplitude * (0.08 * cos(2 * M_PI * 503 * time) + 0.04 * sin(2 * M_PI * 1129 * time)));
    }
    tdj_asset *asset;
    uint64_t ticket = 0;
    if (streamed) {
        tdj_stream_config config = {.output_rate = rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = buffer_frames, .reserved = TDJ_STREAM_COMPACT_POOL};
        int32_t status;
        asset = tdj_asset_open_decoder(frames, rate, &config, decode, free, input, &status);
        require(asset != NULL, "Cannot open the streamed fixture.");
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 2,
                                      .ranges = {{.first = rate / 2, .end = rate * 3, .priority = 1},
                                                 {.first = rate * 4, .end = rate * 6, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        require(ticket && tdj_asset_service(asset, 64) >= 0 &&
                tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY, "Cannot prepare the streamed fixture.");
    } else {
        asset = tdj_asset_create(input, frames, rate);
        free(input);
    }
    tdj_engine *engine = tdj_engine_create(rate, 1);
    require(asset && engine, "Cannot create the transport fixture.");
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .flag = 8, .value = rate, .value2 = 120,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    if (ratio != 1)
        submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = ratio});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    render(engine, warm, block, false);
    if (jump)
        submit(engine, (tdj_command){.kind = TDJ_JUMP, .flag = TDJ_JUMP_HOTCUE, .value = rate * 5});
    render(engine, (unsigned)round(384.0 * rate / 44100), block, true);
    if (streamed) {
        tdj_stream_telemetry telemetry = {0};
        tdj_asset_stream_telemetry(asset, &telemetry);
        require(!telemetry.missing_output_frames, "The prepared stream ran out of audio.");
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
}

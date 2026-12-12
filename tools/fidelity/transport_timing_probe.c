#include "TDJTransport.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { rate = 44100, frames = 220500, block = 128, music_postroll = 4096 };
enum { preview, playing_hotcue, stop, prepared_loop_preview, prepared_loop_preview_flux,
       promoted_loop_preview, promoted_loop_preview_flux };
static bool constant_source;
static bool capture_peer_cue;
static int16_t *music_samples;
static unsigned callback_frames = block;
static const float peer_level = 0.0625f;

static float tag(uint64_t frame) {
    return 0.125f + (float)frame / 1048576;
}

static int32_t decode(void *context, uint64_t first, uint32_t count, float *stereo) {
    (void)context;
    for (uint32_t frame = 0; frame < count; ++frame) {
        if (music_samples) {
            stereo[2 * frame] = music_samples[2 * (first + frame)] / 32768.0f;
            stereo[2 * frame + 1] = music_samples[2 * (first + frame) + 1] / 32768.0f;
        } else {
            stereo[2 * frame] = constant_source ? 0.125f : tag(first + frame);
            stereo[2 * frame + 1] = 0;
        }
    }
    return TDJ_STREAM_READY;
}

static void release_decoder(void *context) {
    (void)context;
}

static int32_t decode_prepared_pcm(void *context, uint64_t first, uint32_t count, float *stereo) {
    const float *pcm = context;
    memcpy(stereo, pcm + 2 * first, 2 * count * sizeof(*stereo));
    return TDJ_STREAM_READY;
}

static void require(bool condition, const char *operation) {
    if (!condition) {
        fprintf(stderr, "%s\n", operation);
        exit(2);
    }
}

static uint64_t publish_saved_loop_pcm(tdj_engine *engine, double speed, double start, double end) {
    const char *path = getenv("GENERIK_FIDELITY_PUBLISHED_LOOP_PCM32");
    if (!path || !*path)
        return 0;
    FILE *file = fopen(path, "rb");
    require(file && !fseek(file, 0, SEEK_END), "Cannot open the prepared loop cache.");
    long bytes = ftell(file);
    require(bytes > 0 && bytes % (2 * sizeof(int32_t)) == 0 && !fseek(file, 0, SEEK_SET),
            "Invalid prepared loop cache size.");
    size_t samples = (size_t)bytes / sizeof(int32_t);
    require(samples / 2 <= TDJ_SAVED_LOOP_CACHE_MAX_FRAMES, "Prepared loop cache is too large.");
    const char *limit = end == 0 ? getenv("GENERIK_FIDELITY_SHORT_FREEZE_CACHE") : NULL;
    if (limit) {
        unsigned long frames = strtoul(limit, NULL, 10);
        require(frames >= 2 && frames <= samples / 2, "Invalid short Freeze cache size.");
        samples = 2 * frames;
    }
    float *pcm = malloc(samples * sizeof(*pcm));
    require(pcm != NULL, "Cannot allocate prepared loop PCM.");
    for (size_t i = 0; i < samples; ++i) {
        int32_t value;
        require(fread(&value, sizeof(value), 1, file) == 1, "Cannot read prepared loop PCM.");
        pcm[i] = value / 16777216.0f;
    }
    fclose(file);
    const char *origin = getenv("GENERIK_FIDELITY_CACHE_FIRST");
    require(origin != NULL, "The prepared loop cache has no origin.");
    tdj_saved_loop_cache_request request = {.ticket = 1, .generation = 1, .first_frame = strtoull(origin, NULL, 10),
                                           .speed = speed, .loop_start = start, .loop_end = end};
    unsigned slot = end == 0 ? TDJ_FREEZE_PAD_CACHE_COUNT : 0;
    tdj_saved_loop_cache_expect_at(engine, 0, slot, request.ticket);
    bool published = tdj_publish_saved_loop_cache_at(engine, 0, slot, request, pcm, (uint32_t)(samples / 2));
    free(pcm);
    require(published, "The renderer did not accept prepared loop PCM.");
    return request.ticket;
}

static void submit(tdj_engine *engine, tdj_command command) {
    static uint64_t next_id = 1;
    command.id = next_id++;
    command.generation = command.deck + 1;
    require(tdj_submit(engine, command), "Command queue rejected the input.");
    tdj_render(engine, 0, NULL, NULL);
    tdj_message message;
    bool acknowledged = false;
    while (tdj_read_message(engine, &message)) {
        if (message.command_id == command.id) {
            if (message.status != TDJ_OK)
                fprintf(stderr, "Command %d on deck %d returned %d.\n", command.kind, command.deck, message.status);
            require(message.status == TDJ_OK, "Command failed.");
            acknowledged = true;
        }
    }
    require(acknowledged, "Command acknowledgement is missing.");
}

static void render(tdj_engine *engine, unsigned count, bool capture) {
    while (count) {
        float left[block], right[block];
        unsigned length = count < callback_frames ? count : callback_frames;
        float cue_left[block], cue_right[block];
        if (capture_peer_cue)
            require(tdj_render_buses(engine, length, left, right, cue_left, cue_right), "Cannot render the cue bus.");
        else
            tdj_render(engine, length, left, right);
        if (capture) {
            for (unsigned frame = 0; frame < length; ++frame) {
                float channels[] = {left[frame], capture_peer_cue ? cue_right[frame] : right[frame], 0};
                size_t width = 2;
                if (music_samples) {
                    // Keep the peer audible for Sync and remove its known signal from the capture.
                    channels[1] = right[frame] - peer_level;
                    channels[2] = cue_right[frame];
                    width = 3;
                }
                require(fwrite(channels, sizeof(float), width, stdout) == width, "Cannot write captured PCM.");
            }
        }
        count -= length;
    }
}

static int sustained_return(unsigned count) {
    const unsigned release_frame = 176400;
    const unsigned source_frames = release_frame + count + 1024;
    float *input = calloc(2 * source_frames, sizeof(*input));
    require(input != NULL, "Cannot allocate the sustained signal.");
    tdj_engine *engine = tdj_engine_create(rate, 1);
    require(engine != NULL, "Cannot create the sustained transport.");
    tdj_asset *sources[2];
    for (int deck = 0; deck < 2; ++deck) {
        for (unsigned frame = 0; frame < source_frames; ++frame) {
            input[2 * frame + deck] = 0.125f + (float)frame / 16777216;
            input[2 * frame + 1 - deck] = 0;
        }
        sources[deck] = tdj_asset_create(input, source_frames, rate);
        require(sources[deck] != NULL, "Cannot create the tagged source.");
        submit(engine, (tdj_command){.kind = TDJ_LOAD, .deck = deck, .asset = sources[deck],
                                     .flag = 8, .value = release_frame + block, .value2 = 120});
        submit(engine, (tdj_command){.kind = TDJ_PLAY, .deck = deck});
        submit(engine, (tdj_command){.kind = TDJ_RATE, .deck = deck, .value = -1});
    }
    free(input);
    render(engine, block, false);
    tdj_snapshot before;
    require(tdj_read_snapshot(engine, &before), "Cannot read the release position.");
    require(before.a.source_frame == release_frame && before.b.source_frame == release_frame,
            "The scratch legs did not reach the common release frame.");
    for (int deck = 0; deck < 2; ++deck)
        submit(engine, (tdj_command){.kind = TDJ_RATE, .deck = deck, .value = 1});
    render(engine, count, true);

    tdj_snapshot after;
    require(tdj_read_snapshot(engine, &after), "Cannot read the sustained endpoint.");
    require(after.a.source_frame == release_frame + count && after.b.source_frame == release_frame + count,
            "A deck lost its source clock after the scratch return.");
    tdj_engine_destroy(engine);
    for (int deck = 0; deck < 2; ++deck)
        tdj_asset_destroy(sources[deck]);
    return 0;
}

static int terminal_stripe_flux(unsigned count, bool wraps_during_fade, bool hold) {
    const unsigned file_frames = 300000;
    const unsigned pre_tap = 128;
    const char *tempo_setting = getenv("GENERIK_FIDELITY_TERMINAL_TEMPO");
    const char *music_path = getenv("GENERIK_FIDELITY_TERMINAL_MUSIC");
    bool streamed = getenv("GENERIK_FIDELITY_TERMINAL_STREAM") != NULL;
    double tempo = tempo_setting ? atof(tempo_setting) : 120;
    double frames_per_beat = 60 * rate / tempo;
    double source_tempo = music_path ? 120 : tempo;
    double source_beat_frames = 60 * rate / source_tempo;
    require(tempo > 0 && floor(frames_per_beat) == frames_per_beat &&
            (!wraps_during_fade || tempo == 120), "Unsupported terminal Flux fixture tempo.");
    double start_beat = 1 + 4 * floor((file_frames / source_beat_frames - 1) / 4);
    unsigned warmup = (unsigned)(4 * frames_per_beat);
    float *input = malloc(2 * file_frames * sizeof(*input));
    require(input != NULL, "Cannot allocate the Flux fixture.");
    if (music_path) {
        FILE *file = fopen(music_path, "rb");
        int16_t *samples = calloc(2 * file_frames, sizeof(*samples));
        require(file && samples, "Cannot open the stereo Flux fixture.");
        size_t count = fread(samples, sizeof(*samples), 2 * file_frames, file);
        require(count >= 2 * 88200 && count % 2 == 0 && !ferror(file), "Invalid stereo Flux fixture.");
        fclose(file);
        for (unsigned frame = 0; frame < 2 * file_frames; ++frame)
            input[frame] = samples[frame] / 32768.0f;
        free(samples);
    } else {
        for (unsigned frame = 0; frame < 2 * file_frames; ++frame)
            input[frame] = 0.125f;
    }
    uint64_t ticket = 0;
    tdj_asset *asset;
    if (streamed) {
        tdj_stream_config config = {.output_rate = rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = block, .reserved = TDJ_STREAM_COMPACT_POOL};
        int32_t status = TDJ_STREAM_INVALID;
        asset = tdj_asset_open_decoder(file_frames, rate, &config, decode_prepared_pcm, release_decoder, input, &status);
        require(asset != NULL, "Cannot open the streamed Flux fixture.");
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 0, .end = file_frames, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        require(ticket && tdj_asset_service(asset, 128) >= 0 &&
                tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY, "The Flux source did not become ready.");
    } else {
        asset = tdj_asset_create(input, file_frames, rate);
    }
    tdj_engine *engine = tdj_engine_create(rate, 1);
    require(asset && engine, "Cannot create the Flux fixture.");
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .flag = 1 | TDJ_LOAD_FLUX | (music_path ? 8 : 0),
                                 .value = start_beat * source_beat_frames, .value2 = source_tempo,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = tempo});
    submit(engine, (tdj_command){.kind = TDJ_PLAY});
    submit(engine, (tdj_command){.kind = TDJ_LOOP, .flag = 1, .value = source_beat_frames,
                                 .value2 = 2 * source_beat_frames + (wraps_during_fade ? 100 : 0)});
    render(engine, warmup - pre_tap, false);
    render(engine, pre_tap, true);
    tdj_snapshot before;
    require(tdj_read_snapshot(engine, &before), "Cannot read the Flux fixture.");
    require(before.a.loop_enabled && before.a.synced && before.a.flux_enabled && before.a.keylock == (music_path != NULL) &&
            fabs(before.a.source_rate - tempo / source_tempo) < 1e-6 &&
            before.a.continuing_frame > file_frames && fabs(before.master_beat - (start_beat + 4)) < 1e-6,
            "The Flux continuation did not pass the end at the intended bar phase.");
    if (wraps_during_fade)
        require(before.a.loop_end - before.a.source_frame == 400, "The loop seam missed the release fade.");
    if (!hold)
        submit(engine, (tdj_command){.kind = TDJ_JUMP, .flag = TDJ_JUMP_STRIPE_PREVIEW,
                                     .value = 4 * source_beat_frames, .value2 = 4});
    render(engine, count, true);
    tdj_snapshot after;
    require(tdj_read_snapshot(engine, &after) && after.a.state == (hold ? TDJ_PLAYING : TDJ_ENDED) &&
            !after.a.jump_pending && after.a.loop_enabled == hold,
            "The terminal Flux fixture did not end.");
    if (streamed) {
        tdj_stream_telemetry telemetry;
        tdj_asset_stream_telemetry(asset, &telemetry);
        require(telemetry.missing_output_frames == 0, "The Flux fixture missed a streamed read.");
    }
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
    free(input);
    return 0;
}

static void capture_freeze_drag(tdj_engine *engine, unsigned count, unsigned callback, bool capture) {
    while (count) {
        unsigned length = count < callback ? count : callback;
        float left[256], right[256];
        require(tdj_render(engine, length, left, right), "Cannot render the Freeze pad.");
        if (capture) {
            for (unsigned frame = 0; frame < length; ++frame) {
                float stereo[] = {left[frame], right[frame]};
                require(fwrite(stereo, sizeof(float), 2, stdout) == 2, "Cannot write the Freeze pad PCM.");
            }
        }
        count -= length;
    }
}

static bool read_freeze_pcm(void *context, uint64_t first, uint32_t count, float *stereo) {
    return decode_prepared_pcm(context, first, count, stereo) == TDJ_STREAM_READY;
}

static int freeze_pad_drag(const char *path, unsigned callback, unsigned duration, bool streamed, double speed,
                           bool key_lock, bool prepare_lift) {
    enum { file_frames = 300000, cue = 132300 };
    require(callback && callback <= 256 && 256 % callback == 0 && duration % (2 * callback) == 0,
            "Invalid Freeze drag fixture timing.");
    require(speed >= 0.5 && speed <= 1.5, "Invalid Freeze drag fixture rate.");
    FILE *file = fopen(path, "rb");
    int16_t *samples = malloc(2 * file_frames * sizeof(*samples));
    float *input = malloc(2 * file_frames * sizeof(*input));
    require(file && samples && input && fread(samples, sizeof(*samples), 2 * file_frames, file) == 2 * file_frames,
            "Cannot read the Freeze drag input.");
    fclose(file);
    for (unsigned i = 0; i < 2 * file_frames; ++i)
        input[i] = samples[i] / 32768.0f;
    free(samples);

    uint64_t ticket = 0;
    tdj_asset *asset;
    if (streamed) {
        tdj_stream_config config = {.output_rate = rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = 256, .reserved = TDJ_STREAM_COMPACT_POOL};
        int32_t status = TDJ_STREAM_INVALID;
        asset = tdj_asset_open_decoder(file_frames, rate, &config, decode_prepared_pcm, release_decoder, input, &status);
        require(asset != NULL, "Cannot open the streamed Freeze drag input.");
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 0, .end = file_frames, .priority = 1}}};
        ticket = tdj_asset_request_prepare(asset, &request);
        require(ticket && tdj_asset_service(asset, 128) >= 0 &&
                tdj_asset_prepare_status(asset, ticket) == TDJ_STREAM_READY, "The Freeze drag input stayed cold.");
    } else {
        asset = tdj_asset_create(input, file_frames, rate);
    }
    tdj_engine *engine = tdj_engine_create(rate, 1);
    require(asset && engine, "Cannot create the Freeze drag fixture.");
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = asset, .value = cue, .value2 = 120,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(asset, ticket);
    // Align the already admitted pad to the archive at the comparison origin.
    double aligned_pad = tdj_prepared_hotcue_preroll(cue, rate, speed, key_lock)
        + 255 * (key_lock ? (float)speed : speed);
    submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = speed});
    if (key_lock)
        submit(engine, (tdj_command){.kind = TDJ_KEYLOCK, .flag = 1});
    uint64_t cache_ticket = key_lock ? publish_saved_loop_pcm(engine, speed, aligned_pad, 0) : 0;
    submit(engine, (tdj_command){.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW, .value = aligned_pad});
    capture_freeze_drag(engine, 256, callback, false);
    capture_freeze_drag(engine, 256, callback, true);
    tdj_snapshot pad, scratch, lift, scheduled;
    require(tdj_read_snapshot(engine, &pad) && pad.a.touch_active, "The saved-loop pad did not start.");
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG});
    require(tdj_read_snapshot(engine, &scratch), "Cannot read the scratch entry.");
    capture_freeze_drag(engine, duration, callback, true);
    require(tdj_read_snapshot(engine, &lift), "Cannot read the lift position.");
    submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_RESTART_PAD_PREVIEW});
    require(tdj_read_snapshot(engine, &scheduled) && scheduled.a.jump_pending, "The replacement was not scheduled.");
    if (cache_ticket && !getenv("GENERIK_FIDELITY_SHORT_FREEZE_CACHE")) {
        require(!scheduled.a.grid_reset_command, "The published cache did not cover the Freeze lift.");
    } else if (prepare_lift) {
        tdj_grid_reset_voice_request request = {
            .command = scheduled.a.grid_reset_command, .generation = scheduled.a.generation,
            .preparation_deadline = (uint64_t)llround(scheduled.a.jump_beat * rate / 2),
            .position = scheduled.a.jump_frame, .speed = speed,
        };
        require(tdj_prepare_grid_reset_voice(engine, 0, asset, request, read_freeze_pcm, input),
                "Cannot prepare the Key Lock replacement.");
    }
    capture_freeze_drag(engine, 1024, callback, true);
    tdj_snapshot after;
    require(tdj_read_snapshot(engine, &after) && !after.a.jump_pending, "The replacement did not start.");
    tdj_stream_telemetry telemetry = {0};
    if (streamed)
        tdj_asset_stream_telemetry(asset, &telemetry);
    require(telemetry.missing_output_frames == 0, "The Freeze drag missed a streamed read.");
    fprintf(stderr, "%.17g %.17g %.17g %.17g %.17g %.17g\n", pad.a.source_frame, scratch.a.source_frame,
            lift.a.source_frame, scheduled.a.jump_frame, scheduled.a.jump_beat * rate / 2, after.a.source_frame);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
    free(input);
    return 0;
}

int main(int argc, char **argv) {
    if ((argc == 6 || argc == 7) && strcmp(argv[1], "freeze-pad-drag") == 0)
        return freeze_pad_drag(argv[2], (unsigned)atoi(argv[3]), (unsigned)atoi(argv[4]), atoi(argv[5]) != 0,
                               argc == 7 ? atof(argv[6]) : 1, false, false);
    if (argc == 8 && strcmp(argv[1], "freeze-pad-drag-keylock") == 0)
        return freeze_pad_drag(argv[2], (unsigned)atoi(argv[3]), (unsigned)atoi(argv[4]), atoi(argv[5]) != 0,
                               atof(argv[6]), true, atoi(argv[7]) != 0);
    const char *requested_callback = getenv("GENERIK_FIDELITY_CALLBACK_FRAMES");
    if (requested_callback) {
        int requested = atoi(requested_callback);
        require(requested > 0 && requested <= block, "The callback size is outside the fixture range.");
        callback_frames = (unsigned)requested;
    }
    if (argc == 3 && strcmp(argv[1], "sustained-return") == 0)
        return sustained_return((unsigned)atoi(argv[2]));
    if (argc == 3 && strcmp(argv[1], "terminal-stripe-flux") == 0)
        return terminal_stripe_flux((unsigned)atoi(argv[2]), false, false);
    if (argc == 3 && strcmp(argv[1], "terminal-stripe-flux-wrap") == 0)
        return terminal_stripe_flux((unsigned)atoi(argv[2]), true, false);
    if (argc == 3 && strcmp(argv[1], "terminal-stripe-flux-hold") == 0)
        return terminal_stripe_flux((unsigned)atoi(argv[2]), false, true);
    constant_source = argc == 9 && strcmp(argv[8], "constant") == 0;
    if (argc != 8 && argc != 9)
        return 2;
    double free_rate = argc == 9 && !constant_source ? atof(argv[8]) : 1;
    int operation = atoi(argv[1]);
    bool prepared_preview = operation == prepared_loop_preview || operation == prepared_loop_preview_flux;
    bool promoted_preview = operation == promoted_loop_preview || operation == promoted_loop_preview_flux;
    bool prior_preview = promoted_preview && getenv("GENERIK_FIDELITY_PRIOR_PREVIEW") != NULL;
    unsigned prior_pause = 1024;
    const char *pause_frames = getenv("GENERIK_FIDELITY_PRIOR_PAUSE_FRAMES");
    if (prior_preview && pause_frames)
        prior_pause = (unsigned)atoi(pause_frames);
    bool prepared = prepared_preview || promoted_preview;
    const char *promoted_rate = getenv("GENERIK_FIDELITY_PROMOTED_RATE");
    if (prepared && promoted_rate)
        free_rate = atof(promoted_rate);
    bool keylock = prepared && getenv("GENERIK_FIDELITY_PROMOTED_KEYLOCK") != NULL;
    bool flux = operation == prepared_loop_preview_flux || operation == promoted_loop_preview_flux;
    bool playing = operation == playing_hotcue || operation == stop;
    bool loop = atoi(argv[2]) != 0;
    double quantum = atof(argv[3]);
    unsigned advance = (unsigned)atoi(argv[4]);
    double cue = atof(argv[5]);
    bool streamed = atoi(argv[6]) != 0;
    unsigned capture = (unsigned)atoi(argv[7]);
    bool synced = quantum > 0;
    double loop_start = 44100;
    const char *fixture_start = getenv("GENERIK_FIDELITY_LOOP_START");
    if (prepared && fixture_start) {
        loop_start = atof(fixture_start);
        require(loop_start >= 0 && loop_start < frames - 22050, "Invalid prepared-loop start.");
    }
    double loop_end = loop_start + 22050;
    const char *loop_length = getenv("GENERIK_FIDELITY_PROMOTED_LOOP_FRAMES");
    if (prepared && loop_length) {
        int length = atoi(loop_length);
        require(length > 0 && length < frames - loop_start, "Invalid promoted-loop fixture length.");
        loop_end = loop_start + length;
    }

    const char *music_path = getenv("GENERIK_FIDELITY_MUSIC_PCM16");
    if (music_path) {
        require(promoted_preview, "Choose a promoted preview for music.");
        FILE *music = fopen(music_path, "rb");
        require(music != NULL, "Cannot open input PCM.");
        music_samples = malloc(2 * frames * sizeof(*music_samples));
        require(music_samples != NULL, "Cannot allocate input PCM.");
        require(fread(music_samples, sizeof(*music_samples), 2 * frames, music) == 2 * frames,
                "Input PCM is shorter than the fixture.");
        fclose(music);
    }
    float *input = calloc(2 * frames, sizeof(*input));
    require(input != NULL, "Cannot allocate the test signal.");
    decode(NULL, 0, frames, input);
    tdj_asset *source = NULL;
    uint64_t ticket = 0;
    if (streamed) {
        int32_t status = TDJ_STREAM_INVALID;
        tdj_stream_config config = {.output_rate = rate, .forward_seconds = 1, .backward_seconds = 0.25,
                                    .max_output_frames = block, .reserved = TDJ_STREAM_COMPACT_POOL};
        source = tdj_asset_open_decoder(frames, rate, &config, decode, release_decoder, NULL, &status);
        require(source != NULL, "Cannot open the streamed source.");
        tdj_stream_request request = {.request_id = 1, .deck_generation = 1, .count = 1,
                                      .ranges = {{.first = 0, .end = frames, .priority = 1}}};
        ticket = tdj_asset_request_prepare(source, &request);
        require(ticket != 0, "Cannot prepare the source.");
        require(tdj_asset_service(source, 64) >= 0 &&
                tdj_asset_prepare_status(source, ticket) == TDJ_STREAM_READY, "The source did not become ready.");
    } else {
        source = tdj_asset_create(input, frames, rate);
    }
    for (unsigned frame = 0; frame < frames; ++frame) {
        input[2 * frame] = 0;
        input[2 * frame + 1] = peer_level;
    }
    tdj_asset *peer = tdj_asset_create(input, frames, rate);
    free(input);
    tdj_engine *engine = tdj_engine_create(rate, 1);
    require(source && peer && engine, "Cannot build the two-deck engine.");
    double master = prepared && synced ? 120 * free_rate : 120;
    if (master != 120)
        submit(engine, (tdj_command){.kind = TDJ_TEMPO, .value = master});

    double initial = operation == playing_hotcue ? 46300 : 0;
    if (prior_preview) {
        require(!synced && loop && advance >= 3072 && prior_pause <= advance - 3072,
                "The prior preview needs an unsynced prepared loop.");
        initial = tdj_prepared_hotcue_preroll(7 * rate / 2, rate, free_rate, keylock);
    }
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .asset = source, .flag = synced,
                                 .value = initial, .value2 = 120,
                                 .load_loop_start = loop && !prior_preview ? loop_start : 0,
                                 .load_loop_end = loop && !prior_preview ? loop_end : 0,
                                 .preparation_ticket = ticket});
    if (ticket)
        tdj_asset_release_preparation(source, ticket);
    submit(engine, (tdj_command){.kind = TDJ_LOAD, .deck = 1, .asset = peer, .value2 = master});
    submit(engine, (tdj_command){.kind = TDJ_PLAY, .deck = 1});
    if (free_rate != 1)
        submit(engine, (tdj_command){.kind = TDJ_FREE_RATE, .value = free_rate});
    if (keylock)
        submit(engine, (tdj_command){.kind = TDJ_KEYLOCK, .flag = 1});
    if (keylock || music_samples) {
        capture_peer_cue = true;
        submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_CUE_BLEND, .value = 0});
        submit(engine, (tdj_command){.kind = TDJ_MIXER, .flag = TDJ_MIX_MONITOR, .value = 1});
        submit(engine, (tdj_command){.kind = TDJ_MIXER, .deck = 1, .flag = TDJ_MIX_CUE, .value = 1});
    }
    if (flux)
        submit(engine, (tdj_command){.kind = TDJ_FLUX, .flag = 1});
    if (playing)
        submit(engine, (tdj_command){.kind = TDJ_PLAY});
    if (prior_preview) {
        render(engine, advance - prior_pause - 3072, false);
        submit(engine, (tdj_command){.kind = TDJ_PLAY});
        render(engine, 3072, false);
        submit(engine, (tdj_command){.kind = TDJ_PLAY});
        submit(engine, (tdj_command){.kind = TDJ_LOOP, .flag = 1, .value = loop_start, .value2 = loop_end});
        render(engine, prior_pause, false);
    } else {
        render(engine, advance, false);
    }

    if (operation == stop)
        submit(engine, (tdj_command){.kind = TDJ_PLAY});
    else if (playing)
        submit(engine, (tdj_command){.kind = TDJ_JUMP, .flag = TDJ_JUMP_HOTCUE, .value = cue});
    else
        submit(engine, (tdj_command){.kind = TDJ_CUE_RECALL, .flag = TDJ_CUE_RECALL_PREVIEW,
                                     .value = cue, .value3 = quantum,
                                     .saved_loop_cache_ticket = publish_saved_loop_pcm(engine, free_rate, loop_start, loop_end)});

    tdj_snapshot release = {0};
    if (promoted_preview) {
        render(engine, capture, music_samples != NULL);
        submit(engine, (tdj_command){.kind = TDJ_PLAY, .flag = TDJ_PLAY_PROMOTE_HOTCUE,
                                     .value = cue, .value3 = quantum});
        submit(engine, (tdj_command){.kind = TDJ_LOOP, .flag = TDJ_LOOP_RELEASE_PROMOTED_HOTCUE,
                                     .value = loop_start, .value2 = loop_end});
        require(tdj_read_snapshot(engine, &release), "Cannot read the promoted release request.");
        unsigned postroll = synced ? (unsigned)(rate * 60 / master) + 1025 : 1536;
        if (music_samples)
            postroll += music_postroll;
        render(engine, postroll, true);
    } else {
        render(engine, capture, true);
    }

    tdj_snapshot snapshot;
    require(tdj_read_snapshot(engine, &snapshot), "Cannot read the final deck state.");
    require(!prepared || (bool)snapshot.a.keylock == keylock, "The fixture has the wrong Key Lock state.");
    require((bool)snapshot.a.flux_enabled == flux, "The fixture has the wrong Flux state.");
    if (prepared_preview) {
        require(snapshot.a.state == TDJ_PLAYING && snapshot.a.loop_enabled,
                "The prepared-loop preview did not become audible.");
        submit(engine, (tdj_command){.kind = TDJ_TOUCH, .value = TDJ_TOUCH_CUE_PARK,
                                     .value2 = cue, .value3 = TDJ_TOUCH_CUE_PREVIEW_ONLY});
        require(tdj_read_snapshot(engine, &snapshot), "Cannot read the preview release state.");
        require(snapshot.a.state == TDJ_PAUSED && snapshot.a.loop_enabled,
                "Preview release did not park the deck with its loop.");
    }
    if (operation == stop)
        require(snapshot.a.state == TDJ_PAUSED && snapshot.a.synced == synced, "Stop lost the parked state.");
    tdj_stream_telemetry telemetry = {0};
    if (streamed)
        tdj_asset_stream_telemetry(source, &telemetry);
    fprintf(stderr, "%.9f %.9f %.9f %llu %llu\n", snapshot.a.source_frame, snapshot.a.loop_start,
            snapshot.a.loop_end, (unsigned long long)snapshot.a.last_start_frame,
            (unsigned long long)telemetry.missing_output_frames);
    if (promoted_preview)
        fprintf(stderr, "%d %.9f %.9f %.9f %.9f %d\n", release.a.jump_pending, release.a.pending_loop_position,
                release.a.jump_beat, release.a.target_beat, release.a.source_frame, snapshot.a.loop_enabled);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(source);
    tdj_asset_destroy(peer);
    free(music_samples);
    return 0;
}

#include "TDJTransport.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "TDJMixer.h"
#include "TDJEffects.h"

typedef struct {
    unsigned frames, enabled;
    double bpm, x, y;
} control_block;

static int reverse_windows(void) {
    uint32_t input[2];
    while (fread(input, sizeof(input), 1, stdin) == 1) {
        uint32_t window = reverse_window(input[0], input[1]);
        if (fwrite(&window, sizeof(window), 1, stdout) != 1)
            return 4;
    }
    return ferror(stdin) ? 2 : 0;
}

static int transpose_controls(void) {
    double x;
    while (fread(&x, sizeof(x), 1, stdin) == 1) {
        double semitones = tdj_transpose_semitones(x);
        double controls[2] = {semitones, tdj_transpose_position(semitones)};
        if (fwrite(controls, sizeof(controls), 1, stdout) != 1)
            return 4;
    }
    return ferror(stdin) ? 2 : 0;
}

int main(int argc, char **argv) {
    if (argc > 2 && strcmp(argv[2], "transpose-controls") == 0)
        return transpose_controls();
    if (argc > 2 && strcmp(argv[2], "reverse-windows") == 0)
        return reverse_windows();
    double rate = argc > 1 ? atof(argv[1]) : 44100;
    bool gater = argc > 2 && strcmp(argv[2], "gater") == 0;
    bool beatmasher = argc > 2 && strcmp(argv[2], "beatmasher") == 0;
    bool lofi = argc > 2 && strcmp(argv[2], "lofi") == 0;
    bool hp = argc > 2 && strcmp(argv[2], "hp") == 0;
    bool lp = argc > 2 && strcmp(argv[2], "lp") == 0;
    bool reverse = argc > 2 && strcmp(argv[2], "reverse") == 0;
    bool transpose_motion = argc > 2 && strcmp(argv[2], "transpose-motion") == 0;
    bool transpose_gains = argc > 2 && strcmp(argv[2], "transpose-gains") == 0;
    bool transpose = transpose_motion || transpose_gains || (argc > 2 && strcmp(argv[2], "transpose") == 0);
    double sample_scale = lofi || hp || lp || reverse || transpose ? 16777216.0 : gater ? 8388608.0 : 4194304.0;
    performance_fx fx = {0};
    if (!fx_init(&fx, rate))
        return 1;
    fx.kind = gater ? TDJ_EFFECT_GATER : beatmasher ? TDJ_EFFECT_BEATMASHER : TDJ_EFFECT_FLANGER;
    if (lofi)
        fx.kind = TDJ_EFFECT_DIGITAL_LOFI;
    if (reverse)
        fx.kind = TDJ_EFFECT_REVERSE_GRAIN;
    if (transpose)
        fx.kind = TDJ_EFFECT_TRANSPOSE_STRETCH;
    if (hp || lp)
        fx.kind = hp ? TDJ_EFFECT_HIGH_PASS : TDJ_EFFECT_LOW_PASS;
    int status = 0;
    control_block control;
    while (fread(&control, sizeof(control), 1, stdin) == 1) {
        int64_t relative_frame = 0;
        if ((gater || beatmasher) && fread(&relative_frame, sizeof(relative_frame), 1, stdin) != 1) {
            status = 2;
            goto stop;
        }
        fx.x = control.x;
        fx.y = control.y;
        fx.enabled = control.enabled != 0;
        if (hp || lp)
            fx_filter_enable(&fx.wet, rate, fx.enabled);
        fx_prepare(&fx, rate, control.bpm);
        fx_begin_block(&fx, fx.y, control.frames);
        for (unsigned frame = 0; frame < control.frames; frame++) {
            int32_t input[2];
            if (fread(input, sizeof(input), 1, stdin) != 1) {
                status = 2;
                goto stop;
            }
            double l = input[0] / sample_scale;
            double r = input[1] / sample_scale;
            double beat = (relative_frame + frame) * control.bpm / (60 * rate);
            if (transpose_gains)
                fx_transpose_mix_next(&fx, &l, &r);
            else
                fx_process(&fx, rate, control.bpm, beat, &l, &r);
            if (!isfinite(l) || !isfinite(r)) {
                status = 3;
                goto stop;
            }
            float output[2] = {(float)l, (float)r};
            if (fwrite(output, sizeof(output), 1, stdout) != 1) {
                status = 4;
                goto stop;
            }
        }
        if (transpose_motion) {
            double state[] = {fx.grain_pad, fx.grain_ratio.value, fx.grain_window.value, fx.grain_phase,
                              1 - fx.grain[0].drift, 1 - fx.grain[1].drift};
            if (fwrite(state, sizeof(state), 1, stdout) != 1) {
                status = 4;
                goto stop;
            }
        }
    }
stop:
    fx_destroy(&fx);
    return status;
}

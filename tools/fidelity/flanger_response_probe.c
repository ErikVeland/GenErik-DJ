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

int main(int argc, char **argv) {
    double rate = argc == 2 ? atof(argv[1]) : 44100;
    performance_fx fx = {0};
    if (!fx_init(&fx, rate))
        return 1;
    fx.kind = TDJ_EFFECT_FLANGER;
    int status = 0;
    control_block control;
    while (fread(&control, sizeof(control), 1, stdin) == 1) {
        fx.x = control.x;
        fx.y = control.y;
        fx.enabled = control.enabled != 0;
        fx_prepare(&fx, rate, control.bpm);
        flanger_begin_block(&fx.flanger, fx.enabled, fx.y, control.frames);
        for (unsigned frame = 0; frame < control.frames; frame++) {
            int32_t input[2];
            if (fread(input, sizeof(input), 1, stdin) != 1) {
                status = 2;
                goto stop;
            }
            double l = input[0] / 4194304.0;
            double r = input[1] / 4194304.0;
            fx_process(&fx, rate, control.bpm, 0, &l, &r);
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
    }
stop:
    fx_destroy(&fx);
    return status;
}

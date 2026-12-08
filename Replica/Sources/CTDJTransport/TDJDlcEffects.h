#ifndef TDJ_DLC_EFFECTS_H
#define TDJ_DLC_EFFECTS_H
static void fx_transpose_read(const performance_fx *f, double delay, double gain, double output[2]) {
    unsigned length = f->capacity;
    double position = f->cursor - delay;
    if (position < 0)
        position += length;
    unsigned at = (unsigned)position;
    unsigned previous = at ? at - 1 : length - 1;
    unsigned next = at + 1 < length ? at + 1 : 0;
    unsigned after = next + 1 < length ? next + 1 : 0;
    double t = position - at;
    for (int ch = 0; ch < 2; ch++) {
        double a = f->buffer[2 * previous + ch], b = f->buffer[2 * at + ch];
        double c = f->buffer[2 * next + ch], d = f->buffer[2 * after + ch];
        output[ch] += gain * (b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a))));
    }
}

static transpose_reader fx_transpose_reader(double ratio, double window, double step, double age) {
    double drift = 1 - ratio;
    return (transpose_reader){2 + fmax(0, -drift * window) + drift * window * age, drift, age, step};
}

static double fx_transpose_weight(double age) {
    double t = 0.25 - fabs(fmin(1, age) - 0.5);
    double t2 = t * t;
    return fmax(0, 0.5 + t * (3.12744 + t2 * (-20.5775 + t2 * 40.6189)));
}

static void fx_transpose_mix_next(performance_fx *f, double *dry, double *wet) {
    bool block_end = f->grain_mix_remaining && !--f->grain_mix_remaining;
    *dry = fx_gain_next(&f->grain_dry, f->grain_gain_step, block_end);
    *wet = fx_gain_next(&f->grain_wet, f->grain_gain_step, block_end);
    if (!f->grain_wet.target && *wet == 0 && *dry >= 255.0 / 256)
        *dry = 1;
}

static void fx_transpose_process(performance_fx *f, double *l, double *r) {
    double difference = f->x - f->grain_pad;
    f->grain_pad = fabs(difference) <= 1e-7 ? f->x : f->grain_pad + f->grain_pad_blend * difference;
    double ratio = ramp_next(&f->grain_ratio);
    bool changing_window = f->grain_window.remaining > 0;
    double window = ramp_next(&f->grain_window);
    if (changing_window)
        f->grain_step = 1 / window;
    double step = f->grain_step;
    if (!f->written) {
        f->grain[0] = fx_transpose_reader(ratio, window, step, 0);
        f->grain[1] = fx_transpose_reader(ratio, window, step, 0.5);
    }
    f->buffer[2 * f->cursor] = (float)*l;
    f->buffer[2 * f->cursor + 1] = (float)*r;
    if (f->written < f->grain_history_frames)
        f->written++;
    double target = f->enabled && f->written == f->grain_history_frames ? 1 : 0;
    if (f->grain_mix.target != target)
        ramp_set(&f->grain_mix, target, f->grain_fade_frames);
    double mix = f->grain_mix.value;
    ramp_next(&f->grain_mix);
    transpose_reader *first = &f->grain[0], *second = &f->grain[1];
    bool moving_gain = f->grain_dry.moving || f->grain_wet.moving;
    bool shifting = mix > 0 && !f->grain_initial_neutral && (f->grain_wet.target || moving_gain) &&
                    (first->drift != 0 || second->drift != 0);
    if (shifting || moving_gain) {
        double dry, wet;
        fx_transpose_mix_next(f, &dry, &wet);
        if (shifting) {
            double keep = dry + wet * (1 - mix * mix);
            double shifted[2] = {*l * keep, *r * keep};
            if (wet > 0) {
                // Leave enough history for the cubic reader's two samples of lookahead.
                double first_delay = fmin(f->written - 1.0, fmax(2, first->delay));
                double second_delay = fmin(f->written - 1.0, fmax(2, second->delay));
                double add = wet * mix * (2 - mix);
                fx_transpose_read(f, first_delay, add * fx_transpose_weight(first->age), shifted);
                fx_transpose_read(f, second_delay, add * fx_transpose_weight(second->age), shifted);
            }
            *l = shifted[0];
            *r = shifted[1];
        }
    }
    first->age += fmax(first->step, step);
    second->age += fmax(second->step, step);
    first->delay += first->drift;
    second->delay += second->drift;
    double phase = f->grain_phase + step;
    if (phase >= 1) {
        phase -= 1;
        *first = fx_transpose_reader(ratio, window, step, phase);
    } else if (phase >= 0.5 && f->grain_phase < 0.5) {
        *second = fx_transpose_reader(ratio, window, step, phase - 0.5);
    }
    f->grain_phase = phase;
    if (++f->cursor == f->capacity)
        f->cursor = 0;
    // Long offline renders need retune boundaries too.
    if (f->grain_until_retune && !--f->grain_until_retune) {
        fx_transpose_follow_pad(f);
        f->grain_until_retune = TRANSPOSE_RETUNE_BLOCK;
    }
}
#endif

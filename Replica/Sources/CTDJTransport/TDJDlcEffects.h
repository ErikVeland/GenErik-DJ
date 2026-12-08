#ifndef TDJ_DLC_EFFECTS_H
#define TDJ_DLC_EFFECTS_H
// Live grain reader for Transpose Stretch.
static double fx_dlc_cyclic(const performance_fx *f, double position, unsigned length, int channel) {
    // Callers keep positions within one wrap of the valid range.
    if (position < 0)
        position += length;
    else if (position >= length)
        position -= length;
    unsigned at = (unsigned)position;
    unsigned previous = at ? at - 1 : length - 1;
    unsigned next = at + 1 < length ? at + 1 : 0;
    unsigned after = next + 1 < length ? next + 1 : 0;
    double t = position - at;
    double a = f->buffer[2 * previous + channel], b = f->buffer[2 * at + channel];
    double c = f->buffer[2 * next + channel], d = f->buffer[2 * after + channel];
    return b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)));
}
static double fx_dlc_delay(const performance_fx *f, double back, int channel) {
    return fx_dlc_cyclic(f, (double)f->cursor - back, f->capacity, channel);
}
static void fx_transpose_process(performance_fx *f, double *l, double *r) {
    f->buffer[2 * f->cursor] = (float)*l;
    f->buffer[2 * f->cursor + 1] = (float)*r;
    if (f->written < f->grain_history_frames)
        f->written++;
    double target = f->enabled && f->written == f->grain_history_frames ? 1 : 0;
    if (f->grain_mix.target != target)
        ramp_set(&f->grain_mix, target, f->grain_fade_frames);
    double mix = f->grain_mix.value;
    ramp_next(&f->grain_mix);
    double amount = ramp_next(&f->wet);
    double span = ramp_next(&f->grain_span), step = ramp_next(&f->grain_step);
    if (amount > 0 && mix > 0 && span != 0) {
        double phase = f->grain_phase;
        double other = phase < 0.5 ? phase + 0.5 : phase - 0.5;
        double t = 0.25 - fabs(phase - 0.5);
        double t2 = t * t;
        double weight = 0.5 + t * (3.12744 + t2 * (-20.5775 + t2 * 40.6189));
        // Keep both cubic readers behind the write head, including their lookahead.
        double first = 2 + (span < 0 ? -span * phase : span * (1 - phase));
        double second = 2 + (span < 0 ? -span * other : span * (1 - other));
        double keep = 1 - amount * mix * mix;
        double add = amount * mix * (2 - mix);
        *l = *l * keep + add * (weight * fx_dlc_delay(f, first, 0) + (1 - weight) * fx_dlc_delay(f, second, 0));
        *r = *r * keep + add * (weight * fx_dlc_delay(f, first, 1) + (1 - weight) * fx_dlc_delay(f, second, 1));
        phase += step;
        f->grain_phase = phase < 1 ? phase : phase - 1;
    }
    if (++f->cursor == f->capacity)
        f->cursor = 0;
}
#endif

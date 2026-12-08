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
static void fx_transpose_process(performance_fx *f, const double dry[2], double output[2]) {
    for (int ch = 0; ch < 2; ch++)
        f->buffer[2 * f->cursor + ch] = (float)dry[ch];
    if (f->grain_written < f->grain_frames + 4) {
        f->grain_written++;
        output[0] = dry[0];
        output[1] = dry[1];
        return;
    }
    if (!f->capture_ready) {
        f->capture_ready = true;
        if (f->grain_ratio != 1)
            fx_transition(f);
    }
    if (f->grain_ratio == 1) {
        output[0] = dry[0];
        output[1] = dry[1];
        return;
    }
    double phase = f->grain_phase;
    output[0] = output[1] = 0;
    for (int grain = 0; grain < 4; grain++) {
        double position = phase + f->grain_frames * (grain * 0.25);
        if (position >= f->grain_frames)
            position -= f->grain_frames;
        double weight = 0.25 * (1 - cos(2 * M_PI * position / f->grain_frames));
        for (int ch = 0; ch < 2; ch++)
            output[ch] += fx_dlc_delay(f, 2 + position, ch) * weight;
    }
    phase += 1 - f->grain_ratio;
    if (phase < 0)
        phase += f->grain_frames;
    else if (phase >= f->grain_frames)
        phase -= f->grain_frames;
    f->grain_phase = phase;
}
#endif

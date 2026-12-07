#ifndef TDJ_MIXER_INTERNAL_H
#define TDJ_MIXER_INTERNAL_H
#include <math.h>
#include <string.h>

// Mixer ramps and independent EQ and filter processing.
typedef struct {
    double value, target, step;
    unsigned remaining;
} ramp;
static void ramp_set(ramp *r, double target, unsigned samples) {
    r->target = target;
    r->remaining = samples;
    r->step = samples ? (target - r->value) / samples : 0;
    if (!samples)
        r->value = target;
}
static double ramp_next(ramp *r) {
    if (r->remaining && !--r->remaining)
        r->value = r->target;
    else if (r->remaining)
        r->value += r->step;
    return r->value;
}
// Trapezoidal state-variable filter. Parameter ramps preserve stability during cutoff sweeps.
// Mathematical derivation: Andrew Simper, SvfLinearTrapOptimised2 (Cytomic).
typedef struct {
    ramp frequency, damping, highpass;
    double integrator1[2], integrator2[2], a1, a2, a3, k, hp;
} state_filter;
static void filter_parameters(state_filter *f, double rate, double position, double resonance, unsigned smoothing) {
    double limit = fmin(20000, rate * 0.45);
    double frequency = 20 * pow(limit / 20, position < 0 ? 1 + position : position);
    ramp_set(&f->frequency, tan(M_PI * frequency / rate), smoothing);
    ramp_set(&f->damping, 1 / (0.70710678 + resonance * 7.29289322), smoothing);
    ramp_set(&f->highpass, position < 0 ? 0 : 1, smoothing);
}
static void filter_step(state_filter *f) {
    double g = ramp_next(&f->frequency);
    f->k = ramp_next(&f->damping);
    f->hp = ramp_next(&f->highpass);
    f->a1 = 1 / (1 + g * (g + f->k));
    f->a2 = g * f->a1;
    f->a3 = g * f->a2;
}
static double filter_sample_state(const state_filter *f, double x, double *first, double *second) {
    double difference = x - *second;
    double band = f->a1 * *first + f->a2 * difference;
    double low = *second + f->a2 * *first + f->a3 * difference;
    *first = 2 * band - *first;
    *second = 2 * low - *second;
    if (fabs(*first) < 1e-25)
        *first = 0;
    if (fabs(*second) < 1e-25)
        *second = 0;
    return low + (x - f->k * band - 2 * low) * f->hp;
}

static double filter_sample(state_filter *f, double x, int channel) {
    return filter_sample_state(f, x, &f->integrator1[channel], &f->integrator2[channel]);
}

typedef struct {
    double scale, history, state_sign, inverse, gain, wet;
} ladder_frame;

typedef struct {
    double value, target;
} filter_control;

typedef struct {
    filter_control position, feedback, enable;
    ladder_frame frame;
    double state[2][2][4];
    bool highpass;
} channel_filter;

enum { FILTER_CURVE_STEPS = 512 };

typedef struct {
    double poles[2][FILTER_CURVE_STEPS + 1];
    double follow;
} channel_filter_curve;

static double channel_filter_pole(double rate, double note) {
    double frequency = fmin(440 * exp2((note - 69) / 12), rate * 0.45);
    double angle = M_PI * (frequency / rate);
    double square = angle * angle;
    double warped = angle * (1 + square * (1.0 / 3 + square * (2.0 / 15)));
    return warped / (1 + warped);
}

static void channel_filter_curve_init(channel_filter_curve *curve, double rate) {
    curve->follow = 1 - pow(0.99, 44100 / rate);
    for (unsigned i = 0; i <= FILTER_CURVE_STEPS; ++i) {
        double travel = (double)i / FILTER_CURVE_STEPS;
        curve->poles[0][i] = channel_filter_pole(rate, 131 - 88 * travel);
        curve->poles[1][i] = channel_filter_pole(rate, 30 + 82 * travel);
    }
}

static void channel_filter_target(channel_filter *filter, double position, double resonance, bool enabled) {
    // The middle 10% is dry. Each side reaches full blend over the next 3.6% of pad width.
    double travel = fmax(0, fabs(position) - 0.1) / 0.9;
    double shaped = 0.4 * resonance;
    filter->position.target = copysign(travel, position);
    filter->feedback.target = 2.8 * shaped * (2 - shaped);
    filter->enable.target = enabled ? 1 : 0;
}

static double channel_filter_follow(filter_control *control, double weight) {
    double difference = control->target - control->value;
    control->value = fabs(difference) <= 1e-7 ? control->target : control->value + weight * difference;
    return control->value;
}

static void channel_filter_coefficients(channel_filter *filter, const channel_filter_curve *curve) {
    double phase = fabs(filter->position.value) * FILTER_CURVE_STEPS;
    unsigned index = (unsigned)phase;
    if (index >= FILTER_CURVE_STEPS)
        index = FILTER_CURVE_STEPS - 1;
    const double *table = curve->poles[filter->highpass];
    double pole = table[index] + (phase - index) * (table[index + 1] - table[index]);
    double scale = filter->highpass ? 1 - pole : pole;
    double history = 2 * (filter->highpass ? -pole : 1 - pole);
    double square = scale * scale;
    double feedback = filter->feedback.value;
    filter->frame.scale = scale;
    filter->frame.history = history;
    filter->frame.state_sign = filter->highpass ? 1 : -1;
    filter->frame.inverse = 1 / (1 + feedback * square * square);
    filter->frame.gain = 1 + feedback;
}

static bool channel_filter_step(channel_filter *filter, const channel_filter_curve *curve) {
    if (filter->enable.value == 0 && filter->enable.target == 0)
        return false;
    double last_position = filter->position.value, last_feedback = filter->feedback.value;
    double position = channel_filter_follow(&filter->position, curve->follow);
    double feedback = channel_filter_follow(&filter->feedback, curve->follow);
    double enable = channel_filter_follow(&filter->enable, curve->follow);
    bool highpass = position > 0;
    if (highpass != filter->highpass) {
        memset(filter->state, 0, sizeof(filter->state));
        filter->highpass = highpass;
    }
    if (position != last_position || feedback != last_feedback)
        channel_filter_coefficients(filter, curve);
    filter->frame.wet = enable * fmin(1, fabs(position) * 12.5);
    return true;
}

static double channel_filter_sample(const channel_filter *filter, double dry, double state[4]) {
    const ladder_frame *frame = &filter->frame;
    // Solve the feedback around all four poles before advancing their integrators.
    double tail = state[0];
    for (int i = 1; i < 4; ++i)
        tail = state[i] + frame->scale * tail;
    double output = (dry - filter->feedback.value * frame->history * tail) * frame->inverse;
    for (int i = 0; i < 4; ++i) {
        output = frame->scale * output + frame->history * state[i];
        double integrated = output + frame->state_sign * state[i];
        state[i] = fabs(integrated) < 1e-25 ? 0 : integrated;
    }
    return dry + (output * frame->gain - dry) * frame->wet;
}

typedef struct {
    double low[2], high[2];
} mixer_bypass;
typedef struct {
    ramp volume, gain, low, mid, high, cue, crossfader_assignment;
    double filter_x, filter_y, low_state[2], high_state[2];
    bool filter_enabled;
    channel_filter filter;
    mixer_bypass bypass;
    double peak;
} mixer_deck;
typedef struct {
    mixer_deck decks[TDJ_DECK_COUNT];
    ramp crossfader, master, monitor, cue_mix;
    ramp sharp_mix, sharp_left, sharp_right;
    double low_coefficient, high_coefficient;
    unsigned smoothing;
    channel_filter_curve filter_curve;
} mixer;
static void mixer_init(mixer *m, double rate, double gain) {
    m->smoothing = (unsigned)fmax(1, rate * 0.005);
    m->low_coefficient = 1 - exp(-2 * M_PI * 250 / rate);
    m->high_coefficient = 1 - exp(-2 * M_PI * 2500 / rate);
    ramp_set(&m->crossfader, 0.5, 0);
    ramp_set(&m->sharp_mix, 0, 0);
    ramp_set(&m->sharp_left, 0, 0);
    ramp_set(&m->sharp_right, 0, 0);
    ramp_set(&m->master, gain, 0);
    ramp_set(&m->monitor, 0.5, 0);
    ramp_set(&m->cue_mix, 0, 0);
    channel_filter_curve_init(&m->filter_curve, rate);
    for (int i = 0; i < TDJ_DECK_COUNT; ++i) {
        mixer_deck *d = &m->decks[i];
        ramp_set(&d->volume, i < 2 ? 1 : 0, 0);
        ramp_set(&d->gain, 1, 0);
        ramp_set(&d->crossfader_assignment, (i & 1) == 0 ? -1 : 1, 0);
        ramp_set(&d->low, 1, 0);
        ramp_set(&d->mid, 1, 0);
        ramp_set(&d->high, 1, 0);
        d->filter.feedback.value = 2;
        channel_filter_coefficients(&d->filter, &m->filter_curve);
    }
}
static void mixer_clear_track(mixer_deck *d) {
    memset(d->low_state, 0, sizeof(d->low_state));
    memset(d->high_state, 0, sizeof(d->high_state));
    memset(d->filter.state, 0, sizeof(d->filter.state));
    d->bypass = (mixer_bypass){0};
}
static void mixer_process_split(mixer *m, int index, double *l, double *r, double *dry) {
    mixer_deck *d = &m->decks[index];
    double gain = ramp_next(&d->gain), low = ramp_next(&d->low), mid = ramp_next(&d->mid), high = ramp_next(&d->high);
    double samples[2] = {*l * gain, *r * gain};
    channel_filter *filter = &d->filter;
    bool filtering = channel_filter_step(filter, &m->filter_curve);
    for (int ch = 0; ch < 2; ++ch) {
        double x = samples[ch];
        d->low_state[ch] += m->low_coefficient * (x - d->low_state[ch]);
        d->high_state[ch] += m->high_coefficient * (x - d->high_state[ch]);
        // Complementary bands sum to the exact dry signal at neutral settings.
        x += (low - 1) * d->low_state[ch] + (mid - 1) * (d->high_state[ch] - d->low_state[ch]) +
             (high - 1) * (x - d->high_state[ch]);
        samples[ch] = filtering ? channel_filter_sample(filter, x, filter->state[0][ch]) : x;
        if (dry) {
            mixer_bypass *b = &d->bypass;
            double y = dry[ch] * gain;
            b->low[ch] += m->low_coefficient * (y - b->low[ch]);
            b->high[ch] += m->high_coefficient * (y - b->high[ch]);
            y += (low - 1) * b->low[ch] + (mid - 1) * (b->high[ch] - b->low[ch]) +
                 (high - 1) * (y - b->high[ch]);
            dry[ch] = filtering ? channel_filter_sample(filter, y, filter->state[1][ch]) : y;
        }
    }
    *l = samples[0];
    *r = samples[1];
    d->peak = fmax(d->peak, fmax(fabs(*l), fabs(*r)));
}

static void mixer_process_deck(mixer *m, int index, double *l, double *r) {
    mixer_process_split(m, index, l, r, NULL);
}

typedef struct {
    double left, right;
} crossfader_attenuation;

static inline crossfader_attenuation mixer_standard_crossfader_response(double cross) {
    return (crossfader_attenuation){fmax(0, 2 * cross - 1), fmax(0, 1 - 2 * cross)};
}

static inline crossfader_attenuation mixer_current_crossfader_response(const mixer *m) {
    crossfader_attenuation attenuation = mixer_standard_crossfader_response(m->crossfader.value);
    double mix = m->sharp_mix.value;
    attenuation.left += mix * (m->sharp_left.value - attenuation.left);
    attenuation.right += mix * (m->sharp_right.value - attenuation.right);
    return attenuation;
}

static inline crossfader_attenuation mixer_crossfader_response(mixer *m, double cross, bool sharp) {
    crossfader_attenuation attenuation = mixer_standard_crossfader_response(cross);
    if (m->sharp_mix.target != sharp)
        ramp_set(&m->sharp_mix, sharp, m->smoothing);
    if (sharp || m->sharp_mix.remaining) {
        // The original compares its single-precision gain with a 0.02 cutoff.
        float position = (float)(2 * m->crossfader.target - 1);
        double left = (float)(1 - position) < 0.02, right = (float)(1 + position) < 0.02;
        unsigned smoothing = m->sharp_mix.value > 0 ? m->smoothing : 0;
        if (left != m->sharp_left.target || (!smoothing && m->sharp_left.remaining))
            ramp_set(&m->sharp_left, left, smoothing);
        if (right != m->sharp_right.target || (!smoothing && m->sharp_right.remaining))
            ramp_set(&m->sharp_right, right, smoothing);
        double mix = ramp_next(&m->sharp_mix);
        attenuation.left += mix * (ramp_next(&m->sharp_left) - attenuation.left);
        attenuation.right += mix * (ramp_next(&m->sharp_right) - attenuation.right);
    }
    return attenuation;
}

static inline double mixer_crossfader_gain_at(double assignment, crossfader_attenuation crossfader) {
    double attenuation = assignment < 0 ? crossfader.left : crossfader.right;
    return 1 - fabs(assignment) * attenuation;
}
static inline double mixer_crossfader_gain(mixer_deck *d, crossfader_attenuation crossfader) {
    return mixer_crossfader_gain_at(ramp_next(&d->crossfader_assignment), crossfader);
}
#endif

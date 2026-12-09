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
    double feedback1, feedback2, lowpass, highpass;
} eq_crossover;

typedef struct {
    double previous, older;
} eq_history;

typedef struct {
    eq_history low, mid, high;
} eq_channel;

typedef struct {
    double current, target;
    double sample, step;
    bool moving;
} gain_sweep;

typedef struct {
    double position;
    gain_sweep gain;
} eq_band;

typedef struct {
    eq_band low, mid, high;
    double wet, wet_step;
    bool active;
    eq_channel main[2], bypass[2];
} deck_eq;

// Moving gains use 1/64 dB steps from the archive's -64 dB floor to four times unity.
enum { LOWEST_DB_STEP = -4096, HIGHEST_DB_STEP = 770 };
static const double eq_blend_limit = 255.0 / 256;

static eq_crossover eq_crossover_init(double rate, double cutoff) {
    double k = tan(M_PI * fmin(cutoff / rate, 0.45));
    double square = k * k;
    double damping = sqrt(3.0) * k;
    double scale = 1 / (1 + damping + square);
    return (eq_crossover){2 * (1 - square) * scale, (damping - 1 - square) * scale, square * scale, scale};
}

static double eq_recurrence(const eq_crossover *cross, const eq_history *history, double sample) {
    return sample + cross->feedback1 * history->previous + cross->feedback2 * history->older;
}

static double eq_process(const eq_crossover *low_cross, const eq_crossover *high_cross, eq_channel *channel,
                         double input, double low, double mid, double high, double wet, double dry) {
    double low_state = eq_recurrence(low_cross, &channel->low, input);
    double low_twice = 2 * channel->low.previous;
    double low_sum = low_state + channel->low.older;
    double bass = low_cross->lowpass * (low_sum + low_twice);
    double above_bass = low_cross->highpass * (low_sum - low_twice);
    channel->low = (eq_history){low_state, channel->low.previous};
    double mid_state = eq_recurrence(high_cross, &channel->mid, above_bass);
    double middle = high_cross->lowpass * (mid_state + 2 * channel->mid.previous + channel->mid.older);
    channel->mid = (eq_history){mid_state, channel->mid.previous};
    double high_state = eq_recurrence(high_cross, &channel->high, input);
    double treble = high_cross->highpass * (high_state - 2 * channel->high.previous + channel->high.older);
    channel->high = (eq_history){high_state, channel->high.previous};
    // The active EQ sums the middle band with inverted low and high bands.
    double filtered = middle * mid - bass * low - treble * high;
    return dry * input + wet * filtered;
}

static void eq_set_band(eq_band *band, double position) {
    band->position = position;
    double travel = position - 1;
    double db = floor(64 * (travel < 0 ? -20 : 12) * travel * travel) / 64;
    band->gain.target = pow(10, db / 20);
}

static int64_t gain_db_code(double gain) {
    double quantized = floor(gain * 2048);
    return quantized < 2 ? INT32_MIN : (int64_t)(20 * log10(quantized / 2048) * (1u << 25));
}

static void gain_sweep_prepare(gain_sweep *gain, unsigned frames, bool logarithmic) {
    if (!frames)
        return;
    gain->moving = gain->current != gain->target;
    if (gain->moving) {
        if (logarithmic) {
            const double units_per_step = 1u << 19;
            int64_t start = gain_db_code(gain->current), end = gain_db_code(gain->target);
            gain->sample = start / units_per_step - LOWEST_DB_STEP;
            // The archive divides each endpoint before it subtracts them.
            gain->step = (end / frames - start / frames) / units_per_step;
        } else {
            gain->sample = gain->current;
            gain->step = (gain->target - gain->current) / frames;
        }
        gain->current = gain->target;
    }
}

static void eq_prepare(deck_eq *eq, unsigned frames, double blend_step) {
    bool engaged = eq->low.gain.target != 1 || eq->mid.gain.target != 1 || eq->high.gain.target != 1;
    eq->active = eq->wet != 0 || engaged;
    if (!eq->active || !frames)
        return;
    eq->wet_step = eq->wet == (engaged ? eq_blend_limit : 0) ? 0 : (engaged ? blend_step : -blend_step);
    gain_sweep_prepare(&eq->low.gain, frames, true);
    gain_sweep_prepare(&eq->mid.gain, frames, false);
    gain_sweep_prepare(&eq->high.gain, frames, true);
}

static double gain_sweep_next(gain_sweep *gain, const double *table) {
    if (!gain->moving)
        return gain->current;
    double sample = gain->sample;
    gain->sample += gain->step;
    return table ? table[(unsigned)sample] : sample;
}

typedef struct {
    ramp volume, crossfader_assignment;
    gain_sweep gain, master_level, cue;
    double filter_x, filter_y;
    bool filter_enabled;
    channel_filter filter;
    deck_eq eq;
    double peak;
} mixer_deck;
typedef struct {
    mixer_deck decks[TDJ_DECK_COUNT];
    ramp crossfader;
    ramp sharp_mix, sharp_left, sharp_right;
    gain_sweep master, monitor, phones_cue, phones_master;
    double cue_mix;
    eq_crossover eq_low, eq_high;
    double eq_blend_step;
    double gain_table[HIGHEST_DB_STEP - LOWEST_DB_STEP + 1];
    unsigned smoothing;
    channel_filter_curve filter_curve;
} mixer;
static void mixer_init(mixer *m, double rate, double gain) {
    m->smoothing = (unsigned)fmax(1, rate * 0.005);
    m->eq_low = eq_crossover_init(rate, 300);
    m->eq_high = eq_crossover_init(rate, 4000);
    m->eq_blend_step = 44100 / (rate * 256);
    for (int step = LOWEST_DB_STEP; step <= HIGHEST_DB_STEP; ++step)
        m->gain_table[step - LOWEST_DB_STEP] = pow(10, step / 1280.0);
    ramp_set(&m->crossfader, 0.5, 0);
    ramp_set(&m->sharp_mix, 0, 0);
    ramp_set(&m->sharp_left, 0, 0);
    ramp_set(&m->sharp_right, 0, 0);
    m->master = (gain_sweep){.current = gain, .target = gain};
    m->monitor = (gain_sweep){.current = 0.5, .target = 0.5};
    m->phones_cue = (gain_sweep){.current = 1, .target = 1};
    channel_filter_curve_init(&m->filter_curve, rate);
    for (int i = 0; i < TDJ_DECK_COUNT; ++i) {
        mixer_deck *d = &m->decks[i];
        ramp_set(&d->volume, i < 2 ? 1 : 0, 0);
        d->master_level.current = d->master_level.target = d->volume.target;
        d->gain = (gain_sweep){.current = 1, .target = 1};
        ramp_set(&d->crossfader_assignment, (i & 1) == 0 ? -1 : 1, 0);
        d->eq.low = d->eq.mid = d->eq.high = (eq_band){.position = 1, .gain = {.current = 1, .target = 1}};
        d->filter.feedback.value = 2;
        channel_filter_coefficients(&d->filter, &m->filter_curve);
    }
}
static void mixer_prepare_output_levels(mixer *m, unsigned frames) {
    if (!frames)
        return;
    m->phones_cue.target = fmin(1, 2 * (1 - m->cue_mix));
    m->phones_master.target = fmin(1, 2 * m->cue_mix);
    gain_sweep_prepare(&m->master, frames, true);
    gain_sweep_prepare(&m->monitor, frames, true);
    gain_sweep_prepare(&m->phones_cue, frames, true);
    gain_sweep_prepare(&m->phones_master, frames, true);
}

static bool output_level_is_muted(const gain_sweep *gain) {
    return !gain->moving && gain->current == 0 && gain->target == 0;
}

static void mixer_clear_track(mixer_deck *d) {
    memset(d->eq.main, 0, sizeof(d->eq.main));
    memset(d->eq.bypass, 0, sizeof(d->eq.bypass));
    memset(d->filter.state, 0, sizeof(d->filter.state));
}
static void mixer_process_split(mixer *m, int index, double *l, double *r, double *dry) {
    mixer_deck *d = &m->decks[index];
    deck_eq *eq = &d->eq;
    double gain = gain_sweep_next(&d->gain, m->gain_table);
    double wet = 1, dry_mix = 0, low = 1, mid = 1, high = 1;
    if (eq->active) {
        if (eq->wet_step) {
            // TDJ1 masks the blend weights to 255 steps during the transition callback.
            wet = eq->wet;
            dry_mix = eq_blend_limit - wet;
            eq->wet = fmin(eq_blend_limit, fmax(0, wet + eq->wet_step));
        }
        low = gain_sweep_next(&eq->low.gain, m->gain_table);
        mid = gain_sweep_next(&eq->mid.gain, NULL);
        high = gain_sweep_next(&eq->high.gain, m->gain_table);
    }
    double samples[2] = {*l * gain, *r * gain};
    channel_filter *filter = &d->filter;
    bool filtering = channel_filter_step(filter, &m->filter_curve);
    for (int ch = 0; ch < 2; ++ch) {
        double x = samples[ch];
        if (eq->active)
            x = eq_process(&m->eq_low, &m->eq_high, &eq->main[ch], x, low, mid, high, wet, dry_mix);
        samples[ch] = filtering ? channel_filter_sample(filter, x, filter->state[0][ch]) : x;
        if (dry) {
            double y = dry[ch] * gain;
            if (eq->active)
                y = eq_process(&m->eq_low, &m->eq_high, &eq->bypass[ch], y, low, mid, high, wet, dry_mix);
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

static inline double mixer_volume_gain(double position) {
    return position * (0.25 + 0.75 * position);
}

typedef struct {
    double left, right;
} crossfader_attenuation;

static inline crossfader_attenuation mixer_standard_crossfader_response(double cross) {
    return (crossfader_attenuation){fmax(0, 2 * cross - 1), fmax(0, 1 - 2 * cross)};
}

static inline crossfader_attenuation mixer_sharp_crossfader_response(double cross) {
    // The original compares its single-precision gain with a 0.02 cutoff.
    float position = (float)(2 * cross - 1);
    return (crossfader_attenuation){(float)(1 - position) < 0.02, (float)(1 + position) < 0.02};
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
        crossfader_attenuation target = mixer_sharp_crossfader_response(m->crossfader.target);
        unsigned smoothing = m->sharp_mix.value > 0 ? m->smoothing : 0;
        if (target.left != m->sharp_left.target || (!smoothing && m->sharp_left.remaining))
            ramp_set(&m->sharp_left, target.left, smoothing);
        if (target.right != m->sharp_right.target || (!smoothing && m->sharp_right.remaining))
            ramp_set(&m->sharp_right, target.right, smoothing);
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
static void mixer_prepare_master_levels(mixer *m, int decks, unsigned frames, bool sharp) {
    if (!frames)
        return;
    crossfader_attenuation target = sharp ? mixer_sharp_crossfader_response(m->crossfader.target)
                                        : mixer_standard_crossfader_response(m->crossfader.target);
    for (int i = 0; i < decks; ++i) {
        mixer_deck *d = &m->decks[i];
        d->master_level.target = mixer_volume_gain(d->volume.target) *
                                 mixer_crossfader_gain_at(d->crossfader_assignment.target, target);
        gain_sweep_prepare(&d->master_level, frames, true);
    }
}

static inline double mixer_next_master_level(mixer *m, mixer_deck *d, crossfader_attenuation crossfader,
                                             bool automatic) {
    double volume = ramp_next(&d->volume);
    double assignment = ramp_next(&d->crossfader_assignment);
    if (automatic) {
        double level = mixer_volume_gain(volume) * mixer_crossfader_gain_at(assignment, crossfader);
        d->master_level.current = level;
        return level;
    }
    return gain_sweep_next(&d->master_level, m->gain_table);
}
#endif

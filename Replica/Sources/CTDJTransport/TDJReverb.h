#ifndef TDJ_REVERB_H
#define TDJ_REVERB_H

#include <limits.h>
#include <stdint.h>

enum {
    REVERB_MID_GAIN, REVERB_INJECTION_GAIN, REVERB_BASS_RATIO, REVERB_TREBLE_RATIO,
    REVERB_FIRST_REFLECTION_GAIN, REVERB_COEFFICIENT_COUNT
};

// Rows are output channels. Columns are input channels. Times refer to 44.1 kHz.
static const unsigned room_reflection_frames[2][2] = {{5333, 5987}, {5653, 5023}};
static const unsigned iceverb_delay_frames[] = {763, 227, 2202, 763, 368, 819, 2662};

typedef struct {
    float *data;
    unsigned length, cursor, valid;
} reverb_line;

typedef struct {
    double input[2], output[2];
} iceverb_filter;

typedef struct {
    float *storage;
    size_t storage_samples;
    reverb_line tank[8], diffuser[2][4], early[2];
    unsigned room_lengths[8], iceverb_lengths[7];
    double iceverb_angle, iceverb_angle_target, iceverb_color_gain, iceverb_blend;
    double iceverb_band, iceverb_pole, iceverb_second_pole, iceverb_level, iceverb_feed;
    iceverb_filter iceverb_history[2];
    double iceverb_feedback;
    double coefficient[REVERB_COEFFICIENT_COUNT][8];
    double coefficient_target[REVERB_COEFFICIENT_COUNT][8];
    double coefficient_step[REVERB_COEFFICIENT_COUNT][8];
    unsigned coefficient_remaining;
    double damping[8], bass_state[8], input_low[2], input_high[2];
    double input_hp, input_lp, bass_pole, treble_pole, rate;
    double decay_seconds, bass_decay_seconds, treble_decay_seconds;
    double early_gain, early_target, early_step;
    double motion_phase[2], motion_velocity[2];
    double motion_cos[2], motion_sin[2];
    double motion_cos_target[2], motion_sin_target[2];
    double motion_cos_step[2], motion_sin_step[2];
    unsigned motion_remaining;
    unsigned predelay, early_taps[3], reflections[2][2];
    bool prepared;
} stereo_reverb;

static unsigned reverb_prime(unsigned n) {
    if (n < 3)
        return 3;
    n |= 1;
    for (;;) {
        bool prime = true;
        for (unsigned d = 3; d <= n / d; d += 2) {
            if (n % d == 0) {
                prime = false;
                break;
            }
        }
        if (prime)
            return n;
        if (n > UINT_MAX - 2)
            return 0;
        n += 2;
    }
}

static bool reverb_reserve_line(stereo_reverb *v, reverb_line *line, double requested, bool prime) {
    if (!isfinite(requested) || requested < 0 || requested > UINT_MAX)
        return false;
    unsigned length = prime ? reverb_prime((unsigned)requested) : (unsigned)requested;
    if (!length || (size_t)length > SIZE_MAX / sizeof(float) - v->storage_samples)
        return false;
    line->length = length;
    v->storage_samples += length;
    return true;
}

static bool reverb_init(stereo_reverb *v, double rate) {
    static const double tank_seconds[8] = {0.0217, 0.0271, 0.0319, 0.0379, 0.0437, 0.0533, 0.0599, 0.0677};
    static const double diffusion_seconds[2][4] = {{0.00191, 0.00473, 0.00937, 0.01373},
                                                   {0.00217, 0.00511, 0.01003, 0.01459}};
    if (!v || !isfinite(rate) || rate <= 0)
        return false;
    v->rate = rate;
    v->iceverb_blend = 1 - pow(0.99, 44100 / rate);
    v->storage_samples = 0;
    for (int i = 0; i < 8; i++) {
        double requested = ceil(rate * tank_seconds[i]);
        if (requested > UINT_MAX)
            return false;
        unsigned room_length = reverb_prime((unsigned)requested);
        if (!room_length)
            return false;
        v->room_lengths[i] = room_length;
        double capacity = room_length;
        if (i < 7) {
            double iceverb_length = fmax(1, round(rate * iceverb_delay_frames[i] / 44100));
            if (iceverb_length > UINT_MAX)
                return false;
            v->iceverb_lengths[i] = (unsigned)iceverb_length;
            capacity = fmax(capacity, iceverb_length);
        }
        if (!reverb_reserve_line(v, &v->tank[i], capacity, false))
            return false;
        v->coefficient[REVERB_INJECTION_GAIN][i] = 1;
        v->coefficient[REVERB_BASS_RATIO][i] = 1;
        v->coefficient[REVERB_TREBLE_RATIO][i] = 1;
    }
    for (int ch = 0; ch < 2; ch++) {
        for (int i = 0; i < 4; i++) {
            if (!reverb_reserve_line(v, &v->diffuser[ch][i], ceil(rate * diffusion_seconds[ch][i]), true))
                return false;
        }
        if (!reverb_reserve_line(v, &v->early[ch], ceil(rate * 0.16) + 1, false))
            return false;
    }
    v->storage = calloc(v->storage_samples, sizeof(float));
    if (!v->storage)
        return false;
    volatile unsigned char *pages = (volatile unsigned char *)v->storage;
    size_t bytes = v->storage_samples * sizeof(float);
    for (size_t offset = 0; offset < bytes; offset += 4096)
        pages[offset] = 0;
    pages[bytes - 1] = 0;
    float *at = v->storage;
    for (int i = 0; i < 8; i++) {
        v->tank[i].data = at;
        at += v->tank[i].length;
    }
    for (int ch = 0; ch < 2; ch++) {
        for (int i = 0; i < 4; i++) {
            v->diffuser[ch][i].data = at;
            at += v->diffuser[ch][i].length;
        }
        v->early[ch].data = at;
        at += v->early[ch].length;
    }
    v->motion_phase[0] = -0.43;
    v->motion_phase[1] = 0.37;
    v->motion_velocity[0] = fmin(4 * 0.173 / rate, 1.0 / 64);
    v->motion_velocity[1] = -fmin(4 * 0.271 / rate, 1.0 / 64);
    v->motion_cos[0] = v->motion_cos[1] = 1;
    return true;
}

static void reverb_reset(stereo_reverb *v) {
    memset(v->iceverb_history, 0, sizeof(v->iceverb_history));
    v->iceverb_feedback = 0;
    v->iceverb_feed = 0;
    v->iceverb_level = 0;
    for (int i = 0; i < 8; i++) {
        v->tank[i].cursor = v->tank[i].valid = 0;
        v->damping[i] = v->bass_state[i] = 0;
    }
    for (int ch = 0; ch < 2; ch++) {
        for (int i = 0; i < 4; i++) {
            v->diffuser[ch][i].cursor = v->diffuser[ch][i].valid = 0;
        }
        v->early[ch].cursor = v->early[ch].valid = 0;
        v->input_low[ch] = v->input_high[ch] = 0;
    }
}

static void reverb_prepare_room_reflections(stereo_reverb *v, double size) {
    // Measured first samples from the archived impulse with an input of 2^22.
    static const double measured[][5] = {
        {0, -59496, -33332, -44832, -78184},
        {0.01, -478936, -346622, -409085, -557420},
        {0.02, -944652, -744603, -841295, -1055849},
        {0.04, -1523441, -1285693, -1402863, -1648530},
        {0.075, -1781790, -1568510, -1674979, -1889923},
        {0.1, -1747014, -1559103, -1653330, -1841049},
        {0.2, -1368336, -1248538, -1309085, -1426911},
        {0.4, -877426, -810189, -844334, -909841},
        {0.49, -751229, -695224, -723693, -778152},
    };
    size = fmin(size, 0.49);
    int upper = 1;
    while (size > measured[upper][0])
        ++upper;
    const double *below = measured[upper - 1], *above = measured[upper];
    double progress = (size - below[0]) / (above[0] - below[0]);
    double normalisation = 4194304 * v->input_hp * v->input_lp;
    for (int path = 0; path < 4; path++) {
        double first_sample = below[path + 1] + (above[path + 1] - below[path + 1]) * progress;
        v->coefficient_target[REVERB_FIRST_REFLECTION_GAIN][path] = first_sample / normalisation;
    }
}

static void reverb_prepare_iceverb(stereo_reverb *v, double x) {
    // Wet gains measured at semitone steps from MIDI note 39 through 116.
    static const double levels[] = {
        0.6855618, 0.6956767, 0.7063074, 0.7174539, 0.7291203, 0.7413106, 0.7540261, 0.7672707,
        0.7810460, 0.7953544, 0.8102000, 0.8255829, 0.8415068, 0.8579748, 0.8749865, 0.8925461,
        0.9106549, 0.9293156, 0.9485294, 0.9682992, 0.9886274, 1.0095128, 1.0309608, 1.0529714,
        1.0755470, 1.0986892, 1.1223980, 1.1466786, 1.1715297, 1.1969539, 1.2229542, 1.2495289,
        1.2766820, 1.3044151, 1.3327293, 1.3326573, 1.3325853, 1.3325121, 1.3324374, 1.3323601,
        1.3322828, 1.3322028, 1.3321215, 1.3320389, 1.3319535, 1.3318669, 1.3317789, 1.3328906,
        1.3329107, 1.3329226, 1.3329307, 1.3329372, 1.3329413, 1.3329467, 1.3329506, 1.3329533,
        1.3329573, 1.3329600, 1.3329626, 1.3329653, 1.3329653, 1.3329667, 1.3329679, 1.3329693,
        1.3329706, 1.3329719, 1.3329732, 1.3153723, 1.2988912, 1.2835096, 1.2692052, 1.2559565,
        1.2437409, 1.2325357, 1.2130300, 1.1996999, 1.1863699, 1.1730399,
    };
    double note_offset = 77 * x;
    unsigned lower = (unsigned)fmin(76, note_offset);
    double level = levels[lower] + (note_offset - lower) * (levels[lower + 1] - levels[lower]);
    double frequency = 440 * exp2((note_offset - 30) / 12);
    v->iceverb_angle_target = 2 * M_PI * fmin(0.45, frequency / v->rate);
    v->iceverb_color_gain = 2 * level;
}

static void reverb_iceverb_coefficients(stereo_reverb *v) {
    double angle = v->iceverb_angle;
    double squared = angle * angle;
    // Use polynomial approximations in the reference's frequency range.
    double sine = angle <= 1 ? angle * (1 + squared * (-0.166667 + squared * (0.00833333 + squared *
        (-0.000198409 + squared * (0.0000027525 - squared * 0.0000000239))))) : sin(angle);
    double cosine = angle <= 1 ? 1 + squared * (-0.49992299 + squared * (0.04166660 + squared *
        (-0.00138884 + squared * (0.0000247609 - squared * 0.0000002605)))) : cos(angle);
    double alpha = 0.132 * sine, inverse_a0 = 1 / (1 + alpha);
    v->iceverb_band = alpha * inverse_a0;
    v->iceverb_pole = 2 * cosine * inverse_a0;
    v->iceverb_second_pole = (alpha - 1) * inverse_a0;
}

static void reverb_prepare(stereo_reverb *v, double x, bool ice, unsigned smoothing) {
    x = isfinite(x) ? fmax(0, fmin(1, x)) : 0.5;
    if (ice) {
        reverb_prepare_iceverb(v, x);
        return;
    }
    if (!v->prepared) {
        v->input_hp = exp(-2 * M_PI * 110 / v->rate);
        v->input_lp = 1 - exp(-2 * M_PI * fmin(v->rate * 0.4, 12000) / v->rate);
        double bass = tan(M_PI * fmin(v->rate * 0.35, 220) / v->rate);
        double treble = tan(M_PI * fmin(v->rate * 0.35, 6500) / v->rate);
        v->bass_pole = bass / (1 + bass);
        v->treble_pole = treble / (1 + treble);
        v->predelay = (unsigned)fmax(1, round(v->rate * (5987.0 / 44100)));
        for (int destination = 0; destination < 2; destination++)
            for (int source = 0; source < 2; source++)
                v->reflections[destination][source] = (unsigned)fmax(
                    1, round(v->rate * room_reflection_frames[destination][source] / 44100));
        static const double early_seconds[3] = {0.0031, 0.0089, 0.0173};
        for (int i = 0; i < 3; i++) {
            v->early_taps[i] = (unsigned)fmax(1, round(v->rate * early_seconds[i]));
        }
        v->prepared = true;
    }
    reverb_prepare_room_reflections(v, x);
    v->decay_seconds = 0.35 * pow(24, x);
    v->bass_decay_seconds = fmin(1.8, v->decay_seconds * (0.62 - 0.20 * x));
    v->treble_decay_seconds = fmin(2.0, v->decay_seconds * (0.40 - 0.12 * x));
    v->early_target = 0.70 * (1 - 0.30 * x);
    v->early_step = smoothing ? (v->early_target - v->early_gain) / smoothing : 0;
    if (!smoothing)
        v->early_gain = v->early_target;
    for (int i = 0; i < 8; i++) {
        double delay = v->room_lengths[i] / v->rate;
        double attenuation = 6.907755278982137 * delay;
        double gain = exp(-attenuation / v->decay_seconds);
        v->coefficient_target[REVERB_MID_GAIN][i] = gain;
        v->coefficient_target[REVERB_INJECTION_GAIN][i] = sqrt(fmax(0, 1 - gain * gain));
        v->coefficient_target[REVERB_BASS_RATIO][i] =
            exp(-attenuation * (1 / v->bass_decay_seconds - 1 / v->decay_seconds));
        v->coefficient_target[REVERB_TREBLE_RATIO][i] =
            exp(-attenuation * (1 / v->treble_decay_seconds - 1 / v->decay_seconds));
    }
    for (int parameter = 0; parameter < REVERB_COEFFICIENT_COUNT; parameter++) {
        for (int i = 0; i < 8; i++) {
            double target = v->coefficient_target[parameter][i];
            v->coefficient_step[parameter][i] = smoothing ? (target - v->coefficient[parameter][i]) / smoothing : 0;
            if (!smoothing)
                v->coefficient[parameter][i] = target;
        }
    }
    v->coefficient_remaining = smoothing;
}

static double reverb_read(const reverb_line *line, unsigned back) {
    if (!back || back > line->length || line->valid < back)
        return 0;
    unsigned at = line->cursor >= back ? line->cursor - back : line->cursor + line->length - back;
    return line->data[at];
}

static void reverb_write(reverb_line *line, double value) {
    line->data[line->cursor] = (float)(fabs(value) < 1e-24 ? 0 : value);
    if (++line->cursor == line->length)
        line->cursor = 0;
    if (line->valid < line->length)
        line->valid++;
}

static double reverb_allpass(reverb_line *line, unsigned delay, double input, double gain) {
    double delayed = reverb_read(line, delay);
    double output = delayed - gain * input;
    reverb_write(line, input + gain * output);
    return output;
}

static void reverb_step_coefficients(stereo_reverb *v) {
    if (!v->coefficient_remaining)
        return;
    if (!--v->coefficient_remaining) {
        for (int parameter = 0; parameter < REVERB_COEFFICIENT_COUNT; parameter++) {
            for (int i = 0; i < 8; i++) {
                v->coefficient[parameter][i] = v->coefficient_target[parameter][i];
            }
        }
        v->early_gain = v->early_target;
    } else {
        for (int parameter = 0; parameter < REVERB_COEFFICIENT_COUNT; parameter++) {
            for (int i = 0; i < 8; i++) {
                v->coefficient[parameter][i] += v->coefficient_step[parameter][i];
            }
        }
        v->early_gain += v->early_step;
    }
}

static void reverb_step_motion(stereo_reverb *v) {
    if (!v->motion_remaining) {
        for (int i = 0; i < 8; i++) {
            if (fabs(v->damping[i]) < 1e-24)
                v->damping[i] = 0;
            if (fabs(v->bass_state[i]) < 1e-24)
                v->bass_state[i] = 0;
        }
        for (int ch = 0; ch < 2; ch++) {
            if (fabs(v->input_low[ch]) < 1e-24)
                v->input_low[ch] = 0;
            if (fabs(v->input_high[ch]) < 1e-24)
                v->input_high[ch] = 0;
        }
        for (int i = 0; i < 2; i++) {
            double phase = v->motion_phase[i] + v->motion_velocity[i] * 32;
            if (phase > 1) {
                phase = 2 - phase;
                v->motion_velocity[i] = -v->motion_velocity[i];
            } else if (phase < -1) {
                phase = -2 - phase;
                v->motion_velocity[i] = -v->motion_velocity[i];
            }
            v->motion_phase[i] = phase;
            double position = phase * (1.5 - 0.5 * phase * phase);
            double angle = position * 0.055;
            double square = angle * angle;
            double scale = 1 / (1 + square);
            v->motion_cos_target[i] = (1 - square) * scale;
            v->motion_sin_target[i] = 2 * angle * scale;
            v->motion_cos_step[i] = (v->motion_cos_target[i] - v->motion_cos[i]) / 32;
            v->motion_sin_step[i] = (v->motion_sin_target[i] - v->motion_sin[i]) / 32;
        }
        v->motion_remaining = 32;
    }
    if (!--v->motion_remaining) {
        for (int i = 0; i < 2; i++) {
            v->motion_cos[i] = v->motion_cos_target[i];
            v->motion_sin[i] = v->motion_sin_target[i];
        }
    } else {
        for (int i = 0; i < 2; i++) {
            v->motion_cos[i] += v->motion_cos_step[i];
            v->motion_sin[i] += v->motion_sin_step[i];
        }
    }
}

static double reverb_iceverb_follow(double current, double target, double blend) {
    double difference = target - current;
    return fabs(difference) < 1e-10 ? target : current + blend * difference;
}

static void reverb_process_iceverb(stereo_reverb *v, const double input[2], double output[2], bool enabled, double amount) {
    double blend = v->iceverb_blend;
    if (v->iceverb_angle != v->iceverb_angle_target) {
        v->iceverb_angle = reverb_iceverb_follow(v->iceverb_angle, v->iceverb_angle_target, blend);
        reverb_iceverb_coefficients(v);
    }
    v->iceverb_feed = reverb_iceverb_follow(v->iceverb_feed, enabled ? 0.509994924 : 0, blend);
    v->iceverb_level = reverb_iceverb_follow(v->iceverb_level, amount * v->iceverb_color_gain, blend);
    double b = v->iceverb_band, a1 = v->iceverb_pole, a2 = v->iceverb_second_pole;
    double value = (input[0] + input[1]) * v->iceverb_feed;
    for (int stage = 0; stage < 2; stage++) {
        iceverb_filter *history = &v->iceverb_history[stage];
        double filtered = b * (value - history->input[1]) + a1 * history->output[0] + a2 * history->output[1];
        history->input[1] = history->input[0];
        history->input[0] = value;
        history->output[1] = history->output[0];
        value = fabs(filtered) > 1e-24 ? filtered : 0;
        history->output[0] = value;
    }
    for (int stage = 0; stage < 2; stage++)
        value = reverb_allpass(&v->tank[stage], v->iceverb_lengths[stage], value, -0.5);
    value += 0.858944 * v->iceverb_feedback;
    for (int stage = 2; stage < 5; stage++)
        value = reverb_allpass(&v->tank[stage], v->iceverb_lengths[stage], value, -0.5);
    output[0] = v->iceverb_level * value;
    value = reverb_allpass(&v->tank[5], v->iceverb_lengths[5], value, -0.5);
    v->iceverb_feedback = reverb_read(&v->tank[6], v->iceverb_lengths[6]);
    reverb_write(&v->tank[6], value);
    output[1] = v->iceverb_level * 1.2 * v->iceverb_feedback;
}

static void reverb_process(stereo_reverb *v, const double input[2], double output[2]) {
    static const double diffusion[4] = {0.62, 0.60, 0.57, 0.53};
    static const double early_weight[3] = {0.065, 0.045, 0.035};
    static const double left_sign[8] = {1, 1, -1, -1, 1, -1, 1, -1};
    static const double right_sign[8] = {1, -1, 1, -1, -1, -1, 1, 1};
    double diffused[2], early[2], delayed[8], feedback[8];
    reverb_step_coefficients(v);
    reverb_step_motion(v);
    double reflections[2] = {0};
    const double *gain = v->coefficient[REVERB_FIRST_REFLECTION_GAIN];
    for (int destination = 0; destination < 2; destination++)
        for (int source = 0; source < 2; source++)
            reflections[destination] += gain[2 * destination + source] *
                reverb_read(&v->early[source], v->reflections[destination][source]);
    for (int ch = 0; ch < 2; ch++) {
        v->input_high[ch] = (1 - v->input_hp) * input[ch] + v->input_hp * v->input_high[ch];
        double high = input[ch] - v->input_high[ch];
        v->input_low[ch] += v->input_lp * (high - v->input_low[ch]);
        reverb_line *line = &v->early[ch];
        double predelayed = reverb_read(line, v->predelay);
        early[ch] = 0;
        for (int i = 0; i < 3; i++) {
            early[ch] += reverb_read(line, v->predelay + v->early_taps[i]) * early_weight[i];
        }
        reverb_write(line, v->input_low[ch]);
        for (int i = 0; i < 4; i++) {
            reverb_line *diffuser = &v->diffuser[ch][i];
            predelayed = reverb_allpass(diffuser, diffuser->length, predelayed, diffusion[i]);
        }
        diffused[ch] = predelayed;
        early[ch] = early[ch] * v->early_gain + reflections[ch];
    }
    for (int i = 0; i < 8; i++) {
        delayed[i] = reverb_read(&v->tank[i], v->room_lengths[i]);
        double change = (delayed[i] - v->damping[i]) * v->treble_pole;
        double low = v->damping[i] + change;
        v->damping[i] = low + change;
        double shaped = low + v->coefficient[REVERB_TREBLE_RATIO][i] * (delayed[i] - low);
        change = (shaped - v->bass_state[i]) * v->bass_pole;
        low = v->bass_state[i] + change;
        v->bass_state[i] = low + change;
        shaped += (v->coefficient[REVERB_BASS_RATIO][i] - 1) * low;
        feedback[i] = shaped * v->coefficient[REVERB_MID_GAIN][i];
    }
    for (unsigned stride = 1; stride < 8; stride *= 2) {
        for (unsigned base = 0; base < 8; base += stride * 2) {
            for (unsigned j = 0; j < stride; j++) {
                double a = feedback[base + j], b = feedback[base + j + stride];
                feedback[base + j] = a + b;
                feedback[base + j + stride] = a - b;
            }
        }
    }
    for (int i = 0; i < 2; i++) {
        int a_index = i * 2, b_index = i * 2 + 5;
        double a = feedback[a_index], b = feedback[b_index];
        feedback[a_index] = v->motion_cos[i] * a - v->motion_sin[i] * b;
        feedback[b_index] = v->motion_sin[i] * a + v->motion_cos[i] * b;
    }
    double left = 0, right = 0;
    for (int i = 0; i < 8; i++) {
        double excitation = (diffused[0] * left_sign[i] + diffused[1] * right_sign[i]) * 0.25 *
                            v->coefficient[REVERB_INJECTION_GAIN][i];
        reverb_write(&v->tank[i], feedback[i] * 0.3535533905932738 + excitation);
        left += delayed[i] * left_sign[i];
        right += delayed[i] * right_sign[i];
    }
    output[0] = left * 0.25 + early[0];
    output[1] = right * 0.25 + early[1];
}

#endif

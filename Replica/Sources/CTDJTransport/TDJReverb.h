#ifndef TDJ_REVERB_H
#define TDJ_REVERB_H
#define TDJ_REVERB_NATIVE_NETWORK 1

#include <limits.h>
#include <stdint.h>

// Delay lengths include the reference renderer's 64-frame feedback step.
static const unsigned room_delay_frames[] = {7549, 7121, 6719, 6343, 5987, 5653, 5333, 5023};
static const unsigned iceverb_delay_frames[] = {763, 227, 2202, 763, 368, 819, 2662};

typedef struct {
    float *data;
    unsigned length, cursor, valid;
} reverb_line;

typedef struct {
    double input[2], output[2];
} iceverb_filter;

typedef struct {
    float *storage, *room_returns;
    size_t storage_samples;
    reverb_line tank[8];
    unsigned room_lengths[8], iceverb_lengths[7];
    double room_poles[8], room_feedback[8], room_previous_sum[2];
    double room_gain[8], room_output_gain, room_feed_grid, room_feed_step;
    unsigned room_feed, room_feed_target, room_feed_remaining, room_quantum;
    unsigned room_return_cursor, room_return_valid;
    double rate;
    double iceverb_angle, iceverb_angle_target, iceverb_color_gain, iceverb_blend;
    double iceverb_band, iceverb_pole, iceverb_second_pole, iceverb_level, iceverb_feed;
    iceverb_filter iceverb_history[2];
    double iceverb_feedback;
} stereo_reverb;

static bool reverb_init(stereo_reverb *v, double rate) {
    if (!v || !isfinite(rate) || rate <= 0)
        return false;
    v->rate = rate;
    v->iceverb_blend = 1 - pow(0.99, 44100 / rate);
    double quantum = fmax(1, round(rate * 64 / 44100));
    if (quantum > UINT_MAX)
        return false;
    v->room_quantum = (unsigned)quantum;
    size_t max_samples = SIZE_MAX / sizeof(float);
    if ((size_t)v->room_quantum > max_samples / 8)
        return false;
    v->storage_samples = (size_t)v->room_quantum * 8;
    double room_pole = exp(-2 * M_PI * 5000 / 44100);
    for (int i = 0; i < 8; i++) {
        double room_length = fmax(1, round(rate * room_delay_frames[i] / 44100) - quantum);
        double iceverb_length = i < 7 ? fmax(1, round(rate * iceverb_delay_frames[i] / 44100)) : 0;
        double capacity = fmax(room_length, iceverb_length);
        if (capacity > UINT_MAX || capacity > max_samples - v->storage_samples)
            return false;
        v->room_lengths[i] = (unsigned)room_length;
        v->room_poles[i] = room_pole * room_delay_frames[i] / room_delay_frames[0];
        if (i < 7)
            v->iceverb_lengths[i] = (unsigned)iceverb_length;
        v->tank[i].length = (unsigned)capacity;
        v->storage_samples += v->tank[i].length;
    }
    v->room_feed_step = fmin(255, 44100 / rate);
    v->storage = calloc(v->storage_samples, sizeof(float));
    if (!v->storage)
        return false;
    volatile unsigned char *pages = (volatile unsigned char *)v->storage;
    size_t bytes = v->storage_samples * sizeof(float);
    for (size_t offset = 0; offset < bytes; offset += 4096)
        pages[offset] = 0;
    pages[bytes - 1] = 0;
    v->room_returns = v->storage;
    float *at = v->storage + (size_t)v->room_quantum * 8;
    for (int i = 0; i < 8; i++) {
        v->tank[i].data = at;
        at += v->tank[i].length;
    }
    return true;
}

static void reverb_reset(stereo_reverb *v) {
    memset(v->iceverb_history, 0, sizeof(v->iceverb_history));
    v->iceverb_feedback = 0;
    v->iceverb_feed = 0;
    v->iceverb_level = 0;
    memset(v->room_feedback, 0, sizeof(v->room_feedback));
    memset(v->room_previous_sum, 0, sizeof(v->room_previous_sum));
    v->room_feed = v->room_feed_target = v->room_feed_remaining = 0;
    v->room_return_cursor = v->room_return_valid = 0;
    for (int i = 0; i < 8; i++)
        v->tank[i].cursor = v->tank[i].valid = 0;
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

static void reverb_prepare(stereo_reverb *v, double x, bool ice) {
    x = isfinite(x) ? fmax(0, fmin(1, x)) : 0.5;
    if (ice) {
        reverb_prepare_iceverb(v, x);
        return;
    }
    double seconds = fmin(10, 0.2 + 20 * x);
    double decay = -6.90775527898214 / (44100 * seconds);
    for (int i = 0; i < 8; i++) {
        double gain = (v->room_poles[i] - 1) * 0.353553390593274 * exp(decay * room_delay_frames[i]);
        v->room_gain[i] = gain;
    }
    // The output gain uses the nominal delay before it is rounded to a prime length.
    v->room_output_gain = -4 * expm1(2 * decay * 7552);
}

static void reverb_set_room_feed(stereo_reverb *v, double amount) {
    unsigned target = (unsigned)(32767.0f * (float)amount);
    if (v->room_feed_target == target)
        return;
    if (v->room_feed_remaining) {
        v->room_feed = (unsigned)v->room_feed_grid << 7;
        v->room_feed_remaining = 0;
    }
    v->room_feed_target = target;
}

static double reverb_next_room_feed(stereo_reverb *v) {
    if (!v->room_feed_remaining) {
        if (v->room_feed == v->room_feed_target)
            return v->room_feed == 32767 ? 1 : (double)v->room_feed / 32768;
        v->room_feed_grid = v->room_feed >> 7;
        v->room_feed_remaining = v->room_quantum;
    }
    // The original slews on the eight-bit gain grid and settles to Q15 between slews.
    double amount = (unsigned)v->room_feed_grid / 256.0;
    double target = v->room_feed_target >> 7;
    if (v->room_feed_grid < target)
        v->room_feed_grid = fmin(target, v->room_feed_grid + v->room_feed_step);
    else if (v->room_feed_grid > target)
        v->room_feed_grid = fmax(target, v->room_feed_grid - v->room_feed_step);
    if (!--v->room_feed_remaining)
        v->room_feed = v->room_feed_grid == target ? v->room_feed_target : (unsigned)v->room_feed_grid << 7;
    return amount;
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
    static const unsigned input_channels[] = {0, 1, 1, 0, 1, 0, 0, 1};
    static const unsigned feedback_rows[] = {4, 2, 6, 1, 5, 3, 7, 0};
    double feedback[8];
    // The current return uses feedback prepared one block earlier.
    float *pending = v->room_returns + (size_t)v->room_return_cursor * 8;
    bool prepared = v->room_return_valid == v->room_quantum;
    for (int i = 0; i < 8; i++) {
        double delayed = reverb_read(&v->tank[i], v->room_lengths[i]);
        double filtered = v->room_poles[i] * v->room_feedback[i] + v->room_gain[i] * delayed;
        v->room_feedback[i] = fabs(filtered) > 1e-24 ? filtered : 0;
        feedback[i] = prepared ? pending[i] : 0;
        pending[i] = (float)v->room_feedback[i];
    }
    if (++v->room_return_cursor == v->room_quantum)
        v->room_return_cursor = 0;
    if (!prepared)
        v->room_return_valid++;
    for (int channel = 0; channel < 2; channel++) {
        double summed = feedback[channel] + feedback[channel + 2] + feedback[channel + 4] + feedback[channel + 6];
        output[channel] = v->room_output_gain * (summed - v->room_poles[0] * v->room_previous_sum[channel]);
        v->room_previous_sum[channel] = summed;
    }
    // The signed feedback matrix uses a permuted eight-point Hadamard transform.
    for (unsigned stride = 1; stride < 8; stride *= 2) {
        for (unsigned base = 0; base < 8; base += stride * 2) {
            for (unsigned j = 0; j < stride; j++) {
                double a = feedback[base + j], b = feedback[base + j + stride];
                feedback[base + j] = a + b;
                feedback[base + j + stride] = a - b;
            }
        }
    }
    for (int i = 0; i < 8; i++)
        reverb_write(&v->tank[i], input[input_channels[i]] + feedback[feedback_rows[i]]);
}

#endif

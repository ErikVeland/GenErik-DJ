#ifndef TDJ_EFFECTS_H
#define TDJ_EFFECTS_H
#include "TDJReverb.h"

typedef struct {
    double level;
    unsigned target;
    bool moving;
} effect_gain_slew;

typedef struct {
    float rate_scale;
    double gain_step, b0, a1, a2;
    double previous_input[2], previous_output[2];
    int history_size, initial_delay, cursor, written, input_end, input_origin;
    int64_t input_position, feedback_position, input_step, feedback_step;
    int64_t period, phase;
    unsigned quantum, block_remaining, chunk_remaining, chunk_length;
    effect_gain_slew dry, wet;
    bool active;
} flanger_state;

static void flanger_reset(flanger_state *v) {
    // The written count invalidates both histories without clearing the shared buffer.
    v->cursor = v->initial_delay;
    v->input_end = v->initial_delay;
    v->written = 0;
    v->input_position = v->feedback_position = 0;
    v->phase = 0;
    v->dry = (effect_gain_slew){32767, 32767, false};
    v->wet = (effect_gain_slew){0};
    v->block_remaining = v->chunk_remaining = 0;
    v->active = false;
    memset(v->previous_input, 0, sizeof(v->previous_input));
    memset(v->previous_output, 0, sizeof(v->previous_output));
}

static void flanger_init(flanger_state *v, double rate) {
    v->rate_scale = (float)(rate / 44100);
    v->history_size = (int)fmax(3, round(511 * v->rate_scale));
    v->initial_delay = (int)fmax(1, round(88 * v->rate_scale));
    v->quantum = (unsigned)fmax(1, round(128 * v->rate_scale));
    v->gain_step = fmin(32768, 128 * 44100 / rate);
    double angle = 2 * M_PI * fmin(150, rate * 0.45) / rate;
    double alpha = sin(angle) * 0.5;
    double cosine = cos(angle);
    double scale = 16777216;
    v->b0 = trunc(scale * (1 + cosine) / (2 * (1 + alpha))) / scale;
    v->a1 = trunc(scale * 2 * cosine / (1 + alpha)) / scale;
    v->a2 = trunc(-scale * (1 - alpha) / (1 + alpha)) / scale;
    flanger_reset(v);
}

static void fx_gain_target(effect_gain_slew *gain, float amount) {
    unsigned target = (unsigned)(amount * 32767.0f);
    if (gain->target != target) {
        gain->target = target;
        gain->level = (unsigned)gain->level & ~127u;
        gain->moving = true;
    }
}

static double fx_gain_next(effect_gain_slew *gain, double step, bool block_end) {
    if (!gain->moving)
        return gain->target >= 32640 ? 1 : gain->target / 32768.0;
    unsigned level = (unsigned)gain->level & ~127u;
    double target = gain->target & ~127u;
    gain->level += fmax(-step, fmin(step, target - gain->level));
    if (block_end && gain->level == target) {
        gain->level = gain->target;
        gain->moving = false;
    }
    return level / 32768.0;
}

#include "TDJLoFi.h"
#include "TDJReverseGrain.h"

static void flanger_begin_block(flanger_state *v, bool enabled, double amount, unsigned frames) {
    float y = enabled ? (float)amount : 0;
    fx_gain_target(&v->dry, 1.0f - y);
    fx_gain_target(&v->wet, 0.75f * y);
    v->block_remaining = frames;
    v->chunk_remaining = 0;
    v->active = frames && (enabled || v->wet.level >= 1);
}

static bool flanger_has_mix(const flanger_state *v) {
    return v->wet.level > 0 || v->dry.moving;
}

enum { flanger_fraction_bits = 19, flanger_fraction_unit = 1 << flanger_fraction_bits };

static void flanger_begin_chunk(flanger_state *v) {
#pragma clang fp contract(off)
    unsigned frames = v->block_remaining < v->quantum ? v->block_remaining : v->quantum;
    float phase = (float)v->phase / (float)v->period;
    float triangle = phase < 0.25f ? 4 * phase
                     : phase > 0.75f ? 4 * phase - 4
                     : phase > 0.25f && phase < 0.75f ? 2 - 4 * phase
                                                      : 0;
    // The archived triangle returns zero at the exact quarter boundaries.
    float tap = fmaxf(1, (88.0f - 72.0f * ((triangle + 1.0f) * 0.5f)) * v->rate_scale);
    int feedback_lag = (v->cursor + v->history_size + 1 - (int)(v->feedback_position >> flanger_fraction_bits)) %
                       v->history_size;
    v->input_step = (int64_t)(((frames + (v->input_end - tap)) / frames) * flanger_fraction_unit);
    v->feedback_step = (int64_t)(((frames + (feedback_lag - tap)) / frames) * flanger_fraction_unit);
    v->input_origin = v->cursor - v->input_end;
    v->chunk_remaining = v->chunk_length = frames;
}

static int flanger_wrap(int at, int size) {
    if (at < 0)
        at += size;
    else if (at >= size)
        at -= size;
    if ((unsigned)at >= (unsigned)size) {
        at %= size;
        if (at < 0)
            at += size;
    }
    return at;
}

static double flanger_sample(const flanger_state *v, const float *buffer, int at, int channel) {
    if (v->written < v->history_size) {
        int distance = v->cursor - at;
        if (distance < 0 || (!distance && channel))
            distance += v->history_size;
        if (distance > v->written)
            return 0;
    }
    return buffer[2 * at + channel];
}

static double flanger_read(const flanger_state *v, const float *buffer, int64_t position, int origin, int channel) {
    int at = flanger_wrap(origin + (int)(position >> flanger_fraction_bits), v->history_size);
    int next = at + 1 == v->history_size ? 0 : at + 1;
    unsigned fraction = (unsigned)((uint64_t)position >> 4) & 32767u;
    double a = flanger_sample(v, buffer, at, channel);
    double b = flanger_sample(v, buffer, next, channel);
    return (a * (32767u - fraction) + b * fraction) / 32768.0;
}

static void flanger_process(flanger_state *v, float *buffer, double *l, double *r) {
    if (!v->block_remaining)
        return;
    if (!v->active) {
        // Short callbacks can finish the wet fade first. Finish the dry fade without moving the tap.
        if (v->dry.moving) {
            double dry = fx_gain_next(&v->dry, v->gain_step, !--v->block_remaining);
            *l *= dry;
            *r *= dry;
        }
        return;
    }
    if (!v->chunk_remaining)
        flanger_begin_chunk(v);
    unsigned offset = v->chunk_length - v->chunk_remaining;
    int64_t input_position = v->input_position + offset * v->input_step;
    // The wet path reads the left input. The second lane stores its feedback.
    buffer[2 * v->cursor] = (float)*l;
    double input = flanger_read(v, buffer, input_position, v->input_origin, 0);
    double feedback = flanger_read(v, buffer, v->feedback_position, 0, 1);
    double echo = input + 0.90625 * feedback;
    buffer[2 * v->cursor + 1] = (float)echo;
    v->cursor = flanger_wrap(v->cursor + 1, v->history_size);
    if (v->written < v->history_size)
        v->written++;
    double filtered = v->b0 * (echo - 2 * v->previous_input[0] + v->previous_input[1]) +
                      v->a1 * v->previous_output[0] + v->a2 * v->previous_output[1];
    v->previous_input[1] = v->previous_input[0];
    v->previous_input[0] = echo;
    v->previous_output[1] = v->previous_output[0];
    v->previous_output[0] = filtered;
    bool block_end = !--v->block_remaining;
    double dry = fx_gain_next(&v->dry, v->gain_step, block_end);
    double wet = filtered * fx_gain_next(&v->wet, v->gain_step, block_end);
    *l = *l * dry + wet;
    *r = *r * dry + wet;
    v->feedback_position += v->feedback_step;
    if (!--v->chunk_remaining) {
        // Keep the fractional input cursor when the next chunk moves its origin.
        input_position += v->input_step;
        int consumed = (int)(input_position >> flanger_fraction_bits) - 1;
        v->input_end += (int)v->chunk_length;
        if (consumed > 0) {
            v->input_end -= consumed;
            v->input_position = input_position - (int64_t)consumed * flanger_fraction_unit;
        }
        int64_t wrap = (int64_t)(v->history_size + 1) * flanger_fraction_unit;
        if (v->feedback_position >= wrap)
            v->feedback_position -= wrap;
        v->phase += v->chunk_length;
        if (v->phase >= v->period)
            v->phase %= v->period;
    }
}

typedef struct {
    double bar, gain_step, edge_gain;
    int64_t period, pending_period, open_frames, elapsed, remaining;
    unsigned align_frames, align_length, edge, block_remaining;
    uint32_t noise;
    state_filter noise_filter;
    effect_gain_slew dry, wet;
    bool enabled, active;
} gater_state;

double tdj_gater_period_beats(double x) {
    static const double divisions[] = {1, 0.5, 0.25, 0.125};
    unsigned band = (unsigned)((float)fmin(1, fmax(0, x)) * 4);
    return divisions[band < 4 ? band : 3];
}

static void gater_reset(gater_state *g) {
    g->elapsed = g->remaining = 0;
    g->dry = (effect_gain_slew){32767, 32767, false};
    g->wet = (effect_gain_slew){0};
    g->noise_filter.integrator1[0] = g->noise_filter.integrator2[0] = 0;
    g->noise = UINT32_C(72791231);
    g->align_frames = g->align_length;
    g->block_remaining = 0;
    g->active = g->enabled = false;
}

static void gater_init(gater_state *g, double rate) {
    g->gain_step = fmin(32768, 128 * 44100 / rate);
    g->edge = (unsigned)fmax(1, round(256 * rate / 44100));
    g->edge_gain = 32767.0 / g->edge;
    g->align_length = (unsigned)(10 * rate);
    gater_reset(g);
}

static void gater_prepare(gater_state *g, double rate, double bpm, double x, bool changed_x) {
    double bar = rate * 240 / fmax(1, bpm);
    if (g->bar != bar) {
        g->bar = bar;
        g->align_frames = g->align_length;
    }
    g->pending_period = (int64_t)fmax(1, floor(bar) * (tdj_gater_period_beats(x) * 0.25));
    if (!changed_x)
        return;
    double center = fmin(rate * 0.48, 200 * pow(80, (float)x));
    // Keep the low-pass response and use integrator state for stable cutoff changes.
    state_filter *filter = &g->noise_filter;
    ramp_set(&filter->frequency, tan(M_PI * center / rate), 0);
    ramp_set(&filter->damping, 1.0 / 8, 0);
    filter_step(filter);
}

static void gater_set_period(gater_state *g, int64_t period) {
    g->period = period;
    g->open_frames = (int64_t)fmax(2 * g->edge, (int64_t)(2.0f * (float)period / 3));
    g->pending_period = 0;
}

static void gater_begin_block(gater_state *g, bool enabled, double amount, unsigned frames) {
    float y = enabled ? (float)amount : 0;
    fx_gain_target(&g->dry, 1 - y);
    fx_gain_target(&g->wet, y);
    if (enabled && !g->enabled) {
        if (g->pending_period)
            gater_set_period(g, g->pending_period);
        g->elapsed = g->remaining = 0;
    }
    g->enabled = enabled;
    g->active = frames && (enabled || g->wet.level >= 1);
    g->block_remaining = frames;
    g->align_frames = g->align_frames > frames ? g->align_frames - frames : 0;
}

static bool gater_has_mix(const gater_state *g) {
    return g->wet.level > 0 || g->dry.moving;
}

static int64_t fx_next_grid_edge(double bar, int64_t frame, int64_t period) {
    double bar_index = floor(frame / bar);
    int64_t bar_start = (int64_t)(bar_index * bar);
    int64_t step = (frame - bar_start) / period + 1;
    if (step * period + period > (int64_t)bar)
        return (int64_t)((bar_index + 1) * bar);
    return bar_start + step * period;
}

static void gater_start_pulse(gater_state *g, double beat) {
    int64_t frame = llround(beat * g->bar * 0.25);
    int64_t next = g->pending_period;
    if (next == g->period)
        g->pending_period = next = 0;
    if (next && g->align_frames) {
        // After a clock change, wait for a full pulse on the requested grid.
        int64_t duration = fx_next_grid_edge(g->bar, frame, next) - frame;
        int64_t quarter = next / 4;
        if (next - quarter < duration && duration < next + quarter) {
            gater_set_period(g, next);
            g->remaining = duration;
        } else {
            g->remaining = g->period;
        }
    } else if (next) {
        float ratio = (float)next / (float)g->period;
        bool multiple = (ratio > 1.99 && ratio < 2.01) || (ratio > 3.98 && ratio < 4.02);
        int64_t bar_start = (int64_t)(floor(frame / g->bar) * g->bar);
        int64_t offset = (frame - bar_start) % next;
        if (!multiple || offset == 0 || next <= offset + g->edge / 8)
            gater_set_period(g, next);
    }
    if (!g->remaining) {
        int64_t next_edge = fx_next_grid_edge(g->bar, frame, g->period);
        if (next_edge - frame < g->period / 2)
            next_edge = fx_next_grid_edge(g->bar, next_edge, g->period);
        g->remaining = next_edge > frame ? next_edge - frame : g->period;
    }
    g->elapsed = 0;
}

static void gater_process(gater_state *g, double beat, double *l, double *r) {
    if (!g->block_remaining)
        return;
    bool block_end = !--g->block_remaining;
    if (!g->active && !g->dry.moving)
        return;
    double dry = fx_gain_next(&g->dry, g->gain_step, block_end);
    if (!g->active) {
        *l *= dry;
        *r *= dry;
        return;
    }
    if (!g->remaining)
        gater_start_pulse(g, beat);
    int64_t age = g->elapsed++;
    int64_t before_close = g->open_frames - age;
    int64_t edge = age < before_close ? age : before_close;
    double gate = edge <= 0 ? 0 : edge >= g->edge ? 32767 : (int)(edge * g->edge_gain);
    gate /= 32768;
    g->remaining--;

    // Shape procedurally generated noise with the same gate as the stereo signal.
    g->noise = g->noise * UINT32_C(1664525) + UINT32_C(1013904223);
    double noise = (g->noise >> 8) * (gate / (8 * 16777216.0));
    double filtered = filter_sample(&g->noise_filter, noise, 0);

    double wet = fx_gain_next(&g->wet, g->gain_step, block_end);
    double mix = dry + gate * wet;
    double texture = filtered * wet;
    *l = *l * mix + texture;
    *r = *r * mix + texture;
}

typedef struct {
    unsigned position;
    double level;
    bool playing, attacking, releasing;
} beatmasher_reader;

typedef struct {
    double bar, envelope_step, amount;
    unsigned history_size, history_cursor, history_written;
    unsigned capture_size, captured, skip, until_pulse, period;
    unsigned block_size, block_remaining, blend_wait, reader;
    bool held, latched, release, clock_changed;
    effect_gain_slew dry, wet;
    beatmasher_reader readers[2];
} beatmasher_state;

static void beatmasher_reset(beatmasher_state *m) {
    m->history_cursor = m->history_written = m->captured = 0;
    m->skip = m->until_pulse = m->reader = m->block_remaining = m->blend_wait = 0;
    m->held = m->latched = m->release = false;
    m->readers[0] = m->readers[1] = (beatmasher_reader){0};
    m->dry = (effect_gain_slew){32767, 32767, false};
    m->wet = (effect_gain_slew){0};
}

static void beatmasher_init(beatmasher_state *m, double rate, unsigned capacity) {
    m->history_size = (unsigned)fmin(capacity - 1, floor(rate * 0.5) + 1);
    m->capture_size = capacity - m->history_size;
    m->envelope_step = fmin(256, 44100 / rate);
    beatmasher_reset(m);
}

static void beatmasher_prepare(beatmasher_state *m, double rate, double bpm, double divisions) {
    double bar = rate * 240 / fmax(30, bpm);
    float nominal = (float)floor(bar) * (float)(divisions * 0.25);
    unsigned period = (unsigned)fmax(1, fmin(m->capture_size, fmin(6 * rate, fmax(1600 * rate / 44100, nominal))));
    m->clock_changed |= bar != m->bar || period != m->period;
    m->period = period;
    m->bar = bar;
}

static void beatmasher_press(beatmasher_state *m, float *buffer, int64_t frame) {
    int64_t bar_start = (int64_t)(floor(frame / m->bar) * m->bar);
    unsigned phase = (unsigned)(frame - bar_start);
    unsigned cell = (unsigned)fmax(1, floor(m->bar / 8));
    unsigned prefix = phase % cell;
    m->captured = 0;
    m->reader = 0;
    m->readers[0] = m->readers[1] = (beatmasher_reader){0};
    m->latched = m->release = false;
    if (prefix > cell / 2 || prefix > m->history_written || prefix >= m->capture_size) {
        m->skip = m->until_pulse = cell - prefix;
        return;
    }
    m->skip = 0;
    m->until_pulse = m->period - phase % m->period;
    unsigned first = (m->history_cursor + m->history_size - prefix) % m->history_size;
    unsigned count = m->history_size - first;
    if (count > prefix)
        count = prefix;
    float *capture = buffer + 2 * m->history_size;
    memcpy(capture, buffer + 2 * first, count * 2 * sizeof(float));
    memcpy(capture + 2 * count, buffer, (prefix - count) * 2 * sizeof(float));
    m->captured = prefix;
}

static void beatmasher_release_reader(beatmasher_reader *reader, double step) {
    if (reader->playing && !reader->releasing) {
        reader->level = fmax(0, reader->level - step);
        reader->releasing = true;
    }
}

static void beatmasher_begin_audio(beatmasher_state *m, float *buffer, bool enabled, float y, double beat) {
    int64_t frame = llround(beat * m->bar * 0.25);
    for (unsigned index = 0; index < 2; index++) {
        if (m->readers[index].level == 256)
            m->readers[index].attacking = false;
    }
    if (enabled && !m->held)
        beatmasher_press(m, buffer, frame);
    else if (!enabled && m->held) {
        m->release = m->latched;
        for (unsigned index = 0; index < 2; index++) {
            if (!m->readers[index].attacking)
                beatmasher_release_reader(&m->readers[index], m->envelope_step);
        }
        m->latched = false;
    } else if (enabled && m->latched && m->clock_changed) {
        m->until_pulse = (unsigned)fmax(0, fx_next_grid_edge(m->bar, frame, m->period) - frame);
    }
    m->held = enabled;
    m->clock_changed = false;
    bool enters_this_block = enabled && !m->latched && m->until_pulse < m->block_size;
    unsigned lead = (unsigned)ceil(256 / m->envelope_step);
    // A longer callback can start the mix fade too far ahead of the first reader.
    m->blend_wait = enters_this_block && m->until_pulse > lead ? m->until_pulse - lead + 1 : 0;
    float wet = enabled && (m->latched || (enters_this_block && !m->blend_wait)) ? y : 0;
    fx_gain_target(&m->dry, 1 - wet);
    fx_gain_target(&m->wet, wet);
}

static void beatmasher_sample(beatmasher_state *m, float *buffer, bool enabled, double beat, double *l, double *r) {
    if (!m->block_remaining)
        return;
    if (m->block_remaining == m->block_size)
        beatmasher_begin_audio(m, buffer, enabled, (float)m->amount, beat);
    bool block_end = !--m->block_remaining;
    if (m->blend_wait && !--m->blend_wait) {
        fx_gain_target(&m->dry, 1 - (float)m->amount);
        fx_gain_target(&m->wet, (float)m->amount);
    }
    buffer[2 * m->history_cursor] = (float)*l;
    buffer[2 * m->history_cursor + 1] = (float)*r;
    if (++m->history_cursor == m->history_size)
        m->history_cursor = 0;
    if (m->history_written < m->history_size)
        m->history_written++;
    if (!m->held && !m->release)
        return;

    float *capture = buffer + 2 * m->history_size;
    if (m->skip && m->held)
        m->skip--;
    else if (m->captured < m->capture_size) {
        capture[2 * m->captured] = (float)*l;
        capture[2 * m->captured + 1] = (float)*r;
        m->captured++;
    }
    if (m->held && !m->until_pulse) {
        beatmasher_release_reader(&m->readers[m->reader], m->envelope_step);
        m->reader ^= 1;
        m->readers[m->reader] = (beatmasher_reader){.playing = true, .attacking = true};
        // The first wait belongs to the selected capture. Later repeats follow the bar grid.
        int64_t frame = llround(beat * m->bar * 0.25);
        int64_t duration = m->latched ? fx_next_grid_edge(m->bar, frame, m->period) - frame : m->period;
        m->until_pulse = (unsigned)fmax(1, duration);
        m->latched = true;
    }
    if (m->held)
        m->until_pulse--;

    double repeated[2] = {0, 0};
    for (unsigned index = 0; index < 2; index++) {
        beatmasher_reader *reader = &m->readers[index];
        if (!reader->playing)
            continue;
        double level = 32767.0 / 32768;
        if (reader->attacking || reader->releasing)
            level *= fmin(255, (unsigned)reader->level) / 256.0;
        unsigned position = reader->position++;
        repeated[0] += level * (position < m->captured ? capture[2 * position] : *l);
        repeated[1] += level * (position < m->captured ? capture[2 * position + 1] : *r);
        if (reader->releasing) {
            reader->level = fmax(0, reader->level - m->envelope_step);
            reader->playing = reader->level > 0;
        } else {
            reader->level = fmin(256, reader->level + m->envelope_step);
        }
    }
    double dry = fx_gain_next(&m->dry, m->envelope_step * 128, block_end);
    double wet = fx_gain_next(&m->wet, m->envelope_step * 128, block_end);
    *l = dry * *l + wet * repeated[0];
    *r = dry * *r + wet * repeated[1];
    if (m->release && !m->dry.moving && !m->wet.moving)
        m->release = false;
}

// Independent processors for the deck FX slots.
static bool fx_is_dedicated_filter(int kind) {
    return kind == TDJ_EFFECT_HIGH_PASS || kind == TDJ_EFFECT_LOW_PASS;
}

static float fx_filter_log_range(float lower, float upper, float t) {
#pragma clang fp contract(off)
    float from = (float)log2(lower);
    float to = (float)log2(upper);
    return (float)exp2(from + (to - from) * t);
}

static void fx_filter_prepare(state_filter *f, double rate, bool high_pass, float x, float y, unsigned smoothing) {
    float cutoff = high_pass ? ((double)x < 0.01 ? 10.0f : fx_filter_log_range(100, 20000, x))
                             : fx_filter_log_range(20000, 60, 1.0f - (1.0f - x));
    float q = fx_filter_log_range(0.25f, 6, y);
    double limit = (float)(rate / 2.01);
    double g = tan(M_PI * fmin(cutoff, limit) / rate);
    double k = 1.0 / q;
    if (!smoothing || g != f->frequency.target)
        ramp_set(&f->frequency, g, smoothing);
    if (!smoothing || k != f->damping.target)
        ramp_set(&f->damping, k, smoothing);
    ramp_set(&f->highpass, high_pass, 0);
    if (!smoothing)
        filter_step(f);
}

static void fx_filter_enable(ramp *wet, double rate, bool enabled) {
    if (wet->target != enabled) {
        // Complementary gains keep level continuous across render callbacks.
        unsigned frames = (unsigned)fmax(1, round(rate * 256 / 44100));
        ramp_set(wet, enabled ? 1 : 0, frames);
    }
}

typedef struct {
    double delay, drift, age, step;
} transpose_reader;

enum { TRANSPOSE_RETUNE_BLOCK = 512 };

typedef struct {
    float *buffer;
    unsigned capacity, cursor, written;
    int kind, cached_kind;
    bool enabled, free_delay, cached_free_delay;
    bool dotted_delay, cached_dotted_delay;
    double x, y, phase;
    double cached_x, cached_y, cached_bpm, frames_per_beat, gate_multiplier;
    unsigned distance;
    unsigned smoothing, transition;
    double previous[2], transition_from[2];
    ramp wet;
    flanger_state flanger;
    stereo_reverb reverb;
    ramp reverb_return;
    unsigned reverb_tail_frames, reverb_tail_fade;
    bool reverb_was_enabled, reverb_tail_active;
    ramp delay_feed;
    unsigned delay_tail_frames;
    double delay_feedback, delay_b0, delay_a1, delay_a2, delay_history[2][2];
    unsigned tap_distance, tap_next, tap_fade, tap_length;
    gater_state gater;
    beatmasher_state beatmasher;
    state_filter filter;
    digital_lofi_state lofi;
    bool dormant;
    unsigned grain_history_frames, grain_fade_frames, grain_until_retune, grain_mix_remaining;
    bool grain_initial_neutral, grain_has_engaged;
    double grain_phase, grain_pad, grain_tuned_pad, grain_pad_blend, grain_step, grain_frames_per_ms;
    double grain_gain_step;
    effect_gain_slew grain_dry, grain_wet;
    ramp grain_mix, grain_ratio, grain_window;
    transpose_reader grain[2];
    reverse_grain reverse;
} performance_fx;

static void fx_clear_grain_history(performance_fx *f) {
    f->grain_phase = 0;
    f->grain_dry = (effect_gain_slew){32767, 32767, false};
    f->grain_wet = (effect_gain_slew){0};
    f->grain_mix_remaining = 0;
    f->grain_has_engaged = false;
    ramp_set(&f->grain_mix, 0, 0);
    f->cursor = 0;
    f->written = 0;
}

static bool fx_init(performance_fx *f, double rate) {
    f->capacity = (unsigned)ceil(rate * 8) + 2;
    size_t bytes = (size_t)f->capacity * 2 * sizeof(float);
    f->buffer = calloc(1, bytes);
    if (!f->buffer)
        return false;
    // Fault writable pages on the allocating thread, not at first FX engagement.
    volatile unsigned char *pages = (volatile unsigned char *)f->buffer;
    for (size_t offset = 0; offset < bytes; offset += 4096)
        pages[offset] = 0;
    pages[bytes - 1] = 0;
    f->x = 0.5;
    f->y = 0.5;
    f->cached_x = NAN;
    f->cached_bpm = NAN;
    f->cached_kind = -1;
    if (!reverb_init(&f->reverb, rate)) {
        free(f->buffer);
        f->buffer = NULL;
        return false;
    }
    f->smoothing = (unsigned)fmax(1, rate * 0.005);
    f->tap_length = (unsigned)fmax(2, rate * 0.025);
    f->grain_history_frames = (unsigned)fmax(1, round(rate * 0.156));
    f->grain_fade_frames = (unsigned)fmax(1, round(rate * 0.1));
    f->grain_gain_step = fmin(32768, 128 * 44100 / rate);
    f->grain_pad_blend = 1 - pow(0.99, 44100 / rate);
    f->grain_frames_per_ms = rate * 0.001;
    fx_clear_grain_history(f);
    flanger_init(&f->flanger, rate);
    lofi_reset(&f->lofi, rate);
    reverse_init(&f->reverse, rate, f->capacity);
    gater_init(&f->gater, rate);
    beatmasher_init(&f->beatmasher, rate, f->capacity);
    double delay_angle = 2 * M_PI * 100 / rate;
    double delay_cosine = cos(delay_angle);
    double delay_alpha = sin(delay_angle) * 0.5;
    double delay_a0 = 1 + delay_alpha;
    f->delay_b0 = (1 + delay_cosine) / (2 * delay_a0);
    f->delay_a1 = 2 * delay_cosine / delay_a0;
    f->delay_a2 = -(1 - delay_alpha) / delay_a0;
    filter_parameters(&f->filter, rate, 0, 0, 0);
    f->dormant = true;
    return true;
}
static void fx_destroy(performance_fx *f) {
    free(f->buffer);
    free(f->reverb.storage);
}
static bool fx_transpose_has_mix(const performance_fx *f) {
    return f->kind == TDJ_EFFECT_TRANSPOSE_STRETCH && (f->grain_wet.level > 0 || f->grain_dry.moving);
}

static void fx_transition(performance_fx *f) {
    bool room_active = f->kind == TDJ_EFFECT_REVERB && !f->dormant;
    bool flanger_active = f->kind == TDJ_EFFECT_FLANGER && flanger_has_mix(&f->flanger);
    bool gater_active = f->kind == TDJ_EFFECT_GATER && gater_has_mix(&f->gater);
    bool beatmasher_active = f->kind == TDJ_EFFECT_BEATMASHER && f->beatmasher.wet.level > 0;
    bool lofi_active = f->kind == TDJ_EFFECT_DIGITAL_LOFI && lofi_has_mix(&f->lofi);
    if (f->wet.value <= 0 && !lofi_active && !flanger_active && !gater_active && !beatmasher_active && !room_active &&
        !fx_transpose_has_mix(f) &&
        !(f->reverb_tail_active && f->reverb_return.value > 0))
        return;
    f->transition = f->smoothing;
    f->transition_from[0] = f->previous[0];
    f->transition_from[1] = f->previous[1];
}
static void fx_finish_output(performance_fx *f, double *l, double *r) {
    if (f->transition) {
        double previous_weight = (double)(f->transition - 1) / f->smoothing;
        *l += (f->transition_from[0] - *l) * previous_weight;
        *r += (f->transition_from[1] - *r) * previous_weight;
        f->transition--;
    }
    f->previous[0] = *l;
    f->previous[1] = *r;
}
static void fx_clear_processing_state(performance_fx *f) {
    if (f->kind == TDJ_EFFECT_FLANGER)
        flanger_reset(&f->flanger);
    memset(f->filter.integrator1, 0, sizeof(f->filter.integrator1));
    memset(f->filter.integrator2, 0, sizeof(f->filter.integrator2));
    f->dormant = true;
    if (f->kind == TDJ_EFFECT_DIGITAL_LOFI)
        lofi_reset(&f->lofi, f->lofi.rate);
    ramp_set(&f->delay_feed, 0, 0);
    f->delay_tail_frames = 0;
    memset(f->delay_history, 0, sizeof(f->delay_history));
    f->tap_distance = f->tap_next = f->tap_fade = 0;
    if (f->kind == TDJ_EFFECT_GATER)
        gater_reset(&f->gater);
    if (f->kind == TDJ_EFFECT_BEATMASHER)
        beatmasher_reset(&f->beatmasher);
    reverb_reset(&f->reverb);
    ramp_set(&f->reverb_return, 0, 0);
    f->reverb_tail_frames = 0;
    f->reverb_was_enabled = false;
    f->reverb_tail_active = false;
    fx_clear_grain_history(f);
    if (f->kind == TDJ_EFFECT_REVERSE_GRAIN) {
        reverse_reset(&f->reverse);
        f->cached_kind = -1;
    }
}
static void fx_reset(performance_fx *f) {
    // Constant-time invalidation. Reads remain silent until their delay history exists.
    // Stale samples are overwritten incrementally as the ring advances.
    fx_transition(f);
    f->cursor = 0;
    f->written = 0;
    fx_clear_processing_state(f);
}
static void fx_new_track(performance_fx *f) {
    if (f->kind == TDJ_EFFECT_TRANSPOSE_STRETCH) {
        fx_clear_grain_history(f);
        f->transition = 0;
    }
    if (f->kind == TDJ_EFFECT_REVERSE_GRAIN) {
        reverse_reset(&f->reverse);
        ramp_set(&f->wet, 0, 0);
        f->cached_kind = -1;
        f->transition = 0;
    }
    if (f->kind == TDJ_EFFECT_DIGITAL_LOFI)
        lofi_clear_history(&f->lofi);
    if (f->kind == TDJ_EFFECT_BEATMASHER) {
        beatmasher_reset(&f->beatmasher);
        f->transition = 0;
        f->previous[0] = f->previous[1] = 0;
    }
}
double tdj_flanger_period_beats(double x) {
    static const double beats[] = {64, 32, 16, 8, 4, 2, 1.5, 1, 0.75, 0.5, 0.25};
    unsigned index = (unsigned)((float)fmin(1, fmax(0, x)) * 11.0f);
    return beats[index < 11 ? index : 10];
}
double tdj_beatmasher_period_beats(double x) {
    static const double beats[] = {4, 2, 1, 0.5, 0.25, 0.125};
    unsigned band = (unsigned)((float)fmin(1, fmax(0, x)) * 6.0f);
    return beats[band < 6 ? band : 5];
}
// The two sides of the Transpose pad share unity near the centre.
static const float transpose_down[] = {
    0, 0, -1, -2, -3, -4, -5, -7, -8, -9, -10, -11, -12,
    -16, -20, -24, -28, -32, -36, -40, -44, -48, -52, -56, -60,
};
static const float transpose_up[] = {
    0, 0, 1, 1.5f, 2, 2.5f, 3, 3.5f, 4, 4.5f, 5, 5.5f, 6,
    6.5f, 7, 7.5f, 8, 8.5f, 9, 9.5f, 10, 10.5f, 11, 11.5f, 12,
};

double tdj_transpose_semitones(double x) {
#pragma clang fp contract(off)
    if (!isfinite(x) || x < 0 || x > 1)
        return NAN;
    float signed_x = (float)x * 2 - 1;
    float position = fabsf(signed_x) * 24;
    unsigned lower = (unsigned)position;
    const float *steps = signed_x < 0 ? transpose_down : transpose_up;
    float semitones = steps[lower];
    if (lower < 24)
        semitones += (steps[lower + 1] - semitones) * (position - lower);
    float quarter_steps = roundf(semitones * 4);
    return quarter_steps == 0 ? 0 : quarter_steps * 0.25;
}

double tdj_transpose_position(double semitones) {
    if (!isfinite(semitones) || semitones < -60 || semitones > 12)
        return NAN;
    if (semitones == 0)
        return 0.5;
    bool down = semitones < 0;
    double amount = fabs(semitones);
    const float *steps = down ? transpose_down : transpose_up;
    unsigned lower = 1;
    while (lower < 23 && fabsf(steps[lower + 1]) < amount)
        lower++;
    double distance = (amount - fabsf(steps[lower])) / (fabsf(steps[lower + 1]) - fabsf(steps[lower]));
    return 0.5 + (down ? -1 : 1) * (lower + distance) / 48.0;
}

static void fx_transpose_retune(performance_fx *f, unsigned frames) {
    double x = f->grain_pad;
    f->grain_tuned_pad = x;
    double ratio = exp2(tdj_transpose_semitones(x) / 12);
    double milliseconds = 80 + (0.5 - x) * (x <= 0.5 ? 132 : 70);
    double window = fmax(2, f->grain_frames_per_ms * milliseconds);
    ramp_set(&f->grain_ratio, ratio, fabs(f->grain_ratio.value - ratio) > 1e-6 ? frames : 0);
    ramp_set(&f->grain_window, window, fabs(f->grain_window.value - window) > 0.001 ? frames : 0);
    f->grain_step = 1 / f->grain_window.value;
}

static void fx_transpose_follow_pad(performance_fx *f) {
    if (f->grain_pad != f->grain_tuned_pad || f->grain_window.remaining || f->grain_ratio.remaining)
        fx_transpose_retune(f, f->grain_fade_frames);
}

static void fx_prepare(performance_fx *f, double rate, double bpm) {
    if (fx_is_dedicated_filter(f->kind)) {
        bool same_filter = f->cached_kind == f->kind;
        if (!same_filter || f->cached_x != f->x || f->cached_y != f->y) {
            unsigned smoothing = same_filter && f->wet.value > 0 ? f->smoothing : 0;
            fx_filter_prepare(&f->filter, rate, f->kind == TDJ_EFFECT_HIGH_PASS,
                              (float)f->x, (float)f->y, smoothing);
            f->cached_x = f->x;
            f->cached_y = f->y;
            f->cached_kind = f->kind;
        }
        return;
    }
    if (f->cached_x == f->x && f->cached_bpm == bpm && f->cached_kind == f->kind &&
        f->cached_free_delay == f->free_delay && f->cached_dotted_delay == f->dotted_delay)
        return;
    double previous_x = f->cached_x;
    int previous_kind = f->cached_kind;
    f->cached_x = f->x;
    f->cached_bpm = bpm;
    f->cached_kind = f->kind;
    f->cached_free_delay = f->free_delay;
    if (f->cached_dotted_delay != f->dotted_delay) {
        f->cached_dotted_delay = f->dotted_delay;
        memset(f->delay_history, 0, sizeof(f->delay_history));
    }
    if (f->kind == TDJ_EFFECT_REVERB || f->kind == TDJ_EFFECT_ICEVERB) {
        if (previous_x != f->x || previous_kind != f->kind)
            reverb_prepare(&f->reverb, f->x, f->kind == TDJ_EFFECT_ICEVERB);
        return;
    }
    f->frames_per_beat = rate * 60 / fmax(30, bpm);
    if (f->kind == TDJ_EFFECT_FLANGER) {
        flanger_state *v = &f->flanger;
        float bar = (float)floor(rate * 240 / fmax(1, bpm));
        int64_t period = (int64_t)fmaxf(1, bar * (float)(tdj_flanger_period_beats(f->x) * 0.25));
        if (v->period && v->period != period)
            v->phase = (int64_t)(((float)v->phase / (float)v->period) * (float)period);
        v->period = period;
        return;
    }
    if (f->kind == TDJ_EFFECT_GATER) {
        gater_prepare(&f->gater, rate, bpm, f->x, previous_x != f->x || previous_kind != f->kind);
        return;
    }
    if (f->kind == TDJ_EFFECT_BEATMASHER) {
        beatmasher_prepare(&f->beatmasher, rate, bpm, tdj_beatmasher_period_beats(f->x));
        return;
    }
    if (f->kind == TDJ_EFFECT_DIGITAL_LOFI)
        return;
    if (f->kind == TDJ_EFFECT_REVERSE_GRAIN) {
        reverse_prepare(&f->reverse, rate, bpm, f->x);
        return;
    }
    if (f->kind == TDJ_EFFECT_TRANSPOSE_STRETCH) {
        if (previous_kind != f->kind) {
            f->grain_initial_neutral = tdj_transpose_semitones(f->x) == 0;
            f->grain_pad = 0;
            fx_transpose_retune(f, 0);
        } else if (f->grain_initial_neutral && previous_x != f->x && tdj_transpose_semitones(f->x) != 0)
            f->grain_initial_neutral = false;
        return;
    }
    f->gate_multiplier = exp2(round(f->x * 4));
    double delay = f->kind == TDJ_EFFECT_DELAY && f->free_delay ? rate * 0.025 * pow(80, f->x)
                                                                : f->frames_per_beat * f->gate_multiplier * 0.25;
    if (f->dotted_delay) {
        delay = fmin(rate * (65536.0 / 44100), floor(rate * 240 / fmax(1, bpm)) * (3.0 / 16));
        f->delay_feedback = (int)(3276.0f + (float)f->x * 22937.0f) / 32768.0;
    }
    unsigned distance = (unsigned)fmax(1, fmin(f->capacity - 1, delay));
    f->distance = distance;
}
#include "TDJDlcEffects.h"

static void fx_begin_block(performance_fx *f, double amount, unsigned frames) {
    if (!frames)
        return;
    if (f->kind == TDJ_EFFECT_FLANGER)
        flanger_begin_block(&f->flanger, f->enabled, amount, frames);
    else if (f->kind == TDJ_EFFECT_GATER)
        gater_begin_block(&f->gater, f->enabled, amount, frames);
    else if (f->kind == TDJ_EFFECT_DIGITAL_LOFI)
        lofi_begin_block(&f->lofi, f->enabled, (float)f->x, (float)amount, frames);
    else if (f->kind == TDJ_EFFECT_TRANSPOSE_STRETCH) {
        fx_transpose_follow_pad(f);
        f->grain_until_retune = frames > TRANSPOSE_RETUNE_BLOCK ? TRANSPOSE_RETUNE_BLOCK : 0;
        float y = f->enabled ? (float)amount : 0;
        fx_gain_target(&f->grain_dry, 1 - y);
        fx_gain_target(&f->grain_wet, y);
        if (f->enabled && !f->grain_has_engaged) {
            // The first touch uses the prepared amount. Later touches keep the current gains.
            f->grain_dry.level = f->grain_dry.target;
            f->grain_wet.level = f->grain_wet.target;
            f->grain_dry.moving = f->grain_wet.moving = false;
            f->grain_has_engaged = true;
        }
        f->grain_mix_remaining = frames;
    } else if (f->kind == TDJ_EFFECT_REVERSE_GRAIN)
        reverse_begin(&f->reverse, &f->wet, f->enabled, amount);
    else if (f->kind == TDJ_EFFECT_BEATMASHER) {
        f->beatmasher.amount = amount;
        f->beatmasher.block_remaining = f->beatmasher.block_size = frames;
    }
}

static void fx_set_room_feed(performance_fx *f, bool enabled, double amount) {
    reverb_set_room_feed(&f->reverb, enabled ? amount : 0);
    if (!enabled && !f->enabled && f->reverb_tail_active && f->y > 0 && amount == 0)
        ramp_set(&f->reverb_return, 0, f->smoothing);
}

static void fx_process_reverb(performance_fx *f, double *l, double *r) {
    bool iceverb = f->kind == TDJ_EFFECT_ICEVERB;
    double previous_wet = f->wet.value;
    if (f->enabled != f->reverb_was_enabled) {
        if (f->enabled) {
            f->reverb_tail_active = false;
            f->reverb_tail_frames = 0;
        } else {
            if (iceverb ? previous_wet > 0 && f->y > 0 : !f->dormant) {
                ramp_set(&f->reverb_return, 1, 0);
                double seconds = iceverb ? 4.5 + 4.603 * f->y : fmin(10, 0.2 + 20 * f->x);
                f->reverb_tail_frames = (unsigned)(f->reverb.rate * seconds);
                // Scale the archive's 256-frame Iceverb fade to the output rate.
                f->reverb_tail_fade = iceverb
                    ? (unsigned)fmax(1, round(256 * f->reverb.rate / 44100))
                    : (unsigned)fmax(1, f->reverb.rate * 0.020);
                f->reverb_tail_active = f->reverb_tail_frames > 0;
            }
        }
        f->reverb_was_enabled = f->enabled;
    }
    double wet = ramp_next(&f->wet);
    if (!f->enabled && wet == 0 && !f->reverb_tail_active) {
        if (!f->dormant)
            fx_clear_processing_state(f);
        fx_finish_output(f, l, r);
        return;
    }
    f->dormant = false;
    double amount = 1;
    if (f->reverb_tail_active) {
        if (iceverb && f->y <= 0 && f->reverb_return.target > 0) {
            ramp_set(&f->reverb_return, 0, f->smoothing);
        } else if (f->reverb_tail_frames <= f->reverb_tail_fade && f->reverb_return.target > 0) {
            ramp_set(&f->reverb_return, 0, f->reverb_tail_frames);
        }
        amount = ramp_next(&f->reverb_return);
    }
    double reverberated[2];
    if (iceverb) {
        double input[2] = {*l, *r};
        reverb_process_iceverb(&f->reverb, input, reverberated, f->enabled, fmin(0.5, f->y));
    } else {
        double feed = reverb_next_room_feed(&f->reverb);
        double input[2] = {*l * feed, *r * feed};
        reverb_process(&f->reverb, input, reverberated);
    }
    *l += amount * reverberated[0];
    *r += amount * reverberated[1];
    fx_finish_output(f, l, r);
    if (f->reverb_tail_active) {
        if (f->reverb_tail_frames)
            f->reverb_tail_frames--;
        if (!f->reverb_tail_frames || f->reverb_return.value == 0) {
            fx_clear_processing_state(f);
        }
    }
}

static bool delay_tap_is_silent(const performance_fx *f, unsigned distance) {
    if (f->written < distance)
        return true;
    unsigned read = (f->cursor + f->capacity - distance) % f->capacity;
    return f->buffer[2 * read] == 0 && f->buffer[2 * read + 1] == 0;
}

// Beat and BPM belong to the deck's grid. Synced decks use the master clock.
static void fx_process(performance_fx *f, double rate, double bpm, double beat, double *l, double *r) {
    (void)rate;
    if (f->kind == TDJ_EFFECT_FLANGER) {
        flanger_process(&f->flanger, f->buffer, l, r);
        fx_finish_output(f, l, r);
        return;
    }
    if (f->kind == TDJ_EFFECT_GATER) {
        gater_process(&f->gater, beat, l, r);
        fx_finish_output(f, l, r);
        return;
    }
    if (f->kind == TDJ_EFFECT_BEATMASHER) {
        beatmasher_sample(&f->beatmasher, f->buffer, f->enabled, beat, l, r);
        fx_finish_output(f, l, r);
        return;
    }
    if (f->kind == TDJ_EFFECT_REVERB || f->kind == TDJ_EFFECT_ICEVERB) {
        fx_process_reverb(f, l, r);
        return;
    }
    if (f->kind == TDJ_EFFECT_DIGITAL_LOFI) {
        lofi_process(&f->lofi, l, r);
        fx_finish_output(f, l, r);
        return;
    }
    if (f->kind == TDJ_EFFECT_REVERSE_GRAIN) {
        reverse_sample(&f->reverse, &f->wet, f->buffer, f->capacity, f->y, l, r);
        fx_finish_output(f, l, r);
        return;
    }
    if (f->kind == TDJ_EFFECT_TRANSPOSE_STRETCH) {
        fx_transpose_process(f, l, r);
        fx_finish_output(f, l, r);
        return;
    }
    (void)bpm;
    double wet = ramp_next(&f->wet);
    if (!f->enabled && wet == 0) {
        if (!f->dormant)
            fx_clear_processing_state(f);
        fx_finish_output(f, l, r);
        return;
    }
    f->dormant = false;
    double samples[2] = {*l, *r};
    unsigned distance = f->distance;
    double delay_feed = 0;
    if (f->kind == TDJ_EFFECT_DELAY) {
        delay_feed = ramp_next(&f->delay_feed);
        if (!f->tap_distance)
            f->tap_distance = distance;
        if (!f->tap_fade && f->tap_distance != distance) {
            if (f->dotted_delay && delay_tap_is_silent(f, f->tap_distance) && delay_tap_is_silent(f, distance)) {
                // Move the quiet read to the new tempo before the next echo arrives.
                f->tap_distance = distance;
            } else {
                f->tap_next = distance;
                f->tap_fade = f->tap_length;
            }
        }
    }
    if (fx_is_dedicated_filter(f->kind) && (f->filter.frequency.remaining || f->filter.damping.remaining))
        filter_step(&f->filter);
    for (int ch = 0; ch < 2; ch++) {
        double dry = samples[ch], past = 0, effect = 0, added = 0;
        bool additive = false;
        if (f->kind == TDJ_EFFECT_DELAY) {
            unsigned old_read = (f->cursor + f->capacity - f->tap_distance) % f->capacity;
            past = f->written >= f->tap_distance ? f->buffer[2 * old_read + ch] : 0;
            if (f->tap_fade) {
                unsigned next_read = (f->cursor + f->capacity - f->tap_next) % f->capacity;
                double next = f->written >= f->tap_next ? f->buffer[2 * next_read + ch] : 0;
                double t = 1 - (double)f->tap_fade / f->tap_length;
                t = t * t * (3 - 2 * t);
                past += (next - past) * t;
            }
            additive = true;
            double feedback = past * 0.5;
            added = past * 0.6;
            if (f->dotted_delay) {
                // The high-pass shapes the feedback. The first repeat passes through directly.
                double *history = f->delay_history[ch];
                double numerator = f->delay_b0 * past;
                double filtered = numerator + history[0];
                double next_first = history[1] - 2 * numerator + f->delay_a1 * filtered;
                double next_second = numerator + f->delay_a2 * filtered;
                history[0] = fabs(next_first) > 1e-20 ? next_first : 0;
                history[1] = fabs(next_second) > 1e-20 ? next_second : 0;
                feedback = filtered * f->delay_feedback;
                added = past;
            }
            f->buffer[2 * f->cursor + ch] = (float)(dry * delay_feed + feedback);
        } else if (fx_is_dedicated_filter(f->kind))
            effect = filter_sample(&f->filter, dry, ch);
        // Echo and space effects add to an untouched dry track. Insert effects replace it by Y.
        samples[ch] = additive ? dry + added * wet : dry + (effect - dry) * wet;
    }
    *l = samples[0];
    *r = samples[1];
    fx_finish_output(f, l, r);
    if (f->delay_tail_frames && !--f->delay_tail_frames)
        ramp_set(&f->wet, 0, f->smoothing);
    if (f->tap_fade && !--f->tap_fade)
        f->tap_distance = f->tap_next;
    f->cursor = (f->cursor + 1) % f->capacity;
    if (f->written < f->capacity)
        f->written++;
}
#endif

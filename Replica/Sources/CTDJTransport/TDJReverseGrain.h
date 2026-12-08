#ifndef TDJ_REVERSE_GRAIN_H
#define TDJ_REVERSE_GRAIN_H
#include <stdint.h>

typedef struct {
    unsigned age, beat_frames, bar_frames, write, available, silent_frames;
    unsigned length, newest, window, maximum_overlap, overlap_frames, fade_frames;
    unsigned history_limit;
    double distance, next_distance, speed, target_speed, follow, overlap;
    bool primed, pressed, captured, releasing;
} reverse_grain;

static void reverse_reset(reverse_grain *v) {
    *v = (reverse_grain){
        .fade_frames = v->fade_frames,
        .maximum_overlap = v->maximum_overlap,
        .history_limit = v->history_limit,
        .follow = v->follow,
        .speed = 0.01,
        .target_speed = 0.01,
    };
}

static void reverse_init(reverse_grain *v, double rate, unsigned capacity) {
    v->fade_frames = (unsigned)fmax(1, round(rate * 256 / 44100));
    v->maximum_overlap = (unsigned)fmax(1, round(rate * 5100 / 44100));
    // Leave enough space to collect new audio during the release fade.
    v->history_limit = capacity > v->fade_frames + 4 ? capacity - v->fade_frames - 4 : capacity;
    v->follow = 1 - pow(0.99, 44100 / rate);
    reverse_reset(v);
}

static unsigned reverse_window(unsigned last_frame, unsigned beat_frames) {
#pragma clang fp contract(off)
    unsigned quantum = beat_frames / 4 + ((beat_frames & 3u) >= 2);
    if (!quantum)
        quantum = 1;
    // The archive chooses a power-of-two count of quarter beats from the valid history.
    unsigned divisions = last_frame / quantum;
    unsigned units = divisions >= 2 ? divisions - 1 : 1;
    unsigned exponent = 31u - (unsigned)__builtin_clz(units);
    float fraction = (float)units / (1u << exponent) - 1;
    float scale = exponent + fraction * (1.34625006f - 0.346246988f * fraction);
    uint64_t window = (uint64_t)quantum << (unsigned)roundf(scale);
    return (unsigned)(window > last_frame ? (window + 1) / 2 : window);
}

static void reverse_prepare(reverse_grain *v, double rate, double bpm, double x) {
    v->beat_frames = (unsigned)fmax(1, floor(rate * 60 / fmax(30, bpm)));
    v->bar_frames = 4 * v->beat_frames;
    v->target_speed = 0.01 + 0.99 * x;
}

static void reverse_begin(reverse_grain *v, ramp *wet, bool enabled, double amount) {
    if (enabled != v->pressed) {
        // Cold touch and lift both begin a fresh capture. A warm touch freezes the available history.
        if (!enabled || !v->primed)
            v->available = v->silent_frames = 0;
        if (!enabled && v->captured)
            v->releasing = true;
        v->pressed = enabled;
    }
    double target = enabled && v->captured && !v->releasing ? amount : 0;
    if (wet->target != target)
        ramp_set(wet, target, v->fade_frames);
}

static void reverse_record(reverse_grain *v, float *buffer, unsigned capacity, double l, double r) {
    if (l != 0 || r != 0) {
        // Start a new history when live input replaces an entirely silent capture.
        if (v->silent_frames == v->available)
            v->available = 0;
        v->silent_frames = 0;
    } else if (v->silent_frames < v->history_limit) {
        v->silent_frames++;
    }
    buffer[2 * v->write] = (float)l;
    buffer[2 * v->write + 1] = (float)r;
    if (++v->write == capacity)
        v->write = 0;
    if (v->available < v->history_limit)
        v->available++;
}

static void reverse_latch(reverse_grain *v, unsigned capacity) {
    v->length = v->available;
    v->newest = v->write ? v->write - 1 : capacity - 1;
    unsigned window = reverse_window(v->length - 1, v->beat_frames);
    unsigned usable = v->length - 1;
    v->window = window < usable ? window : usable;
    unsigned overlap = (v->window + 1) / 2;
    v->overlap_frames = overlap < v->maximum_overlap ? overlap : v->maximum_overlap;
    v->distance = v->next_distance = v->overlap = 0;
    v->captured = true;
}

static unsigned reverse_index(const reverse_grain *v, unsigned capacity, unsigned back) {
    return back <= v->newest ? v->newest - back : v->newest + capacity - back;
}

static void reverse_read(const reverse_grain *v, const float *buffer, unsigned capacity, double distance,
                         double sample[2]) {
    unsigned last = v->length - 1;
    double position = fmin(distance, last);
    unsigned base = (unsigned)position;
    double t = position - base;
    unsigned previous = 2 * reverse_index(v, capacity, base ? base - 1 : 0);
    unsigned centre = 2 * reverse_index(v, capacity, base);
    unsigned next = 2 * reverse_index(v, capacity, base < last ? base + 1 : last);
    unsigned after = 2 * reverse_index(v, capacity, base + 2 < last ? base + 2 : last);
    for (int ch = 0; ch < 2; ch++) {
        double a = buffer[previous + ch], b = buffer[centre + ch];
        double c = buffer[next + ch], d = buffer[after + ch];
        sample[ch] = b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)));
    }
}

static void reverse_sample(reverse_grain *v, ramp *wet, float *buffer, unsigned capacity, double amount,
                           double *l, double *r) {
    if (!v->primed && ++v->age >= v->bar_frames) {
        v->primed = true;
        if (!v->pressed)
            v->available = v->silent_frames = 0;
    }
    double speed_step = v->target_speed - v->speed;
    if (fabs(speed_step) > 1e-10)
        v->speed += speed_step * v->follow;
    else
        v->speed = v->target_speed;

    if (v->releasing && wet->value == 0)
        v->captured = v->releasing = false;
    // Play live audio until both interpolation and the next repeat have valid samples.
    unsigned minimum = reverse_window(0, v->beat_frames);
    if (minimum < 4)
        minimum = 4;
    if (v->pressed && !v->captured && v->primed && v->available >= minimum &&
        v->available > v->silent_frames) {
        reverse_latch(v, capacity);
        ramp_set(wet, amount, v->fade_frames);
    }
    if (!v->captured || v->releasing)
        reverse_record(v, buffer, capacity, *l, *r);
    double mix = ramp_next(wet);
    if (!v->captured)
        return;

    double outgoing[2];
    if (mix > 0)
        reverse_read(v, buffer, capacity, v->distance, outgoing);
    double step = 1.0 / v->overlap_frames;
    if (v->overlap == 0 && v->distance >= v->window - v->overlap_frames * v->speed) {
        v->next_distance = 0;
        v->overlap = step;
    } else if (v->overlap > 0) {
        if (mix > 0) {
            double incoming[2];
            reverse_read(v, buffer, capacity, v->next_distance, incoming);
            double weight = v->overlap * v->overlap * (3 - 2 * v->overlap);
            for (int ch = 0; ch < 2; ch++)
                outgoing[ch] += (incoming[ch] - outgoing[ch]) * weight;
        }
        v->next_distance += v->speed;
        v->overlap += step;
        if (v->overlap >= 1) {
            v->distance = v->next_distance - v->speed;
            v->overlap = 0;
        }
    }
    v->distance += v->speed;
    if (mix > 0) {
        *l += (outgoing[0] - *l) * mix;
        *r += (outgoing[1] - *r) * mix;
    }
}

#endif

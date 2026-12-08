#ifndef TDJ_REVERSE_GRAIN_H
#define TDJ_REVERSE_GRAIN_H
#include <stdint.h>

typedef struct {
    unsigned age, beat_frames, bar_frames, write, available, silent_frames;
    unsigned length, newest, window, maximum_overlap, fade_frames;
    unsigned minimum_capture, idle_overlap, captured_overlap;
    unsigned outgoing, incoming, next_start, overlap_remaining, hop_frames;
    unsigned retune_frames, retune_remaining, overlap_elapsed;
    unsigned history_limit;
    float overlap, overlap_start, overlap_step, overlap_follow, blend, outgoing_weight;
    double speed, grain_speed, target_speed, follow;
    bool primed, pressed, captured, releasing;
} reverse_grain;

static void reverse_reset(reverse_grain *v) {
    *v = (reverse_grain){
        .fade_frames = v->fade_frames,
        .maximum_overlap = v->maximum_overlap,
        .history_limit = v->history_limit,
        .retune_frames = v->retune_frames,
        .follow = v->follow,
        .overlap_follow = v->overlap_follow,
        .speed = 0.01,
        .grain_speed = 0.01,
        .target_speed = 0.01,
    };
}

static void reverse_init(reverse_grain *v, double rate, unsigned capacity) {
    v->fade_frames = (unsigned)fmax(1, round(rate * 256 / 44100));
    v->retune_frames = (unsigned)fmax(1, round(rate * 512 / 44100));
    v->maximum_overlap = (unsigned)fmax(1, round(rate * 5100 / 44100));
    // Leave enough space to collect new audio during the release fade.
    v->history_limit = capacity > v->fade_frames + 4 ? capacity - v->fade_frames - 4 : capacity;
    v->follow = 1 - pow(0.99, 44100 / rate);
    v->overlap_follow = (float)(0.0002 * 44100 / rate);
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

static unsigned reverse_overlap(const reverse_grain *v, unsigned window) {
    unsigned half = (window + 1) / 2;
    return half < v->maximum_overlap ? half : v->maximum_overlap;
}

static void reverse_prepare(reverse_grain *v, double rate, double bpm, double x) {
    v->beat_frames = (unsigned)fmax(1, floor(rate * 60 / fmax(30, bpm)));
    v->bar_frames = 4 * v->beat_frames;
    v->target_speed = 0.01 + 0.99 * x;
    unsigned window = reverse_window(0, v->beat_frames);
    v->minimum_capture = window > 4 ? window : 4;
    v->idle_overlap = reverse_overlap(v, window);
}

static void reverse_begin(reverse_grain *v, ramp *wet, bool enabled, double amount) {
    v->retune_remaining = 0;
    if (enabled != v->pressed) {
        // Cold touch and lift both begin a fresh capture. A warm touch freezes the available history.
        if (!enabled || !v->primed)
            v->available = v->silent_frames = 0;
        if (!enabled && v->captured)
            v->releasing = true;
        v->pressed = enabled;
    }
    double target = enabled && v->captured && !v->releasing ? amount : 0;
    if (wet->target != target) {
        unsigned frames = v->fade_frames;
        // A held pad slews at a fixed gain per frame. Lift keeps the full dry return.
        if (enabled && v->captured && !v->releasing)
            frames = (unsigned)fmax(1, ceil(frames * fabs(target - wet->value)));
        ramp_set(wet, target, frames);
    }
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
    v->captured_overlap = reverse_overlap(v, v->window);
    v->outgoing = v->incoming = v->next_start = v->overlap_remaining = v->hop_frames = 0;
    v->blend = 0;
    v->outgoing_weight = 1;
    v->captured = true;
}

static unsigned reverse_index(const reverse_grain *v, unsigned capacity, unsigned back) {
    return back <= v->newest ? v->newest - back : v->newest + capacity - back;
}

static void reverse_advance_grains(reverse_grain *v) {
    unsigned overlap = (unsigned)fmaxf(1, roundf(v->overlap));
    if (overlap > v->captured_overlap)
        overlap = v->captured_overlap;
    if (!v->hop_frames) {
        v->hop_frames = v->overlap_remaining = overlap;
        return;
    }
    unsigned last = v->length - 1;
    if (v->outgoing < last)
        v->outgoing++;
    if (v->incoming < last)
        v->incoming++;
    if (!--v->overlap_remaining) {
        v->outgoing = v->incoming;
        // Wrap when the next grain would cross the repeat end. Carry its overshoot into both clocks.
        unsigned end = v->next_start + v->hop_frames;
        if (end > v->window) {
            v->next_start = end - v->window;
            v->incoming = v->next_start;
        } else {
            v->incoming = v->next_start;
            v->next_start += (unsigned)round(v->hop_frames * v->grain_speed);
        }
        v->outgoing_weight = v->blend;
        v->hop_frames = v->overlap_remaining = overlap;
    }
    v->blend = fmaxf(0, 1 - v->outgoing_weight * v->overlap_remaining / overlap);
}

static void reverse_sample(reverse_grain *v, ramp *wet, float *buffer, unsigned capacity, double amount,
                           double *l, double *r) {
#pragma clang fp contract(off)
    if (!v->primed && ++v->age >= v->bar_frames) {
        v->primed = true;
        if (!v->pressed)
            v->available = v->silent_frames = 0;
    }
    bool retune = !v->retune_remaining;
    if (retune) {
        // Each control interval holds the smoothed X value for new grains.
        v->grain_speed = v->speed;
        v->retune_remaining = v->retune_frames;
    }
    v->retune_remaining--;
    double speed_step = v->target_speed - v->speed;
    if (fabs(speed_step) > 1e-10)
        v->speed += speed_step * v->follow;
    else
        v->speed = v->target_speed;

    if (v->releasing && wet->value == 0) {
        v->captured = v->releasing = false;
        retune = true;
    }
    // Play live audio until a repeat has enough valid history.
    if (v->pressed && !v->captured && v->primed && v->available >= v->minimum_capture &&
        v->available > v->silent_frames) {
        reverse_latch(v, capacity);
        ramp_set(wet, amount, v->fade_frames);
        retune = true;
    }
    if (retune) {
        unsigned target = v->captured ? v->captured_overlap : v->idle_overlap;
        v->overlap_step = (target - v->overlap) * v->overlap_follow;
        v->overlap_start = v->overlap;
        // The first sample uses the last overlap value before the new ramp advances.
        v->overlap_elapsed = 0;
    }
    v->overlap = v->overlap_start + v->overlap_elapsed * v->overlap_step;
    v->overlap_elapsed++;
    if (!v->captured || v->releasing)
        reverse_record(v, buffer, capacity, *l, *r);
    double mix = ramp_next(wet);
    if (!v->captured)
        return;

    // Lift returns from the last blended source position while recording the next capture.
    if (!v->releasing)
        reverse_advance_grains(v);
    if (mix > 0) {
        unsigned a = 2 * reverse_index(v, capacity, v->outgoing);
        unsigned b = 2 * reverse_index(v, capacity, v->incoming);
        double left = buffer[a] + (buffer[b] - buffer[a]) * v->blend;
        double right = buffer[a + 1] + (buffer[b + 1] - buffer[a + 1]) * v->blend;
        *l += (left - *l) * mix;
        *r += (right - *r) * mix;
    }
}

#endif

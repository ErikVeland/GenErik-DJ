#include "TDJRecordingBlock.h"
#include <stdatomic.h>
#include <stdlib.h>
#include <sched.h>

enum { track_capacity = 4096 };
enum { capture_open = 1u, capture_copying = 2u, capture_armed = 4u };
typedef struct {
    uint64_t generation, start;
    uint32_t observation_order;
    bool active, qualified;
} tracklist_interval;

struct tdj_recording {
    float *samples;
    uint32_t capacity;
    _Atomic uint64_t read, write, dropped;
    _Atomic unsigned gate;
    _Atomic bool failed;
    tdj_recorded_track tracks[track_capacity], tracklist[track_capacity];
    uint32_t track_count;
    uint32_t tracklist_count;
    uint32_t tracklist_observation_count;
    tracklist_interval intervals[4];
    uint64_t last_generation[4];
    bool tracks_overflowed, tracklist_overflowed;
};
static void prepare_storage_pages(tdj_recording *r) {
    // Touch all capture storage before enabling the audio producer.
    volatile float *samples = r->samples;
    for (size_t i = 0; i < (size_t)r->capacity * 2; i += 256)
        samples[i] = 0;
    volatile tdj_recorded_track *tracks = r->tracks;
    volatile tdj_recorded_track *tracklist = r->tracklist;
    for (uint32_t i = 0; i < track_capacity; ++i) {
        tracks[i].generation = 0;
        tracklist[i].generation = 0;
    }
}
tdj_recording *tdj_recording_create(uint32_t capacity) {
    if (!capacity)
        return NULL;
    tdj_recording *r = calloc(1, sizeof(*r));
    if (!r)
        return NULL;
    r->samples = calloc((size_t)capacity * 2, sizeof(float));
    if (!r->samples) {
        free(r);
        return NULL;
    }
    r->capacity = capacity;
    atomic_init(&r->read, 0);
    atomic_init(&r->write, 0);
    atomic_init(&r->dropped, 0);
    atomic_init(&r->gate, 0);
    atomic_init(&r->failed, false);
    prepare_storage_pages(r);
    return r;
}
void tdj_recording_destroy(tdj_recording *r) {
    if (r) {
        free(r->samples);
        free(r);
    }
}
static void reset_capture(tdj_recording *r) {
    prepare_storage_pages(r);
    atomic_store(&r->read, 0);
    atomic_store(&r->write, 0);
    atomic_store(&r->dropped, 0);
    atomic_store(&r->failed, false);
    r->track_count = 0;
    r->tracklist_count = 0;
    r->tracklist_observation_count = 0;
    for (unsigned i = 0; i < 4; ++i) {
        r->last_generation[i] = 0;
        r->intervals[i] = (tracklist_interval){0};
    }
    r->tracks_overflowed = false;
    r->tracklist_overflowed = false;
}
void tdj_recording_start(tdj_recording *r) {
    reset_capture(r);
    atomic_store_explicit(&r->gate, capture_open, memory_order_release);
}
void tdj_recording_arm_start(tdj_recording *r) {
    atomic_store_explicit(&r->gate, capture_armed, memory_order_release);
}
void tdj_recording_start_armed(tdj_recording *r) {
    reset_capture(r);
    unsigned expected = capture_armed;
    atomic_compare_exchange_strong_explicit(&r->gate, &expected, capture_open, memory_order_release, memory_order_relaxed);
}
void tdj_recording_request_stop(tdj_recording *r) {
    atomic_fetch_and_explicit(&r->gate, ~(unsigned)(capture_open | capture_armed), memory_order_acq_rel);
}
void tdj_recording_stop(tdj_recording *r) {
    tdj_recording_request_stop(r);
    while (atomic_load_explicit(&r->gate, memory_order_acquire) & capture_copying)
        sched_yield();
}
bool tdj_recording_is_capturing(const tdj_recording *r) {
    return (atomic_load_explicit(&r->gate, memory_order_relaxed) & capture_open) != 0;
}
void tdj_recording_push(tdj_recording *r, uint32_t frames, const float *left, const float *right) {
    tdj_recording_push_tracks(r, frames, left, right, NULL, NULL);
}
void tdj_recording_push_tracks(tdj_recording *r, uint32_t frames, const float *left, const float *right,
                               const uint64_t generations[2], const uint32_t offsets[2]) {
    tdj_recording_push_decks(r, frames, left, right, generations, offsets, 2);
}
void tdj_recording_push_decks(tdj_recording *r, uint32_t frames, const float *left, const float *right,
                              const uint64_t *generations, const uint32_t *offsets, unsigned decks) {
    tdj_recording_push_capture(r, frames, left, right, generations, offsets, decks, NULL);
}
static void update_tracklist(tdj_recording *r, const tdj_recording_tracklist_input *input, uint64_t frame, unsigned decks) {
    for (unsigned i = 0; i < decks && i < 4; ++i) {
        tracklist_interval *interval = &r->intervals[i];
        uint64_t generation = input->generations[i];
        if (generation != interval->generation)
            *interval = (tracklist_interval){.generation = generation};
        if (!generation || interval->qualified)
            continue;
        if (!(input->active_decks & (1u << i))) {
            interval->active = false;
            continue;
        }
        if (!interval->active) {
            interval->active = true;
            interval->start = frame;
            if (!interval->observation_order)
                interval->observation_order = ++r->tracklist_observation_count;
        }
        if (frame - interval->start <= input->eligibility_frames)
            continue;
        interval->qualified = true;
        if (r->tracklist_count == track_capacity) {
            r->tracklist_overflowed = true;
            continue;
        }
        r->tracklist[r->tracklist_count++] = (tdj_recorded_track){
            .generation = generation, .frame = interval->start, .deck = i,
            .observation_order = interval->observation_order};
    }
}
void tdj_recording_push_capture(tdj_recording *r, uint32_t frames, const float *left, const float *right,
                                const uint64_t *generations, const uint32_t *offsets, unsigned decks,
                                const tdj_recording_tracklist_input *tracklist) {
    tdj_recording_block block = tdj_recording_begin_block(r, frames);
    if (!block.samples)
        return;
    for (uint32_t i = 0; i < block.frames; ++i)
        tdj_recording_write_frame(&block, left[i], right[i]);
    tdj_recording_finish_block(r, &block, generations, offsets, decks, tracklist);
}

tdj_recording_block tdj_recording_begin_block(tdj_recording *r, uint32_t frames) {
    unsigned expected = capture_open;
    if (!r || !frames || atomic_load_explicit(&r->gate, memory_order_relaxed) != expected ||
        !atomic_compare_exchange_strong_explicit(&r->gate, &expected, capture_open | capture_copying,
                                                 memory_order_acquire, memory_order_relaxed))
        return (tdj_recording_block){0};
    uint64_t w = atomic_load_explicit(&r->write, memory_order_relaxed);
    uint64_t rd = atomic_load_explicit(&r->read, memory_order_acquire);
    uint32_t available = r->capacity - (uint32_t)(w - rd);
    if (frames > available) {
        atomic_fetch_add_explicit(&r->dropped, frames - available, memory_order_relaxed);
        // End capture at the first lost frame. Keep the gate owned until the prefix is published.
        atomic_fetch_and_explicit(&r->gate, available ? capture_copying : 0u, memory_order_release);
        if (!available)
            return (tdj_recording_block){0};
        frames = available;
    }
    return (tdj_recording_block){
        .samples = r->samples,
        .next = r->samples + (size_t)(w % r->capacity) * 2,
        .end = r->samples + (size_t)r->capacity * 2,
        .start = w,
        .frames = frames,
    };
}

void tdj_recording_finish_block(tdj_recording *r, const tdj_recording_block *block,
                                const uint64_t *generations, const uint32_t *offsets, unsigned decks,
                                const tdj_recording_tracklist_input *tracklist) {
    if (generations && offsets) {
        for (unsigned i = 0; i < decks && i < 4; ++i) {
            if (!generations[i] || offsets[i] >= block->frames || r->last_generation[i] == generations[i])
                continue;
            r->last_generation[i] = generations[i];
            if (r->track_count == track_capacity) {
                r->tracks_overflowed = true;
                continue;
            }
            r->tracks[r->track_count++] =
                (tdj_recorded_track){.generation = generations[i], .frame = block->start + offsets[i], .deck = i};
        }
    }
    if (tracklist)
        update_tracklist(r, tracklist, block->start, decks);
    atomic_store_explicit(&r->write, block->start + block->frames, memory_order_release);
    atomic_fetch_and_explicit(&r->gate, capture_open, memory_order_release);
}
uint32_t tdj_recording_track_count(const tdj_recording *r) {
    return r->track_count;
}
bool tdj_recording_track(const tdj_recording *r, uint32_t index, tdj_recorded_track *out) {
    if (!out || index >= r->track_count)
        return false;
    *out = r->tracks[index];
    return true;
}
bool tdj_recording_tracks_overflowed(const tdj_recording *r) {
    return r->tracks_overflowed;
}
uint32_t tdj_recording_tracklist_count(const tdj_recording *r) {
    return r->tracklist_count;
}
bool tdj_recording_tracklist_entry(const tdj_recording *r, uint32_t index, tdj_recorded_track *out) {
    if (!out || index >= r->tracklist_count)
        return false;
    *out = r->tracklist[index];
    return true;
}
bool tdj_recording_tracklist_overflowed(const tdj_recording *r) {
    return r->tracklist_overflowed;
}
uint32_t tdj_recording_read(tdj_recording *r, uint32_t capacity, float *left, float *right) {
    uint64_t rd = atomic_load_explicit(&r->read, memory_order_relaxed);
    uint64_t available = atomic_load_explicit(&r->write, memory_order_acquire) - rd;
    uint32_t count = available < capacity ? (uint32_t)available : capacity;
    size_t index = (size_t)(rd % r->capacity) * 2;
    const size_t end = (size_t)r->capacity * 2;
    for (uint32_t i = 0; i < count; ++i) {
        left[i] = r->samples[index];
        right[i] = r->samples[index + 1];
        index += 2;
        if (index == end)
            index = 0;
    }
    atomic_store_explicit(&r->read, rd + count, memory_order_release);
    return count;
}
uint64_t tdj_recording_dropped(tdj_recording *r) {
    return atomic_load(&r->dropped);
}

uint64_t tdj_recording_captured(const tdj_recording *r) {
    return atomic_load_explicit(&r->write, memory_order_acquire);
}

void tdj_recording_mark_failed(tdj_recording *r) {
    atomic_store_explicit(&r->failed, true, memory_order_release);
}
bool tdj_recording_failed(const tdj_recording *r) {
    return atomic_load_explicit(&r->failed, memory_order_acquire) ||
           atomic_load_explicit(&r->dropped, memory_order_relaxed) != 0;
}

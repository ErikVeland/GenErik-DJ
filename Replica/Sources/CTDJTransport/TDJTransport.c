#include "TDJTransport.h"
#include "TDJKeylock.h"
#include "TDJKeylockCache.h"
#include "TDJPackedLoopPCM.h"
#include <stdatomic.h>
#include <stdlib.h>
#include <float.h>
#include <math.h>
#include <string.h>
#include <time.h>
#include <fcntl.h>
#include <pthread.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include "TDJMixer.h"
#include "TDJMainCompressor.h"
#include "TDJBassAssist.h"
#include "TDJEffects.h"
#include "TDJAsset.h"
#include "TDJAuxiliary.h"
#include "TDJLoopRecorder.h"
#include "TDJRecordingBlock.h"
#include "TDJPattern.h"
#include "TDJTimecode.h"
#include "TDJMk2Position.h"
#include "TDJGroove.h"

#define STANDARD_COMMAND_CAPACITY 128u
#define CONTACT_RELEASE_COMMAND_CAPACITY (STANDARD_COMMAND_CAPACITY + TDJ_DECK_COUNT)
#define COMMAND_CAPACITY (CONTACT_RELEASE_COMMAND_CAPACITY + TDJ_DECK_COUNT)
#define MESSAGE_CAPACITY 512u

enum { SNAPSHOT_BANKS = 2, SNAPSHOT_ALL_BANKS = (1 << SNAPSHOT_BANKS) - 1 };

enum { LOOP_EXPORT_IDLE, LOOP_EXPORT_WAITING, LOOP_EXPORT_READY, LOOP_EXPORT_UNAVAILABLE };

typedef struct {
    uint64_t deadline;
    double position, speed, loop_start, loop_end;
} prepared_scratch_return;

typedef struct {
    uint64_t generation, first, capacity;
    unsigned deck;
    _Atomic uint64_t published;
    float samples[];
} live_vocal;

enum { PROMOTED_EXIT_IDLE, PROMOTED_EXIT_QUEUED, PROMOTED_EXIT_MIXING };

typedef struct {
    uint64_t deadline, resume_at_loop_in, prior_release_deadline;
    double outgoing_speed, incoming_speed, cue;
    int16_t reference_deadline_delta;
    bool keeps_loop, follows_exit, starts_past_loop, overlaps_fade, needs_postroll, adjacent_reference;
} saved_loop_tempo_change;

// The queued entries share the live handoff's clock and acquire an outgoing rate when selected.
typedef struct {
    double incoming_speed, cue;
    uint32_t deadline_low;
    // A held edit stores its reference correction. A release edit stores its earlier release lead.
    uint32_t timing_offset : 26;
    uint32_t adjacent_reference : 1;
    uint32_t keeps_loop : 1;
    uint32_t follows_exit : 1;
    uint32_t starts_past_loop : 1;
    uint32_t overlaps_fade : 1;
    uint32_t needs_postroll : 1;
} queued_saved_loop_tempo_change;

enum {
    SAVED_LOOP_TEMPO_QUEUE_BYTES = 32 * sizeof(saved_loop_tempo_change),
    SAVED_LOOP_TEMPO_QUEUE_CAPACITY = SAVED_LOOP_TEMPO_QUEUE_BYTES / sizeof(queued_saved_loop_tempo_change)
};
typedef struct {
    queued_saved_loop_tempo_change changes[SAVED_LOOP_TEMPO_QUEUE_CAPACITY];
    unsigned count;
} saved_loop_tempo_queue;

typedef struct {
    tdj_asset *asset;
    const live_vocal *vocal;
    uint64_t vocal_end;
    int vocal_mode;
    uint64_t stem_mix;
    uint32_t stem_sends;
    bool stem_split;
    uint64_t generation, last_start, last_master_audio_frame, first_z1_cue_render_ns;
    uint64_t scratch_keylock_return_frame, waveform_jump_revision;
    uint64_t scratch_resume_at, stopped_report_frame, jump_request_frame, splice_command;
    uint64_t terminal_flux_fade_start, terminal_flux_end;
    uint64_t pad_preview_return_frame;
    double pad_preview_return_position, pad_preview_return_step;
    double pad_preview_reference_start, pad_preview_reference_lift;
    unsigned pad_preview_retire_age;
    prepared_scratch_return scratch_prime;
    int64_t scratch_encoder_position;
    double scratch_resume_position, scratch_resume_rate, stopped_report;
    bool scratch_resume_synced;
    int32_t state;
    unsigned promoted_exit;
    uint64_t promoted_exit_frame;
    double prepared_end_speed;
    saved_loop_tempo_change tempo_change;
    saved_loop_tempo_queue queued_tempo_changes;
    bool synced, keylock, has_started, scratch_keylock_return, keylock_enable_pending;
    uint8_t sync_phase;
    groove_sync groove;
    tdj_beatgrid_map map;
    uint8_t map_dirty_banks;
    double position, bpm, anchor, downbeat, target, queued_origin, free_rate;
    bool loop_enabled, flux_enabled, touch_active, jump_pending, touch_was_playing, slice_play_promoted;
    bool slice_play_preparing, ordinary_freeze, s2mk2_scratch, stopped_slice_contact, stutter_contact;
    bool pad_preview_drag, pad_preview_cached_return, pad_preview_terminal_return;
    double loop_start, loop_end, continuing, performance_rate, jump_frame, jump_beat;
    double scratch_source_rate, scratch_reserve_rate;
    double touch_start, touch_end, touch_loop_frame, pending_touch_end, pending_loop_end, pending_loop_position;
    bool jump_loop, loop_rolling, hotcue_loop_tail;
    enum { JUMP_NORMAL, JUMP_GRID_RESET, JUMP_STRIPE } jump_kind;
    bool grid_click, grid_click_position_valid;
    double grid_click_offset, grid_click_next, grid_click_last;
    unsigned grid_click_age;
    double pending_touch_rate;
    bool pending_touch_rate_valid, pending_touch_restore_loop;
    tdj_stutter_sequence stutter, pending_stutter;
    double held_stutter_rate, stutter_phase_origin;
    uint32_t stutter_index;
    double stream_fade;
    float stream_last_l, stream_last_r;
    bool stream_failed, stream_starved;
    bool recovery_armed, recovery_active, recovery_mix, recovery_mixing;
    double recovery_start, recovery_end, recovery_mix_start, recovery_incoming;
    uint64_t recovery_incoming_generation;
    bool braking, brake_primed;
    double brake_rate, brake_seconds, brake_strength, brake_target_strength;
    double brake_phase, brake_cursor;
    float brake_l[2], brake_r[2], brake_bypass_l[2], brake_bypass_r[2];
} deck;

typedef struct {
    _Atomic uint32_t count;
    _Atomic double start[TDJ_STUTTER_MAX_SLICES], end[TDJ_STUTTER_MAX_SLICES];
} atomic_stutter;

// Atomic fields make the snapshot race-free under the C memory model.
typedef struct {
    _Atomic uint64_t generation, last_start, last_master_audio_frame, first_z1_cue_render_ns, waveform_jump_revision;
    _Atomic int32_t state, synced, keylock, groove_sync;
    _Atomic uint8_t sync_phase;
    _Atomic bool hotcue_hold;
    _Atomic double position, scratch_report, bpm, local_bpm, target, rate, lead, prepared_preview_frame;
    _Atomic double scratch_flux_entry, early_preview_exit, freeze_entry_report;
    _Atomic uint64_t scratch_flux_deadline;
    _Atomic double source_sample_rate, grid_anchor, scratch_reserve_rate;
    _Atomic int32_t grid_downbeat;
    _Atomic uint32_t map_count;
    _Atomic int32_t map_downbeat;
    _Atomic double map_rate, map_beats[TDJ_MAX_GRID_ANCHORS], map_frames[TDJ_MAX_GRID_ANCHORS];
    _Atomic double volume, gain, low, mid, high, cue, filter_x, filter_y, peak;
    _Atomic int32_t filter_enabled, crossfader_assignment;
    _Atomic int32_t recovery_armed, recovery_active, recovery_mix;
    _Atomic double recovery_start, recovery_end, recovery_mix_start;
    _Atomic int32_t loop_enabled, flux_enabled, touch_active, jump_pending, loop_rolling;
    _Atomic double loop_start, loop_end, continuing, performance_rate;
    _Atomic double free_rate, touch_start, touch_end, touch_loop_frame, jump_frame, jump_beat, pending_touch_end, pending_loop_end;
    _Atomic double pending_loop_position;
    _Atomic uint64_t splice_command;
    _Atomic int32_t touch_was_playing, jump_loop, jump_grid_reset, slice_play_promoted, slice_play_preparing, ordinary_freeze;
    _Atomic bool stutter_contact;
    _Atomic double held_stutter_rate, stutter_phase_origin;
    _Atomic double pending_touch_rate;
    _Atomic int32_t pending_touch_rate_valid;
    atomic_stutter stutter, pending_stutter;
    _Atomic int32_t braking;
    _Atomic double brake_rate;
} atomic_deck;

typedef struct {
    _Atomic uint64_t frame, clock_anchor_frame, paired_frames, centred_paired_frames;
    _Atomic double crossfader, master, monitor, cue_blend, bpm, beat;
    _Atomic bool running, extra;
    _Atomic uint32_t beat_fix_clock_decks, live_sync_clock_decks;
    atomic_deck decks[TDJ_DECK_COUNT];
} snapshot_bank;

typedef struct {
    tdj_asset *asset;
    uint64_t ticket, serial;
    unsigned decks;
    bool pending;
} stream_claim;

enum {
    LOOP_RESAMPLE_BITS = 19, LOOP_RESAMPLE_ONE = 1 << LOOP_RESAMPLE_BITS,
    LOOP_BLEND_ONE = 1 << 15,
};

typedef struct {
    uint32_t phase, read_back;
} loop_resampler;

typedef struct {
    loop_resampler resampler;
    double read_frame, start, end;
    uint32_t step;
} retired_loop_voice;

typedef struct {
    double cue, outgoing_frame, outgoing_l, outgoing_r;
    double promoted_outgoing_gain, promoted_outgoing_step, reference_fade_step;
    double cache_tail_start, cache_tail_step;
    double stop_step, stop_seam_from_l, stop_seam_from_r;
    double overlap_power, overlap_difference;
    double scratch_step, scratch_rate, scratch_reserve_rate, incoming_preroll;
    unsigned age, length, first_block, tail_count, tail_read, outgoing_silence, incoming_age;
    unsigned stop_seam_length, stop_seam_remaining, outgoing_fade_frames;
    unsigned cache_tail_loop_start, cache_tail_loop_end;
    unsigned tempo_retire_age, tempo_retire_until_age, tempo_tail_frames;
    bool hold_cue, read_outgoing, continuous, scratch_press, scratch_release, filtered_scratch, incoming_silent;
    bool linear_fade, waveform_entry, cache_tail_overlap, tempo_fade;
    bool weighted_tempo_tail;
    bool outgoing_loop_edge, unlooped_outgoing, promoted_release, promoted_signed_entry, prepared_release;
    bool retire_eof_tail, reference_outgoing_gain;
    retired_loop_voice loop_voice;
} hotcue_transition;

// A 256-frame fade at 44.1 kHz takes at most 2230 frames at the Key Lock ceiling of 384 kHz.
enum { HOTCUE_KEYLOCK_TAIL_CAPACITY = 2230 };
typedef struct {
    float left[HOTCUE_KEYLOCK_TAIL_CAPACITY], right[HOTCUE_KEYLOCK_TAIL_CAPACITY];
} hotcue_keylock_tail;

enum { RESET_VOICE_IDLE, RESET_VOICE_WRITING, RESET_VOICE_READY, RESET_VOICE_MIXING };
enum {
    STRIPE_REFERENCE_LEAD = 256,
    STRIPE_REFERENCE_BLEND_START = 1536,
    STRIPE_REFERENCE_END = 1792,
    STRIPE_REFERENCE_FRAMES = STRIPE_REFERENCE_LEAD + STRIPE_REFERENCE_END + 2,
};
typedef struct {
    tdj_grid_reset_voice_request request;
    uint64_t cut_frame;
    double at_cut;
    float samples[2 * STRIPE_REFERENCE_FRAMES];
} stripe_reference_pcm;
typedef struct {
    _Atomic int state;
    tdj_grid_reset_voice_request request;
    uint64_t cut_frame;
    uint64_t fade_start;
    tdj_keylock *processor;
    hotcue_keylock_tail lead;
    bool reference_ready;
    stripe_reference_pcm *reference;
} grid_reset_voice;

enum { SAVED_LOOP_CACHE_IDLE, SAVED_LOOP_CACHE_WRITING, SAVED_LOOP_CACHE_READY, SAVED_LOOP_CACHE_ACTIVE };
enum { SAVED_LOOP_CACHE_RETURN_FRAMES = 512, HOTCUE_SEGMENT_FRAMES = 128, PREPARED_HOTCUE_FADE_LEAD = 255 };
typedef struct {
    _Atomic int state;
    _Atomic uint64_t *expected_ticket;
    tdj_saved_loop_cache_request request;
    double source_frames_per_cache_frame;
    uint32_t frames, loop_in, loop_out;
    bool released, has_chunk_overlaps, waiting_for_tempo;
    uint8_t packed_format;
    float *pcm;
    tdj_asset *file;
    uint64_t file_block, file_jump_block;
    uint32_t file_cutoff;
    _Atomic bool file_read_ahead;
} saved_loop_cache;

typedef struct {
    _Atomic(saved_loop_cache *) cache;
    _Atomic uint64_t ticket;
} saved_loop_cache_slot;

enum {
    FREEZE_WAVEFORM_CACHE_FIRST = 1 + TDJ_FREEZE_PAD_CACHE_COUNT,
    SAVED_LOOP_CACHE_SLOTS = TDJ_SAVED_LOOP_ALTERNATE_SLOT + 1,
};

typedef struct {
    int64_t x1, x2, y1, y2;
} scratch_filter_channel;

typedef struct {
    scratch_filter_channel left, right;
    int32_t b0, b1, b2, a1, a2;
    float speed, target, cutoff;
} scratch_filter;

enum {
    SCRATCH_FILTER_SCALE = 1 << 24, SCRATCH_GAIN_ONE = 32767,
    SCRATCH_RATE_WINDOW = 10, SCRATCH_CORRECTION_WINDOW = 22,
};

typedef struct {
    double frame, beat, bpm;
} scratch_flux_clock;

typedef struct {
    int64_t consumed_position, source_center, head_advance;
    float reference, correction, error_sum, rates[SCRATCH_RATE_WINDOW], phase, source_step;
    double read_rate, last_position;
    double press_report, report_cursor, report_lead;
    double flux_press_ticks, flux_press_clock;
    float flux_tempo;
    scratch_flux_clock flux_clock;
    bool cursor_valid, signed_head, flux_clock_rebased;
    unsigned correction_count, rate_count, silent_frames;
    unsigned press_release_remaining, press_release_length;
    int gain, gain_target, gain_step;
} scratch_motion;

typedef struct {
    double cursor;
    double stop_reference_step, stop_reference_phase;
    uint64_t stop_frame;
    unsigned stop_gain, stop_age;
    bool active, freeze_return;
} prepared_loop_end;

// Output history survives source changes. Musical position remains in deck.
typedef struct {
    double last_l, last_r, from_l, from_r;
    unsigned length, remaining, requested;
    unsigned preview_fade, pad_scratch_tail, late_loop_cache_blend;
    bool pending, playing, preview_started, prepared_varispeed, preview_retiring, saved_loop_audition, queued_waveform;
    bool retry_queued_loop_cache, retry_parked_loop_cache, parked_loop_reference_reads;
    bool pad_scratch_waiting, pad_preview_returned;
    uint64_t pad_scratch_wait_started, pad_preview_mixed_through, queued_waveform_request;
    uint64_t stripe_fade_deadline;
    unsigned stripe_fade_frames;
    double stripe_fade_step;
    bool stripe_reference_active;
    stripe_reference_pcm *stripe_reference;
    hotcue_transition hotcue, press_tail;
    prepared_loop_end prepared_end;
    scratch_filter scratch;
    scratch_motion motion;
    scratch_flux_clock loop_exit_clock;
    loop_resampler loop_playback;
    uint64_t loop_playback_frame, preview_silent_until, recall_loop_cache_ticket, recall_loop_alternate_ticket;
    double saved_loop_report_phase, saved_loop_preview_phase, saved_loop_exit_reference, preview_retire_end_reference;
    double late_flux_cache_speed;
    uint64_t loop_exit_blended_until;
} dry_transition;

enum { SYNC_LEGACY = 0, SYNC_TEMPO_ONLY, SYNC_BAR };

struct tdj_engine {
    _Atomic int sync_entry_policy;
    double rate, gain, bpm, epoch_ticks;
    mixer mix;
    tdj_main_compressor main_compressor;
    bool main_compressor_started;
    bass_assist bass;
    _Atomic int32_t bass_mode, bass_leader;
    _Atomic bool sharp_crossfader;
    _Atomic uint64_t bass_sequence;
    _Atomic bool bass_available;
    _Atomic double bass_correlation, bass_cancellation, bass_reduction[2];
    performance_fx effects[TDJ_DECK_COUNT][3];
    uint64_t frame, epoch_frame, paired_frames, centred_paired_frames;
    bool running, master_chosen;
    uint32_t maximum_output_frames;
    int deck_count;
    _Atomic bool extra_prepared;
    atomic_flag extra_allocating;
    deck decks[TDJ_DECK_COUNT];
    tdj_keylock *keylocks[TDJ_DECK_COUNT];
    grid_reset_voice grid_reset_voices[TDJ_DECK_COUNT];
    stripe_reference_pcm stripe_reference_storage[TDJ_DECK_COUNT][2];
    saved_loop_cache_slot saved_loop_caches[TDJ_DECK_COUNT][SAVED_LOOP_CACHE_SLOTS];
    saved_loop_cache *active_saved_loop_cache[TDJ_DECK_COUNT];
    /* Storage replacement and file service share this lock. The renderer claims slots through state. */
    pthread_mutex_t saved_loop_worker_lock;
    _Atomic bool saved_loop_file_published;
    _Atomic(tdj_keylock *) stem_keylocks[TDJ_DECK_COUNT];
    dry_transition transitions[TDJ_DECK_COUNT];
    hotcue_keylock_tail hotcue_tails[TDJ_DECK_COUNT], held_tempo_overlap;
    tdj_command commands[COMMAND_CAPACITY];
    _Atomic unsigned command_write, command_read;
    /* Serialise control producers only. The callback consumes the published FIFO without a lock. */
    pthread_mutex_t command_producer_lock;
    uint64_t hardware_command_sequence;
    _Atomic uint64_t hardware_completed_sequence, hardware_failed_sequence;
    tdj_message messages[MESSAGE_CAPACITY];
    _Atomic unsigned message_write, message_read;
    atomic_flag render_busy;
    _Atomic uint64_t snapshot_revision, published_frame;
    _Atomic int32_t published_running;
    _Atomic uint64_t published_splice_commands[TDJ_DECK_COUNT];
    snapshot_bank snapshots[SNAPSHOT_BANKS];
    stream_claim claims[TDJ_STREAM_MAX_TICKETS * TDJ_DECK_COUNT];
    auxiliary_mix auxiliary;
    _Atomic uint64_t pattern_settings[TDJ_PATTERN_UNITS];
    pattern_voice patterns[TDJ_PATTERN_UNITS];
    _Atomic(pattern_kit *) pattern_kits[PATTERN_KITS];
    _Atomic uint64_t stem_settings[TDJ_DECK_COUNT], stem_send_settings[TDJ_DECK_COUNT];
    _Atomic uint64_t timecode[2];
    mk2_decoder mk2[2];
    uint64_t mk2_capture_configuration;
    _Atomic uint32_t factory_live_inputs;
    _Atomic bool factory_s8_input;
    _Atomic(loop_recorder *) loop_recorder_buffer;
    _Atomic bool loop_recorder_enabled, loop_recorder_reset;
    _Atomic int32_t loop_recorder_status, loop_export_state;
    _Atomic bool master_meter_enabled;
    _Atomic double master_peak[2];
    _Atomic uint32_t master_clip[2];
    _Atomic(live_vocal *) vocals[TDJ_DECK_COUNT];
    _Atomic int vocal_modes[TDJ_DECK_COUNT];
    _Atomic uint64_t vocal_render_epoch;
    atomic_flag vocal_writer;
};

static bool deck_active(const deck *d) { return d->state == TDJ_PLAYING || d->state == TDJ_QUEUED; }
static void clear_saved_loop_tempo_changes(deck *d) {
    d->tempo_change = (saved_loop_tempo_change){0};
    d->queued_tempo_changes.count = 0;
}

static uint64_t queued_saved_loop_deadline(const deck *d, const queued_saved_loop_tempo_change *change) {
    uint64_t head = d->tempo_change.deadline;
    // Recover the full clock frame, including a wrap in the low word since the head.
    uint32_t offset = change->deadline_low - (uint32_t)head;
    return head + offset;
}

static saved_loop_tempo_change queued_saved_loop_tempo(const deck *d, unsigned at) {
    const queued_saved_loop_tempo_change *change = &d->queued_tempo_changes.changes[at];
    uint64_t deadline = queued_saved_loop_deadline(d, change);
    return (saved_loop_tempo_change){
        .deadline = deadline,
        .prior_release_deadline = !change->keeps_loop && change->timing_offset ? deadline - change->timing_offset : 0,
        .incoming_speed = change->incoming_speed,
        .cue = change->cue,
        .reference_deadline_delta = change->keeps_loop ? (int16_t)((int)change->timing_offset + INT16_MIN) : 0,
        .keeps_loop = change->keeps_loop,
        .follows_exit = change->follows_exit,
        .starts_past_loop = change->starts_past_loop,
        .overlaps_fade = change->overlaps_fade,
        .needs_postroll = change->needs_postroll,
        .adjacent_reference = change->adjacent_reference,
    };
}

static void consume_saved_loop_tempo_changes(deck *d, unsigned count, double rate) {
    saved_loop_tempo_queue *queue = &d->queued_tempo_changes;
    if (count > queue->count) {
        clear_saved_loop_tempo_changes(d);
        return;
    }
    d->tempo_change = queued_saved_loop_tempo(d, count - 1);
    d->tempo_change.outgoing_speed = rate;
    queue->count -= count;
    if (queue->count)
        memmove(queue->changes, queue->changes + count, queue->count * sizeof(queue->changes[0]));
}

static unsigned coalesced_saved_loop_tempo_changes(const deck *d, uint64_t segment_deadline,
                                                   uint64_t exit_frame, unsigned fade_length) {
    const saved_loop_tempo_queue *queue = &d->queued_tempo_changes;
    unsigned skip = 0;
    while (skip < queue->count) {
        uint64_t deadline = queued_saved_loop_deadline(d, &queue->changes[skip]);
        if (segment_deadline <= deadline || (d->tempo_change.keeps_loop && d->promoted_exit != PROMOTED_EXIT_IDLE &&
            exit_frame < deadline + fade_length))
            break;
        ++skip;
    }
    return skip;
}

static bool playing_saved_loop_exit(const deck *d) {
    return d->state == TDJ_PLAYING && !d->touch_active && d->promoted_exit_frame &&
        (d->promoted_exit == PROMOTED_EXIT_MIXING || (!d->loop_enabled && !d->jump_pending));
}

static void end_deck_source(deck *d) {
    d->state = TDJ_ENDED;
    d->jump_pending = false;
    d->jump_loop = false;
    d->pad_preview_drag = false;
    d->pad_preview_cached_return = false;
    d->pad_preview_terminal_return = false;
    d->pad_preview_return_frame = 0;
    d->pad_preview_reference_start = 0;
    d->promoted_exit_frame = 0;
    clear_saved_loop_tempo_changes(d);
    d->terminal_flux_end = 0;
}
static bool ordinary_freeze_play_pending(const deck *d) {
    return d->ordinary_freeze && !d->touch_active &&
           (d->slice_play_preparing || (d->state == TDJ_QUEUED && d->slice_play_promoted));
}
static bool waiting_for_slice(const deck *d) {
    return d->touch_active && (!d->touch_was_playing || d->slice_play_promoted) &&
           d->jump_pending && !d->jump_loop && !deck_active(d);
}
static bool deck_needs_output(const deck *d) { return deck_active(d) || waiting_for_slice(d) || d->slice_play_preparing; }
static bool any_deck_active(const tdj_engine *e) {
    return deck_needs_output(&e->decks[0]) || deck_needs_output(&e->decks[1]) ||
           (e->deck_count > 2 && (deck_needs_output(&e->decks[2]) || deck_needs_output(&e->decks[3])));
}
static bool asset_is_used(const tdj_engine *e, const tdj_asset *asset, int first, int end, int excluding) {
    for (int i = first; i < end; ++i)
        if (i != excluding && e->decks[i].asset == asset)
            return true;
    return false;
}
static bool valid_deck_command(const tdj_engine *e, int index) {
    return index >= 0 && index < TDJ_DECK_COUNT &&
           (index < 2 || atomic_load_explicit(&e->extra_prepared, memory_order_acquire));
}

void tdj_saved_loop_cache_expect(tdj_engine *e, unsigned index, uint64_t ticket) {
    tdj_saved_loop_cache_expect_at(e, index, 0, ticket);
}

bool tdj_saved_loop_cache_can_prepare(const tdj_engine *e, unsigned index, uint64_t ticket) {
    return tdj_saved_loop_cache_can_prepare_at(e, index, 0, ticket);
}

bool tdj_publish_saved_loop_cache(tdj_engine *e, unsigned index, tdj_saved_loop_cache_request request,
                                  const float *pcm, uint32_t frames) {
    return tdj_publish_saved_loop_cache_at(e, index, 0, request, pcm, frames);
}

void tdj_saved_loop_cache_expect_at(tdj_engine *e, unsigned index, unsigned slot, uint64_t ticket) {
    if (e && index < TDJ_DECK_COUNT && slot < SAVED_LOOP_CACHE_SLOTS)
        atomic_store_explicit(&e->saved_loop_caches[index][slot].ticket, ticket, memory_order_release);
}

bool tdj_saved_loop_cache_can_prepare_at(const tdj_engine *e, unsigned index, unsigned slot, uint64_t ticket) {
    return e && index < TDJ_DECK_COUNT && slot < SAVED_LOOP_CACHE_SLOTS && ticket &&
        !atomic_load_explicit(&e->published_running, memory_order_acquire) &&
        atomic_load_explicit(&e->saved_loop_caches[index][slot].ticket, memory_order_acquire) == ticket;
}

float tdj_saved_loop_cache_rate(double speed, double source_rate) {
    return (float)((double)(float)speed * source_rate / 44100);
}

uint32_t tdj_keylock_cache_packed_capacity(unsigned format) {
    if (format != 2 && format != 3 && format != TDJ_KEYLOCK_CACHE_PACKED_12)
        return 0;
    size_t budget = 2 * TDJ_SAVED_LOOP_CACHE_MAX_FRAMES * sizeof(float);
    size_t overlap = tdj_packed_loop_frame_bytes(format) * TDJ_KEYLOCK_CACHE_OVERLAP;
    return (uint32_t)((budget - overlap) / tdj_packed_loop_stride(format)) * TDJ_KEYLOCK_CACHE_HOP
        + TDJ_KEYLOCK_CACHE_OVERLAP;
}

size_t tdj_keylock_cache_packed_size(uint32_t frames, unsigned format) {
    if (frames < TDJ_KEYLOCK_CACHE_RECORD || frames > tdj_keylock_cache_packed_capacity(format) ||
        frames % TDJ_KEYLOCK_CACHE_HOP != TDJ_KEYLOCK_CACHE_OVERLAP)
        return 0;
    return (frames / TDJ_KEYLOCK_CACHE_HOP) * tdj_packed_loop_stride(format)
        + tdj_packed_loop_frame_bytes(format) * TDJ_KEYLOCK_CACHE_OVERLAP;
}

static bool valid_saved_loop_pcm(const void *pcm, uint32_t frames, unsigned format) {
    if (format) {
        const uint8_t *record = pcm;
        size_t stride = tdj_packed_loop_stride(format);
        float limit = FLT_MAX / tdj_packed_loop_sample_limit(format);
        for (unsigned i = 0; i < frames / TDJ_KEYLOCK_CACHE_HOP; ++i, record += stride) {
            float scale = tdj_packed_loop_scale(record);
            if (!(scale > 0 && scale <= limit))
                return false;
        }
    } else {
        const float *samples = pcm;
        for (size_t i = 0; i < (size_t)frames * 2; ++i)
            if (!isfinite(samples[i]))
                return false;
    }
    return true;
}

static void clear_saved_loop_storage(saved_loop_cache *slot) {
    free(slot->pcm);
    slot->pcm = NULL;
    tdj_asset_destroy(slot->file);
    slot->file = NULL;
}

static void add_saved_loop_file_range(tdj_stream_request *request, const saved_loop_cache *slot,
                                      uint64_t first, uint64_t end) {
    if (end > slot->frames)
        end = slot->frames;
    if (first < end)
        request->ranges[request->count++] = (tdj_stream_range){.first = first, .end = end};
}

static void add_saved_loop_file_edges(tdj_stream_request *request, const saved_loop_cache *slot) {
    const uint64_t block = TDJ_STREAM_BLOCK_FRAMES;
    add_saved_loop_file_range(request, slot, 0, 2 * block);
    uint64_t last = slot->loop_out / block;
    add_saved_loop_file_range(request, slot, (last ? last - 1 : 0) * block, (last + 2) * block);
}

static bool prepare_saved_loop_file(tdj_engine *e, unsigned index, unsigned slot_index,
                                   saved_loop_cache *prepared, const char *path) {
    if (!prepared->loop_out || !tdj_saved_loop_cache_can_prepare_at(e, index, slot_index, prepared->request.ticket))
        return false;
    tdj_stream_config config = {.output_rate = e->rate, .max_output_frames = 65536,
                                .reserved = TDJ_STREAM_SAVED_LOOP_POOL};
    tdj_asset *file = tdj_asset_open_stream(path, prepared->frames, 44100, &config, NULL);
    if (!file)
        return false;
    if (tdj_stream_allocation_bytes(file) + sizeof(*prepared) <= 2 * TDJ_SAVED_LOOP_CACHE_MAX_FRAMES * sizeof(float) &&
        tdj_stream_attach(file, e) == TDJ_OK) {
        tdj_stream_request opening = {.deck_generation = prepared->request.generation};
        add_saved_loop_file_edges(&opening, prepared);
        add_saved_loop_file_range(&opening, prepared, 0, 5 * TDJ_STREAM_BLOCK_FRAMES);
        tdj_stream_render_request(file, &opening);
        for (unsigned pass = 0; pass < 4; ++pass) {
            if (!tdj_saved_loop_cache_can_prepare_at(e, index, slot_index, prepared->request.ticket))
                break;
            int status = tdj_asset_service(file, 2);
            if (status == TDJ_STREAM_READY) {
                if (tdj_saved_loop_cache_can_prepare_at(e, index, slot_index, prepared->request.ticket)) {
                    prepared->file = file;
                    return true;
                }
                break;
            }
            if (status < 0)
                break;
        }
    }
    tdj_asset_destroy(file);
    return false;
}

static bool write_saved_loop_cache(tdj_engine *e, unsigned index, unsigned slot_index,
                                   saved_loop_cache *prepared, const void *pcm, size_t size, const char *path) {
    saved_loop_cache_slot *entry = &e->saved_loop_caches[index][slot_index];
    uint64_t ticket = prepared->request.ticket;
    if (atomic_load_explicit(&entry->ticket, memory_order_acquire) != ticket)
        return false;
    saved_loop_cache *slot = atomic_load_explicit(&entry->cache, memory_order_acquire);
    if (!slot) {
        slot = calloc(1, sizeof(*slot));
        if (!slot)
            return false;
        atomic_init(&slot->state, SAVED_LOOP_CACHE_IDLE);
        atomic_init(&slot->file_read_ahead, false);
        slot->expected_ticket = &entry->ticket;
        atomic_store_explicit(&entry->cache, slot, memory_order_release);
    }
    int state = atomic_load_explicit(&slot->state, memory_order_acquire);
    if ((state != SAVED_LOOP_CACHE_IDLE && state != SAVED_LOOP_CACHE_READY) ||
        !atomic_compare_exchange_strong_explicit(&slot->state, &state, SAVED_LOOP_CACHE_WRITING,
                                                  memory_order_acq_rel, memory_order_acquire))
        return false;

    bool written = false;
    if (atomic_load_explicit(&entry->ticket, memory_order_acquire) == ticket &&
        !(state == SAVED_LOOP_CACHE_READY && slot->request.ticket == ticket && (path || slot->file))) {
        if (path || slot->file) {
            clear_saved_loop_storage(slot);
            state = SAVED_LOOP_CACHE_IDLE;
        }
        if (path) {
            written = prepare_saved_loop_file(e, index, slot_index, prepared, path);
        } else {
            float *storage = realloc(slot->pcm, size);
            if (storage) {
                slot->pcm = storage;
                memcpy(storage, pcm, size);
                written = true;
            }
        }
    }
    if (written) {
        slot->request = prepared->request;
        slot->source_frames_per_cache_frame = prepared->source_frames_per_cache_frame;
        slot->frames = prepared->frames;
        slot->loop_in = prepared->loop_in;
        slot->loop_out = prepared->loop_out;
        slot->has_chunk_overlaps = prepared->has_chunk_overlaps;
        slot->packed_format = prepared->packed_format;
        slot->file = prepared->file;
        slot->file_block = UINT64_MAX;
        slot->file_jump_block = UINT64_MAX;
        slot->file_cutoff = 0;
        atomic_store_explicit(&slot->file_read_ahead, false, memory_order_relaxed);
        if (slot->file)
            atomic_store_explicit(&e->saved_loop_file_published, true, memory_order_release);
        state = SAVED_LOOP_CACHE_READY;
    }
    atomic_store_explicit(&slot->state, state, memory_order_release);
    return written;
}

static bool publish_saved_loop_pcm(tdj_engine *e, unsigned index, unsigned slot_index, tdj_saved_loop_cache_request request,
                                   const void *pcm, size_t size, uint32_t frames, unsigned format, const char *path) {
    bool loop_slot = slot_index == 0 || slot_index == TDJ_SAVED_LOOP_ALTERNATE_SLOT;
    unsigned capacity = loop_slot ? TDJ_SAVED_LOOP_CACHE_MAX_FRAMES
        : TDJ_FREEZE_PAD_CACHE_CHUNKS * TDJ_KEYLOCK_CACHE_HOP + TDJ_KEYLOCK_CACHE_OVERLAP;
    if (!request.source_rate)
        request.source_rate = 44100;
    float cache_rate = tdj_saved_loop_cache_rate(request.speed, request.normalised_input ? 44100 : request.source_rate);
    if (!e || index >= TDJ_DECK_COUNT || !valid_deck_command(e, index) || !request.ticket || !request.generation ||
        slot_index >= SAVED_LOOP_CACHE_SLOTS || (!loop_slot && request.loop_end != 0) ||
        (slot_index == TDJ_SAVED_LOOP_ALTERNATE_SLOT && request.loop_end == 0) ||
        (request.loop_prefix && request.loop_end == 0) ||
        !(pcm || path) || frames < 2 || request.first_frame >= (UINT64_C(1) << 53) ||
        !(request.speed >= 0.125 && request.speed <= 8) || !(cache_rate >= 0.125f && cache_rate <= 8) ||
        (request.source_rate == 44100 && cache_rate == 1) ||
        !isfinite(request.loop_start) || request.loop_start < 0 || !isfinite(request.loop_end) ||
        (request.loop_end != 0 && request.loop_end - request.loop_start < 1))
        return false;
    if (format || path) {
        if (!loop_slot || !request.loop_end || request.loop_prefix || cache_rate == 1 ||
            request.first_frame % TDJ_KEYLOCK_CACHE_HOP)
            return false;
        if (format) {
            size_t expected = tdj_keylock_cache_packed_size(frames, format);
            if (!expected || size != expected)
                return false;
        }
    } else if (frames > capacity) {
        return false;
    }
    if (pcm && !valid_saved_loop_pcm(pcm, frames, format))
        return false;
    saved_loop_cache prepared = {.request = request, .frames = frames, .packed_format = (uint8_t)format};
    prepared.source_frames_per_cache_frame = request.source_rate == 44100 ? request.speed
        : request.speed * request.source_rate / 44100;
    if (request.loop_end && !request.loop_prefix) {
        float speed = (float)prepared.source_frames_per_cache_frame;
        double first = truncf((float)request.loop_start / speed) - request.first_frame;
        double end = truncf((float)request.loop_end / speed) - request.first_frame;
        if (first >= 0 && end > first && end < frames) {
            prepared.loop_in = (uint32_t)first;
            prepared.loop_out = (uint32_t)end;
        }
    }
    prepared.has_chunk_overlaps = cache_rate != 1 && request.first_frame % TDJ_KEYLOCK_CACHE_HOP == 0 &&
        frames > TDJ_KEYLOCK_CACHE_RECORD && frames % TDJ_KEYLOCK_CACHE_HOP == TDJ_KEYLOCK_CACHE_OVERLAP;
    pthread_mutex_lock(&e->saved_loop_worker_lock);
    bool ready = write_saved_loop_cache(e, index, slot_index, &prepared, pcm, size, path);
    pthread_mutex_unlock(&e->saved_loop_worker_lock);
    return ready;
}

bool tdj_publish_saved_loop_cache_at(tdj_engine *e, unsigned index, unsigned slot_index,
                                     tdj_saved_loop_cache_request request, const float *pcm, uint32_t frames) {
    return publish_saved_loop_pcm(e, index, slot_index, request, pcm, (size_t)frames * 2 * sizeof(float), frames, 0, NULL);
}

bool tdj_publish_saved_loop_packed_cache_at(tdj_engine *e, unsigned index, unsigned slot_index,
                                           tdj_saved_loop_cache_request request, const uint8_t *pcm, size_t size,
                                           uint32_t frames, unsigned format) {
    return format && publish_saved_loop_pcm(e, index, slot_index, request, pcm, size, frames, format, NULL);
}

bool tdj_publish_saved_loop_file_at(tdj_engine *e, unsigned index, unsigned slot_index,
                                    tdj_saved_loop_cache_request request, const char *path, uint32_t frames) {
    return publish_saved_loop_pcm(e, index, slot_index, request, NULL, 0, frames, 0, path);
}

void tdj_service_saved_loop_files(tdj_engine *e) {
    if (!e || !atomic_load_explicit(&e->saved_loop_file_published, memory_order_acquire))
        return;
    const unsigned indices[] = {0, TDJ_SAVED_LOOP_ALTERNATE_SLOT};
    pthread_mutex_lock(&e->saved_loop_worker_lock);
    for (unsigned i = 0; i < TDJ_DECK_COUNT; ++i)
        for (unsigned j = 0; j < sizeof(indices) / sizeof(*indices); ++j) {
            saved_loop_cache_slot *entry = &e->saved_loop_caches[i][indices[j]];
            saved_loop_cache *slot = atomic_load_explicit(&entry->cache, memory_order_acquire);
            if (!slot || !slot->file)
                continue;
            int state = atomic_load_explicit(&slot->state, memory_order_acquire);
            if (state == SAVED_LOOP_CACHE_ACTIVE) {
                (void)tdj_asset_service(slot->file, 2);
            } else if ((state == SAVED_LOOP_CACHE_READY || state == SAVED_LOOP_CACHE_IDLE) &&
                       slot->request.ticket != atomic_load_explicit(&entry->ticket, memory_order_acquire) &&
                       atomic_compare_exchange_strong_explicit(&slot->state, &state, SAVED_LOOP_CACHE_WRITING,
                                                               memory_order_acq_rel, memory_order_acquire)) {
                clear_saved_loop_storage(slot);
                atomic_store_explicit(&slot->state, SAVED_LOOP_CACHE_IDLE, memory_order_release);
            }
        }
    // Read for the audible caches before warming the other prepared rates.
    for (unsigned i = 0; i < TDJ_DECK_COUNT; ++i)
        for (unsigned j = 0; j < sizeof(indices) / sizeof(*indices); ++j) {
            saved_loop_cache_slot *entry = &e->saved_loop_caches[i][indices[j]];
            saved_loop_cache *slot = atomic_load_explicit(&entry->cache, memory_order_acquire);
            if (slot && slot->file && atomic_load_explicit(&slot->state, memory_order_acquire) == SAVED_LOOP_CACHE_READY &&
                slot->request.ticket == atomic_load_explicit(&entry->ticket, memory_order_acquire) &&
                atomic_exchange_explicit(&slot->file_read_ahead, false, memory_order_acq_rel) &&
                tdj_asset_service(slot->file, 1) == TDJ_STREAM_PENDING)
                atomic_store_explicit(&slot->file_read_ahead, true, memory_order_release);
        }
    pthread_mutex_unlock(&e->saved_loop_worker_lock);
}

static void return_saved_loop_cache(saved_loop_cache *slot) {
    uint64_t expected = atomic_load_explicit(slot->expected_ticket, memory_order_acquire);
    int state = expected == slot->request.ticket ? SAVED_LOOP_CACHE_READY : SAVED_LOOP_CACHE_IDLE;
    atomic_store_explicit(&slot->state, state, memory_order_release);
}

static saved_loop_cache *claim_ready_loop_cache(saved_loop_cache_slot *entry, uint64_t ticket, uint64_t frame) {
    if (!ticket)
        return NULL;
    saved_loop_cache *slot = atomic_load_explicit(&entry->cache, memory_order_acquire);
    int state = SAVED_LOOP_CACHE_READY;
    if (!slot || !atomic_compare_exchange_strong_explicit(&slot->state, &state, SAVED_LOOP_CACHE_ACTIVE,
                                                          memory_order_acq_rel, memory_order_acquire))
        return NULL;
    uint64_t expected = atomic_load_explicit(&entry->ticket, memory_order_acquire);
    if (ticket == expected && ticket == slot->request.ticket) {
        if (slot->file) {
            slot->file_cutoff = 0;
            tdj_stream_render_begin(slot->file, frame);
            tdj_stream_mark_started(slot->file);
        }
        return slot;
    }
    return_saved_loop_cache(slot);
    return NULL;
}

static void release_saved_loop_cache(tdj_engine *e, int index) {
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    if (slot) {
        e->active_saved_loop_cache[index] = NULL;
        e->transitions[index].hotcue.prepared_release = false;
        e->transitions[index].late_loop_cache_blend = 0;
        e->transitions[index].parked_loop_reference_reads = false;
        e->transitions[index].prepared_end.active = false;
        e->decks[index].prepared_end_speed = 0;
        if (e->decks[index].pad_preview_reference_start) {
            e->decks[index].pad_preview_reference_start = 0;
            e->decks[index].pad_preview_retire_age = 0;
        }
        return_saved_loop_cache(slot);
    }
}

static void release_stripe_reference(tdj_engine *e, int index) {
    e->transitions[index].stripe_reference_active = false;
}

static void reset_deck_keylock_voice(tdj_engine *e, int index) {
    release_stripe_reference(e, index);
    e->decks[index].scratch_prime.deadline = 0;
    tdj_keylock_reset(e->keylocks[index]);
    if (e->decks[index].stem_split) {
        tdj_keylock *bypass = atomic_load_explicit(&e->stem_keylocks[index], memory_order_acquire);
        if (bypass)
            tdj_keylock_reset(bypass);
    }
}

static void reset_deck_keylock(tdj_engine *e, int index) {
    release_saved_loop_cache(e, index);
    reset_deck_keylock_voice(e, index);
}

static double terminal_flux_gain(const deck *d, uint64_t frame) {
    if (frame < d->terminal_flux_fade_start)
        return 1;
    if (frame >= d->terminal_flux_end)
        return 0;
    return (double)(d->terminal_flux_end - frame - 1) / (d->terminal_flux_end - d->terminal_flux_fade_start);
}

static void stop_terminal_flux_tail(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    if (!d->terminal_flux_end)
        return;
    double gain = terminal_flux_gain(d, e->frame ? e->frame - 1 : 0);
    e->transitions[index].last_l *= gain;
    e->transitions[index].last_r *= gain;
    d->loop_enabled = false;
    d->terminal_flux_end = 0;
}

static unsigned transport_edge_frames(const tdj_engine *e) {
    return (unsigned)fmax(2, ceil(e->rate * 0.002));
}

static void clear_loop_recall_cache(dry_transition *t) {
    t->recall_loop_cache_ticket = 0;
    t->recall_loop_alternate_ticket = 0;
    t->retry_queued_loop_cache = false;
    t->retry_parked_loop_cache = false;
    t->late_flux_cache_speed = 0;
}

// Two milliseconds suppresses measured transport edges without delaying controls.
// Smoothstep is convex and has zero slope at both ends. It cannot add overshoot.
static void transition_request(tdj_engine *e, int index, unsigned limit) {
    release_saved_loop_cache(e, index);
    release_stripe_reference(e, index);
    dry_transition *t = &e->transitions[index];
    e->decks[index].hotcue_loop_tail = false;
    e->decks[index].promoted_exit = PROMOTED_EXIT_IDLE;
    e->decks[index].promoted_exit_frame = 0;
    clear_saved_loop_tempo_changes(&e->decks[index]);
    e->decks[index].pad_preview_drag = false;
    e->decks[index].pad_preview_cached_return = false;
    e->decks[index].pad_preview_terminal_return = false;
    e->decks[index].pad_preview_return_frame = 0;
    t->pad_preview_mixed_through = 0;
    t->pad_scratch_waiting = false;
    t->pad_scratch_wait_started = 0;
    t->pad_preview_returned = false;
    t->pad_scratch_tail = 0;
    t->queued_waveform = false;
    t->stripe_fade_frames = 0;
    t->hotcue.length = 0;
    t->hotcue.promoted_release = false;
    t->press_tail.length = 0;
    t->hotcue.hold_cue = false;
    t->preview_fade = 0;
    t->preview_started = false;
    clear_loop_recall_cache(t);
    t->saved_loop_preview_phase = 0;
    t->preview_retiring = false;
    t->preview_retire_end_reference = 0;
    t->preview_silent_until = 0;
    t->prepared_varispeed = false;
    t->saved_loop_audition = false;
    t->saved_loop_exit_reference = 0;
    t->loop_exit_clock = (scratch_flux_clock){0};
    unsigned length = transport_edge_frames(e);
    if (limit && length > limit)
        length = limit;
    if (length < 2)
        return;
    t->pending = true;
    t->requested = length;
}
static double transition_curve(unsigned length, unsigned remaining) {
    double phase = (double)(length - remaining) / (length - 1);
    return phase * phase * (3 - 2 * phase);
}

static void transition_sample(dry_transition *t, double *l, double *r) {
    if (t->pending) {
        t->pending = false;
        t->from_l = t->last_l;
        t->from_r = t->last_r;
        t->length = t->remaining = t->requested;
        if (*l == t->last_l && *r == t->last_r)
            t->remaining = 0;
    }
    if (t->remaining) {
        if (t->remaining != 1) {
            double mix = transition_curve(t->length, t->remaining);
            *l = t->from_l * (1 - mix) + *l * mix;
            *r = t->from_r * (1 - mix) + *r * mix;
        }
        --t->remaining;
    }
    t->last_l = *l;
    t->last_r = *r;
}

static bool valid_rate(double rate) {
    return isfinite(rate) && rate > 0;
}

tdj_asset *tdj_asset_create(const float *samples, uint64_t frames, double rate) {
    if (!samples || !frames || frames > SIZE_MAX / (2 * sizeof(float)) || !valid_rate(rate))
        return NULL;
    tdj_asset *asset = calloc(1, sizeof(*asset));
    if (!asset)
        return NULL;
    asset->bytes = (size_t)frames * 2 * sizeof(float);
    float *copy = malloc(asset->bytes);
    if (!copy) {
        free(asset);
        return NULL;
    }
    memcpy(copy, samples, asset->bytes);
    asset->samples = copy;
    asset->frames = frames;
    asset->rate = rate;
    return asset;
}

tdj_asset *tdj_asset_map(const char *path, uint64_t frames, double rate) {
    if (!path || !frames || frames > SIZE_MAX / (2 * sizeof(float)) || !valid_rate(rate))
        return NULL;
    int fd = open(path, O_RDONLY);
    if (fd < 0)
        return NULL;
    size_t bytes = (size_t)frames * 2 * sizeof(float);
    struct stat info;
    if (fstat(fd, &info) || info.st_size < 0 || (uint64_t)info.st_size != bytes) {
        close(fd);
        return NULL;
    }
    void *mapping = mmap(NULL, bytes, PROT_READ, MAP_PRIVATE, fd, 0);
    close(fd);
    if (mapping == MAP_FAILED)
        return NULL;
    // Complete the first read of each mapped page on the loader, before a deck
    // becomes ready. A page-in must not be deferred to its first audio sample.
    // These clean pages remain reclaimable. This does not lock track-sized RAM.
    (void)madvise(mapping, bytes, MADV_WILLNEED);
    long system_page = sysconf(_SC_PAGESIZE);
    size_t page = system_page > 0 ? (size_t)system_page : 4096;
    const volatile unsigned char *source = mapping;
    for (size_t offset = 0; offset < bytes;) {
        (void)source[offset];
        if (bytes - offset <= page)
            break;
        offset += page;
    }
    tdj_asset *asset = calloc(1, sizeof(*asset));
    if (!asset) {
        munmap(mapping, bytes);
        return NULL;
    }
    asset->samples = mapping;
    asset->frames = frames;
    asset->rate = rate;
    asset->bytes = bytes;
    asset->mapped = true;
    return asset;
}

tdj_asset *tdj_asset_create_stems(const tdj_asset *master, const tdj_asset *const *stems) {
    if (!master || !master->samples || !stems || master->stems[0])
        return NULL;
    for (unsigned i = 0; i < 4; ++i)
        if (!stems[i] || !stems[i]->samples || stems[i]->frames != master->frames || stems[i]->rate != master->rate)
            return NULL;
    tdj_asset *asset = calloc(1, sizeof(*asset));
    if (!asset)
        return NULL;
    asset->samples = master->samples;
    asset->frames = master->frames;
    asset->rate = master->rate;
    for (unsigned i = 0; i < 4; ++i)
        asset->stems[i] = stems[i];
    return asset;
}

#define TDJ_STEM_DEFAULT UINT64_C(0x007f007f007f007f)

void tdj_asset_destroy(tdj_asset *asset) {
    if (!asset)
        return;
    if (asset->stream)
        tdj_stream_destroy(asset);
    else if (asset->mapped)
        munmap((void *)asset->samples, asset->bytes);
    else if (!asset->stems[0])
        free((void *)asset->samples);
    free(asset);
}

bool tdj_beatgrid_validate(tdj_beatgrid_map m, uint64_t frames) {
    if (m.count < 2 || m.count > TDJ_MAX_GRID_ANCHORS || !valid_rate(m.sample_rate) || m.downbeat < 0 ||
        m.downbeat > 3 || !frames)
        return false;
    for (unsigned i = 0; i < m.count; i++) {
        if (!isfinite(m.beats[i]) || !isfinite(m.frames[i]) || m.frames[i] < 0 || m.frames[i] >= frames)
            return false;
        if (i) {
            double beats = m.beats[i] - m.beats[i - 1], delta = m.frames[i] - m.frames[i - 1];
            double bpm = 60 * m.sample_rate * beats / delta;
            if (!isfinite(beats) || !isfinite(delta) || beats <= 0 || delta <= 0 || !isfinite(bpm) || bpm < 20 ||
                bpm > 400)
                return false;
        }
    }
    return true;
}
static unsigned map_segment(const tdj_beatgrid_map *m, double value, bool inverse) {
    const double *x = inverse ? m->frames : m->beats;
    unsigned low = 0, high = m->count - 1;
    while (low + 1 < high) {
        unsigned mid = (low + high) / 2;
        if (x[mid] <= value)
            low = mid;
        else
            high = mid;
    }
    return low;
}
static double map_lookup(const tdj_beatgrid_map *m, double value, bool inverse) {
    if (m->count < 2 || m->count > TDJ_MAX_GRID_ANCHORS || !isfinite(value))
        return NAN;
    const double *x = inverse ? m->frames : m->beats, *y = inverse ? m->beats : m->frames;
    unsigned i = map_segment(m, value, inverse);
    return y[i] + (value - x[i]) * (y[i + 1] - y[i]) / (x[i + 1] - x[i]);
}
double tdj_beatgrid_frame(tdj_beatgrid_map m, double beat) {
    return map_lookup(&m, beat, false);
}
double tdj_beatgrid_beat(tdj_beatgrid_map m, double frame) {
    return map_lookup(&m, frame, true);
}
static double deck_beat(deck *d, double frame) {
    return d->map.count ? map_lookup(&d->map, frame, true) : (frame - d->anchor) * d->bpm / (60 * d->asset->rate);
}
static double deck_frame(deck *d, double beat) {
    return d->map.count ? map_lookup(&d->map, beat, false) : d->anchor + beat * 60 * d->asset->rate / d->bpm;
}
static double grid_click_sample(deck *d, double rate, double step) {
    double frame = d->position - d->grid_click_offset;
    if (!d->grid_click_position_valid || frame < d->grid_click_last ||
        frame - d->grid_click_last > 2 * fmax(1, fabs(step))) {
        d->grid_click_next = deck_frame(d, ceil(deck_beat(d, frame) - 1e-9));
        d->grid_click_position_valid = true;
        d->grid_click_age = 0;
    }
    d->grid_click_last = frame;
    if (frame >= d->grid_click_next - 1e-8) {
        d->grid_click_next = deck_frame(d, floor(deck_beat(d, frame) + 1e-9) + 1);
        d->grid_click_age = 1;
    }
    if (!d->grid_click_age)
        return 0;
    double seconds = (d->grid_click_age++ - 1) / rate;
    if (seconds >= 0.012) {
        d->grid_click_age = 0;
        return 0;
    }
    double envelope = fmin(seconds * 1000, 1) * (1 - seconds / 0.012);
    double phase = seconds * 1500;
    double triangle = 1 - 4 * fabs(phase - floor(phase) - 0.5);
    return 0.16 * envelope * triangle;
}
static double deck_bpm_at(deck *d, double frame) {
    if (!d->map.count)
        return d->bpm;
    unsigned i = map_segment(&d->map, frame, true);
    return 60 * d->map.sample_rate * (d->map.beats[i + 1] - d->map.beats[i]) /
           (d->map.frames[i + 1] - d->map.frames[i]);
}
static double deck_bpm(deck *d) {
    return deck_bpm_at(d, d->position);
}
/**
 * Measures bar phase without straightening the internal beats.
 */
static double groove_bar_phase(deck *d, double position) {
    double beat = deck_beat(d, position) - d->map.downbeat;
    double bar = floor(beat / 4) * 4;
    double first = deck_frame(d, bar + d->map.downbeat);
    double last = deck_frame(d, bar + d->map.downbeat + 4);
    return bar + 4 * (position - first) / (last - first);
}
static double ticks_at(const tdj_engine *e, uint64_t frame) {
    return e->epoch_ticks + (e->running ? (double)(frame - e->epoch_frame) * e->bpm : 0);
}
static double ticks_now(tdj_engine *e) {
    return ticks_at(e, e->frame);
}
static double beat_now(tdj_engine *e) {
    return ticks_now(e) / (60 * e->rate);
}

static bool direct_jump_at_file_end(const deck *d) {
    // Allow source cursor roundoff when the source and output rates differ.
    return fabs(d->position - d->asset->frames) <= 1e-5 && d->jump_pending && !d->jump_loop &&
           !d->touch_active && !d->loop_enabled && d->promoted_exit == PROMOTED_EXIT_IDLE;
}

static bool ordinary_loop_exit_pending(const deck *d) {
    return d->jump_pending && d->jump_loop && d->pending_loop_end == 0 &&
           d->promoted_exit == PROMOTED_EXIT_IDLE;
}

static bool stutter_loop_exit_pending(const deck *d) {
    return ordinary_loop_exit_pending(d) && !d->loop_enabled && d->held_stutter_rate > 0;
}

static uint64_t output_frame_for_beat(tdj_engine *e, double beat, bool round_down) {
    double offset = (beat * (60 * e->rate) - e->epoch_ticks) / e->bpm;
    if (offset <= 0)
        return e->frame;
    // Allow one millionth of a frame for rounding noise at a whole-frame deadline.
    double frame = round_down ? floor(offset + 1e-6) : ceil(offset - 1e-6);
    return frame < (double)(UINT64_MAX - e->epoch_frame)
        ? e->epoch_frame + (uint64_t)frame : UINT64_MAX;
}

static double scratch_flux_clock_frame(scratch_flux_clock clock, double tick) {
    return clock.frame + trunc((tick / 4096 - clock.beat) * 60 / clock.bpm * 44100);
}

static scratch_flux_clock scratch_flux_master_clock(const tdj_engine *e);

static bool synced_fixed_grid(const deck *d) {
    return d->synced && d->bpm > 0 && !d->map.count && !d->groove.mode;
}

static const scratch_flux_clock *promoted_exit_clock(const tdj_engine *e, int index) {
    const deck *d = &e->decks[index];
    const scratch_flux_clock *clock = &e->transitions[index].loop_exit_clock;
    return synced_fixed_grid(d) && clock->bpm > 0 && clock->bpm == (float)e->bpm
        ? clock : NULL;
}

static double promoted_exit_reference_frame(const tdj_engine *e, int index) {
    const deck *d = &e->decks[index];
    const scratch_flux_clock *clock = promoted_exit_clock(e, index);
    if (clock)
        return scratch_flux_clock_frame(*clock, d->jump_beat * 4096);
    if (synced_fixed_grid(d))
        return scratch_flux_clock_frame(scratch_flux_master_clock(e), d->jump_beat * 4096);
    return NAN;
}

static bool tempo_replaces_loop_exit(const deck *d) {
    return d->tempo_change.deadline && !d->tempo_change.keeps_loop && !d->tempo_change.follows_exit;
}

static uint64_t promoted_exit_output_frame(tdj_engine *e, int index) {
    const deck *d = &e->decks[index];
    if (d->tempo_change.prior_release_deadline)
        return d->tempo_change.prior_release_deadline;
    if (tempo_replaces_loop_exit(d))
        return d->tempo_change.deadline;
    double reference = promoted_exit_reference_frame(e, index);
    if (isfinite(reference)) {
        double frame = round(reference * e->rate / 44100);
        if (frame >= 0 && frame < 0x1p64) {
            uint64_t output = (uint64_t)frame;
            return output > e->frame ? output : e->frame;
        }
    }
    return output_frame_for_beat(e, d->jump_beat, true);
}
static double deck_source_rate(deck *d, double master) {
    if (!d->braking && d->synced && d->groove.mode)
        return d->groove.rate;
    return !d->braking && d->synced && d->bpm > 0 ? master / deck_bpm(d) : d->free_rate;
}

static double source_rate(tdj_engine *e, deck *d) {
    if (d->tempo_change.outgoing_speed > 0)
        return d->tempo_change.outgoing_speed;
    return d->prepared_end_speed > 0 ? d->prepared_end_speed : deck_source_rate(d, e->bpm);
}

static bool saved_loop_cache_matches_rate(deck *d, const saved_loop_cache *slot, double speed) {
    return d->asset && d->asset->rate == slot->request.source_rate && d->keylock && !d->loop_rolling &&
        !d->map.count && !d->groove.mode && !d->braking && !d->vocal_mode && !d->stem_split &&
        (!d->asset->stems[0] || d->stem_mix == TDJ_STEM_DEFAULT) &&
        d->performance_rate == 1 && slot->request.generation == d->generation &&
        slot->request.speed == speed;
}

static bool saved_loop_cache_playback_matches(tdj_engine *e, deck *d, const saved_loop_cache *slot) {
    return !slot->waiting_for_tempo && saved_loop_cache_matches_rate(d, slot, source_rate(e, d));
}

static bool saved_loop_cache_matches(tdj_engine *e, deck *d, const saved_loop_cache *slot) {
    return !slot->released && d->loop_enabled && saved_loop_cache_playback_matches(e, d, slot) &&
        slot->request.loop_start == d->loop_start &&
        slot->request.loop_end == d->loop_end;
}

static bool unlooped_preview_cache_matches(tdj_engine *e, deck *d, const saved_loop_cache *slot) {
    return slot->request.loop_end == 0 && !d->loop_enabled && !d->touch_was_playing && d->touch_end <= 0 &&
        (d->touch_active || (d->ordinary_freeze && d->slice_play_promoted)) &&
        saved_loop_cache_playback_matches(e, d, slot);
}

static saved_loop_cache *unlooped_preview_cache(tdj_engine *e, int index) {
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    return slot && unlooped_preview_cache_matches(e, &e->decks[index], slot) ? slot : NULL;
}

static saved_loop_cache *pad_preview_cache(tdj_engine *e, int index) {
    return e->decks[index].ordinary_freeze ? NULL : unlooped_preview_cache(e, index);
}

static double saved_loop_cache_offset(const saved_loop_cache *slot, double position, double output_rate) {
    double frame = position / slot->source_frames_per_cache_frame;
    return (output_rate == 44100 ? round(frame) : frame) - slot->request.first_frame;
}

static double saved_loop_cache_reference_position(const saved_loop_cache *slot, double position,
                                                  double output_rate, uint64_t frame, double phase) {
    double reference = (double)frame * 44100 / output_rate;
    double offset = position / slot->source_frames_per_cache_frame - phase + (round(reference) - reference);
    return round(offset) * slot->source_frames_per_cache_frame;
}

static double align_saved_loop_cache_offset(const saved_loop_cache *slot, double offset, double phase) {
    if (!phase)
        return offset;
    double aligned = offset - phase;
    return aligned >= 0 && aligned < slot->frames - 1 ? aligned : offset;
}

static double released_saved_loop_cache_offset(const saved_loop_cache *slot, const dry_transition *transition,
                                                double position, double output_rate) {
    double offset = saved_loop_cache_offset(slot, position, output_rate);
    return align_saved_loop_cache_offset(slot, offset, transition->saved_loop_report_phase);
}

static inline void read_saved_loop_cache_frame(const saved_loop_cache *slot, unsigned frame, float *left, float *right) {
    if (slot->file) {
        tdj_stream_render_read_stereo(slot->file, frame, left, right);
        return;
    }
    unsigned format = slot->packed_format;
    if (!format) {
        *left = slot->pcm[2 * frame];
        *right = slot->pcm[2 * frame + 1];
        return;
    }
    unsigned record = frame / TDJ_KEYLOCK_CACHE_HOP;
    unsigned last_record = slot->frames / TDJ_KEYLOCK_CACHE_HOP - 1;
    if (record > last_record)
        record = last_record;
    const uint8_t *bytes = (const uint8_t *)slot->pcm + record * tdj_packed_loop_stride(format);
    float scale = tdj_packed_loop_scale(bytes);
    unsigned record_frame = frame - record * TDJ_KEYLOCK_CACHE_HOP;
    const uint8_t *pcm = bytes + sizeof(scale) + tdj_packed_loop_frame_bytes(format) * record_frame;
    if (format == TDJ_KEYLOCK_CACHE_PACKED_12) {
        *left = (pcm[0] + (((pcm[1] & 15) ^ 8) << 8) - 2048) * scale;
        *right = ((pcm[1] >> 4) + ((pcm[2] ^ 128) << 4) - 2048) * scale;
    } else {
        *left = tdj_packed_loop_sample(pcm, format) * scale;
        *right = tdj_packed_loop_sample(pcm + format, format) * scale;
    }
}

static inline bool read_saved_loop_cache_pair(const saved_loop_cache *slot, unsigned first, unsigned next,
                                              float fraction, float *left, float *right) {
    if (slot->file && (!tdj_stream_has_frames(slot->file, first, (uint64_t)first + 1) ||
                       !tdj_stream_has_frames(slot->file, next, (uint64_t)next + 1)))
        return false;
    float next_l, next_r;
    read_saved_loop_cache_frame(slot, first, left, right);
    read_saved_loop_cache_frame(slot, next, &next_l, &next_r);
    *left += (next_l - *left) * fraction;
    *right += (next_r - *right) * fraction;
    return true;
}

static inline bool read_saved_loop_cache_seam(const saved_loop_cache *slot, double offset, float *left, float *right) {
    unsigned last = slot->loop_out - 1;
    return read_saved_loop_cache_pair(slot, last, slot->loop_in, (float)(offset - last), left, right);
}

static bool read_saved_loop_cache_at_offset(const saved_loop_cache *slot, double offset, float *left, float *right) {
    if (!(offset >= 0 && offset < slot->frames - 1))
        return false;
    uint32_t first = (uint32_t)offset;
    float fraction = (float)(offset - first);
    if (slot->file && !tdj_stream_has_frames(slot->file, first, (uint64_t)first + (fraction ? 2 : 1)))
        return false;
    if (slot->file || slot->packed_format) {
        read_saved_loop_cache_frame(slot, first, left, right);
        if (fraction) {
            float next_l, next_r;
            read_saved_loop_cache_frame(slot, first + 1, &next_l, &next_r);
            *left += (next_l - *left) * fraction;
            *right += (next_r - *right) * fraction;
        }
        return true;
    }
    float a = slot->pcm[2 * first], b = slot->pcm[2 * first + 1];
    *left = a + (slot->pcm[2 * first + 2] - a) * fraction;
    *right = b + (slot->pcm[2 * first + 3] - b) * fraction;
    return true;
}

static bool read_saved_loop_cache(const saved_loop_cache *slot, double position, double output_rate,
                                  float *left, float *right) {
    return read_saved_loop_cache_at_offset(slot, saved_loop_cache_offset(slot, position, output_rate), left, right);
}

static bool read_parked_loop_cache(const saved_loop_cache *slot, double head, double reference_frame,
                                   double *offset, float *left, float *right) {
    // Read the samples the 44.1 kHz mixer would select on either side of this output frame.
    double fraction = reference_frame - floor(reference_frame);
    // Keep rounding and wrap decisions stable when the output clock accumulates error.
    double first = head - fraction + 1e-7;
    if (slot->request.loop_prefix || (first >= slot->loop_in + 1 && first + 1 < slot->loop_out)) {
        *offset = round(first) + fraction;
        return read_saved_loop_cache_at_offset(slot, *offset, left, right);
    }
    double scale = slot->source_frames_per_cache_frame;
    double start = slot->request.loop_start / scale - slot->request.first_frame;
    double end = slot->request.loop_end / scale - slot->request.first_frame;
    double lower = round(tdj_loop_wrap_position(first, start, end));
    double upper = round(tdj_loop_wrap_position(first + 1, start, end));
    *offset = lower + fraction;
    if (!fraction || upper == lower + 1)
        return read_saved_loop_cache_at_offset(slot, *offset, left, right);
    if (lower < 0 || upper < 0 || lower >= slot->frames - 1 || upper >= slot->frames - 1)
        return false;
    return read_saved_loop_cache_pair(slot, (unsigned)lower, (unsigned)upper, (float)fraction, left, right);
}

static bool saved_loop_file_covers(const saved_loop_cache *slot, double first, double last) {
    return !slot->file || ((!slot->file_cutoff || last < slot->file_cutoff) &&
           tdj_stream_has_frames(slot->file, (uint64_t)first, (uint64_t)last + 1));
}

static bool saved_loop_cache_covers_tail(const saved_loop_cache *slot, double start, double end, double output_rate) {
    double first = saved_loop_cache_offset(slot, start, output_rate);
    double last = saved_loop_cache_offset(slot, end, output_rate) + SAVED_LOOP_CACHE_RETURN_FRAMES;
    return first >= 0 && last < slot->frames - 1 && saved_loop_file_covers(slot, first, last + 1);
}

static double saved_loop_cache_tail_gain(const saved_loop_cache *slot, double offset) {
    double remaining = slot->frames - 1 - offset;
    double gain = fmin(1, remaining / SAVED_LOOP_CACHE_RETURN_FRAMES);
    return gain * gain * (3 - 2 * gain);
}

static float keylock_cache_overlap_gain(unsigned frame, unsigned render_age) {
    unsigned offset = frame % TDJ_KEYLOCK_CACHE_HOP;
    unsigned segment_age = render_age % HOTCUE_SEGMENT_FRAMES;
    // The adjacent records share the first 255 samples. Their gains sum to 255/256 through the segment.
    return frame >= TDJ_KEYLOCK_CACHE_HOP && offset < TDJ_KEYLOCK_CACHE_OVERLAP + segment_age ? 255.0f / 256 : 1;
}

static float resampled_cache_overlap_gain(double offset, double reference_age, unsigned loop_start, unsigned loop_end) {
    unsigned first = (unsigned)offset;
    // A wrap restarts the record's gain hold from Loop In.
    if (loop_end)
        reference_age = fmax(0, fmin(reference_age, offset - loop_start));
    unsigned age = (unsigned)round(reference_age);
    float a = keylock_cache_overlap_gain(first, age);
    float b = loop_end && first + 1 == loop_end ? keylock_cache_overlap_gain(loop_start, 0)
                                               : keylock_cache_overlap_gain(first + 1, age + 1);
    return a + (b - a) * (float)(offset - first);
}

static void apply_cache_overlap_gain(const saved_loop_cache *slot, double reference_step, double offset,
                                     unsigned render_age, unsigned segment_frames, float *left, float *right) {
    if (!slot->has_chunk_overlaps || reference_step > 1 || (reference_step < 1 && !slot->request.loop_end))
        return;
    float gain = reference_step == 1 ? keylock_cache_overlap_gain((unsigned)offset, render_age)
        : resampled_cache_overlap_gain(offset, (render_age % segment_frames) * reference_step, 0, 0);
    *left *= gain;
    *right *= gain;
}

static double saved_loop_file_gain(saved_loop_cache *slot, double offset, bool wraps) {
    if (!slot->file || !(offset >= 0 && offset < slot->frames - 1))
        return 1;
    uint64_t frame = (uint64_t)offset;
    uint64_t next = (frame / TDJ_STREAM_BLOCK_FRAMES + 1) * TDJ_STREAM_BLOCK_FRAMES;
    uint32_t limit = wraps ? slot->loop_out : slot->frames;
    if (!slot->file_cutoff && next < limit && next - offset <= SAVED_LOOP_CACHE_RETURN_FRAMES + 1 &&
        !tdj_stream_has_frames(slot->file, next, next + 1))
        slot->file_cutoff = (uint32_t)next;
    if (!slot->file_cutoff)
        return 1;
    double gain = fmax(0, fmin(1, (slot->file_cutoff - 1 - offset) / SAVED_LOOP_CACHE_RETURN_FRAMES));
    return gain * gain * (3 - 2 * gain);
}

static double sample_saved_loop_cache(tdj_engine *e, int index, deck *d, double wrap_start, double wrap_end,
                                      unsigned render_age, unsigned segment_frames, double reference_step,
                                      float *left, float *right) {
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    if (!slot)
        return 0;
    if (slot->waiting_for_tempo) {
        if (!e->transitions[index].saved_loop_audition || !d->touch_active || !d->loop_enabled ||
            slot->request.generation != d->generation || slot->request.loop_start != d->loop_start ||
            slot->request.loop_end != d->loop_end)
            release_saved_loop_cache(e, index);
        return 0;
    }
    dry_transition *transition = &e->transitions[index];
    double blend = transition->late_loop_cache_blend
        ? transition_curve(transport_edge_frames(e), transition->late_loop_cache_blend--) : 1;
    prepared_loop_end *end = &transition->prepared_end;
    if (end->active) {
        bool matches = end->freeze_return ? unlooped_preview_cache_matches(e, d, slot)
                                         : !d->touch_active && saved_loop_cache_playback_matches(e, d, slot);
        double offset = end->freeze_return ? saved_loop_cache_offset(slot, end->cursor, e->rate)
            : released_saved_loop_cache_offset(slot, transition, end->cursor, e->rate);
        double ready_gain = saved_loop_file_gain(slot, offset, false);
        if (ready_gain > 0 && !wrap_end && matches && read_saved_loop_cache_at_offset(slot, offset, left, right)) {
            apply_cache_overlap_gain(slot, reference_step, offset, render_age, segment_frames, left, right);
            return ready_gain;
        }
        release_saved_loop_cache(e, index);
        if (d->position >= d->asset->frames) {
            *left = *right = 0;
            return 1;
        }
        return 0;
    }
    if (slot->request.loop_end == 0) {
        double offset = saved_loop_cache_offset(slot, d->position, e->rate);
        if (!wrap_end && unlooped_preview_cache_matches(e, d, slot) &&
            read_saved_loop_cache_at_offset(slot, offset, left, right)) {
            apply_cache_overlap_gain(slot, reference_step, offset, render_age, segment_frames, left, right);
            return saved_loop_cache_tail_gain(slot, offset);
        }
    } else if (slot->released) {
        double offset = released_saved_loop_cache_offset(slot, transition, d->position, e->rate);
        double ready_gain = saved_loop_file_gain(slot, offset, false);
        if (ready_gain > 0 && !wrap_end && !d->touch_active && saved_loop_cache_playback_matches(e, d, slot) &&
            read_saved_loop_cache_at_offset(slot, offset, left, right)) {
            apply_cache_overlap_gain(slot, reference_step, offset, render_age, segment_frames, left, right);
            return blend * fmin(ready_gain, saved_loop_cache_tail_gain(slot, offset));
        }
    } else if (saved_loop_cache_matches(e, d, slot) && wrap_start == d->loop_start && wrap_end == d->loop_end) {
        double read_head = saved_loop_cache_offset(slot, d->position, e->rate);
        if (transition->parked_loop_reference_reads) {
            double offset;
            double reference_frame = (e->frame - d->last_start) * reference_step;
            if (read_parked_loop_cache(slot, read_head, reference_frame, &offset, left, right)) {
                double ready_gain = slot->request.loop_prefix ? saved_loop_cache_tail_gain(slot, offset)
                    : saved_loop_file_gain(slot, offset, true);
                if (ready_gain > 0) {
                    apply_cache_overlap_gain(slot, reference_step, offset, render_age, segment_frames, left, right);
                    return blend * ready_gain;
                }
            }
        }
        double phase = transition->saved_loop_preview_phase;
        double offset = align_saved_loop_cache_offset(slot, read_head, phase);
        // After the preview lead-in, the corrected read stays inside the loop.
        if (slot->loop_out && read_head >= slot->loop_in && read_head - phase < slot->loop_in &&
            !transition->preview_started && !transition->preview_fade)
            offset = tdj_loop_wrap_position(read_head - phase, slot->loop_in, slot->loop_out);
        if (reference_step != 1 && slot->loop_out && offset >= slot->loop_out - 1) {
            if (offset >= slot->loop_out)
                offset = tdj_loop_wrap_position(offset, slot->loop_in, slot->loop_out);
            if (offset >= slot->loop_out - 1 && read_saved_loop_cache_seam(slot, offset, left, right)) {
                if (slot->has_chunk_overlaps && reference_step < 1) {
                    double age = (render_age % segment_frames) * reference_step;
                    float gain = resampled_cache_overlap_gain(offset, age, slot->loop_in, slot->loop_out);
                    *left *= gain;
                    *right *= gain;
                }
                return blend;
            }
        }
        double ready_gain = saved_loop_file_gain(slot, offset, true);
        if (ready_gain > 0 && read_saved_loop_cache_at_offset(slot, offset, left, right)) {
            apply_cache_overlap_gain(slot, reference_step, offset, render_age, segment_frames, left, right);
            return blend * (slot->request.loop_prefix ? saved_loop_cache_tail_gain(slot, offset) : ready_gain);
        }
    }
    release_saved_loop_cache(e, index);
    return 0;
}

static bool active_stutter_slice(const deck *d) {
    return d->touch_active && (d->stutter.count || (d->stutter_contact && d->touch_end > d->touch_start));
}

static bool keeps_stutter_rate_during_tempo_edit(const deck *d) {
    return d->state == TDJ_PLAYING && d->synced && !d->map.count && !d->groove.mode &&
           active_stutter_slice(d) && d->touch_was_playing && !d->slice_play_promoted;
}

static void note_live_keylock_rate_change(deck *d, deck *proposed, double master, double next_master) {
    if (d->state == TDJ_PLAYING && d->keylock &&
        fabs(deck_source_rate(d, master) - 1) <= 1e-12 && fabs(deck_source_rate(proposed, next_master) - 1) > 1e-12)
        d->keylock_enable_pending = true;
}

static double prepared_hotcue_preroll(double cue, double sample_rate, double speed, bool keylock) {
    float rate = isfinite(speed) && speed > 0 ? (float)speed : 1;
    double lead = truncf(255 / rate);
    if (keylock && (rate != 1 || sample_rate != 44100)) {
        double cache_frame = truncf((float)(cue * 44100 / sample_rate) / rate);
        return (cache_frame - lead) * rate * sample_rate / 44100;
    }
    return cue - lead * sample_rate / 44100;
}

static double prepared_hotcue_entry(deck *d, double cue, double master) {
    double speed = d->map.count ? 1 : deck_source_rate(d, master);
    return fmin(d->asset->frames, tdj_prepared_hotcue_preroll(cue, d->asset->rate, speed, d->keylock));
}

static double saved_loop_tempo_entry(const deck *d, const saved_loop_tempo_change *change, float speed) {
    double scale = d->asset->rate / 44100;
    return change->cue - truncf(255 / speed) * (double)speed * scale;
}

static double saved_loop_tempo_fade_entry(const deck *d, const saved_loop_tempo_change *change) {
    return change->starts_past_loop ? d->loop_start : saved_loop_tempo_entry(d, change, (float)change->incoming_speed);
}

static double promoted_loop_exit_entry(deck *d, double master) {
    if (tempo_replaces_loop_exit(d))
        return saved_loop_tempo_fade_entry(d, &d->tempo_change);
    if (d->tempo_change.follows_exit && d->tempo_change.outgoing_speed > 0)
        return fmin(d->asset->frames, tdj_prepared_hotcue_preroll(d->pending_loop_position, d->asset->rate,
                                                                 d->tempo_change.outgoing_speed, d->keylock));
    return prepared_hotcue_entry(d, d->pending_loop_position, master);
}

/**
 * Keeps auxiliary performances on their existing clock phase.
 */
static bool groove_clock_in_use(tdj_engine *e) {
    loop_recorder *r = atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire);
    if (r && (r->armed || r->recording || r->playing))
        return true;
    for (unsigned i = 0; i < TDJ_PATTERN_UNITS; ++i)
        if ((atomic_load_explicit(&e->pattern_settings[i], memory_order_relaxed) & 0x1f0000) > 0x100000)
            return true;
    return false;
}

static uint32_t beat_fix_clock_decks(tdj_engine *e) {
    uint32_t eligible = 0, playing = 0;
    for (int i = 0; i < e->deck_count; ++i) {
        const deck *d = &e->decks[i];
        if (d->state == TDJ_QUEUED)
            return 0;
        if (!d->asset || !d->synced || !(d->bpm > 0))
            continue;
        if (d->state == TDJ_PLAYING)
            playing |= 1u << i;
        if (d->state != TDJ_ENDED && !d->map.count && !d->touch_active && !d->braking &&
            d->performance_rate == 1 && !d->jump_pending && !d->loop_rolling && !d->stream_failed)
            eligible |= 1u << i;
    }
    if (playing & (playing - 1))
        return 0;
    if (playing)
        eligible &= playing;
    return eligible && !groove_clock_in_use(e) ? eligible : 0;
}

static uint32_t live_sync_clock_decks(tdj_engine *e) {
    if (!e->running)
        return 0;
    uint32_t eligible = 0, references = 0;
    for (int i = 0; i < e->deck_count; ++i) {
        const deck *d = &e->decks[i];
        if (d->state == TDJ_QUEUED || d->jump_pending || d->scratch_resume_at || d->slice_play_preparing ||
            d->touch_active)
            return 0;
        if (d->state != TDJ_PLAYING)
            continue;
        if (d->synced && d->bpm > 0)
            references |= 1u << i;
        if (d->bpm > 0 && d->bpm <= 1000 && !d->map.count && !d->groove.mode &&
            !d->loop_rolling && !d->hotcue_loop_tail && !d->braking && d->performance_rate == 1 && !d->stream_failed)
            eligible |= 1u << i;
    }
    if (references & (references - 1))
        return 0;
    if (references)
        eligible &= references;
    return eligible && !groove_clock_in_use(e) ? eligible : 0;
}

static double active_grid_downbeat(const deck *d) {
    return d->map.count ? d->map.downbeat : d->downbeat;
}

static double loop_exit_position(deck *d, double reference_beat) {
    if (!d->flux_enabled)
        return d->position;
    double position = d->continuing;
    if (d->state == TDJ_PLAYING && d->synced && d->bpm > 0 && !d->map.count) {
        double beat = deck_beat(d, position) - d->downbeat;
        double corrected = tdj_flux_exit_beat(beat, reference_beat);
        if (corrected != beat)
            position = deck_frame(d, corrected + d->downbeat);
    }
    return fmax(0, fmin(d->asset->frames, position));
}

static int flex_reference(tdj_engine *e, const deck *d, bool *paired) {
    int best = -1;
    for (int i = 0; i < e->deck_count; ++i) {
        deck *other = &e->decks[i];
        if (other == d || other->state != TDJ_PLAYING || !other->asset)
            continue;
        *paired = true;
        if (other->bpm <= 0 || other->touch_active || other->braking ||
            other->stream_starved || other->performance_rate != 1)
            continue;
        if (other->synced && other->map.count &&
            (other->last_start > d->last_start ||
             (other->last_start == d->last_start && other > d)))
            continue;
        if (best < 0 || ((!other->synced || !other->map.count) &&
                         e->decks[best].synced && e->decks[best].map.count))
            best = i;
    }
    return best;
}

static double flex_target_beat(tdj_engine *e, int reference, double beat) {
    if (reference >= 0) {
        deck *peer = &e->decks[reference];
        double downbeat = active_grid_downbeat(peer);
        double next = floor(deck_beat(peer, peer->position) - downbeat) + 1 + downbeat;
        double frame = deck_frame(peer, next);
        double scale = e->bpm / (60 * peer->asset->rate * source_rate(e, peer));
        double delay = (frame - peer->position) * scale;
        if (delay < 0.25) {
            frame = deck_frame(peer, next + 1);
            delay = (frame - peer->position) * scale;
        }
        double limit = peer->loop_enabled ? peer->loop_end : peer->asset->frames;
        if (isfinite(delay) && delay > 0 && frame < limit)
            return beat + delay;
    }
    return floor(beat + 0.25) + 1;
}

/**
 * Updates the phase target without seeking or changing the source grid.
 */
static void groove_update(tdj_engine *e, deck *d, bool advance, bool auxiliary_clock) {
    groove_sync *g = &d->groove;
    // Return to the fixed rate without changing the source cursor.
    if (g->flex_release && !d->map.count && d->synced && d->bpm > 0 &&
        d->state == TDJ_PLAYING && !d->touch_active && !d->braking &&
        d->performance_rate == 1 && !d->loop_enabled && !d->jump_pending && !d->stream_starved) {
        double nominal = e->bpm / d->bpm;
        if (g->master_bpm > 0 && g->master_bpm != e->bpm)
            g->rate *= e->bpm / g->master_bpm;
        g->master_bpm = e->bpm;
        double fraction = fmax(0, fmin(1, (beat_now(e) - g->last_beat) / (g->target_beat - g->last_beat)));
        double eased = fraction * fraction * (3 - 2 * fraction);
        double requested = (g->solo_ratio * e->bpm) * (1 - eased) + nominal * eased;
        bool limited;
        if (advance)
            g->rate = groove_correct_rate(g->rate, requested, nominal, e->rate, d->keylock, &limited);
        if (fraction >= 1 && fabs(g->rate - nominal) < 1e-9)
            *g = (groove_sync){0};
        return;
    }
    if (!d->synced || d->bpm <= 0 || !d->map.count || d->state != TDJ_PLAYING ||
        d->touch_active || d->braking || d->performance_rate != 1 || d->loop_enabled || d->stream_starved) {
        if (g->mode || g->position_valid)
            *g = (groove_sync){0};
        return;
    }
    bool legacy = atomic_load_explicit(&e->sync_entry_policy, memory_order_relaxed) == SYNC_LEGACY;
    bool paired = legacy && auxiliary_clock;
    int reference = -1;
    if (legacy) {
        for (int i = 0; i < e->deck_count && !paired; ++i) {
            deck *other = &e->decks[i];
            paired = other != d && other->synced && other->bpm > 0 && deck_active(other);
        }
    } else {
        reference = flex_reference(e, d, &paired);
    }
    double nominal = e->bpm / d->bpm, beat = beat_now(e);
    bool moved = g->position_valid && (fabs(d->position - g->expected_position) > 0.001 || beat < g->last_beat);
    if (!g->mode)
        g->rate = nominal;
    else if (g->master_bpm > 0 && g->master_bpm != e->bpm)
        g->rate *= e->bpm / g->master_bpm;
    bool master_changed = g->master_bpm > 0 && g->master_bpm != e->bpm;
    g->master_bpm = e->bpm;
    if (!paired) {
        if (legacy) {
            if (g->mode != TDJ_GROOVE_SOLO)
                g->solo_ratio = g->rate / e->bpm;
            g->rate = g->solo_ratio * e->bpm;
        } else if (advance) {
            bool limited;
            g->rate = groove_correct_rate(g->rate, nominal, nominal, e->rate, d->keylock, &limited);
        }
        g->mode = TDJ_GROOVE_SOLO;
        g->target_valid = g->aligned = false;
    } else if (!legacy) {
        uint64_t generation = reference >= 0 ? e->decks[reference].generation : 0;
        if (g->mode == TDJ_GROOVE_SOLO || moved || master_changed || reference != g->reference_deck ||
            generation != g->reference_generation) {
            g->target_valid = g->aligned = false;
        }
        g->reference_deck = reference;
        g->reference_generation = generation;
        if (g->target_valid && beat >= g->target_beat - 1e-9) {
            double tolerance = fmax(2, 0.01 * 60 * d->asset->rate * g->rate / e->bpm);
            g->aligned = fabs(d->position - g->target_frame) <= tolerance;
            g->target_valid = false;
        }
        if (!g->target_valid) {
            g->target_beat = flex_target_beat(e, reference, beat);
            double seconds = (g->target_beat - beat) * 60 / e->bpm;
            double downbeat = active_grid_downbeat(d);
            double now = deck_beat(d, d->position) - downbeat;
            double end = d->position + nominal * d->asset->rate * seconds;
            double projected = deck_beat(d, end) - downbeat;
            g->target_source_beat = fmax(floor(now) + 1, round(projected)) + downbeat;
            g->target_frame = deck_frame(d, g->target_source_beat);
            g->target_valid = true;
        }
        double seconds = (g->target_beat - beat) * 60 / e->bpm;
        double requested = (g->target_frame - d->position) / (seconds * d->asset->rate);
        bool limited;
        double rate = groove_correct_rate(g->rate, requested, nominal, e->rate, d->keylock, &limited);
        if (advance)
            g->rate = rate;
        if (limited)
            g->aligned = false;
        g->mode = limited ? TDJ_GROOVE_LIMITED : g->aligned ? TDJ_GROOVE_ALIGNED : TDJ_GROOVE_ACQUIRING;
    } else {
        if (g->mode == TDJ_GROOVE_SOLO || moved) {
            g->target_valid = g->aligned = false;
        }
        if (!g->target_valid) {
            double source_beat = deck_beat(d, d->position) - d->map.downbeat;
            double next_source_bar = (floor(source_beat / TDJ_GROOVE_INTERVAL_BEATS) + 1)
                * TDJ_GROOVE_INTERVAL_BEATS + d->map.downbeat;
            g->target_beat = (floor(beat / TDJ_GROOVE_INTERVAL_BEATS) + 1) * TDJ_GROOVE_INTERVAL_BEATS;
            for (unsigned attempt = 0; attempt < 2; ++attempt) {
                double predicted = d->position + nominal * d->asset->rate * (g->target_beat - beat) * 60 / e->bpm;
                double projected_beat = deck_beat(d, predicted) - d->map.downbeat;
                g->target_source_beat = floor(projected_beat / TDJ_GROOVE_INTERVAL_BEATS + 0.5)
                    * TDJ_GROOVE_INTERVAL_BEATS + d->map.downbeat;
                if (deck_frame(d, g->target_source_beat) > d->position)
                    break;
                g->target_beat += TDJ_GROOVE_INTERVAL_BEATS;
            }
            g->target_source_beat = fmax(next_source_bar, g->target_source_beat);
            g->target_frame = deck_frame(d, g->target_source_beat);
            g->target_valid = true;
        }
        if (beat >= g->target_beat - 1e-9) {
            double tolerance = fmax(2, 0.01 * 60 * d->asset->rate * g->rate / e->bpm);
            g->aligned = fabs(d->position - g->target_frame) <= tolerance;
            double bars = floor(fmax(0, beat - g->target_beat) / TDJ_GROOVE_INTERVAL_BEATS) + 1;
            g->target_beat += bars * TDJ_GROOVE_INTERVAL_BEATS;
            g->target_source_beat += bars * TDJ_GROOVE_INTERVAL_BEATS;
            g->target_frame = deck_frame(d, g->target_source_beat);
        }
        double seconds = (g->target_beat - beat) * 60 / e->bpm;
        double requested = (g->target_frame - d->position) / (seconds * d->asset->rate);
        bool limited;
        double rate = groove_correct_rate(g->rate, requested, nominal, e->rate, d->keylock, &limited);
        if (advance)
            g->rate = rate;
        if (limited)
            g->aligned = false;
        g->mode = limited ? TDJ_GROOVE_LIMITED : g->aligned ? TDJ_GROOVE_ALIGNED : TDJ_GROOVE_ACQUIRING;
    }
    g->position_valid = true;
    g->last_beat = beat;
    g->expected_position = d->position + (advance ? d->asset->rate / e->rate * g->rate : 0);
}
// Effects follow the master clock when synced, otherwise the deck's own grid.
static void effect_clock(tdj_engine *e, int index, double *bpm, double *beat) {
    deck *d = &e->decks[index];
    if (d->groove.mode == TDJ_GROOVE_SOLO) {
        *bpm = deck_bpm(d) * d->groove.rate;
        *beat = deck_beat(d, d->position) - d->map.downbeat;
        return;
    }
    double tempo = d->asset && !d->synced && d->bpm > 0 ? d->bpm * d->free_rate : 0;
    if (!(isfinite(tempo) && tempo > 0) || !isfinite(d->position)) {
        *bpm = e->bpm;
        *beat = beat_now(e);
        return;
    }
    *bpm = tempo;
    *beat = (d->position - d->anchor) * d->bpm / (60 * d->asset->rate) - d->downbeat;
}

static inline void process_deck_signal(tdj_engine *e, int index, double *left, double *right,
                                       double bypass_left, double bypass_right) {
    double gain = gain_sweep_next(&e->mix.decks[index].gain, e->mix.gain_table);
    bypass_left *= gain;
    bypass_right *= gain;
    *left = *left * gain - bypass_left;
    *right = *right * gain - bypass_right;
    double bpm, beat;
    effect_clock(e, index, &bpm, &beat);
    for (int slot = 0; slot < 3; ++slot)
        fx_process(&e->effects[index][slot], e->rate, bpm, beat, left, right);
    // Keep unsent stems out of the FX rack. EQ and Filter apply to the whole deck.
    *left += bypass_left;
    *right += bypass_right;
    mixer_process_tone(&e->mix, index, left, right);
}

// Raw performance playback does not consume the spectral cursor. Invalidate it
// when crossing that boundary so resumption reads the current source position.
static void set_performance_rate(tdj_engine *e, int index, double value, bool repositioned) {
    deck *d = &e->decks[index];
    bool crossing = (d->performance_rate == 1) != (value == 1);
    bool silence_boundary = (d->performance_rate == 0) != (value == 0);
    if (crossing) {
        d->scratch_keylock_return = value == 1 && d->state == TDJ_PLAYING;
        d->scratch_keylock_return_frame = e->frame;
    }
    d->performance_rate = value;
    if (crossing || repositioned)
        reset_deck_keylock(e, index);
    // Preserve emitted output across pipeline changes and held stops. Ordinary
    // nonzero raw-rate updates keep their continuous cursor and existing ramp.
    if (crossing || silence_boundary || repositioned)
        transition_request(e, index, 0);
}
static void reposition_pad_preview(tdj_engine *e, int index, double rate, saved_loop_cache *slot) {
    // Keep ownership of the immutable cache while resetting the render voice.
    if (slot)
        e->active_saved_loop_cache[index] = NULL;
    set_performance_rate(e, index, rate, true);
    if (slot)
        e->active_saved_loop_cache[index] = slot;
}

static void brake_clear(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    if (!d->braking)
        return;
    d->braking = false;
    d->brake_primed = false;
    d->brake_rate = 0;
    reset_deck_keylock(e, index);
    transition_request(e, index, 0);
}
static bool vocal_read(void *context, uint64_t frame, float *l, float *r) {
    deck *d = context;
    if (frame >= d->asset->frames)
        return false;
    if (d->asset->stream) {
        if (!tdj_stream_render_read_stereo(d->asset, frame, l, r))
            return false;
    } else {
        *l = d->asset->samples[2 * frame];
        *r = d->asset->samples[2 * frame + 1];
    }
    const live_vocal *vocal = d->vocal;
    if (frame >= vocal->first && frame < d->vocal_end) {
        uint64_t offset = frame - vocal->first;
        float fade = fminf(1, fminf(offset, d->vocal_end - frame - 1) / 256);
        float vl = vocal->samples[2 * offset], vr = vocal->samples[2 * offset + 1];
        if (d->vocal_mode == 1) {
            *l += fade * (vl - *l);
            *r += fade * (vr - *r);
        } else {
            *l -= fade * vl;
            *r -= fade * vr;
        }
    }
    return true;
}

static bool stem_active(const deck *d) {
    return d->asset->stems[0] && (d->stem_split || d->stem_mix != TDJ_STEM_DEFAULT);
}

static bool stem_read_lane(deck *d, uint64_t frame, bool bypass, float *l, float *r) {
    *l = *r = 0;
    if (frame >= d->asset->frames)
        return false;
    uint64_t before = frame > 6 ? frame - 6 : 0;
    uint64_t after = frame + 6 < d->asset->frames ? frame + 6 : d->asset->frames - 1;
    uint64_t mix = d->stem_mix;
    for (unsigned i = 0; i < 4; ++i, mix >>= 16) {
        unsigned gain_byte = mix & 127;
        if (!gain_byte)
            continue;
        unsigned send = d->stem_split ? (d->stem_sends >> (8 * i)) & 255 : 255;
        unsigned weight = bypass ? 255 - send : send;
        if (!weight)
            continue;
        float gain = (float)gain_byte / 127 * ((float)weight / 255);
        int filter = (int8_t)(mix >> 8);
        const float *samples = d->asset->stems[i]->samples;
        float left = samples[2 * frame], right = samples[2 * frame + 1];
        if (filter) {
            float low_l = (samples[2 * before] + samples[2 * after] + 2 * left) * 0.25f;
            float low_r = (samples[2 * before + 1] + samples[2 * after + 1] + 2 * right) * 0.25f;
            float amount = (float)filter / 127;
            left += amount < 0 ? (left - low_l) * amount : -low_l * amount;
            right += amount < 0 ? (right - low_r) * amount : -low_r * amount;
        }
        *l += gain * left;
        *r += gain * right;
    }
    return true;
}

static bool stem_read(void *context, uint64_t frame, float *l, float *r) {
    return stem_read_lane(context, frame, false, l, r);
}

static bool stem_bypass_read(void *context, uint64_t frame, float *l, float *r) {
    return stem_read_lane(context, frame, true, l, r);
}

static void stem_bypass_sample(tdj_keylock *processor, deck *d, double position, double rate,
                               double start, double end, float *l, float *r) {
    tdj_keylock_sample_stream(processor, d, stem_bypass_read, d->asset->frames, d->asset->rate,
                              position, rate, d->keylock, start, end, l, r);
}

static void brake_input(tdj_engine *e, int index, double position, double start, double end,
                        float *l, float *r, float *bl, float *br) {
    deck *d = &e->decks[index];
    if (d->stem_split)
        stem_bypass_sample(atomic_load_explicit(&e->stem_keylocks[index], memory_order_relaxed),
                           d, position, d->free_rate, start, end, bl, br);
    if (d->vocal_mode)
        tdj_keylock_sample_stream(e->keylocks[index], d, vocal_read, d->asset->frames, d->asset->rate,
                                 position, d->free_rate, d->keylock, start, end, l, r);
    else if (stem_active(d))
        tdj_keylock_sample_stream(e->keylocks[index], d, stem_read, d->asset->frames, d->asset->rate,
                                 position, d->free_rate, d->keylock, start, end, l, r);
    else if (d->asset->stream)
        tdj_keylock_sample_stream_spans(e->keylocks[index], d->asset, tdj_stream_render_read_stereo,
                                        tdj_stream_render_span, d->asset->frames, d->asset->rate, position,
                                        d->free_rate, d->keylock, start, end, l, r);
    else
        tdj_keylock_sample_loop(e->keylocks[index], d->asset->samples, d->asset->frames, d->asset->rate, position,
                                d->free_rate, d->keylock, start, end, l, r);
}
static double brake_cursor_next(deck *d, double cursor, double step, double start, double end) {
    cursor += step;
    if (end > start)
        cursor = start + fmod(fmax(0, cursor - start), end - start);
    return fmax(0, fmin(d->asset->frames - 1, cursor));
}
static void brake_sample(tdj_engine *e, int index, double start, double end,
                         float *l, float *r, float *bl, float *br) {
    deck *d = &e->decks[index];
    double step = d->asset->rate / e->rate * d->free_rate;
    if (!d->brake_primed) {
        d->brake_cursor = d->position;
        d->brake_phase = 0;
        brake_input(e, index, d->brake_cursor, start, end, &d->brake_l[0], &d->brake_r[0],
                    &d->brake_bypass_l[0], &d->brake_bypass_r[0]);
        d->brake_cursor = brake_cursor_next(d, d->brake_cursor, step, start, end);
        brake_input(e, index, d->brake_cursor, start, end, &d->brake_l[1], &d->brake_r[1],
                    &d->brake_bypass_l[1], &d->brake_bypass_r[1]);
        d->brake_primed = true;
    }
    *l = d->brake_l[0] + (d->brake_l[1] - d->brake_l[0]) * d->brake_phase;
    *r = d->brake_r[0] + (d->brake_r[1] - d->brake_r[0]) * d->brake_phase;
    // A short source envelope reaches zero before the paused path takes over.
    double remaining = d->brake_rate * e->rate * d->brake_seconds / d->brake_strength;
    double gain = remaining <= 1.00001 ? 0 : fmin(1, (remaining - 1) / (e->rate * 0.002));
    *l *= gain;
    *r *= gain;
    if (d->stem_split) {
        *bl = (d->brake_bypass_l[0] + (d->brake_bypass_l[1] - d->brake_bypass_l[0]) * d->brake_phase) * gain;
        *br = (d->brake_bypass_r[0] + (d->brake_bypass_r[1] - d->brake_bypass_r[0]) * d->brake_phase) * gain;
    }
    d->brake_phase += d->brake_rate;
    if (d->brake_phase >= 1) {
        d->brake_phase -= 1;
        d->brake_l[0] = d->brake_l[1];
        d->brake_r[0] = d->brake_r[1];
        d->brake_bypass_l[0] = d->brake_bypass_l[1];
        d->brake_bypass_r[0] = d->brake_bypass_r[1];
        d->brake_cursor = brake_cursor_next(d, d->brake_cursor, step, start, end);
        brake_input(e, index, d->brake_cursor, start, end, &d->brake_l[1], &d->brake_r[1],
                    &d->brake_bypass_l[1], &d->brake_bypass_r[1]);
    }
}
static double maximum_source_rate(deck *d, double master) {
    double rate = d->synced && d->bpm > 0 ? master / deck_bpm(d) : d->free_rate;
    if (d->synced && d->map.count)
        for (unsigned k = 1; k < d->map.count; k++) {
            double bpm = 60 * d->map.sample_rate * (d->map.beats[k] - d->map.beats[k - 1]) /
                         (d->map.frames[k] - d->map.frames[k - 1]);
            rate = fmax(rate, master / bpm);
        }
    if (d->synced && d->map.count) {
        double envelope = master / d->bpm * (1 + TDJ_GROOVE_CORRECTION_PERCENT / 100.0);
        rate = fmax(rate, fmax(d->groove.rate, d->keylock ? fmin(8, envelope) : envelope));
    }
    if (d->groove.flex_release)
        rate = fmax(rate, d->groove.rate);
    if (d->braking)
        rate = fmax(rate, d->free_rate);
    return active_stutter_slice(d) || stutter_loop_exit_pending(d)
        ? fmax(rate, d->held_stutter_rate) : rate;
}
static bool slice_touch(const deck *d) {
    return d->touch_end > d->touch_start ||
           (d->jump_pending && !d->jump_loop && d->pending_touch_end > d->jump_frame);
}

static double touch_entry(double start, double end, double rate) {
    return rate < 0 && end > start ? fmax(start, end - 1) : start;
}

static double pending_touch_entry(const deck *d) {
    if (d->pad_preview_return_frame) {
        if (d->pad_preview_terminal_return)
            return fmin(d->pad_preview_return_position, d->asset->frames - 1);
        return d->pad_preview_return_position;
    }
    double rate = d->pending_touch_rate_valid ? d->pending_touch_rate : 1;
    return touch_entry(d->jump_frame, d->pending_touch_end, rate);
}

static bool valid_stutter(const tdj_stutter_sequence *sequence, double start, double end) {
    unsigned count = sequence->count;
    if (!count)
        return true;
    if (count < 2 || count > TDJ_STUTTER_MAX_SLICES || sequence->slices[0].start != start)
        return false;
    for (unsigned i = 0; i < count; i++) {
        tdj_stutter_slice slice = sequence->slices[i];
        if (!isfinite(slice.start) || !isfinite(slice.end) || slice.end - slice.start < 1 ||
            slice.end > end || (i && slice.start <= sequence->slices[i - 1].start))
            return false;
    }
    return true;
}

static bool same_stutter(const tdj_stutter_sequence *a, const tdj_stutter_sequence *b) {
    return a->count == b->count && !memcmp(a->slices, b->slices, a->count * sizeof(tdj_stutter_slice));
}

static unsigned stutter_slice_at(const tdj_stutter_sequence *sequence, double position) {
    for (unsigned i = 0; i < sequence->count; i++)
        if (position < sequence->slices[i].end)
            return i;
    return 0;
}

static void advance_stutter(deck *d) {
    unsigned count = d->stutter.count;
    const tdj_stutter_slice *slices = d->stutter.slices;
    unsigned index = d->stutter_index;
    double overrun = d->position - slices[index].end;
    if (overrun < 0)
        return;
    double duration = 0;
    for (unsigned i = 0; i < count; i++)
        duration += slices[i].end - slices[i].start;
    if (overrun >= duration)
        overrun = fmod(overrun, duration);
    do {
        index = (index + 1) % count;
        double length = slices[index].end - slices[index].start;
        if (overrun < length)
            break;
        overrun -= length;
    } while (index != d->stutter_index);
    d->stutter_index = index;
    d->position = slices[index].start + overrun;
}

double tdj_loop_wrap_position(double frame, double start, double end) {
    if (frame >= start && frame < end)
        return frame;
    double length = end - start;
    double offset = fmod(frame - start, length);
    return start + (offset < 0 ? offset + length : offset);
}

double tdj_slice_phase_position(double start, double end, double elapsed, double rate) {
    return tdj_loop_wrap_position(touch_entry(start, end, rate) + elapsed * rate, start, end);
}

static double frame_in_loop(const deck *d, double frame) {
    return tdj_loop_wrap_position(frame, d->loop_start, d->loop_end);
}

static unsigned loop_seam_length(const tdj_engine *e, const deck *d, double step) {
    double period = (d->loop_end - d->loop_start) / fmax(1e-12, fabs(step));
    return (unsigned)fmin(ceil(e->rate * 0.002), floor(period / 4));
}

static void smooth_loop_seam(tdj_engine *e, int index, double step) {
    deck *d = &e->decks[index];
    dry_transition *transition = &e->transitions[index];
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    // Smooth any dry contribution during a Key Lock blend.
    if (d->performance_rate != 1 || transition->hotcue.length ||
        (slot && saved_loop_cache_matches(e, d, slot)) || tdj_keylock_fully_spectral(e->keylocks[index]))
        return;
    // Limit the correction to a quarter loop.
    unsigned limit = loop_seam_length(e, d, step);
    if (limit >= 2) {
        if (d->keylock && (transition->saved_loop_audition || d->tempo_change.keeps_loop)) {
            // Preserve the held pad and any scheduled tempo change across the seam.
            transition->pending = true;
            transition->requested = limit;
            return;
        }
        bool queued_exit = d->promoted_exit == PROMOTED_EXIT_QUEUED;
        bool prepared_varispeed = transition->prepared_varispeed;
        scratch_flux_clock exit_clock = transition->loop_exit_clock;
        transition_request(e, index, limit);
        transition->prepared_varispeed = prepared_varispeed;
        if (queued_exit) {
            d->promoted_exit = PROMOTED_EXIT_QUEUED;
            transition->loop_exit_clock = exit_clock;
        }
    }
}

static void scratch_filter_update(scratch_filter *filter, double speed, double rate, bool match_reference_delay) {
    float normalized = (float)fmax(0.2, fmin(1, fabs(speed)));
    if (filter->speed != normalized) {
        filter->speed = normalized;
        const float low = 4.321928094887363f, high = 14.287712379549449f;
        float offset = normalized * (high - low);
        filter->target = exp2f(low + offset);
    }
    float cutoff = filter->cutoff ?
        fmaxf(filter->cutoff * 0.5f, fminf(filter->cutoff * 2, filter->target)) : filter->target;
    if (cutoff == filter->cutoff)
        return;
    filter->cutoff = cutoff;
    const double pi = 3.141592653589793;
    double angle = 2 * pi * cutoff / rate;
    if (match_reference_delay && rate < 44100) {
        // Preserve the low-frequency delay of the 44.1 kHz scratch filter.
        double reference = tan(pi * cutoff / 44100);
        angle = 2 * atan(reference * (44100 / rate));
    }
    angle = fmin(angle, 3.125962885079467);
    double c = cos(angle), s = sin(angle), a0 = 1 + s;
    filter->b0 = (int32_t)((1 - c) * 0.5 / a0 * SCRATCH_FILTER_SCALE);
    filter->b1 = (int32_t)((1 - c) / a0 * SCRATCH_FILTER_SCALE);
    filter->b2 = filter->b0;
    filter->a1 = (int32_t)(-2 * c / a0 * SCRATCH_FILTER_SCALE);
    filter->a2 = (int32_t)((1 - s) / a0 * SCRATCH_FILTER_SCALE);
}

static inline double scratch_filter_sample(const scratch_filter *filter, scratch_filter_channel *channel,
                                           double sample, int gain, int entry_gain) {
    int64_t x = (int64_t)(fmin(64, fmax(-64, sample)) * SCRATCH_FILTER_SCALE);
    if (entry_gain != SCRATCH_GAIN_ONE + 1)
        x = (x * entry_gain) >> 15;
    if (gain != SCRATCH_GAIN_ONE + 1)
        x = (x * gain) >> 15;
    int64_t y = (filter->b0 * x + filter->b1 * channel->x1 + filter->b2 * channel->x2 -
                 filter->a1 * channel->y1 - filter->a2 * channel->y2) >> 24;
    channel->x2 = channel->x1;
    channel->x1 = x;
    channel->y2 = channel->y1;
    channel->y1 = y;
    return (double)y / SCRATCH_FILTER_SCALE;
}

static bool uses_scratch_filter(const deck *d) {
    return d->touch_active && d->s2mk2_scratch && !d->braking && !d->vocal_mode && !stem_active(d);
}

static void scratch_segment(scratch_motion *motion, double platter_rate, double rate_limit,
                            double source_step, unsigned frames) {
    float reported = (float)platter_rate;
    const float encoder_scale = 1.6108843088150024f;
    float error = motion->reference / encoder_scale - reported;
    motion->error_sum += error;
    if (++motion->correction_count == SCRATCH_CORRECTION_WINDOW) {
        motion->correction = motion->error_sum / SCRATCH_CORRECTION_WINDOW;
        motion->error_sum = 0;
        motion->correction_count = 0;
    }

    unsigned history = motion->rate_count < SCRATCH_RATE_WINDOW ? motion->rate_count++ : SCRATCH_RATE_WINDOW - 1;
    memmove(motion->rates + 1, motion->rates, history * sizeof(*motion->rates));
    motion->rates[0] = reported + motion->correction;
    float sum = 0;
    for (unsigned i = 0; i < motion->rate_count; ++i)
        sum += motion->rates[i];
    double rate = fmax(-rate_limit, fmin(rate_limit, sum / motion->rate_count));
    motion->read_rate = fabs(rate) * source_step * frames < 0.5 ? 0 : rate;

    motion->gain = motion->gain_target;
    motion->gain_target = fabs((double)reported) < 0.03 ? 0 : SCRATCH_GAIN_ONE;
    motion->gain_step = (motion->gain_target - motion->gain) / (int)frames;
}

static void scratch_cursor_begin(scratch_motion *motion, double position, float step) {
    if (motion->cursor_valid && motion->last_position == position) {
        int64_t whole = (int64_t)motion->phase;
        motion->source_center += whole;
        motion->phase -= whole;
        if (motion->source_step)
            motion->phase = copysignf(motion->phase, motion->source_step);
    } else {
        motion->source_center = (int64_t)position;
        motion->phase = (float)(position - motion->source_center);
        motion->cursor_valid = true;
    }
    if (step < 0 && motion->phase > 0)
        motion->phase = 0;
    motion->source_step = step;
    motion->last_position = position;
}

static double wrap_scratch_cursor(scratch_motion *motion, const deck *d, double position, float step) {
    double start = d->loop_start, end = d->loop_end;
    bool preserve_phase = motion->cursor_valid && motion->last_position == position &&
                          start == trunc(start) && end == trunc(end);
    double cursor = preserve_phase ? motion->source_center + trunc(motion->phase) : position;
    double wrapped;
    if (step < 0 && cursor < start)
        wrapped = preserve_phase ? end - fmod(start - cursor, end - start) : frame_in_loop(d, cursor);
    else if (step > 0 && cursor > end)
        wrapped = frame_in_loop(d, cursor);
    else
        return position;
    if (!preserve_phase)
        return wrapped;
    motion->source_center += (int64_t)(wrapped - cursor);
    motion->last_position = motion->source_center + (double)motion->phase;
    return motion->last_position;
}

static double scratch_report_cursor(const scratch_motion *motion, double scale) {
    return round(motion->source_center / scale) + trunc(motion->phase / scale);
}

static void scratch_file_head(scratch_motion *motion, unsigned frames) {
    motion->silent_frames = 0;
    if (!motion->signed_head || !motion->source_step)
        return;
    int64_t span = (int64_t)roundf(fabsf(motion->source_step) * frames) + 4;
    bool reverse = motion->source_step < 0;
    if (motion->source_center < 0 || (reverse && motion->source_center < span)) {
        motion->head_advance = reverse ? -span : span;
        motion->silent_frames = frames;
    }
}

static inline double scratch_cursor_next(scratch_motion *motion) {
    if (motion->silent_frames) {
        if (--motion->silent_frames == 0)
            motion->source_center += motion->head_advance;
    } else {
        motion->phase += motion->source_step;
    }
    motion->last_position = motion->source_center + (double)motion->phase;
    return motion->last_position;
}

static bool scratch_read(const deck *d, const scratch_motion *motion, double start, double end, bool required,
                         float *left, float *right) {
    int64_t whole = (int64_t)motion->phase;
    double fraction = fabs(motion->phase - whole);
    int direction = motion->source_step < 0 ? -1 : 1;
    int64_t frame = motion->source_center + llabs(whole) * direction - (direction < 0);
    unsigned count = fraction == 0 ? 1 : 4;
    int64_t last = frame + direction * ((int)count - 1);
    int64_t low = direction > 0 ? frame : last, high = direction > 0 ? last : frame;
    float taps[8];
    const float *pcm = NULL;
    if (low >= 0 && high < d->asset->frames && (end <= start || (low >= start && high < end))) {
        uint32_t available;
        if (!d->asset->stream)
            pcm = d->asset->samples + 2 * low;
        else {
            pcm = tdj_stream_render_span(d->asset, low, &available);
            if (available < count)
                pcm = NULL;
        }
    }
    if (!pcm) {
        for (unsigned i = 0; i < count; ++i) {
            int64_t at = low + i;
            if (end > start)
                at = (int64_t)tdj_loop_wrap_position(at, start, end);
            if (d->pad_preview_drag && at >= 0 && (uint64_t)at >= d->asset->frames) {
                taps[2 * i] = taps[2 * i + 1] = 0;
                continue;
            }
            uint64_t source = (uint64_t)fmax(0, fmin(d->asset->frames - 1, at));
            if (d->asset->stream && required) {
                tdj_stream_render_read_stereo(d->asset, source, &taps[2 * i], &taps[2 * i + 1]);
            } else {
                uint32_t available;
                const float *tap = d->asset->stream ? tdj_stream_render_span(d->asset, source, &available)
                                                    : d->asset->samples + 2 * source;
                if (!tap)
                    return false;
                taps[2 * i] = tap[0];
                taps[2 * i + 1] = tap[1];
            }
        }
        pcm = taps;
    }
    if (count == 1) {
        *left = pcm[0];
        *right = pcm[1];
        return true;
    }
    if (direction < 0)
        pcm += 6;

    double x = fraction, x1 = x - 1, x2 = x - 2, x3 = x - 3;
    double a = -x1 * x2 * x3 / 6, b = x * x2 * x3 * 0.5;
    double c = -x * x1 * x3 * 0.5, fourth = x * x1 * x2 / 6;
    *left = a * pcm[0] + b * pcm[2 * direction] + c * pcm[4 * direction] + fourth * pcm[6 * direction];
    *right = a * pcm[1] + b * pcm[2 * direction + 1] + c * pcm[4 * direction + 1] + fourth * pcm[6 * direction + 1];
    return true;
}

static bool read_pad_preview_scratch(tdj_engine *e, deck *d, scratch_motion *motion, float *left, float *right) {
    if (!d->pad_preview_drag)
        return false;
    double speed = source_rate(e, d);
    if (fabs(speed - 1) <= 1e-12)
        return false;
    scratch_cursor_begin(motion, d->position, (float)(speed * d->asset->rate / e->rate));
    return scratch_read(d, motion, 0, 0, false, left, right);
}

static inline void scratch_filter_pair(dry_transition *transition, double *left, double *right, int entry_gain) {
    scratch_filter *filter = &transition->scratch;
    scratch_motion *motion = &transition->motion;
    if (motion->press_release_length) {
        entry_gain = (SCRATCH_GAIN_ONE + 1) * motion->press_release_remaining / motion->press_release_length;
        if (motion->press_release_remaining)
            --motion->press_release_remaining;
    }
    int gain = motion->gain == SCRATCH_GAIN_ONE && !motion->gain_step ? SCRATCH_GAIN_ONE + 1 : motion->gain;
    motion->gain += motion->gain_step;
    *left = scratch_filter_sample(filter, &filter->left, *left, gain, entry_gain);
    *right = scratch_filter_sample(filter, &filter->right, *right, gain, entry_gain);
}

static inline void mix_pad_scratch_tail(dry_transition *transition, double *left, double *right) {
    double tail_l = 0, tail_r = 0;
    scratch_filter_pair(transition, &tail_l, &tail_r, SCRATCH_GAIN_ONE + 1);
    *left += tail_l;
    *right += tail_r;
    --transition->pad_scratch_tail;
}

static uint32_t loop_resample_step(tdj_engine *e, deck *d) {
    float step = (float)(source_rate(e, d) * d->asset->rate / e->rate) * LOOP_RESAMPLE_ONE;
    return step >= 1 && step < 0x1p31f ? (uint32_t)step : 0;
}

static uint64_t advance_loop_resampler(loop_resampler *resampler, uint32_t step, unsigned frames) {
    uint64_t last = resampler->phase + (uint64_t)(frames - 1) * step;
    uint64_t required = (last >> LOOP_RESAMPLE_BITS) + 2;
    uint64_t next = last + step;
    uint64_t consumed = next >> LOOP_RESAMPLE_BITS;
    resampler->phase = next & (LOOP_RESAMPLE_ONE - 1);
    resampler->read_back = required > consumed ? (uint32_t)(required - consumed) : 0;
    return consumed;
}

static void prepare_retired_loop_segment(hotcue_transition *tail, unsigned frames) {
    retired_loop_voice *voice = &tail->loop_voice;
    voice->read_frame = tail->outgoing_frame - voice->resampler.read_back
        + (double)voice->resampler.phase / LOOP_RESAMPLE_ONE;
    tail->outgoing_frame += (double)advance_loop_resampler(&voice->resampler, voice->step, frames);
    if (tail->outgoing_frame >= voice->end)
        tail->outgoing_frame = tdj_loop_wrap_position(tail->outgoing_frame, voice->start, voice->end);
}

static double promoted_overlap_gain(hotcue_transition *fade, double left, double right, double incoming, double outgoing) {
    double old_l = fade->outgoing_l, old_r = fade->outgoing_r;
    double power = left * left + right * right + old_l * old_l + old_r * old_r;
    double delta_l = left - old_l, delta_r = right - old_r;
    double difference = delta_l * delta_l + delta_r * delta_r;
    double follow = fmin(1.0, 8.0 / fade->length);
    fade->overlap_power += follow * (power - fade->overlap_power);
    fade->overlap_difference += follow * (difference - fade->overlap_difference);
    if (incoming <= 0 || outgoing <= 0 || fade->overlap_power <= 1e-12 || fade->overlap_difference <= 0)
        return 1;

    // Keep the linear fade for aligned samples. Limit recovery to the equal-power gain.
    double separation = fmin(1, fade->overlap_difference / fade->overlap_power);
    double total = incoming + outgoing;
    double gain = total / sqrt(total * total - 2 * incoming * outgoing * separation);
    double peak = fmax(fabs(left * incoming + old_l * outgoing), fabs(right * incoming + old_r * outgoing));
    if (peak * gain > 1)
        gain = fmax(1, 1 / peak);
    return gain;
}

static double held_tempo_retiring_steps(const hotcue_transition *fade) {
    return fade->tempo_retire_age ? 2.0 * (fade->tempo_retire_age - 1) - fade->age : (double)fade->age - 2;
}

static double held_tempo_reference_outgoing_gain(double age) {
    return fmax(0, fmin(1, (PREPARED_HOTCUE_FADE_LEAD - age) / (PREPARED_HOTCUE_FADE_LEAD + 1)));
}

static double promoted_release_outgoing_gain(const hotcue_transition *fade, unsigned age, double phase) {
    if (fade->reference_fade_step && fade->tail_count &&
        (fade->reference_outgoing_gain || fade->promoted_outgoing_gain == (fade->length - 1.0) / fade->length)) {
        double length = PREPARED_HOTCUE_FADE_LEAD + 1;
        double start = fade->reference_outgoing_gain ? fade->promoted_outgoing_gain * length : PREPARED_HOTCUE_FADE_LEAD;
        double remaining = start - (age * fade->reference_fade_step - phase);
        return fmax(0, fmin(length, remaining)) / length;
    }
    return fmax(0, fade->promoted_outgoing_gain - (double)age / fade->length);
}

static void mix_hotcue(dry_transition *transition, hotcue_transition *t, const hotcue_keylock_tail *tail, const deck *d,
                       unsigned callback_frames, unsigned render_age, double reference_block, double step,
                       bool segment_boundary, bool incoming_ready,
                       double *left, double *right) {
    bool stop_wrapped = false;
    if (t->scratch_press && t->age == t->length)
        return;
    if (t->scratch_release && t->incoming_age == t->length) {
        double gain = 1 - 1.0 / t->length;
        *left *= gain;
        *right *= gain;
        if (t->filtered_scratch) {
            double old_l = 0, old_r = 0;
            scratch_filter_pair(transition, &old_l, &old_r, SCRATCH_GAIN_ONE + 1);
            *left += old_l;
            *right += old_r;
        }
        return;
    }
    if (t->loop_voice.step && (segment_boundary || !t->first_block) && t->read_outgoing) {
        if (!t->first_block && t->outgoing_frame < d->asset->rate / 44100)
            t->outgoing_silence = (unsigned)fmin(callback_frames, reference_block);
        prepare_retired_loop_segment(t, (unsigned)fmin(callback_frames, reference_block));
    }
    if (!t->first_block) {
        t->first_block = (unsigned)fmin(callback_frames, reference_block);
        if (!t->loop_voice.step && t->scratch_press && t->read_outgoing &&
            t->outgoing_frame < d->asset->rate / 44100)
            t->outgoing_silence = t->first_block;
    }
    if (t->outgoing_silence) {
        --t->outgoing_silence;
        t->outgoing_l = t->outgoing_r = 0;
        if (!t->loop_voice.step)
            t->outgoing_frame += step;
    } else if (t->tail_read < t->tail_count) {
        float gain = 1;
        if (t->cache_tail_overlap && t->cache_tail_step) {
            double offset = t->cache_tail_start + t->tail_read * t->cache_tail_step;
            if (offset >= t->cache_tail_loop_end)
                offset = tdj_loop_wrap_position(offset, t->cache_tail_loop_start, t->cache_tail_loop_end);
            double age = (render_age % (unsigned)reference_block) * t->cache_tail_step;
            gain = resampled_cache_overlap_gain(offset, age, t->cache_tail_loop_start, t->cache_tail_loop_end);
        } else if (t->cache_tail_overlap) {
            unsigned frame = (unsigned)t->cache_tail_start + t->tail_read;
            if (t->cache_tail_loop_end && frame >= t->cache_tail_loop_end) {
                unsigned length = t->cache_tail_loop_end - t->cache_tail_loop_start;
                unsigned wrapped = (frame - t->cache_tail_loop_end) % length;
                frame = t->cache_tail_loop_start + wrapped;
                unsigned age = render_age % HOTCUE_SEGMENT_FRAMES;
                render_age = wrapped < age ? wrapped : age;
            }
            gain = keylock_cache_overlap_gain(frame, render_age);
        }
        t->outgoing_l = tail->left[t->tail_read] * gain;
        t->outgoing_r = tail->right[t->tail_read++] * gain;
    } else if (t->read_outgoing && t->filtered_scratch) {
        scratch_motion *motion = &transition->motion;
        float l = 0, r = 0;
        if (!motion->source_step || motion->silent_frames || scratch_read(d, motion, 0, 0, false, &l, &r)) {
            t->outgoing_l = l;
            t->outgoing_r = r;
        }
        t->outgoing_frame = scratch_cursor_next(motion);
    } else if (t->read_outgoing && (t->loop_voice.step ||
               (t->outgoing_frame >= 0 && t->outgoing_frame < d->asset->frames))) {
        retired_loop_voice *loop = &t->loop_voice;
        double frame = t->outgoing_frame;
        if (loop->step) {
            if (loop->read_frame >= loop->end)
                loop->read_frame = tdj_loop_wrap_position(loop->read_frame, loop->start, loop->end);
            frame = fmax(0, loop->read_frame);
            loop->read_frame += (double)loop->step / LOOP_RESAMPLE_ONE;
        } else if (t->scratch_press && d->loop_enabled) {
            // The retired playback voice reads one source frame behind its loop cursor.
            if (t->outgoing_loop_edge && !segment_boundary)
                frame = d->loop_end;
            frame = fmax(0, frame - d->asset->rate / 44100);
            t->outgoing_loop_edge = false;
        }
        uint64_t at = (uint64_t)frame;
        uint64_t next = at + 1 < d->asset->frames ? at + 1 : at;
        if (loop->step && next >= loop->end)
            next = (uint64_t)loop->start;
        else if (!loop->step && !t->unlooped_outgoing && (d->loop_enabled || t->promoted_release) && next >= d->loop_end)
            next = (uint64_t)d->loop_start;
        uint32_t available;
        const float *a = d->asset->stream ? tdj_stream_render_span(d->asset, at, &available)
                                         : d->asset->samples + 2 * at;
        const float *b = d->asset->stream ? tdj_stream_render_span(d->asset, next, &available)
                                         : d->asset->samples + 2 * next;
        if (a && b) {
            double fraction = frame - at;
            if (loop->step || t->promoted_outgoing_step)
                fraction = (unsigned)(fraction * LOOP_BLEND_ONE) / (double)LOOP_BLEND_ONE;
            t->outgoing_l = a[0] + (b[0] - a[0]) * fraction;
            t->outgoing_r = a[1] + (b[1] - a[1]) * fraction;
        }
        if (!loop->step) {
            double outgoing_step = t->stop_step ? t->stop_step : t->scratch_release ? t->scratch_step : step;
            if (t->promoted_outgoing_step)
                outgoing_step = t->promoted_outgoing_step;
            t->outgoing_frame += outgoing_step;
            if (!t->unlooped_outgoing && (d->loop_enabled || t->promoted_release) && t->outgoing_frame >= d->loop_end) {
                t->outgoing_frame = frame_in_loop(d, t->outgoing_frame);
                t->outgoing_loop_edge = t->scratch_press;
                stop_wrapped = t->stop_seam_length >= 2;
            }
        }
    }
    if (t->stop_seam_remaining) {
        if (t->stop_seam_remaining == t->stop_seam_length &&
            t->outgoing_l == t->stop_seam_from_l && t->outgoing_r == t->stop_seam_from_r) {
            t->stop_seam_remaining = 0;
        } else {
            double mix = transition_curve(t->stop_seam_length, t->stop_seam_remaining--);
            t->outgoing_l = t->stop_seam_from_l * (1 - mix) + t->outgoing_l * mix;
            t->outgoing_r = t->stop_seam_from_r * (1 - mix) + t->outgoing_r * mix;
        }
    }
    if (stop_wrapped) {
        t->stop_seam_from_l = t->outgoing_l;
        t->stop_seam_from_r = t->outgoing_r;
        t->stop_seam_remaining = t->stop_seam_length;
    }
    bool independent_entry = t->scratch_release || t->promoted_signed_entry;
    double incoming = (double)(independent_entry ? t->incoming_age : t->age) / t->length;
    if (t->tempo_retire_age)
        incoming = fmax(0, held_tempo_retiring_steps(t)) / t->length;
    double outgoing = t->age < t->length ? 1 - (double)(t->age + 1) / t->length : 0;
    if (t->outgoing_fade_frames)
        outgoing = t->age < t->outgoing_fade_frames ? (double)(t->outgoing_fade_frames - t->age) / t->length : 0;
    if (!incoming_ready) {
        // Keep the outgoing voice audible while the stream recovers.
        incoming = 0;
        outgoing = t->promoted_release ? t->promoted_outgoing_gain : 1;
    } else {
        if (t->promoted_release) {
            double phase = transition->saved_loop_report_phase;
            outgoing = promoted_release_outgoing_gain(t, t->age, phase);
            if (t->reference_fade_step && !t->tempo_retire_age) {
                double age = t->age * t->reference_fade_step - phase;
                incoming = fmax(0, fmin(age, PREPARED_HOTCUE_FADE_LEAD)) / (PREPARED_HOTCUE_FADE_LEAD + 1);
            }
            if (t->tail_count == t->length && !t->prepared_release) {
                double gain = promoted_overlap_gain(t, *left, *right, incoming, outgoing);
                incoming *= gain;
                outgoing *= gain;
            }
        } else if (t->weighted_tempo_tail) {
            outgoing = 1;
            /**
             * Keep one gain step when all the retiring ramps have reached zero.
             */
            if (t->tail_read > t->tempo_tail_frames)
                incoming = fmax(incoming, 1.0 / t->length);
        } else if (t->continuous)
            outgoing = 1 - incoming;
        else if (!t->scratch_press && !t->scratch_release && !t->linear_fade && t->age < t->first_block)
            incoming *= (double)t->age / t->first_block * (1 - 1.0 / t->length);
        if (t->tempo_fade && !t->unlooped_outgoing && t->reference_fade_step) {
            double age = t->age * t->reference_fade_step - transition->saved_loop_preview_phase;
            if (!t->tempo_retire_age) {
                // The incoming voice reaches full gain at the reference deadline.
                double final_step = fmax(0, fmin(1, age - (PREPARED_HOTCUE_FADE_LEAD - 1)));
                incoming = fmax(0, fmin(1, (age + final_step) / (PREPARED_HOTCUE_FADE_LEAD + 1)));
            }
            if (!t->weighted_tempo_tail)
                outgoing = held_tempo_reference_outgoing_gain(age);
        }
        const prepared_loop_end *end = &transition->prepared_end;
        if (t->retire_eof_tail && !t->weighted_tempo_tail && end->active && end->stop_gain) {
            // The old loop keeps its last gain step until its scheduled release.
            unsigned elapsed = t->age - end->stop_age + (d->promoted_exit != PROMOTED_EXIT_MIXING);
            outgoing *= elapsed < end->stop_gain ? (double)(end->stop_gain - elapsed) / end->stop_gain : 0;
        }
        if (independent_entry && !t->incoming_silent && t->incoming_age < t->length)
            ++t->incoming_age;
        if ((t->age < t->length || t->age <= t->tempo_retire_until_age) &&
            ++t->age >= t->length && t->age > t->tempo_retire_until_age) {
            if (t->scratch_press || t->scratch_release)
                t->read_outgoing = false;
            else if (!independent_entry)
                t->length = 0;
        }
        if (t->promoted_signed_entry && t->incoming_age == t->length && t->age == t->length)
            t->length = 0;
    }
    if (t->filtered_scratch && transition->motion.press_release_length)
        outgoing = 1;
    double old_l = t->outgoing_l * outgoing, old_r = t->outgoing_r * outgoing;
    if (t->filtered_scratch)
        scratch_filter_pair(transition, &old_l, &old_r, SCRATCH_GAIN_ONE + 1);
    if (t->scratch_press && incoming_ready)
        incoming = 1;
    if (d->pad_preview_drag && t == &transition->hotcue) {
        *left *= incoming;
        *right *= incoming;
        scratch_filter_pair(transition, left, right, SCRATCH_GAIN_ONE + 1);
        incoming = 1;
    }
    *left = *left * incoming + old_l;
    *right = *right * incoming + old_r;
}

static hotcue_transition playing_voice_tail_at_gain(tdj_engine *e, int index, unsigned prepared_frames,
                                                    unsigned outgoing_fade_frames) {
    deck *d = &e->decks[index];
    dry_transition *transition = &e->transitions[index];
    tdj_keylock *keylock = e->keylocks[index];
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    unsigned length = (unsigned)fmax(2, round(256 * e->rate / 44100));
    unsigned frames = outgoing_fade_frames ? outgoing_fade_frames : length;
    if (!prepared_frames)
        prepared_frames = frames;
    bool prepared_preview = slot && unlooped_preview_cache_matches(e, d, slot) &&
        saved_loop_cache_covers_tail(slot, d->position,
            d->position + prepared_frames * 44100 / e->rate * slot->source_frames_per_cache_frame, e->rate);
    bool released_voice = slot && d->tempo_change.follows_exit && slot->released;
    double tail_start = released_voice && transition->prepared_end.active ? transition->prepared_end.cursor : d->position;
    bool prepared_exit = released_voice && saved_loop_cache_playback_matches(e, d, slot) &&
        saved_loop_cache_covers_tail(slot, tail_start,
            tail_start + prepared_frames * 44100 / e->rate * slot->source_frames_per_cache_frame, e->rate);
    bool live = transition->playing && (!transition->hotcue.length || (outgoing_fade_frames && prepared_preview)) &&
        !d->stream_failed && !d->vocal_mode && !stem_active(d);
    bool prepared = slot && (prepared_preview || prepared_exit || saved_loop_cache_matches(e, d, slot));
    bool spectral = tdj_keylock_spectral(keylock) || prepared;
    unsigned tail_count = 0;
    unsigned cache_loop_start = 0, cache_loop_end = 0;
    double cache_cursor = 0;
    if (live && spectral && !transition->pending && !transition->remaining) {
        hotcue_keylock_tail *tail = &e->hotcue_tails[index];
        if (prepared)
            frames = prepared_frames;
        unsigned count = frames < HOTCUE_KEYLOCK_TAIL_CAPACITY ? frames : HOTCUE_KEYLOCK_TAIL_CAPACITY;
        if (prepared) {
            double cache_step = 44100 / e->rate;
            double step = cache_step * slot->source_frames_per_cache_frame;
            double cursor = saved_loop_cache_offset(slot, tail_start, e->rate);
            if (d->promoted_exit == PROMOTED_EXIT_QUEUED && !prepared_preview && !prepared_exit && cursor >= 0) {
                /**
                 * The retiring loop wraps before the exclusive cache index at Loop Out.
                 */
                if (slot->loop_out && cursor < slot->frames) {
                    cache_loop_start = slot->loop_in;
                    cache_loop_end = slot->loop_out;
                }
            }
            double preview_phase = prepared_preview || prepared_exit ? 0 : transition->saved_loop_preview_phase;
            if (cache_loop_end) {
                cursor = align_saved_loop_cache_offset(slot, cursor, preview_phase);
                cache_cursor = cursor;
            }
            bool blending_prefix = slot->request.loop_prefix && !prepared_exit &&
                cursor + (count - 1) * cache_step > (double)slot->frames - 1 - SAVED_LOOP_CACHE_RETURN_FRAMES;
            bool blending_file = slot->file_cutoff != 0;
            unsigned blend_remaining = transition->late_loop_cache_blend;
            bool blending = blending_prefix || blending_file || blend_remaining;
            unsigned live_tail = blending
                ? tdj_keylock_copy_tail(keylock, count, tail->left, tail->right) : 0;
            for (unsigned i = 0; i < count; ++i) {
                double offset;
                if (cache_loop_end) {
                    offset = cursor + i * cache_step;
                    if (offset >= cache_loop_end)
                        offset = tdj_loop_wrap_position(offset, cache_loop_start, cache_loop_end);
                } else {
                    double position = tail_start + i * step;
                    if (!prepared_preview && !prepared_exit && position >= d->loop_end)
                        position = frame_in_loop(d, position);
                    offset = prepared_exit ? released_saved_loop_cache_offset(slot, transition, position, e->rate)
                                           : saved_loop_cache_offset(slot, position, e->rate);
                    offset = align_saved_loop_cache_offset(slot, offset, preview_phase);
                }
                bool seam = cache_loop_end && e->rate != 44100 && offset >= cache_loop_end - 1;
                if (seam && i >= blend_remaining) {
                    // The second interpolation tap wraps to Loop In.
                    if (!read_saved_loop_cache_seam(slot, offset, &tail->left[i], &tail->right[i]))
                        break;
                } else if (blending) {
                    // Retire the same live and prepared blend that is already audible.
                    float cached_l, cached_r;
                    bool cached = seam ? read_saved_loop_cache_seam(slot, offset, &cached_l, &cached_r)
                        : read_saved_loop_cache_at_offset(slot, offset, &cached_l, &cached_r);
                    double gain = cached ? (seam ? 1 : saved_loop_cache_tail_gain(slot, offset)) : 0;
                    if (i < blend_remaining)
                        gain *= transition_curve(transport_edge_frames(e), blend_remaining - i);
                    if (blending_file && cached)
                        gain = fmin(gain, saved_loop_file_gain(slot, offset, !prepared_exit));
                    float live_l = i < live_tail ? tail->left[i] : transition->last_l;
                    float live_r = i < live_tail ? tail->right[i] : transition->last_r;
                    tail->left[i] = cached ? cached_l * gain + live_l * (1 - gain) : live_l;
                    tail->right[i] = cached ? cached_r * gain + live_r * (1 - gain) : live_r;
                } else if (!read_saved_loop_cache_at_offset(slot, offset, tail->left + i, tail->right + i))
                    break;
                ++tail_count;
            }
        } else {
            tail_count = tdj_keylock_copy_tail(keylock, count, tail->left, tail->right);
        }
    }
    bool cache_tail_overlap = tail_count && (prepared_preview || cache_loop_end ||
        (prepared_exit && transition->prepared_end.active)) && e->rate == 44100 && slot->has_chunk_overlaps;
    bool resampled_overlap = tail_count && cache_loop_end && e->rate > 44100 && slot->has_chunk_overlaps;
    return (hotcue_transition){.outgoing_frame = d->position, .outgoing_l = transition->last_l,
                               .outgoing_r = transition->last_r, .length = length, .tail_count = tail_count,
                               .read_outgoing = live && !spectral, .outgoing_fade_frames = outgoing_fade_frames,
                               .cache_tail_overlap = cache_tail_overlap || resampled_overlap,
                               .cache_tail_loop_start = cache_loop_start, .cache_tail_loop_end = cache_loop_end,
                               .cache_tail_start = resampled_overlap ? cache_cursor : cache_tail_overlap
                                   ? (unsigned)saved_loop_cache_offset(slot, tail_start, e->rate) : 0,
                               .cache_tail_step = resampled_overlap ? 44100 / e->rate : 0};
}

static hotcue_transition playing_voice_tail(tdj_engine *e, int index) {
    return playing_voice_tail_at_gain(e, index, 0, 0);
}

static inline __attribute__((always_inline)) void advance_playback_timelines(tdj_engine *e, deck *d, double step,
                                                                              bool continuing_slice) {
    if (continuing_slice || (d->loop_enabled && !d->touch_active))
        d->continuing += d->map.count && d->synced && !d->groove.mode
                             ? d->asset->rate / e->rate * e->bpm / deck_bpm_at(d, d->continuing)
                             : step;
    else if (!d->touch_active)
        d->continuing = d->position;
    if (d->loop_enabled && continuing_slice) {
        double loop_step = d->map.count && d->synced
            ? d->asset->rate / e->rate * e->bpm / deck_bpm_at(d, d->touch_loop_frame) : step;
        d->touch_loop_frame = frame_in_loop(d, d->touch_loop_frame + loop_step);
    }
}

double tdj_loop_display_position(double frame, double start, double end) {
    return frame < start && start < end ? tdj_loop_wrap_position(frame, start, end) : frame;
}

static tdj_stream_target stream_target(deck *d, double master) {
    double start = 0, end = 0;
    if (d->touch_active && d->touch_end > d->touch_start) {
        start = d->touch_start;
        end = d->touch_end;
    } else if (d->loop_enabled && d->promoted_exit != PROMOTED_EXIT_MIXING) {
        start = d->loop_start;
        end = d->loop_end;
    } else if (d->recovery_active) {
        start = d->recovery_start;
        end = d->recovery_end;
    }
    return (tdj_stream_target){.position = fmax(0, d->position),
                               .source_speed = fmax(maximum_source_rate(d, master), d->tempo_change.outgoing_speed),
                               .performance_rate = d->performance_rate,
                               .loop_start = start,
                               .loop_end = end,
                               .stutter = d->touch_active ? d->stutter : (tdj_stutter_sequence){0},
                               .continuing_position = d->continuing,
                               .keylock = d->keylock,
                               .bidirectional_scratch = uses_scratch_filter(d),
                               .scratch_reserve_rate = d->scratch_reserve_rate,
                               .reserve_continuing = (d->flux_enabled || d->loop_rolling) && (d->loop_enabled || d->touch_active)};
}
static bool append_request(tdj_stream_request *r, const tdj_stream_request *extra) {
    if (r->count + extra->count <= TDJ_STREAM_MAX_RANGES) {
        memcpy(r->ranges + r->count, extra->ranges, extra->count * sizeof(tdj_stream_range));
        r->count += extra->count;
        return true;
    }
    tdj_stream_request combined = {.request_id = r->request_id, .deck_generation = r->deck_generation};
    const tdj_stream_request *requests[] = {r, extra};
    for (unsigned i = 0; i < 2; i++) {
        for (unsigned j = 0; j < requests[i]->count; j++) {
            tdj_stream_range range = requests[i]->ranges[j];
            for (unsigned k = 0; k < combined.count;) {
                tdj_stream_range other = combined.ranges[k];
                // Equal-priority adjacent PCM blocks require the same reads after a merge.
                if (range.priority != other.priority || range.reserved != other.reserved ||
                    range.first / TDJ_STREAM_BLOCK_FRAMES > (other.end - 1) / TDJ_STREAM_BLOCK_FRAMES + 1 ||
                    other.first / TDJ_STREAM_BLOCK_FRAMES > (range.end - 1) / TDJ_STREAM_BLOCK_FRAMES + 1) {
                    ++k;
                    continue;
                }
                range.first = range.first < other.first ? range.first : other.first;
                range.end = range.end > other.end ? range.end : other.end;
                combined.ranges[k] = combined.ranges[--combined.count];
                k = 0;
            }
            if (combined.count == TDJ_STREAM_MAX_RANGES)
                return false;
            combined.ranges[combined.count++] = range;
        }
    }
    *r = combined;
    return true;
}
static bool matching_scratch_prime(tdj_engine *e, deck *d, uint64_t deadline, double position) {
    const prepared_scratch_return *prepared = &d->scratch_prime;
    return !d->recovery_active && !d->recovery_mixing && prepared->deadline &&
           prepared->deadline == deadline && prepared->position == position &&
           prepared->speed == source_rate(e, d) && prepared->loop_start == (d->loop_enabled ? d->loop_start : 0) &&
           prepared->loop_end == (d->loop_enabled ? d->loop_end : 0);
}

static bool can_prepare_scratch_return(tdj_engine *e, deck *d, uint64_t earliest) {
    return d->scratch_resume_at && d->scratch_resume_at >= earliest && d->asset && d->keylock &&
           d->state == TDJ_PLAYING && uses_scratch_filter(d) && !d->stem_split && !d->stream_starved &&
           !d->stream_failed && !d->map.count && !d->groove.mode && !d->jump_pending &&
           !d->recovery_armed && !d->recovery_active && !d->recovery_mixing &&
           d->scratch_resume_position >= 0 && d->scratch_resume_position < d->asset->frames &&
           fabs(source_rate(e, d) - 1) > 1e-12;
}

static bool should_prepare_scratch_pair(tdj_engine *e, uint64_t earliest) {
    deck *a = &e->decks[0], *b = &e->decks[1];
    return a->scratch_resume_at == b->scratch_resume_at &&
           can_prepare_scratch_return(e, a, earliest) && can_prepare_scratch_return(e, b, earliest) &&
           !matching_scratch_prime(e, b, b->scratch_resume_at, b->scratch_resume_position);
}

static bool ramp_at(const ramp *value, double target) {
    return value->value == target && value->target == target;
}

static bool scratch_return_has_output(tdj_engine *e, int index, bool has_cue) {
    const mixer *m = &e->mix;
    const mixer_deck *channel = &m->decks[index];
    if (has_cue && !output_level_is_muted(&m->monitor) && !output_level_is_muted(&m->phones_cue) &&
        !output_level_is_muted(&channel->cue))
        return true;
    if (ramp_at(&channel->volume, 0) || output_level_is_muted(&m->master))
        return false;
    bool left_cut = ramp_at(&channel->crossfader_assignment, -1) && ramp_at(&m->crossfader, 1);
    bool right_cut = ramp_at(&channel->crossfader_assignment, 1) && ramp_at(&m->crossfader, 0);
    if (!(left_cut || right_cut) || e->decks[0].recovery_mix || e->decks[1].recovery_mix)
        return true;
    return mixer_crossfader_gain_at(channel->crossfader_assignment.value, mixer_current_crossfader_response(m)) > 0;
}

static uint64_t short_scratch_return_frame(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    if (!d->asset || d->state != TDJ_PLAYING || !d->keylock || d->braking || d->stream_starved ||
        d->stem_split || fabs(source_rate(e, d) - 1) <= 1e-12)
        return UINT64_MAX;
    if (d->scratch_resume_at) {
        if (can_prepare_scratch_return(e, d, e->frame) &&
            !matching_scratch_prime(e, d, d->scratch_resume_at, d->scratch_resume_position))
            return d->scratch_resume_at;
    } else if (d->scratch_keylock_return && !d->touch_active && d->performance_rate == 1 &&
               !e->transitions[index].hotcue.incoming_silent) {
        return e->frame;
    }
    return UINT64_MAX;
}

static bool audible_second_return_first(tdj_engine *e, unsigned count, bool has_cue) {
    uint64_t first = short_scratch_return_frame(e, 0);
    return first < e->frame + count && short_scratch_return_frame(e, 1) == first &&
           !scratch_return_has_output(e, 0, has_cue) && scratch_return_has_output(e, 1, has_cue);
}

static void prepare_second_scratch_return(tdj_engine *e) {
    deck *d = &e->decks[1];
    tdj_stream_target target = stream_target(d, e->bpm);
    target.position = d->scratch_resume_position;
    target.performance_rate = 1;
    target.bidirectional_scratch = false;
    target.reserve_continuing = false;
    tdj_asset *asset = d->asset;
    if (asset->stream) {
        tdj_stream_request request;
        if (tdj_stream_read_failed(asset) ||
            tdj_stream_plan(asset, &target, e->frame + 1, d->generation, false, &request) <= 0 ||
            !tdj_stream_covers(asset, &request))
            return;
    }
    double speed = source_rate(e, d);
    tdj_keylock_prepare_return(e->keylocks[1], asset->samples, asset,
                               asset->stream ? tdj_stream_render_read_stereo : NULL,
                               asset->stream ? tdj_stream_render_span : NULL, asset->frames, asset->rate,
                               target.position, speed, target.loop_start, target.loop_end);
    if (asset->stream && tdj_stream_read_failed(asset)) {
        reset_deck_keylock(e, 1);
        return;
    }
    d->scratch_prime = (prepared_scratch_return){d->scratch_resume_at, target.position, speed,
                                                 target.loop_start, target.loop_end};
}

static int deck_request(tdj_engine *e, deck *d, double master, bool reserve, tdj_stream_request *r) {
    tdj_stream_target t = stream_target(d, master);
    int status = tdj_stream_plan(d->asset, &t, e->frame + 1, d->generation, reserve, r);
    if (status < 0)
        return status;
    const saved_loop_tempo_queue *queue = &d->queued_tempo_changes;
    for (unsigned i = 0; i <= queue->count; ++i) {
        saved_loop_tempo_change change = i ? queued_saved_loop_tempo(d, i - 1) : d->tempo_change;
        if (!change.keeps_loop && !change.follows_exit)
            break;
        // A terminal replacement reads only from the prepared cache.
        if (change.needs_postroll)
            continue;
        tdj_stream_target replacement = t;
        replacement.source_speed = change.incoming_speed;
        replacement.position = saved_loop_tempo_fade_entry(d, &change);
        replacement.reserve_continuing = false;
        if (change.follows_exit)
            replacement.loop_start = replacement.loop_end = 0;
        tdj_stream_request pending;
        status = tdj_stream_plan(d->asset, &replacement, e->frame + 1, d->generation, false, &pending);
        if (status < 0 || !append_request(r, &pending))
            return TDJ_STREAM_CAPACITY;
    }
    if (d->scratch_resume_at && d->scratch_resume_position < d->asset->frames) {
        tdj_stream_target release = t;
        release.position = fmax(0, d->scratch_resume_position);
        release.performance_rate = 1;
        release.bidirectional_scratch = false;
        release.reserve_continuing = false;
        tdj_stream_request pending;
        status = tdj_stream_plan(d->asset, &release, e->frame + 1, d->generation, false, &pending);
        if (status < 0 || !append_request(r, &pending))
            return TDJ_STREAM_CAPACITY;
    }
    if (d->hotcue_loop_tail && d->loop_enabled) {
        tdj_stream_target tail = t;
        tail.position = d->loop_end;
        tail.loop_start = tail.loop_end = 0;
        tail.keylock = false;
        tail.reserve_continuing = false;
        tdj_stream_request extension;
        status = tdj_stream_plan(d->asset, &tail, e->frame + 1, d->generation, false, &extension);
        if (status < 0 || !append_request(r, &extension))
            return TDJ_STREAM_CAPACITY;
    }
    if (d->recovery_armed && d->recovery_start >= 0) {
        tdj_stream_target replay = t;
        replay.position = d->recovery_start;
        replay.loop_start = d->recovery_start;
        replay.loop_end = d->recovery_end;
        replay.stutter.count = 0;
        replay.performance_rate = 1;
        replay.reserve_continuing = false;
        tdj_stream_request pending;
        status = tdj_stream_plan(d->asset, &replay, e->frame + 1, d->generation, reserve, &pending);
        if (status < 0 || !append_request(r, &pending))
            return TDJ_STREAM_CAPACITY;
    }
    if (d->pending_touch_restore_loop || (reserve && d->loop_enabled && (d->slice_play_preparing ||
        (d->touch_active && d->touch_was_playing && (d->slice_play_promoted || (d->flux_enabled && slice_touch(d))))))) {
        tdj_stream_target release = t;
        release.position = frame_in_loop(d, d->touch_loop_frame);
        release.loop_start = d->loop_start;
        release.loop_end = d->loop_end;
        release.stutter.count = 0;
        release.performance_rate = 1;
        release.reserve_continuing = false;
        tdj_stream_request warm;
        status = tdj_stream_plan(d->asset, &release, e->frame + 1, d->generation, false, &warm);
        if (d->pending_touch_restore_loop && status < 0)
            return status;
        if (status > 0 && !append_request(r, &warm) && d->pending_touch_restore_loop)
            return TDJ_STREAM_CAPACITY;
    }
    if (d->jump_pending) {
        t.position = d->jump_frame;
        t.grid_reset_preroll = d->pad_preview_return_frame || ((d->jump_kind == JUMP_GRID_RESET || ordinary_loop_exit_pending(d)) && !d->touch_active);
        t.stutter.count = 0;
        if (d->jump_loop) {
            t.position = d->pending_loop_position;
            if (d->promoted_exit == PROMOTED_EXIT_QUEUED)
                t.position = promoted_loop_exit_entry(d, master);
            t.loop_start = d->pending_loop_end > 0 ? d->jump_frame : 0;
            t.loop_end = d->pending_loop_end;
            t.reserve_continuing = d->flux_enabled && d->pending_loop_end > 0;
            if (!d->loop_enabled && !d->touch_active)
                t.continuing_position = d->position;
        } else if (d->touch_active) {
            t.stutter = d->pending_stutter;
            t.position = pending_touch_entry(d);
            if (d->pending_touch_end > d->jump_frame) {
                t.loop_start = d->jump_frame;
                t.loop_end = d->pending_touch_end;
            } else if (d->loop_enabled) {
                t.loop_start = d->loop_start;
                t.loop_end = d->loop_end;
            } else {
                t.loop_start = 0;
                t.loop_end = 0;
            }
            if (d->pending_touch_rate_valid)
                t.performance_rate = d->pending_touch_rate;
        }
        tdj_stream_request pending;
        status = tdj_stream_plan(d->asset, &t, e->frame + 1, d->generation, reserve, &pending);
        if (status < 0 || !append_request(r, &pending))
            return TDJ_STREAM_CAPACITY;
    }
    return TDJ_STREAM_READY;
}
static unsigned future_targets(deck *d, double master, unsigned timeline, unsigned pending_timeline,
                               tdj_stream_future *out) {
    bool moving = d->state == TDJ_PLAYING || d->state == TDJ_QUEUED;
    bool continuing = moving && ((d->touch_active && d->touch_was_playing) || (d->loop_enabled && !d->touch_active));
    tdj_stream_target t = stream_target(d, master);
    out[0] = (tdj_stream_future){t, moving, continuing, timeline, timeline};
    if (d->scratch_resume_at && d->scratch_resume_position < d->asset->frames) {
        t.position = fmax(0, d->scratch_resume_position);
        t.performance_rate = 1;
        t.bidirectional_scratch = false;
        t.reserve_continuing = false;
        out[1] = (tdj_stream_future){t, 2, 0, pending_timeline, pending_timeline};
        return 2;
    }
    if (d->recovery_armed && d->recovery_start >= 0) {
        t.position = d->recovery_start;
        t.loop_start = d->recovery_start;
        t.loop_end = d->recovery_end;
        t.stutter.count = 0;
        t.reserve_continuing = false;
        t.performance_rate = 1;
        out[1] = (tdj_stream_future){t, 0, 0, pending_timeline, pending_timeline};
        return 2;
    }
    if (!d->jump_pending || d->promoted_exit == PROMOTED_EXIT_MIXING)
        return 1;
    t.position = d->jump_frame;
    bool stripe_preroll = d->jump_kind == JUMP_STRIPE && !d->map.count && !d->groove.mode &&
        (!d->keylock || fabs(deck_source_rate(d, master) - 1) <= 1e-12);
    t.grid_reset_preroll = d->pad_preview_return_frame ||
        ((d->jump_kind == JUMP_GRID_RESET || stripe_preroll || ordinary_loop_exit_pending(d)) && !d->touch_active);
    t.stutter.count = 0;
    if (d->jump_loop) {
        t.position = d->pending_loop_position;
        if (d->promoted_exit == PROMOTED_EXIT_QUEUED)
            t.position = promoted_loop_exit_entry(d, master);
        t.loop_start = d->pending_loop_end > 0 ? d->jump_frame : 0;
        t.loop_end = d->pending_loop_end;
        t.reserve_continuing = d->flux_enabled && d->pending_loop_end > 0;
        if (!d->loop_enabled && !d->touch_active)
            t.continuing_position = d->position;
        continuing = moving;
    } else if (d->touch_active) {
        t.stutter = d->pending_stutter;
        t.position = pending_touch_entry(d);
        if (d->pending_touch_end > d->jump_frame) {
            t.loop_start = d->jump_frame;
            t.loop_end = d->pending_touch_end;
        } else {
            t.loop_start = d->loop_enabled ? d->loop_start : 0;
            t.loop_end = d->loop_enabled ? d->loop_end : 0;
        }
        if (d->pending_touch_rate_valid)
            t.performance_rate = d->pending_touch_rate;
    }
    // A pending audible jump starts later, while its continuing timeline can
    // remain coupled to the current native path. Unknown captures stay independent.
    unsigned continuing_timeline =
        (d->performance_rate == 1 || d->loop_enabled || d->touch_active) ? timeline : pending_timeline + 4;
    out[1] = (tdj_stream_future){t, deck_needs_output(d) ? 2u : 0u,
                                 continuing, pending_timeline, continuing_timeline};
    return 2;
}
static int future_capacity(tdj_engine *e, deck *const proposed[TDJ_DECK_COUNT], int decks, double master, uint32_t maximum) {
    tdj_asset *checked[TDJ_DECK_COUNT] = {0};
    unsigned unique = 0;
    for (int i = 0; i < decks; i++) {
        deck *candidate = proposed && proposed[i] ? proposed[i] : &e->decks[i];
        tdj_asset *asset = candidate->asset;
        if (!asset || !asset->stream)
            continue;
        unsigned match = 0;
        while (match < unique && checked[match] != asset)
            ++match;
        if (match < unique)
            continue;
        checked[unique++] = asset;
        tdj_stream_future targets[2 * TDJ_DECK_COUNT];
        unsigned count = 0;
        for (int j = 0; j < decks; j++) {
            deck *d = proposed && proposed[j] ? proposed[j] : &e->decks[j];
            if (d->asset == asset)
                count += future_targets(d, master, d->state == TDJ_QUEUED ? (unsigned)j + 1 : 0,
                                        (unsigned)j + TDJ_DECK_COUNT + 1, targets + count);
        }
        int status = tdj_stream_future_capacity(asset, targets, count, maximum);
        if (status != TDJ_OK)
            return status;
    }
    return TDJ_OK;
}
static int stream_validate_change(tdj_engine *e, int index, deck *d, double master, uint64_t ticket,
                                  uint64_t generation, bool check_capacity) {
    if (!d->asset || !d->asset->stream)
        return ticket ? TDJ_STALE : TDJ_OK;
    int status = tdj_stream_check_ticket(d->asset, ticket, generation);
    if (status == TDJ_STALE)
        return status;
    tdj_stream_request r;
    if (deck_request(e, d, master, false, &r) < 0)
        return TDJ_INVALID;
    if (check_capacity) {
        deck *proposed[TDJ_DECK_COUNT] = {0};
        proposed[index] = d;
        int decks = index >= e->deck_count ? TDJ_DECK_COUNT : e->deck_count;
        int capacity = future_capacity(e, proposed, decks, master, 0);
        if (capacity != TDJ_OK)
            return capacity;
    }
    if (status != TDJ_OK)
        return status;
    if (!tdj_stream_covers(d->asset, &r)) {
        tdj_stream_cold(d->asset);
        return TDJ_SOURCE_COLD;
    }
    return TDJ_OK;
}
static int stream_validate(tdj_engine *e, int index, deck *d, double master, uint64_t ticket, uint64_t generation) {
    return stream_validate_change(e, index, d, master, ticket, generation, true);
}
static void release_deck_claims(tdj_engine *e, unsigned deck_index) {
    for (unsigned n = 0; n < TDJ_STREAM_MAX_TICKETS * (unsigned)e->deck_count; n++) {
        stream_claim *c = &e->claims[n];
        if (!c->asset)
            continue;
        c->decks &= ~(1u << deck_index);
        if (!c->decks) {
            tdj_stream_release_claim(c->asset, c->ticket);
            memset(c, 0, sizeof(*c));
        }
    }
}
static void add_claim(tdj_engine *e, tdj_asset *asset, uint64_t ticket, unsigned deck_index, bool pending) {
    if (!ticket || !asset || !asset->stream)
        return;
    stream_claim *slot = NULL;
    for (unsigned n = 0; n < TDJ_STREAM_MAX_TICKETS * (unsigned)e->deck_count; n++) {
        stream_claim *c = &e->claims[n];
        if (c->asset == asset && c->ticket == ticket) {
            slot = c;
            break;
        }
        if (!c->asset && !slot)
            slot = c;
    }
    if (!slot)
        return;
    if (!slot->asset) {
        tdj_stream_claim(asset, ticket);
        slot->asset = asset;
        slot->ticket = ticket;
    }
    slot->decks |= 1u << deck_index;
    slot->serial = tdj_stream_next_request(asset);
    slot->pending = pending;
}
static bool supported_keylock_rate(double speed) {
    return isfinite(speed) && speed >= 0.125 && speed <= 8;
}
static bool supported_deck_keylock(deck *d, double master) {
    if (!d->synced || !d->map.count)
        return supported_keylock_rate(d->synced && d->bpm > 0 ? master / deck_bpm(d) : d->free_rate);
    if (!supported_keylock_rate(master / d->bpm) ||
        (d->groove.mode && !supported_keylock_rate(d->groove.rate * master / d->groove.master_bpm)))
        return false;
    for (unsigned k = 1; k < d->map.count; k++) {
        double bpm = 60 * d->map.sample_rate * (d->map.beats[k] - d->map.beats[k - 1]) /
                     (d->map.frames[k] - d->map.frames[k - 1]);
        if (!supported_keylock_rate(master / bpm))
            return false;
    }
    return true;
}
static void clear_loop_exit_clocks(tdj_engine *e) {
    for (int i = 0; i < e->deck_count; ++i)
        e->transitions[i].loop_exit_clock.bpm = 0;
}

static void anchor_clock(tdj_engine *e, double beat) {
    e->epoch_ticks = beat * (60 * e->rate);
    e->epoch_frame = e->frame;
    clear_loop_exit_clocks(e);
}
static bool nearest_sync_position(deck *d, double beat, double *position);
static bool align_synced_position(deck *d, double beat);
static double reference_beats(deck *d, tdj_engine *e) {
    if (d->loop_enabled || (d->touch_active && d->touch_end > d->touch_start))
        return INFINITY;
    if (d->map.count)
        return deck_beat(d, d->asset->frames) - deck_beat(d, d->position);
    return (d->asset->frames - d->position) * e->bpm / (60 * d->asset->rate * source_rate(e, d));
}
tdj_synced_play_entry tdj_synced_play_plan(double source_beat, double reference_beat) {
    double source_bar = 4 * floor(source_beat / 4);
    double reference_bar = 4 * floor(reference_beat / 4);
    double match = source_bar + (reference_beat - reference_bar);
    double advance = match - source_beat;
    if (advance >= -1e-9 && advance < 1 - 1e-9)
        return (tdj_synced_play_entry){fmax(source_beat, match), reference_beat};
    double launch = reference_bar + (source_beat - source_bar);
    if (advance > 0)
        launch += 4;
    return (tdj_synced_play_entry){floor(source_beat + 0.5), floor(launch + 0.5)};
}

tdj_synced_play_entry tdj_stutter_loop_exit_plan(double origin, double clock) {
    double source_beat = floor(clock - origin) + 1;
    return (tdj_synced_play_entry){source_beat, origin + source_beat};
}

tdj_synced_play_entry tdj_stripe_preview_jump_plan(double tapped_beat, double reference_beat, bool synced,
                                                 bool bar_quantized) {
    double source_bar = 4 * floor(tapped_beat / 4);
    if (!synced)
        return (tdj_synced_play_entry){source_bar, reference_beat};
    if (bar_quantized)
        return (tdj_synced_play_entry){source_bar, 4 * ceil(reference_beat / 4)};
    return tdj_synced_play_plan(source_bar, reference_beat);
}

tdj_synced_play_entry tdj_hotcue_preview_plan(double cue_beat, double reference_beat, double quantum) {
    if (quantum <= 0)
        return (tdj_synced_play_entry){cue_beat, reference_beat};
    double source_quantum = quantum == 4 ? 1 : quantum;
    double source = floor(cue_beat / source_quantum + 0.5) * source_quantum;
    double phase = quantum == 4 ? source - 4 * floor(source / 4) : 0;
    double target = ceil((reference_beat - phase) / quantum - 1e-9) * quantum + phase;
    return (tdj_synced_play_entry){source, fmax(reference_beat, target)};
}

double tdj_ordinary_freeze_beat(double region_beat, double subdivision) {
    return isfinite(subdivision) && subdivision > 0
        ? floor(region_beat / subdivision + 1e-9) * subdivision
        : region_beat;
}

static double plan_synced_play(tdj_engine *e, deck *d, deck *peer, double reference, bool shared_clock,
                               tdj_play_retry *retry) {
    double downbeat = active_grid_downbeat(d);
    tdj_synced_play_entry entry = tdj_synced_play_plan(deck_beat(d, d->position) - downbeat, reference);
    double position = deck_frame(d, entry.source_beat + downbeat);
    double low = d->loop_enabled ? fmax(0, d->loop_start) : 0;
    double high = d->loop_enabled ? fmin(d->asset->frames, d->loop_end) : d->asset->frames;
    if (!isfinite(position) || position < low || position >= high)
        return 0;
    double clock_wait = fmax(0, entry.reference_beat - reference);
    if (!shared_clock && clock_wait > 0) {
        double reference_frame = deck_frame(peer, entry.reference_beat + active_grid_downbeat(peer));
        bool repeating = peer->loop_enabled || (peer->touch_active && peer->touch_end > peer->touch_start);
        if (!repeating && reference_frame >= peer->asset->frames)
            return 0;
        double speed = source_rate(e, peer) * peer->performance_rate;
        clock_wait = (reference_frame - peer->position) * e->bpm / (60 * peer->asset->rate * speed);
    }
    if (!isfinite(clock_wait) || clock_wait < 0)
        return 0;
    bool steady_reference = peer->synced && !peer->map.count && !peer->loop_enabled &&
        !peer->touch_active && !peer->loop_rolling && !peer->braking && peer->performance_rate == 1;
    if (retry && !d->map.count && !d->loop_enabled && (shared_clock || steady_reference))
        *retry = (tdj_play_retry){position, d->position, beat_now(e) + clock_wait, true};
    d->position = position;
    return clock_wait;
}

static double bar_sync_reference(tdj_engine *e, int index) {
    for (int i = 0; i < e->deck_count; ++i) {
        deck *peer = &e->decks[i];
        if (i != index && peer->state == TDJ_PLAYING && peer->synced && peer->bpm > 0)
            return deck_beat(peer, peer->position) - active_grid_downbeat(peer);
    }
    return beat_now(e);
}

static bool bar_aligned_position(deck *d, double reference, double *position) {
    double phase = active_grid_downbeat(d) + reference - 4 * floor(reference / 4);
    double low = d->loop_enabled ? fmax(0, d->loop_start) : 0;
    double high = d->loop_enabled ? fmin(d->asset->frames, d->loop_end) : d->asset->frames;
    double first = ceil((deck_beat(d, low) - phase) / 4);
    double last = ceil((deck_beat(d, high) - phase) / 4) - 1;
    double bar = floor((deck_beat(d, d->position) - phase) / 4 + 0.5);
    if (first > last)
        return false;
    double aligned = deck_frame(d, phase + 4 * fmax(first, fmin(last, bar)));
    if (!isfinite(aligned))
        return false;
    if (aligned < low || aligned >= high)
        return false;
    *position = aligned;
    return true;
}

double tdj_grid_edit_beat_plan(double projected, double clock, double first, double end, bool looping) {
    if (!isfinite(projected) || !isfinite(clock) || !isfinite(first) || !isfinite(end) || first >= end)
        return NAN;
    double phase = fmod(clock, 4);
    double bar = trunc(projected / 4);
    double difference = phase - (projected - 4 * bar);
    if (difference >= 2)
        --bar;
    else if (difference <= -2)
        ++bar;
    if (looping) {
        double beat = 4 * bar + phase;
        if (beat >= end)
            return first + fmod(beat - end, end - first);
        return beat;
    }
    double earliest = ceil((first - phase) / 4);
    double latest = ceil((end - phase) / 4) - 1;
    if (earliest > latest)
        return NAN;
    return 4 * fmax(earliest, fmin(latest, bar)) + phase;
}

tdj_synced_play_entry tdj_grid_reset_alignment_plan(double source_beat, double clock_beat, double first_beat,
                                                   double end_beat, bool looping) {
    double deadline = ceil(round(clock_beat * 4096) / 4096);
    double target = tdj_grid_edit_beat_plan(source_beat, deadline, first_beat, end_beat, looping);
    if (looping && isfinite(target))
        target = tdj_loop_wrap_position(target, first_beat, end_beat);
    return (tdj_synced_play_entry){target, deadline};
}

bool tdj_playing_hotcue_exits_loop(double frame, bool ordinary_loop, double loop_start, double loop_end) {
    return ordinary_loop && (frame < loop_start || frame >= loop_end);
}

double tdj_playing_hotcue_frame(double frame, bool loop_enabled, double loop_start, double loop_end) {
    return tdj_playing_hotcue_exits_loop(frame, loop_enabled, loop_start, loop_end) ? loop_start : frame;
}

double tdj_playing_hotcue_preroll(double cue, double sample_rate) {
    // The archived interpolation taps put the first audible tag 254 frames before the cue.
    return fmax(0, cue - 254 * sample_rate / 44100);
}

static bool prepared_hotcue_waits_for_file(const dry_transition *transition, double position, uint64_t frame) {
    return transition->preview_fade &&
        (position < 0 || (transition->preview_silent_until && frame <= transition->preview_silent_until));
}

enum { SAVED_LOOP_TEMPO_LEAD = 512 };

static unsigned prepared_hotcue_fade_length(double output_rate) {
    return (unsigned)fmax(1, round(PREPARED_HOTCUE_FADE_LEAD * output_rate / 44100)) + 1;
}

static double queued_loop_preview_phase(const tdj_engine *e, const deck *d, uint64_t target, unsigned fade_length) {
    // Use the same queued beat and lead-in on the reference clock.
    double scale = 44100 / e->rate;
    scratch_flux_clock master = scratch_flux_master_clock(e);
    double reference_target = round(master.frame) + ceil((d->target - master.beat) * 60 / e->bpm * 44100 - 1e-6);
    uint64_t fade_start = target - (fade_length - 1);
    double late = round((double)(e->frame - fade_start) * scale);
    return reference_target - PREPARED_HOTCUE_FADE_LEAD + late - (double)e->frame * scale;
}

static double adjacent_reference_frame(double frame) {
    double closest = round(frame);
    return frame <= closest ? closest - 1 : closest + 1;
}

static bool held_saved_loop_uses_reference_clock(double output_rate) {
    // Half an output sample must fit in the stored reference correction.
    return output_rate != 44100 && output_rate >= 44100.0 / (2 * INT16_MAX);
}

static double held_loop_reference_deadline(saved_loop_tempo_change change, double output_rate) {
    return round((double)change.deadline * 44100 / output_rate) + change.reference_deadline_delta;
}

static uint64_t saved_loop_tempo_lead(double output_rate) {
    return (uint64_t)round(SAVED_LOOP_TEMPO_LEAD * output_rate / 44100);
}

static double scratch_flux_elapsed_ticks(double elapsed, float tempo);
static void rebase_reference_clock(scratch_flux_clock *clock, double frame, double bpm);

static void rebase_saved_loop_clock(scratch_flux_clock *clock, scratch_flux_clock master, double frame, double bpm) {
    if (clock->bpm != (float)master.bpm) {
        *clock = master;
        clock->beat = round(clock->beat * 4096) / 4096;
    }
    rebase_reference_clock(clock, frame, bpm);
}

static double saved_loop_tempo_source_report(const tdj_engine *e, int index, double report, float previous_speed,
                                             double master_bpm, double frame) {
    const deck *d = &e->decks[index];
    scratch_flux_clock master = scratch_flux_master_clock(e);
    scratch_flux_clock clock = master;
    if (d->synced) {
        clock = e->transitions[index].loop_exit_clock;
        rebase_saved_loop_clock(&clock, master, frame, master_bpm);
    }
    /**
     * TDJ1 snaps the edit to a master tick, then projects the report onto the source grid.
     */
    double ticks = scratch_flux_elapsed_ticks(frame - clock.frame, (float)clock.bpm);
    double snapped = scratch_flux_clock_frame(clock, clock.beat * 4096 + ticks);
    return tdj_promoted_hotcue_unsynced_frame(report, 44100, previous_speed, d->bpm,
                                              d->anchor / (d->asset->rate / 44100), snapped - frame, 44100);
}

static bool saved_loop_cache_covers_end(tdj_engine *e, deck *d, const saved_loop_cache *slot, double entry);

static saved_loop_tempo_change plan_saved_loop_tempo_change(tdj_engine *e, int index, double speed, double master_bpm,
                                                          saved_loop_tempo_queue *next) {
    deck *d = &e->decks[index];
    const dry_transition *t = &e->transitions[index];
    if (speed == deck_source_rate(d, e->bpm)) {
        *next = d->queued_tempo_changes;
        return d->tempo_change;
    }
    next->count = 0;
    bool held = t->saved_loop_audition && d->touch_active && !d->touch_was_playing && !d->jump_pending;
    bool queued_exit = d->promoted_exit == PROMOTED_EXIT_QUEUED && d->jump_pending && !d->touch_active;
    bool follows_exit = playing_saved_loop_exit(d);
    const hotcue_transition *fade = &t->hotcue;
    bool repeating_edit = (held || follows_exit) && fade->length && fade->tempo_fade;
    bool releasing = follows_exit && d->promoted_exit == PROMOTED_EXIT_MIXING;
    if ((!held && !queued_exit && !follows_exit) || d->state != TDJ_PLAYING ||
        (t->prepared_end.active && t->prepared_end.stop_frame) ||
        !d->asset || !d->keylock || (!d->loop_enabled && !follows_exit) || d->loop_rolling ||
        d->map.count || d->groove.mode || d->performance_rate != 1 || d->braking ||
        d->recovery_armed || d->vocal_mode || stem_active(d) || d->stream_failed || d->stream_starved ||
        !t->playing || t->preview_fade || (fade->length && !repeating_edit && !releasing) ||
        (!follows_exit && d->position < d->loop_start))
        return (saved_loop_tempo_change){0};

    unsigned fade_length = prepared_hotcue_fade_length(e->rate);
    double reference = (double)e->frame * 44100 / e->rate;
    double closest = round(reference);
    bool reference_held = held && held_saved_loop_uses_reference_clock(e->rate);
    double reference_deadline = closest + SAVED_LOOP_TEMPO_LEAD;
    uint64_t deadline = reference_held
        ? (uint64_t)round(reference_deadline * e->rate / 44100)
        : e->frame + saved_loop_tempo_lead(e->rate);
    uint64_t queued_deadline = queued_exit ? promoted_exit_output_frame(e, index) : 0;
    uint64_t one_reference_frame = (uint64_t)round(e->rate / 44100);
    /**
     * TDJ1 skips the original voice when the replacement deadline is earlier or at most one frame later.
     */
    bool keeps_queued_exit = queued_exit && deadline > queued_deadline + one_reference_frame;
    follows_exit |= keeps_queued_exit;
    unsigned remaining_fade = fade->age < fade->length && (repeating_edit || releasing) ? fade->length - fade->age : 0;
    if (remaining_fade && remaining_fade + fade_length > deadline - e->frame + 1)
        return (saved_loop_tempo_change){0};
    const saved_loop_tempo_queue *queue = &d->queued_tempo_changes;
    bool has_pending = d->tempo_change.deadline && d->tempo_change.keeps_loop == held;
    saved_loop_tempo_change pending = has_pending && queue->count ? queued_saved_loop_tempo(d, queue->count - 1)
                                                                  : d->tempo_change;
    double outgoing_speed = source_rate(e, d);
    double previous_speed = has_pending ? pending.incoming_speed : outgoing_speed;
    float next_speed = (float)speed;
    // The archived replacement reports its read head with the remaining fade lead.
    double report_lead = remaining_fade ? round((remaining_fade - 1) * 44100.0 / e->rate) : 0;
    // Plan in 44.1 kHz frames and convert the result back to the file clock.
    double source_scale = d->asset->rate / 44100;
    double position = d->position / source_scale;
    saved_loop_cache *preview_slot = e->active_saved_loop_cache[index];
    bool prepared_held = reference_held && preview_slot && saved_loop_cache_matches(e, d, preview_slot);
    if (prepared_held) {
        position = saved_loop_cache_reference_position(preview_slot, d->position, e->rate, e->frame,
                                                       t->saved_loop_preview_phase) / source_scale;
    } else if (e->rate != 44100 && follows_exit && !queued_exit && !fade->promoted_signed_entry) {
        // Convert the report relative to the incoming voice start before snapping to the source grid.
        double phase = closest - reference - t->saved_loop_report_phase;
        // Round an exact half-frame up if resampling leaves it one representable value low.
        position = nextafter(position + phase * outgoing_speed, INFINITY);
        if (remaining_fade && fade->length == fade_length)
            report_lead = fmax(0, PREPARED_HOTCUE_FADE_LEAD - round(fade->age * 44100.0 / e->rate + phase));
    }
    double raw_report = round(position) + report_lead;
    double report = saved_loop_tempo_source_report(e, index, raw_report, (float)previous_speed, master_bpm, closest);
    // Project on the retiring voice clock, then convert to the new cache index.
    double projected = trunc(report + SAVED_LOOP_TEMPO_LEAD * (double)(float)previous_speed);
    double cache_frame = trunc(projected / next_speed);
    double cache_lead = truncf(255 / next_speed);
    double fade_frames = fade_length * 44100.0 / e->rate;
    double cue = cache_frame * next_speed * source_scale;
    saved_loop_tempo_change change = {.deadline = deadline, .outgoing_speed = outgoing_speed,
                                      .incoming_speed = speed, .cue = cue, .keeps_loop = held, .follows_exit = follows_exit};
    if (reference_held && e->rate < 44100)
        change.reference_deadline_delta = (int16_t)(reference_deadline - round((double)deadline * 44100 / e->rate));
    if (e->rate < 44100 && queued_exit && synced_fixed_grid(d)) {
        saved_loop_cache *slot = e->active_saved_loop_cache[index];
        if (slot && saved_loop_cache_matches(e, d, slot)) {
            // Resolve the fade time from the prepared read head when two reference frames share this sample.
            double adjacent = adjacent_reference_frame(reference);
            double preview_position = position - t->saved_loop_preview_phase * outgoing_speed;
            double read_head = round(position);
            if (round(preview_position) == read_head &&
                round(adjacent * e->rate / 44100) == (double)e->frame &&
                round(preview_position + (closest - reference) * outgoing_speed) != read_head &&
                round(preview_position + (adjacent - reference) * outgoing_speed) == read_head) {
                double alternate = saved_loop_tempo_source_report(e, index, raw_report, (float)previous_speed, master_bpm, adjacent);
                double projected_alternate = trunc(alternate + SAVED_LOOP_TEMPO_LEAD * (double)(float)previous_speed);
                change.adjacent_reference = trunc(projected_alternate / next_speed) == cache_frame;
            }
        }
    }
    if (keeps_queued_exit) {
        change.prior_release_deadline = queued_deadline;
        change.overlaps_fade = deadline - queued_deadline < fade_length;
    }
    double entry = saved_loop_tempo_entry(d, &change, next_speed);
    double min_entry = held ? d->loop_start : 0;
    if (entry < min_entry)
        return (saved_loop_tempo_change){0};
    if (!held && fmax(cue, entry + fade_frames * next_speed * source_scale) >= d->asset->frames) {
        bool queued_postroll = false;
        if (queued_exit) {
            saved_loop_cache *slot = e->active_saved_loop_cache[index];
            double original_entry = prepared_hotcue_preroll(d->pending_loop_position, d->asset->rate, outgoing_speed, true);
            queued_postroll = saved_loop_cache_covers_end(e, d, slot, original_entry);
        }
        if (follows_exit && (queued_postroll || t->prepared_end.active)) {
            change.needs_postroll = true;
        } else if (queued_postroll) {
            return (saved_loop_tempo_change){.prior_release_deadline = queued_deadline, .outgoing_speed = outgoing_speed};
        } else {
            return (saved_loop_tempo_change){0};
        }
    }
    if (held) {
        double cache_end = round(d->loop_end / source_scale / (double)next_speed);
        change.starts_past_loop = cache_frame - cache_lead > cache_end;
    }
    if (!has_pending)
        return change;

    bool same_frame = deadline == pending.deadline;
    change.overlaps_fade = same_frame ? pending.overlaps_fade : deadline - pending.deadline < fade_length;
    if (same_frame && !queue->count)
        return change;

    uint64_t prior_release_lead = change.prior_release_deadline ? deadline - change.prior_release_deadline : 0;
    if (deadline - d->tempo_change.deadline > UINT32_MAX || prior_release_lead > (UINT32_MAX >> 6))
        return change;

    *next = *queue;
    if (!same_frame) {
        if (next->count < SAVED_LOOP_TEMPO_QUEUE_CAPACITY)
            ++next->count;
        else {
            // The two newest edits can start in different mixer segments.
            next->changes[next->count - 2] = next->changes[next->count - 1];
        }
    }
    next->changes[next->count - 1] = (queued_saved_loop_tempo_change){
        .incoming_speed = change.incoming_speed,
        .cue = change.cue,
        .deadline_low = (uint32_t)deadline,
        .timing_offset = held ? (uint32_t)(change.reference_deadline_delta - INT16_MIN) : (uint32_t)prior_release_lead,
        .keeps_loop = change.keeps_loop,
        .follows_exit = change.follows_exit,
        .starts_past_loop = change.starts_past_loop,
        .overlaps_fade = change.overlaps_fade,
        .needs_postroll = change.needs_postroll,
        .adjacent_reference = change.adjacent_reference,
    };
    return d->tempo_change;
}

enum { RESET_READ_FRAMES = 2048 };
typedef struct {
    tdj_grid_reset_read_frames read;
    void *context;
    uint64_t frames, first[2];
    uint32_t count[2];
    unsigned next;
    bool failed;
    float stereo[2][RESET_READ_FRAMES * 2];
} grid_reset_reader;

static const float *grid_reset_read_span(void *context, uint64_t at, uint32_t *available) {
    grid_reset_reader *reader = context;
    for (unsigned i = 0; i < 2; ++i) {
        if (at >= reader->first[i] && at - reader->first[i] < reader->count[i]) {
            uint32_t offset = (uint32_t)(at - reader->first[i]);
            *available = reader->count[i] - offset;
            return reader->stereo[i] + offset * 2;
        }
    }
    *available = 0;
    if (reader->failed || at >= reader->frames)
        return NULL;
    unsigned slot = reader->next++ % 2;
    uint64_t first = at / RESET_READ_FRAMES * RESET_READ_FRAMES;
    uint64_t remaining = reader->frames - first;
    uint32_t count = remaining < RESET_READ_FRAMES ? (uint32_t)remaining : RESET_READ_FRAMES;
    if (!reader->read(reader->context, first, count, reader->stereo[slot])) {
        reader->failed = true;
        return NULL;
    }
    reader->first[slot] = first;
    reader->count[slot] = count;
    uint32_t offset = (uint32_t)(at - first);
    *available = count - offset;
    return reader->stereo[slot] + offset * 2;
}

static bool grid_reset_read_sample(void *context, uint64_t at, float *left, float *right) {
    uint32_t available;
    const float *sample = grid_reset_read_span(context, at, &available);
    if (!sample)
        return false;
    *left = sample[0];
    *right = sample[1];
    return true;
}

bool tdj_grid_reset_preparation_current(tdj_engine *e, unsigned index, tdj_grid_reset_voice_request request) {
    return e && index < TDJ_DECK_COUNT && request.command &&
        atomic_load_explicit(&e->published_splice_commands[index], memory_order_acquire) == request.command &&
        atomic_load_explicit(&e->published_frame, memory_order_acquire) < request.preparation_deadline;
}

bool tdj_prepare_grid_reset_voice(tdj_engine *e, unsigned index, const tdj_asset *asset,
                                 tdj_grid_reset_voice_request request, tdj_grid_reset_read_frames read, void *context) {
    return tdj_prepare_grid_reset_voice_with_reference(e, index, asset, request, read, context, NULL, NULL);
}

bool tdj_prepare_grid_reset_voice_with_reference(tdj_engine *e, unsigned index, const tdj_asset *asset,
    tdj_grid_reset_voice_request request, tdj_grid_reset_read_frames read, void *context,
    tdj_grid_reset_read_frames read_reference, void *reference_context) {
    if (!e || index >= TDJ_DECK_COUNT || !asset || !read || !request.command || !valid_deck_command(e, index) ||
        !tdj_grid_reset_preparation_current(e, index, request) ||
        !supported_keylock_rate(request.speed) || fabs(request.speed - 1) <= 1e-12 ||
        !(request.position >= 0 && request.position < asset->frames) ||
        !(request.loop_start >= 0 && request.loop_end >= request.loop_start && request.loop_end <= asset->frames))
        return false;
    unsigned lead = prepared_hotcue_fade_length(e->rate) - 1;
    double step = asset->rate / e->rate * request.speed;
    double first = request.position - lead * step;
    if (lead > HOTCUE_KEYLOCK_TAIL_CAPACITY || first < 0)
        return false;
    grid_reset_voice *voice = &e->grid_reset_voices[index];
    int state = atomic_load_explicit(&voice->state, memory_order_acquire);
    if ((state != RESET_VOICE_IDLE && state != RESET_VOICE_READY) ||
        !atomic_compare_exchange_strong_explicit(&voice->state, &state, RESET_VOICE_WRITING,
                                                 memory_order_acq_rel, memory_order_acquire))
        return false;
    if (state == RESET_VOICE_READY && voice->request.command >= request.command) {
        atomic_store_explicit(&voice->state, RESET_VOICE_READY, memory_order_release);
        return false;
    }
    if (!voice->processor)
        voice->processor = tdj_keylock_create(e->rate);
    if (!voice->processor) {
        atomic_store_explicit(&voice->state, RESET_VOICE_IDLE, memory_order_release);
        return false;
    }
    tdj_keylock_set_trace(voice->processor, NULL, index);
    tdj_keylock_reset(voice->processor);
    grid_reset_reader reader = {.read = read, .context = context, .frames = asset->frames};
    bool ready = true;
    for (unsigned i = 0; i < lead; ++i) {
        if (!tdj_grid_reset_preparation_current(e, index, request)) {
            ready = false;
            break;
        }
        tdj_keylock_sample_stream_spans(voice->processor, &reader, grid_reset_read_sample, grid_reset_read_span,
                                       asset->frames, asset->rate, first + i * step, request.speed, true,
                                       request.loop_start, request.loop_end, &voice->lead.left[i], &voice->lead.right[i]);
        if (reader.failed || !isfinite(voice->lead.left[i]) || !isfinite(voice->lead.right[i])) {
            ready = false;
            break;
        }
    }
    voice->request = request;
    voice->reference_ready = false;
    ready = ready && tdj_grid_reset_preparation_current(e, index, request);
    atomic_store_explicit(&voice->state, ready ? RESET_VOICE_READY : RESET_VOICE_IDLE, memory_order_release);
    if (!ready || !read_reference || request.loop_end != 0)
        return ready;
    // Keep the prepared live voice available while the optional reference worker runs.
    double stretch = request.speed * (asset->rate / 44100);
    double cache_position = request.position / stretch;
    double cache_end = asset->frames / stretch;
    if (!(cache_position >= STRIPE_REFERENCE_LEAD && cache_position < (double)UINT64_MAX &&
          cache_end - cache_position > STRIPE_REFERENCE_END + 1))
        return true;
    uint64_t reserve = transport_edge_frames(e);
    request.preparation_deadline = request.preparation_deadline > reserve ? request.preparation_deadline - reserve : 0;
    double first_reference = floor(cache_position) - STRIPE_REFERENCE_LEAD;
    float reference[2 * STRIPE_REFERENCE_FRAMES];
    state = RESET_VOICE_READY;
    if (tdj_grid_reset_preparation_current(e, index, request) &&
        read_reference(reference_context, (uint64_t)first_reference, STRIPE_REFERENCE_FRAMES, reference) &&
        tdj_grid_reset_preparation_current(e, index, request) &&
        atomic_compare_exchange_strong_explicit(&voice->state, &state, RESET_VOICE_WRITING,
                                                memory_order_acq_rel, memory_order_acquire)) {
        if (voice->request.command == request.command) {
            memcpy(voice->reference->samples, reference, sizeof(reference));
            voice->reference->at_cut = cache_position - first_reference;
            voice->reference->request = voice->request;
            voice->reference_ready = true;
        }
        atomic_store_explicit(&voice->state, RESET_VOICE_READY, memory_order_release);
    }
    return true;
}

static void stripe_reference_sample(const stripe_reference_pcm *voice, double age, double *left, double *right) {
    double position = voice->at_cut + age;
    unsigned first = (unsigned)position;
    double phase = position - first;
    const float *sample = voice->samples + 2 * first;
    *left = sample[0] + (sample[2] - sample[0]) * phase;
    *right = sample[1] + (sample[3] - sample[1]) * phase;
}

static void mix_stripe_reference(tdj_engine *e, int index, bool keylock, float *left, float *right) {
    deck *d = &e->decks[index];
    const stripe_reference_pcm *voice = e->transitions[index].stripe_reference;
    double age = (e->frame - voice->cut_frame) * (44100 / e->rate);
    double expected = voice->request.position + age * voice->request.speed * (d->asset->rate / 44100);
    if (age >= STRIPE_REFERENCE_END || !keylock || d->generation != voice->request.generation ||
        d->loop_enabled || d->stream_failed || fabs(d->position - expected) > 0.001 ||
        d->performance_rate != 1 || d->braking || d->touch_active || source_rate(e, d) != voice->request.speed) {
        release_stripe_reference(e, index);
        return;
    }
    double ref_l, ref_r;
    stripe_reference_sample(voice, age, &ref_l, &ref_r);
    double phase = fmax(0, age - STRIPE_REFERENCE_BLEND_START) / (STRIPE_REFERENCE_END - STRIPE_REFERENCE_BLEND_START);
    double gain = phase * phase * (3 - 2 * phase);
    *left = ref_l + (*left - ref_l) * gain;
    *right = ref_r + (*right - ref_r) * gain;
}

static bool grid_reset_can_blend(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    const dry_transition *transition = &e->transitions[index];
    return d->state == TDJ_PLAYING && transition->playing && d->performance_rate == 1 && !d->braking &&
        !d->touch_active && !d->scratch_resume_at && !d->vocal_mode && !stem_active(d) && !d->stream_failed &&
        !transition->hotcue.length && !transition->press_tail.length && !transition->preview_fade &&
        !transition->pending && !transition->remaining;
}

static bool grid_reset_uses_pcm(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    return !tdj_keylock_spectral(e->keylocks[index]) && (!d->keylock || fabs(source_rate(e, d) - 1) <= 1e-12);
}

static bool stripe_uses_prepared_voice(const deck *d) {
    return d->jump_kind == JUMP_STRIPE && d->keylock && d->synced && !d->map.count && !d->groove.mode &&
        !d->loop_enabled && !d->touch_active;
}

static bool splice_voice_matches(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    const tdj_grid_reset_voice_request *request = &e->grid_reset_voices[index].request;
    bool keep_loop = d->jump_kind == JUMP_GRID_RESET && d->loop_enabled;
    return d->jump_pending &&
        (d->jump_kind == JUMP_GRID_RESET || stripe_uses_prepared_voice(d) || ordinary_loop_exit_pending(d)) &&
        d->keylock && request->command == d->splice_command &&
        request->generation == d->generation && request->position == d->jump_frame &&
        request->speed == source_rate(e, d) &&
        request->loop_start == (keep_loop ? d->loop_start : 0) &&
        request->loop_end == (keep_loop ? d->loop_end : 0);
}

static bool mix_prepared_grid_reset(tdj_engine *e, int index, uint64_t deadline, unsigned length,
                                    dry_transition *scratch, double *left, double *right) {
    grid_reset_voice *voice = &e->grid_reset_voices[index];
    unsigned remaining = (unsigned)(deadline - e->frame);
    int state = atomic_load_explicit(&voice->state, memory_order_acquire);
    if (state == RESET_VOICE_READY &&
        atomic_compare_exchange_strong_explicit(&voice->state, &state, RESET_VOICE_MIXING,
                                                memory_order_acq_rel, memory_order_acquire)) {
        if (!splice_voice_matches(e, index)) {
            atomic_store_explicit(&voice->state, RESET_VOICE_IDLE, memory_order_release);
            return false;
        }
        voice->cut_frame = deadline;
        voice->fade_start = e->frame;
        state = RESET_VOICE_MIXING;
    }
    if (state != RESET_VOICE_MIXING || voice->cut_frame != deadline || !splice_voice_matches(e, index))
        return false;
    unsigned lead_index = length - 1 - remaining;
    unsigned age = (unsigned)(e->frame - voice->fade_start);
    double incoming = (double)age / length, outgoing = (double)(length - 1 - age) / length;
    double incoming_l = voice->lead.left[lead_index], incoming_r = voice->lead.right[lead_index];
    if (e->decks[index].jump_kind == JUMP_STRIPE) {
        incoming = (double)age / (deadline - voice->fade_start);
        outgoing = 1 - incoming;
        double reference_age = -(double)remaining * (44100 / e->rate);
        if (voice->reference_ready && reference_age >= -STRIPE_REFERENCE_LEAD)
            stripe_reference_sample(voice->reference, reference_age, &incoming_l, &incoming_r);
    }
    *left *= outgoing;
    *right *= outgoing;
    if (scratch)
        scratch_filter_pair(scratch, left, right, SCRATCH_GAIN_ONE + 1);
    *left += incoming_l * incoming;
    *right += incoming_r * incoming;
    return true;
}

static void blend_jump_preroll(double incoming_l, double incoming_r, unsigned age, unsigned length,
                                dry_transition *scratch, double *left, double *right) {
    double incoming = (double)age / length;
    double outgoing = (double)(length - 1 - age) / length;
    *left *= outgoing;
    *right *= outgoing;
    if (scratch)
        scratch_filter_pair(scratch, left, right, SCRATCH_GAIN_ONE + 1);
    *left += incoming_l * incoming;
    *right += incoming_r * incoming;
}

static bool read_jump_preroll(const deck *d, double position, bool wrap_loop, double *left, double *right) {
    // The incoming voice reads the file before loop-in and wraps at loop-out.
    if (wrap_loop && position >= d->loop_end)
        position = frame_in_loop(d, position);
    if (!(position >= 0 && position < d->asset->frames))
        return false;
    uint64_t first = (uint64_t)position, next = first + 1 < d->asset->frames ? first + 1 : first;
    if (wrap_loop && next >= d->loop_end)
        next = (uint64_t)d->loop_start;
    uint32_t available;
    const float *a = d->asset->stream ? tdj_stream_render_span(d->asset, first, &available)
                                     : d->asset->samples + 2 * first;
    const float *b = d->asset->stream ? tdj_stream_render_span(d->asset, next, &available)
                                     : d->asset->samples + 2 * next;
    if (!a || !b)
        return false;
    double phase = position - first;
    *left = a[0] + (b[0] - a[0]) * phase;
    *right = a[1] + (b[1] - a[1]) * phase;
    return true;
}

static bool mix_jump_preroll(const deck *d, double destination, bool wrap_loop, uint64_t remaining, unsigned age,
                             unsigned length, double step, dry_transition *scratch, double *left, double *right) {
    double incoming_l, incoming_r;
    if (!read_jump_preroll(d, destination - remaining * step, wrap_loop, &incoming_l, &incoming_r))
        return false;
    blend_jump_preroll(incoming_l, incoming_r, age, length, scratch, left, right);
    return true;
}

static void mix_stripe_preroll(tdj_engine *e, int index, uint64_t deadline, unsigned length, double step,
                              bool outgoing_ready, double *left, double *right) {
    const deck *d = &e->decks[index];
    dry_transition *t = &e->transitions[index];
    uint64_t remaining = deadline > e->frame ? deadline - e->frame : 0;
    bool can_mix = d->jump_pending && d->jump_kind == JUMP_STRIPE && d->synced && !d->loop_enabled &&
        !d->map.count && !d->groove.mode && remaining && remaining < length && outgoing_ready &&
        grid_reset_can_blend(e, index) && d->position + remaining * step <= d->asset->frames;
    bool raw = can_mix && grid_reset_uses_pcm(e, index);
    if (can_mix && !raw && (t->stripe_fade_frames || remaining >= transport_edge_frames(e)) &&
        mix_prepared_grid_reset(e, index, deadline, length, NULL, left, right)) {
        t->stripe_fade_deadline = deadline;
        t->stripe_fade_frames = (unsigned)remaining;
        t->stripe_fade_step = step;
        return;
    }
    double position = d->jump_frame - remaining * step;
    if (raw && position >= 0) {
        if (!t->stripe_fade_frames && remaining >= transport_edge_frames(e) &&
            (!d->asset->stream || tdj_stream_has_frames(d->asset, (uint64_t)floor(position),
                (uint64_t)fmin(d->asset->frames, ceil(d->jump_frame) + 1)))) {
            t->stripe_fade_deadline = deadline;
            t->stripe_fade_frames = (unsigned)remaining;
            t->stripe_fade_step = step;
        }
        double incoming_l, incoming_r;
        if (t->stripe_fade_frames && t->stripe_fade_deadline == deadline && t->stripe_fade_step == step &&
            read_jump_preroll(d, position, false, &incoming_l, &incoming_r)) {
            double gain = 1 - (double)remaining / t->stripe_fade_frames;
            *left += (incoming_l - *left) * gain;
            *right += (incoming_r - *right) * gain;
            return;
        }
    }
    if (t->stripe_fade_frames) {
        t->stripe_fade_frames = 0;
        t->requested = transport_edge_frames(e);
        t->pending = true;
    }
}

static bool mix_cached_pad_preroll(tdj_engine *e, int index, uint64_t remaining, unsigned age, unsigned length,
                                    dry_transition *scratch, double *left, double *right) {
    const deck *d = &e->decks[index];
    saved_loop_cache *slot = pad_preview_cache(e, index);
    double position = d->pad_preview_return_position - remaining * d->pad_preview_return_step;
    float incoming_l, incoming_r;
    if (!slot || !read_saved_loop_cache(slot, position, e->rate, &incoming_l, &incoming_r))
        return false;
    blend_jump_preroll(incoming_l, incoming_r, age, length, scratch, left, right);
    return true;
}

static double clipped_pad_reference_callback(const deck *d, uint64_t frame, uint32_t count, double step) {
    const double reference_frame = (double)frame * step;
    // A callback can end after a quarter of a reference mixer segment.
    const double segment = HOTCUE_SEGMENT_FRAMES / 4;
    const double length = round(count * step / segment) * segment;
    const double lift = d->pad_preview_reference_lift;
    const double start = lift + round((reference_frame - lift) / segment) * segment;
    // Both boundaries must map back to the actual output callback.
    if (length > 0 && round(start / step) == (double)frame && round((start + length) / step) == (double)frame + count)
        return start;
    return round(reference_frame);
}

static void mix_terminal_pad_preroll(tdj_engine *e, int index, unsigned length, bool segment_boundary,
                                      double reference_age, double poll_age, bool incoming_ready,
                                      dry_transition *scratch, double *left, double *right) {
    deck *d = &e->decks[index];
    uint64_t remaining = d->pad_preview_return_frame - e->frame;
    double age = (double)(length - 1) - remaining;
    double position = d->pad_preview_return_position - remaining * d->pad_preview_return_step;
    double gain_length = length;
    if (d->pad_preview_reference_start) {
        const double step = d->pad_preview_return_step * e->rate / 44100;
        position += (reference_age - age * 44100 / e->rate) * step;
        age = reference_age;
        gain_length = PREPARED_HOTCUE_FADE_LEAD + 1;
        if (segment_boundary && !d->pad_preview_retire_age) {
            const double scale = d->asset->rate / 44100;
            const double poll_position = position + (poll_age - age) * step;
            const double report = round(poll_position / scale) + PREPARED_HOTCUE_FADE_LEAD - poll_age;
            if (poll_age > 0 && report > d->asset->frames / scale)
                d->pad_preview_retire_age = (unsigned)poll_age;
        }
    } else if (segment_boundary && age > 0 && !d->pad_preview_retire_age) {
        // The source report includes the part of the incoming fade that remains.
        if (round(position) + remaining * d->asset->rate / e->rate > d->asset->frames)
            d->pad_preview_retire_age = (unsigned)age;
    }
    double outgoing = fmin(1, (double)remaining / length);
    *left *= outgoing;
    *right *= outgoing;
    if (scratch)
        scratch_filter_pair(scratch, left, right, SCRATCH_GAIN_ONE + 1);
    unsigned retire_age = d->pad_preview_retire_age;
    double incoming = retire_age ? fmin(age, 2.0 * retire_age - age) : age;
    if (incoming <= 0 || !incoming_ready)
        return;
    saved_loop_cache *slot = d->pad_preview_cached_return ? pad_preview_cache(e, index) : NULL;
    float cached_l, cached_r;
    double incoming_l, incoming_r;
    if (slot && read_saved_loop_cache(slot, position, e->rate, &cached_l, &cached_r)) {
        incoming_l = cached_l;
        incoming_r = cached_r;
    } else if (!read_jump_preroll(d, position, d->loop_enabled, &incoming_l, &incoming_r)) {
        return;
    }
    *left += incoming_l * (incoming / gain_length);
    *right += incoming_r * (incoming / gain_length);
}

double tdj_prepared_hotcue_preroll(double loop_in, double sample_rate, double speed, bool keylock) {
    return fmax(0, prepared_hotcue_preroll(loop_in, sample_rate, speed, keylock));
}

static bool saved_loop_cache_covers_release(tdj_engine *e, deck *d, const saved_loop_cache *slot,
                                            double entry, unsigned length) {
    if (d->recovery_armed || !saved_loop_cache_matches(e, d, slot))
        return false;
    double playable_entry = fmax(0, entry);
    double first = saved_loop_cache_offset(slot, playable_entry, e->rate);
    // Allow the first readable segment to start after frame zero.
    double elapsed = ceil(length * 44100.0 / e->rate) * (entry < 0 ? 2 : 1);
    double end = first + elapsed + SAVED_LOOP_CACHE_RETURN_FRAMES + 1;
    return first >= 0 && end < slot->frames &&
        playable_entry + elapsed * slot->source_frames_per_cache_frame < d->asset->frames &&
        saved_loop_file_covers(slot, first, end);
}

static bool saved_loop_cache_covers_postroll(tdj_engine *e, deck *d, const saved_loop_cache *slot, double entry) {
    if (entry < 0)
        return false;
    double first = saved_loop_cache_offset(slot, entry, e->rate);
    double last = saved_loop_cache_offset(slot, fmax(entry, d->asset->frames), e->rate);
    // Keep a complete mixer segment and retirement fade in the cache.
    double segment = fmax(1, round(HOTCUE_SEGMENT_FRAMES * e->rate / 44100));
    double tail = ceil((segment + prepared_hotcue_fade_length(e->rate)) * 44100 / e->rate);
    double end = last + tail + 2;
    return first >= 0 && end < slot->frames && saved_loop_file_covers(slot, first, end);
}

static bool saved_loop_cache_covers_end(tdj_engine *e, deck *d, const saved_loop_cache *slot, double entry) {
    return slot && !d->recovery_armed &&
        (saved_loop_cache_matches(e, d, slot) || unlooped_preview_cache_matches(e, d, slot)) &&
        saved_loop_cache_covers_postroll(e, d, slot, entry);
}

static void start_prepared_loop_end(deck *d, dry_transition *t, const saved_loop_cache *slot, double entry) {
    d->prepared_end_speed = slot->request.speed;
    t->prepared_end = (prepared_loop_end){.cursor = entry, .active = true};
}

static void report_prepared_loop_end(tdj_engine *e, const deck *d, dry_transition *t, unsigned fade_length) {
    prepared_loop_end *end = &t->prepared_end;
    unsigned age = t->hotcue.length ? t->hotcue.age : fade_length;
    if (end->stop_frame || !age)
        return;
    // The reported read head includes the remaining incoming fade.
    double lead = fmax(0, 255 - round(age * 44100.0 / e->rate));
    double scale = d->asset->rate / 44100;
    if (round(end->cursor / scale) + lead > d->asset->frames / scale) {
        end->stop_frame = e->frame;
        end->stop_gain = age + (age < fade_length);
        end->stop_age = age;
        if (age == fade_length && e->rate != 44100 && (!end->freeze_return || e->rate > 44100)) {
            double step = 44100 / e->rate;
            double reference_frame = (double)e->frame * step;
            double phase = reference_frame - round(reference_frame);
            // When the clocks do not coincide, require a single reference frame for this output sample.
            bool reference_matches = e->rate > 44100 || phase == 0 ||
                round(adjacent_reference_frame(reference_frame) * e->rate / 44100) != (double)e->frame;
            if (reference_matches && fabs(phase) <= step * 0.5 &&
                (end->freeze_return || phase + (fade_length - 2) * step < PREPARED_HOTCUE_FADE_LEAD)) {
                end->stop_reference_step = step;
                end->stop_reference_phase = phase;
                // Keep a fractional last gain step if the output fade starts early.
                if (end->freeze_return)
                    end->stop_gain = (unsigned)ceil((PREPARED_HOTCUE_FADE_LEAD - phase) / step) + 1;
            }
        }
    }
}

static double prepared_loop_end_gain(const dry_transition *t, uint64_t frame, unsigned fade_length) {
    const prepared_loop_end *end = &t->prepared_end;
    // The settled release keeps the last gain step of the reference fade.
    const double settled_gain = (double)PREPARED_HOTCUE_FADE_LEAD / (PREPARED_HOTCUE_FADE_LEAD + 1);
    if (!end->stop_frame)
        return end->freeze_return || t->hotcue.length ? 1 : settled_gain;
    uint64_t elapsed = frame - end->stop_frame + 1;
    unsigned age = t->hotcue.length ? t->hotcue.age : fade_length;
    if (!age || elapsed >= end->stop_gain)
        return 0;
    if (end->stop_reference_step) {
        double reference_age = end->stop_reference_phase + (elapsed - 1) * end->stop_reference_step;
        return (PREPARED_HOTCUE_FADE_LEAD - fmax(0, reference_age)) / (PREPARED_HOTCUE_FADE_LEAD + 1);
    }
    if (!end->freeze_return && end->stop_age == fade_length)
        return (double)(end->stop_gain - elapsed) * settled_gain / (fade_length - 1);
    return (double)(end->stop_gain - elapsed) / age;
}

static void retire_prepared_preview(tdj_engine *e, int index, uint64_t until_fade,
                                    unsigned segment, unsigned length) {
    deck *d = &e->decks[index];
    dry_transition *transition = &e->transitions[index];
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    if (!slot || transition->preview_retiring || !transition->preview_fade || until_fade >= segment ||
        until_fade >= length - transition->preview_fade ||
        prepared_hotcue_waits_for_file(transition, d->position, e->frame))
        return;
    double entry = prepared_hotcue_preroll(d->pending_loop_position, d->asset->rate, slot->request.speed, true);
    // Use the archive's segment start while both voices can meet at the handoff.
    if (entry >= 0 && (saved_loop_cache_covers_release(e, d, slot, entry, length) ||
                       saved_loop_cache_covers_end(e, d, slot, entry))) {
        if (e->rate > 44100) {
            double scale = 44100 / e->rate;
            double first = ((double)e->frame - (length - transition->preview_fade)) * scale;
            double retire = (double)e->frame * scale;
            // Count the preview's gain steps on the reference clock from its first readable sample.
            transition->preview_retire_end_reference = 2 * round(retire) - round(first);
        }
        transition->preview_retiring = true;
    }
}

static bool prepared_loop_release_has_tail(const dry_transition *transition) {
    const hotcue_transition *fade = &transition->hotcue;
    return fade->length && fade->tail_count == fade->length && fade->promoted_release && fade->prepared_release &&
        !fade->promoted_signed_entry && !transition->prepared_end.active;
}

static hotcue_transition overlapping_saved_loop_tempo_tail(tdj_engine *e, int index,
                                                           bool postroll_overlap, unsigned segment_age) {
    deck *d = &e->decks[index];
    dry_transition *t = &e->transitions[index];
    hotcue_transition prior = t->hotcue;
    bool independent_postroll = postroll_overlap && prior.prepared_release && !prior.promoted_signed_entry &&
        prior.tail_count == prior.length;
    bool prepared_release = prepared_loop_release_has_tail(t) || independent_postroll;
    if (independent_postroll) {
        unsigned part = segment_age < prior.age ? segment_age : prior.age;
        prior.tempo_retire_age = prior.age - part + 1;
    }
    hotcue_keylock_tail *samples = &e->hotcue_tails[index];
    hotcue_keylock_tail *overlap = &e->held_tempo_overlap;
    size_t bytes = prior.tail_count * sizeof(float);
    memcpy(overlap->left, samples->left, bytes);
    memcpy(overlap->right, samples->right, bytes);
    t->hotcue.length = 0;
    bool reference_held = d->tempo_change.keeps_loop && !d->tempo_change.starts_past_loop &&
        held_saved_loop_uses_reference_clock(e->rate);
    unsigned prepared_frames = d->tempo_change.follows_exit || reference_held ? prior.length : 0;
    hotcue_transition tail = playing_voice_tail_at_gain(e, index, prepared_frames, 0);
    // The combined file-end tail has more than one cache cursor.
    if (d->tempo_change.follows_exit && t->prepared_end.active)
        tail.cache_tail_overlap = false;
    unsigned remaining = prior.age < prior.length ? prior.length - prior.age : 0;
    double step = source_rate(e, d) * d->asset->rate / e->rate;
    if (tail.read_outgoing) {
        unsigned count = remaining < HOTCUE_KEYLOCK_TAIL_CAPACITY ? remaining : HOTCUE_KEYLOCK_TAIL_CAPACITY;
        bool wrap_loop = d->tempo_change.keeps_loop;
        for (unsigned i = 0; i < count; ++i) {
            double left, right;
            if (!read_jump_preroll(d, tail.outgoing_frame, wrap_loop, &left, &right))
                break;
            samples->left[i] = (float)left;
            samples->right[i] = (float)right;
            tail.outgoing_frame += step;
            if (wrap_loop)
                tail.outgoing_frame = frame_in_loop(d, tail.outgoing_frame);
            ++tail.tail_count;
        }
    }
    if ((prior.weighted_tempo_tail || prepared_release) && tail.tail_count == prior.length) {
        /**
         * Preserve each retiring voice's gain ramp. The current voice starts
         * fading at the segment boundary. Earlier voices keep their own ramps.
         */
        double steps = held_tempo_retiring_steps(&prior);
        for (unsigned i = 0; i < tail.tail_count; ++i) {
            unsigned at = prior.tail_read + i;
            double gain = fmax(0, steps - i) / prior.length;
            double earlier_gain = prepared_release ? promoted_release_outgoing_gain(&prior, at, t->saved_loop_report_phase) : 1;
            samples->left[i] = samples->left[i] * gain + (at < prior.tail_count ? overlap->left[at] * earlier_gain : 0);
            samples->right[i] = samples->right[i] * gain + (at < prior.tail_count ? overlap->right[at] * earlier_gain : 0);
        }
        tail.weighted_tempo_tail = true;
        unsigned earlier_frames = prepared_release ? (unsigned)(prior.promoted_outgoing_gain * prior.length)
                                                   : prior.tempo_tail_frames;
        unsigned remaining_gain = earlier_frames > prior.tail_read ? earlier_frames - prior.tail_read : 0;
        tail.tempo_tail_frames = (unsigned)fmin(tail.tail_count, fmax(remaining_gain, steps));
        return tail;
    }
    // Carry the existing mix through the new fade with complementary gain.
    unsigned count = remaining < tail.tail_count ? remaining : tail.tail_count;
    for (unsigned i = 0; i < count; ++i) {
        double left = samples->left[i], right = samples->right[i];
        mix_hotcue(t, &prior, overlap, d, count - i, i, count, step, false, true, &left, &right);
        samples->left[i] = (float)left;
        samples->right[i] = (float)right;
    }
    return tail;
}

static bool take_saved_loop_cache_slot(tdj_engine *e, int index, deck *d, saved_loop_cache_slot *entry,
                                       uint64_t ticket, double cue, bool released, bool *retry);
static void request_saved_loop_file_pages(saved_loop_cache *slot, const deck *d, double cursor, double rate);

static bool saved_loop_tempo_release_matches_rate(deck *d, const saved_loop_cache *slot, double speed) {
    return slot->request.loop_end > 0 && slot->request.loop_start == d->loop_start &&
        slot->request.loop_end == d->loop_end && !d->touch_active && !d->recovery_armed &&
        saved_loop_cache_matches_rate(d, slot, speed);
}

static bool saved_loop_tempo_release_matches(tdj_engine *e, deck *d, const saved_loop_cache *slot) {
    double end = d->position + prepared_hotcue_fade_length(e->rate) * 44100 / e->rate *
                 slot->source_frames_per_cache_frame;
    return !slot->waiting_for_tempo && saved_loop_tempo_release_matches_rate(d, slot, source_rate(e, d)) &&
        ((end < d->asset->frames && saved_loop_cache_covers_tail(slot, d->position, end, e->rate)) ||
         saved_loop_cache_covers_postroll(e, d, slot, d->position));
}

static saved_loop_cache *claim_saved_loop_postroll(tdj_engine *e, int index, deck *d, double position, double speed) {
    const unsigned loop_slots[] = {0, TDJ_SAVED_LOOP_ALTERNATE_SLOT};
    saved_loop_cache *active = e->active_saved_loop_cache[index];
    if (active && saved_loop_tempo_release_matches_rate(d, active, speed) &&
        saved_loop_cache_covers_postroll(e, d, active, position))
        return active;
    for (unsigned i = 0; i < sizeof(loop_slots) / sizeof(*loop_slots); ++i) {
        saved_loop_cache_slot *entry = &e->saved_loop_caches[index][loop_slots[i]];
        uint64_t ticket = atomic_load_explicit(&entry->ticket, memory_order_acquire);
        saved_loop_cache *slot = claim_ready_loop_cache(entry, ticket, e->frame);
        if (!slot)
            continue;
        if (saved_loop_tempo_release_matches_rate(d, slot, speed) &&
            saved_loop_cache_covers_postroll(e, d, slot, position))
            return slot;
        return_saved_loop_cache(slot);
    }
    return NULL;
}

static bool select_saved_loop_tempo_cache(tdj_engine *e, int index, deck *d, saved_loop_cache *outgoing,
                                         bool released) {
    if (outgoing && (released ? saved_loop_tempo_release_matches(e, d, outgoing)
                             : outgoing->request.speed == source_rate(e, d))) {
        outgoing->waiting_for_tempo = false;
        outgoing->released = released;
        return true;
    }
    const unsigned loop_slots[] = {0, TDJ_SAVED_LOOP_ALTERNATE_SLOT};
    for (unsigned i = 0; i < sizeof(loop_slots) / sizeof(*loop_slots); ++i) {
        saved_loop_cache_slot *entry = &e->saved_loop_caches[index][loop_slots[i]];
        uint64_t ticket = atomic_load_explicit(&entry->ticket, memory_order_acquire);
        if (take_saved_loop_cache_slot(e, index, d, entry, ticket, d->loop_start, released, NULL)) {
            if (outgoing)
                return_saved_loop_cache(outgoing);
            return true;
        }
    }
    if (outgoing && !released)
        outgoing->waiting_for_tempo = true;
    return false;
}

static double saved_loop_tempo_phase(const tdj_engine *e, uint64_t deadline, unsigned length, bool adjacent) {
    // Keep the reference start tied to the command when hardware rounding moves the fade one frame.
    uint64_t request_frame = deadline - saved_loop_tempo_lead(e->rate);
    uint64_t fade_frame = deadline - (length - 1);
    double reference = (double)request_frame * 44100 / e->rate;
    double request = adjacent ? adjacent_reference_frame(reference) : round(reference);
    double late = round((double)(e->frame - fade_frame) * 44100 / e->rate);
    return request + SAVED_LOOP_TEMPO_LEAD - PREPARED_HOTCUE_FADE_LEAD +
           late - (double)e->frame * 44100 / e->rate;
}

static void begin_saved_loop_tempo_change(tdj_engine *e, int index, unsigned length, unsigned segment_remaining,
                                         unsigned segment_age) {
    deck *d = &e->decks[index];
    dry_transition *t = &e->transitions[index];
    saved_loop_tempo_change *change = &d->tempo_change;
    if (t->prepared_end.active && t->prepared_end.stop_frame) {
        clear_saved_loop_tempo_changes(d);
        return;
    }
    bool overlapping = t->hotcue.length && (t->hotcue.tempo_fade ||
                                           (change->follows_exit && t->hotcue.promoted_release));
    bool following_overlap = d->queued_tempo_changes.count && d->queued_tempo_changes.changes[0].overlaps_fade;
    if (change->follows_exit && t->hotcue.length && !overlapping)
        return;
    if (overlapping && !change->overlaps_fade)
        return;
    if (change->starts_past_loop) {
        // TDJ1 resets the cursor here and reads from Loop In in the next segment.
        if (!change->resume_at_loop_in) {
            change->resume_at_loop_in = e->frame + segment_remaining;
            return;
        }
        if (e->frame < change->resume_at_loop_in)
            return;
        length = e->frame < change->deadline ? (unsigned)(change->deadline - e->frame + 1) : 2;
    }
    double entry = saved_loop_tempo_fade_entry(d, change);
    saved_loop_cache *postroll = NULL;
    if (change->needs_postroll) {
        if (t->prepared_end.active)
            postroll = claim_saved_loop_postroll(e, index, d, entry, change->incoming_speed);
        if (!postroll) {
            clear_saved_loop_tempo_changes(d);
            return;
        }
    }
    bool postroll_overlap = postroll && overlapping && d->promoted_exit == PROMOTED_EXIT_MIXING;
    bool released = change->follows_exit;
    bool held = change->keeps_loop;
    bool reference_held = held && held_saved_loop_uses_reference_clock(e->rate) && !change->starts_past_loop;
    unsigned prepared_frames = released || (reference_held && following_overlap) ? length : 0;
    hotcue_transition tail = overlapping ? overlapping_saved_loop_tempo_tail(e, index, postroll_overlap, segment_age)
                                         : playing_voice_tail_at_gain(e, index, prepared_frames, 0);
    tail.length = length;
    tail.continuous = true;
    tail.tempo_fade = true;
    tail.unlooped_outgoing = released;
    tail.retire_eof_tail = postroll_overlap;
    tail.stop_step = change->outgoing_speed * d->asset->rate / e->rate;
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    bool prepared_outgoing = slot && (held ? saved_loop_cache_matches(e, d, slot)
                                          : released && slot->released);
    d->position = entry;
    d->prepared_end_speed = 0;
    double preview_phase = 0;
    if (reference_held) {
        // Recover the reference deadline before its output-frame rounding.
        double reference_deadline = held_loop_reference_deadline(*change, e->rate);
        preview_phase = reference_deadline - PREPARED_HOTCUE_FADE_LEAD - (double)e->frame * 44100 / e->rate;
    }
    t->saved_loop_preview_phase = 0;
    t->parked_loop_reference_reads = false;
    if (released && e->rate != 44100)
        t->saved_loop_report_phase = saved_loop_tempo_phase(e, change->deadline, length, false);
    consume_saved_loop_tempo_changes(d, 1, change->incoming_speed);
    bool prepared_incoming;
    if (postroll) {
        postroll->released = true;
        postroll->waiting_for_tempo = false;
        e->active_saved_loop_cache[index] = postroll;
        if (slot && slot != postroll)
            return_saved_loop_cache(slot);
        prepared_incoming = true;
    } else {
        prepared_incoming = (held || released) && select_saved_loop_tempo_cache(e, index, d, slot, released);
    }
    if (held && prepared_incoming)
        t->saved_loop_preview_phase = preview_phase;
    if (released && prepared_incoming) {
        saved_loop_cache *incoming = e->active_saved_loop_cache[index];
        t->prepared_end = (prepared_loop_end){0};
        if (saved_loop_cache_covers_postroll(e, d, incoming, d->position))
            start_prepared_loop_end(d, t, incoming, d->position);
        uint64_t release = d->promoted_exit_frame;
        if (e->rate < 44100 && release && !t->hotcue.tempo_fade && synced_fixed_grid(d) &&
            fabs(t->saved_loop_report_phase) > 22050 / e->rate &&
            round(t->saved_loop_exit_reference * e->rate / 44100) == (double)release) {
            // Keep the first replacement on the original Sync reference when command rounding crosses a sample.
            double scale = 44100 / e->rate;
            double reference = round(t->saved_loop_exit_reference) + round(((double)e->frame - release) * scale);
            if (round(reference / scale) == (double)e->frame)
                t->saved_loop_report_phase = reference - (double)e->frame * scale;
        }
    }
    if (reference_held && !overlapping && !following_overlap && prepared_outgoing && prepared_incoming &&
        tail.tail_count >= length - 1)
        tail.reference_fade_step = 44100 / e->rate;
    if (!overlapping && prepared_outgoing && prepared_incoming && tail.tail_count == length) {
        hotcue_keylock_tail *pcm = &e->hotcue_tails[index];
        for (unsigned i = 0; i < length; ++i) {
            double gain = tail.reference_fade_step
                ? held_tempo_reference_outgoing_gain(i * tail.reference_fade_step - preview_phase)
                : (double)(length - i - 1) / length;
            pcm->left[i] *= gain;
            pcm->right[i] *= gain;
        }
        tail.weighted_tempo_tail = true;
        tail.tempo_tail_frames = length - 1;
    }
    // A held loop keeps its admitted cache during a temporary rate without prepared audio.
    if (prepared_incoming || (held && e->active_saved_loop_cache[index]))
        reset_deck_keylock_voice(e, index);
    else
        reset_deck_keylock(e, index);
    t->hotcue = tail;
    t->pending = false;
    t->remaining = 0;
}

static void take_saved_loop_cache(tdj_engine *e, int index, deck *d, uint64_t ticket, uint64_t alternate, double cue);

static void begin_promoted_loop_exit(tdj_engine *e, int index, uint64_t deadline, unsigned length, double prepared_step) {
    deck *d = &e->decks[index];
    dry_transition *transition = &e->transitions[index];
    bool waiting_for_file = prepared_hotcue_waits_for_file(transition, d->position, e->frame);
    hotcue_transition tail = playing_voice_tail_at_gain(e, index, length, 0);
    transition->late_loop_cache_blend = 0;
    unsigned preview_age = length - transition->preview_fade;
    tail.length = length;
    tail.promoted_release = true;
    if (transition->prepared_varispeed)
        tail.promoted_outgoing_step = prepared_step;
    bool has_tempo_change = d->tempo_change.deadline && !d->tempo_change.follows_exit;
    if (has_tempo_change) {
        tail.stop_step = d->asset->rate / e->rate * d->tempo_change.outgoing_speed;
        d->tempo_change.outgoing_speed = 0;
        if (d->tempo_change.keeps_loop)
            clear_saved_loop_tempo_changes(d);
    }
    bool replaces_exit = tempo_replaces_loop_exit(d);
    transition->prepared_varispeed = false;
    tail.promoted_outgoing_gain = (double)(preview_age < length ? preview_age : length - 1) / length;
    if (!tail.read_outgoing && !tail.tail_count && tail.promoted_outgoing_gain > 0) {
        tail.outgoing_l /= tail.promoted_outgoing_gain;
        tail.outgoing_r /= tail.promoted_outgoing_gain;
    }
    tail.cue = replaces_exit ? d->tempo_change.cue : d->pending_loop_position;
    double entry = promoted_loop_exit_entry(d, e->bpm);
    if (waiting_for_file && !d->map.count)
        entry = prepared_hotcue_preroll(tail.cue, d->asset->rate, source_rate(e, d), d->keylock);
    saved_loop_cache *slot = e->active_saved_loop_cache[index];
    bool admitted_at_lift = false;
    if (!slot && !has_tempo_change && !replaces_exit && (tail.tail_count == length || waiting_for_file) &&
        (transition->recall_loop_cache_ticket || transition->recall_loop_alternate_ticket)) {
        // Capture the live preview tail before using the newly prepared release.
        take_saved_loop_cache(e, index, d, transition->recall_loop_cache_ticket,
                              transition->recall_loop_alternate_ticket, d->loop_start);
        slot = e->active_saved_loop_cache[index];
        admitted_at_lift = slot != NULL;
    }
    transition->retry_queued_loop_cache = false;
    if (!has_tempo_change && slot && (tail.tail_count == length || waiting_for_file)) {
        double prepared_entry = prepared_hotcue_preroll(tail.cue, d->asset->rate, slot->request.speed, true);
        bool through_end = saved_loop_cache_covers_end(e, d, slot, prepared_entry);
        if (through_end || saved_loop_cache_covers_release(e, d, slot, prepared_entry, length)) {
            if (waiting_for_file) {
                // Retire the silent preview without reading its first segment.
                tail.tail_count = 0;
                tail.outgoing_l = tail.outgoing_r = 0;
            }
            slot->released = true;
            tail.prepared_release = true;
            entry = prepared_entry;
            if (through_end)
                start_prepared_loop_end(d, transition, slot, entry);
        }
    }
    if (entry < 0) {
        tail.promoted_signed_entry = tail.incoming_silent = true;
        tail.incoming_preroll = entry;
    }
    d->position = fmin(d->asset->frames, fmax(0, entry));
    tail.hold_cue = !replaces_exit && d->position < tail.cue && tail.cue < d->asset->frames;
    d->promoted_exit = PROMOTED_EXIT_MIXING;
    d->promoted_exit_frame = deadline;
    if (e->rate != 44100 && replaces_exit) {
        transition->saved_loop_report_phase = saved_loop_tempo_phase(e, deadline, length, d->tempo_change.adjacent_reference);
    } else if (e->rate != 44100) {
        double now = (double)e->frame * 44100 / e->rate;
        transition->saved_loop_report_phase = round(now) - now;
        bool synced = synced_fixed_grid(d);
        if ((synced || (tail.prepared_release && d->keylock && !d->map.count)) && deadline >= length - 1) {
            double reference = synced && !d->tempo_change.prior_release_deadline
                ? promoted_exit_reference_frame(e, index) : (double)deadline * 44100 / e->rate;
            if (e->rate < 44100 && (!synced || d->tempo_change.prior_release_deadline) &&
                round(transition->saved_loop_exit_reference * e->rate / 44100) == (double)deadline)
                reference = transition->saved_loop_exit_reference;
            if (round(reference * e->rate / 44100) == (double)deadline) {
                uint64_t fade_frame = deadline - (length - 1);
                // Anchor a late start to its absolute reference frame.
                double start = e->frame > fade_frame ? round(now) : round(reference) - PREPARED_HOTCUE_FADE_LEAD;
                transition->saved_loop_report_phase = start - now;
                if (tail.prepared_release && !tail.promoted_signed_entry && !has_tempo_change)
                    tail.reference_fade_step = 44100 / e->rate;
            }
        }
    }
    double retiring_reference_end = transition->preview_retire_end_reference;
    transition->preview_fade = 0;
    transition->preview_started = false;
    transition->saved_loop_preview_phase = 0;
    transition->preview_retiring = false;
    transition->preview_retire_end_reference = 0;
    transition->preview_silent_until = 0;
    transition->pending = false;
    transition->remaining = 0;
    if (replaces_exit) {
        consume_saved_loop_tempo_changes(d, 1, d->tempo_change.incoming_speed);
        tail.prepared_release = entry >= 0 && select_saved_loop_tempo_cache(e, index, d, slot, true);
        if (tail.prepared_release) {
            saved_loop_cache *incoming = e->active_saved_loop_cache[index];
            bool through_end = saved_loop_cache_covers_postroll(e, d, incoming, entry);
            if (through_end)
                start_prepared_loop_end(d, transition, incoming, entry);
            if (e->rate != 44100 && (through_end || (tail.tail_count && retiring_reference_end)))
                tail.reference_fade_step = 44100 / e->rate;
            reset_deck_keylock_voice(e, index);
        }
    }
    if (tail.reference_fade_step && tail.tail_count && retiring_reference_end) {
        double reference_start = (double)e->frame * tail.reference_fade_step + transition->saved_loop_report_phase;
        double steps = retiring_reference_end - reference_start;
        tail.promoted_outgoing_gain = fmax(0, fmin(PREPARED_HOTCUE_FADE_LEAD, steps)) / (PREPARED_HOTCUE_FADE_LEAD + 1);
        tail.reference_outgoing_gain = true;
    }
    transition->hotcue = tail;
    if (!tail.prepared_release && !has_tempo_change && !replaces_exit && d->keylock &&
        (transition->recall_loop_cache_ticket || transition->recall_loop_alternate_ticket))
        transition->late_flux_cache_speed = source_rate(e, d);
    else
        clear_loop_recall_cache(transition);
    if (!tail.prepared_release)
        reset_deck_keylock(e, index);
    else if (admitted_at_lift)
        reset_deck_keylock_voice(e, index);
}

static void retry_late_flux_cache(tdj_engine *e, int index) {
    dry_transition *t = &e->transitions[index];
    deck *d = &e->decks[index];
    double speed = t->late_flux_cache_speed;
    if (!t->hotcue.promoted_release || !playing_saved_loop_exit(d) || e->active_saved_loop_cache[index] ||
        !d->keylock || d->scratch_resume_at || d->recovery_armed || d->stream_starved ||
        d->tempo_change.deadline || source_rate(e, d) != speed) {
        clear_loop_recall_cache(t);
        return;
    }

    const unsigned slots[] = {0, TDJ_SAVED_LOOP_ALTERNATE_SLOT};
    const unsigned blend = transport_edge_frames(e);
    double last = d->position + blend * d->asset->rate * speed / e->rate;
    bool pending = false;
    for (unsigned i = 0; i < sizeof(slots) / sizeof(*slots); ++i) {
        saved_loop_cache_slot *entry = &e->saved_loop_caches[index][slots[i]];
        uint64_t ticket = atomic_load_explicit(&entry->ticket, memory_order_acquire);
        if (!ticket || (ticket != t->recall_loop_cache_ticket && ticket != t->recall_loop_alternate_ticket))
            continue;
        saved_loop_cache *slot = claim_ready_loop_cache(entry, ticket, e->frame);
        if (!slot) {
            pending = true;
            continue;
        }
        if (last < d->asset->frames && saved_loop_tempo_release_matches_rate(d, slot, speed) &&
            saved_loop_cache_covers_tail(slot, d->position, last, e->rate)) {
            // Keep the in-flight release fade and blend its running voice at the current position.
            slot->waiting_for_tempo = false;
            slot->released = true;
            e->active_saved_loop_cache[index] = slot;
            t->late_loop_cache_blend = blend;
            pending = false;
            break;
        }
        return_saved_loop_cache(slot);
    }
    if (!pending)
        clear_loop_recall_cache(t);
}

static bool tapers_unity_saved_loop_end(tdj_engine *e, deck *d, const hotcue_transition *fade) {
    return fade->promoted_release && d->asset && d->keylock && !d->map.count && !d->groove.mode &&
        !d->touch_active && !d->braking && !d->scratch_resume_at && !d->recovery_armed &&
        d->performance_rate == 1 && (d->promoted_exit == PROMOTED_EXIT_MIXING ||
                                     (!d->loop_enabled && !d->jump_pending)) && source_rate(e, d) == 1;
}

static double scratch_grid_ticks(double reference_frame, double anchor_time, double time_per_tick) {
    const double time_per_frame = 10000000.0 / 44100;
    double frame_time = trunc(reference_frame * time_per_frame + 0.5);
    return trunc((frame_time - anchor_time) / time_per_tick + 0.5);
}

static double scratch_grid_frame(double ticks, double anchor_time, double time_per_tick) {
    const double time_per_frame = 10000000.0 / 44100;
    double cue_time = anchor_time + trunc(ticks * time_per_tick);
    return trunc(cue_time / time_per_frame + 0.5);
}

static double scratch_grid_cue(double reference_frame, double sample_rate, double bpm, double anchor) {
    double anchor_time = round(anchor * 10000000 / sample_rate);
    double time_per_tick = 600000000 / (bpm * 4096);
    double ticks = scratch_grid_ticks(reference_frame, anchor_time, time_per_tick);
    return scratch_grid_frame(ticks, anchor_time, time_per_tick);
}

double tdj_controller_scratch_press_frame(double position, double sample_rate, double bpm, double anchor) {
    double cue = scratch_grid_cue(position * 44100 / sample_rate, sample_rate, bpm > 0 ? bpm : 120, bpm > 0 ? anchor : 0);
    return (cue - 255) * sample_rate / 44100;
}

double tdj_controller_scratch_resume_frame(double position, double sample_rate, double speed, bool keylock) {
    return position + (512 - 255 / (keylock ? 1 : speed)) * sample_rate / 44100;
}

static double scratch_resume_cache_entry(double cue, double sample_rate, double speed, bool keylock) {
    float playback_rate = (float)speed;
    double cache_cue = keylock ? truncf((float)cue / playback_rate) : cue;
    double entry = cache_cue - truncf(255 / playback_rate);
    return entry * (keylock ? playback_rate : 1) * sample_rate / 44100;
}

static double unsynced_scratch_resume_cue(double position, double sample_rate, double bpm, double anchor) {
    double projected = trunc(position * 44100 / sample_rate + 512 + 0.5);
    return scratch_grid_cue(projected, sample_rate, bpm, anchor);
}

double tdj_controller_unsynced_scratch_resume_frame(double position, double sample_rate, double bpm,
                                                   double anchor, double speed, bool keylock) {
    return scratch_resume_cache_entry(unsynced_scratch_resume_cue(position, sample_rate, bpm, anchor),
                                      sample_rate, speed, keylock);
}

double tdj_controller_unsynced_scratch_resume_delay(double beat, double bpm, double output_rate) {
    if (bpm <= 0)
        return round(256 * output_rate / 44100);
    double frames_per_tick = 44100 * 60 / (bpm * 4096);
    double ticks = beat * 4096;
    double delta = (round(ticks) - ticks + floor(512 / frames_per_tick)) * frames_per_tick;
    double tolerance = 8 * DBL_EPSILON * fmax(512, fabs(ticks * frames_per_tick));
    return round((floor(delta + tolerance) - 255) * output_rate / 44100);
}

static double scratch_resume_half_beat(double ticks) {
    return floor(ticks / 2048 + 0.5) * 0.5;
}

static double synced_scratch_resume_cue(double position, double sample_rate, double bpm, double anchor) {
    double ticks_per_frame = 10000000 / sample_rate;
    double anchor_time = round(anchor * ticks_per_frame);
    double projected_time = trunc(position * ticks_per_frame + 512 * (10000000.0 / 44100) + 0.5);
    double ticks = trunc((projected_time - anchor_time) * bpm * 4096 / 600000000 + 0.5);
    double cue_time = anchor_time + trunc(scratch_resume_half_beat(ticks) * 600000000 / bpm);
    return trunc(cue_time * (44100.0 / 10000000) + 0.5);
}

double tdj_controller_synced_scratch_resume_frame(double position, double sample_rate, double bpm,
                                                 double anchor, double speed, bool keylock) {
    return scratch_resume_cache_entry(synced_scratch_resume_cue(position, sample_rate, bpm, anchor),
                                      sample_rate, speed, keylock);
}

double tdj_controller_loop_scratch_resume_frame(double position, double sample_rate, double bpm, double anchor,
                                                double speed, bool keylock, bool synced, double start, double end) {
    double cue = synced ? synced_scratch_resume_cue(position, sample_rate, bpm, anchor)
                        : unsynced_scratch_resume_cue(position, sample_rate, bpm, anchor);
    double loop_start = round(start * 44100 / sample_rate);
    double loop_end = round(end * 44100 / sample_rate);
    if (cue < loop_start || cue >= loop_end)
        cue = loop_start;
    return scratch_resume_cache_entry(cue, sample_rate, speed, keylock);
}

double tdj_controller_synced_scratch_resume_delay(double beat, double bpm, double output_rate) {
    double frames_per_beat = 44100 * 60 / bpm;
    double delta = (scratch_resume_half_beat(round(beat * 4096)) - beat) * frames_per_beat;
    double tolerance = 8 * DBL_EPSILON * fmax(1, fabs(beat * frames_per_beat));
    return round((floor(delta + tolerance) - 255) * output_rate / 44100);
}

static bool scheduled_scratch_release(double value) {
    return value == TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME || value == TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME;
}

double tdj_grid_edit_loop_frame(double frame, double start, double end) {
    // Keep beat-to-frame roundoff from turning a loop edge into a lead-in.
    double tolerance = 8 * DBL_EPSILON * fmax(1, end);
    if (frame >= end - tolerance || fabs(frame - start) <= tolerance)
        return start;
    return fmax(0, frame);
}

double tdj_flux_exit_beat(double continuing, double clock) {
    double difference = fmod(clock, 0.5) - fmod(continuing, 0.5);
    if (difference >= 0.25)
        difference -= 0.5;
    else if (difference <= -0.25)
        difference += 0.5;
    return fabs(difference) < 0.0125 ? continuing + difference : continuing;
}

static scratch_flux_clock scratch_flux_master_clock(const tdj_engine *e) {
    return (scratch_flux_clock){.frame = (double)e->epoch_frame * 44100 / e->rate,
        .beat = e->epoch_ticks / (60 * e->rate), .bpm = e->bpm};
}

static double scratch_flux_elapsed_ticks(double elapsed, float tempo) {
    // TDJ1 rounds the elapsed grid interval before it applies the tempo.
    float beat_time = (float)elapsed / (44100.0f / 4096) * tempo;
    return trunc(beat_time / 60.0);
}

static void rebase_reference_clock(scratch_flux_clock *clock, double frame, double bpm) {
    // Rebase at the last whole grid tick from the old tempo segment.
    double ticks = scratch_flux_elapsed_ticks(frame - clock->frame, (float)clock->bpm);
    clock->bpm = (float)bpm;
    clock->frame = frame - trunc(ticks / 4096 * 60 / clock->bpm * 44100);
}

static void rebase_scratch_flux_clocks(tdj_engine *e, double bpm, bool replace_phase) {
    double frame = round((double)e->frame * 44100 / e->rate);
    for (int i = 0; i < e->deck_count; ++i) {
        deck *d = &e->decks[i];
        scratch_motion *motion = &e->transitions[i].motion;
        if (!uses_scratch_filter(d) || motion->flux_tempo <= 0)
            continue;
        if (replace_phase || (float)bpm == 0) {
            motion->flux_clock = scratch_flux_master_clock(e);
            motion->flux_clock.bpm = bpm;
            motion->flux_clock_rebased = false;
        } else {
            rebase_reference_clock(&motion->flux_clock, frame, bpm);
            motion->flux_clock_rebased = true;
        }
    }
}

static bool fixed_scratch_loop(const deck *d) {
    return d->loop_enabled && !d->loop_rolling && d->bpm > 0 && !d->map.count && !d->groove.mode;
}

static void anchor_scratch_flux(tdj_engine *e, deck *d, scratch_motion *motion) {
    if (!d->flux_enabled || !fixed_scratch_loop(d) || e->bpm <= 0)
        return;

    double rate = d->asset->rate;
    double anchor_time = round(d->anchor * 10000000 / rate);
    double time_per_tick = 600000000 / (d->bpm * 4096);
    motion->flux_press_ticks = scratch_grid_ticks(d->position * 44100 / rate, anchor_time, time_per_tick);
    motion->flux_clock = scratch_flux_master_clock(e);
    motion->flux_press_clock = scratch_flux_clock_frame(motion->flux_clock, round(beat_now(e) * 4096));
    motion->flux_tempo = d->synced ? (float)e->bpm : (float)d->bpm * (float)d->free_rate;
}

static double scratch_flux_resume(tdj_engine *e, deck *d, const scratch_motion *motion, double beat,
                                  uint64_t *deadline) {
    if (!d->flux_enabled || !fixed_scratch_loop(d) || motion->flux_tempo <= 0 || e->bpm <= 0)
        return NAN;

    scratch_flux_clock clock = scratch_flux_master_clock(e);
    if (motion->flux_clock_rebased) {
        clock = motion->flux_clock;
        double frame = (double)e->frame * 44100 / e->rate;
        beat = clock.beat + (frame - clock.frame) * clock.bpm / (44100 * 60);
    }
    double clock_tick = round(beat * 4096);
    double clock_frame = scratch_flux_clock_frame(clock, clock_tick);
    double output_frame = round((clock_frame - 255) * e->rate / 44100);
    if (!isfinite(output_frame) || output_frame >= 0x1p64)
        return NAN;
    double ticks = motion->flux_press_ticks + scratch_flux_elapsed_ticks(clock_frame - motion->flux_press_clock,
                                                                         motion->flux_tempo);
    if (d->synced)
        ticks = round(4096 * tdj_flux_exit_beat(ticks / 4096, clock_tick / 4096));

    double rate = d->asset->rate;
    double anchor_time = round(d->anchor * 10000000 / rate);
    double time_per_tick = 600000000 / (d->bpm * 4096);
    double start = scratch_grid_ticks(d->loop_start * 44100 / rate, anchor_time, time_per_tick);
    double end = scratch_grid_ticks(d->loop_end * 44100 / rate, anchor_time, time_per_tick);
    if (end <= start)
        return NAN;
    if (ticks > end) {
        // Keep Loop Out when the continuation lands on a full forward cycle.
        double remainder = fmod(ticks - end, end - start);
        ticks = remainder == 0 ? end : start + remainder;
    } else if (ticks < start) {
        ticks = tdj_loop_wrap_position(ticks, start, end);
    }

    *deadline = (uint64_t)fmax(0, output_frame);
    double cue = scratch_grid_frame(ticks, anchor_time, time_per_tick);
    return scratch_resume_cache_entry(cue, rate, source_rate(e, d), d->keylock);
}

static bool align_grid_edit(tdj_engine *e, int index, deck *previous, deck *edited, bool phase_edit) {
    if (previous->state != TDJ_PLAYING || !previous->synced || previous->touch_active ||
        previous->braking || previous->performance_rate != 1 ||
        (previous->bpm == edited->bpm && previous->anchor == edited->anchor && previous->downbeat == edited->downbeat))
        return false;

    bool phase_only = phase_edit && edited->bpm == previous->bpm;
    // A numbered beat moves beat one forward within the old bar.
    double bar_advance = phase_only && edited->anchor == previous->anchor && edited->downbeat < previous->downbeat ? 4 : 0;
    if (previous->loop_enabled && !previous->loop_rolling && previous->flux_enabled) {
        double beat = deck_beat(previous, previous->continuing) - previous->downbeat + bar_advance;
        double frame = deck_frame(edited, beat + edited->downbeat);
        if (isfinite(frame))
            edited->continuing = frame;
    }
    double reference = previous->loop_enabled ? tdj_loop_display_position(previous->position, previous->loop_start,
                                                                          previous->loop_end) : previous->position;
    double projected = deck_beat(edited, reference) - edited->downbeat;
    if (phase_only) {
        bool solo = true;
        bool queued = false;
        for (int i = 0; i < e->deck_count; ++i) {
            if (i == index)
                continue;
            const deck *peer = &e->decks[i];
            queued |= peer->state == TDJ_QUEUED;
            if (peer->state == TDJ_PLAYING && peer->synced && peer->bpm > 0) {
                solo = false;
                break;
            }
        }
        if (solo && !previous->loop_enabled && !queued)
            return true;
        if (solo)
            projected = deck_beat(previous, reference) - previous->downbeat + bar_advance;
    }
    double low = edited->loop_enabled ? fmax(0, edited->loop_start) : 0;
    double high = edited->loop_enabled ? fmin(edited->asset->frames, edited->loop_end) : edited->asset->frames;
    double beat = tdj_grid_edit_beat_plan(projected, beat_now(e), deck_beat(edited, low) - edited->downbeat,
                                         deck_beat(edited, high) - edited->downbeat, edited->loop_enabled);
    if (isfinite(beat)) {
        double position = deck_frame(edited, beat + edited->downbeat);
        if (edited->loop_enabled && isfinite(position))
            edited->position = tdj_grid_edit_loop_frame(position, low, high);
        else if (position >= low && position < high)
            edited->position = position;
    }
    return false;
}

static bool deck_audible_in_mix(const mixer *mix, int index, crossfader_attenuation crossfader) {
    const mixer_deck *channel = &mix->decks[index];
    return channel->volume.value * channel->gain.current *
        mixer_crossfader_gain_at(channel->crossfader_assignment.value, crossfader) > 0.005;
}

static bool has_audible_reference(tdj_engine *e, int index, bool require_sync) {
    crossfader_attenuation crossfader = mixer_current_crossfader_response(&e->mix);
    for (int i = 0; i < e->deck_count; ++i) {
        const deck *peer = &e->decks[i];
        if (i != index && peer->state == TDJ_PLAYING && (!peer->touch_active || peer->touch_was_playing) &&
            (!require_sync || peer->synced) && deck_audible_in_mix(&e->mix, i, crossfader))
            return true;
    }
    return false;
}

tdj_loop_beat_bounds tdj_slicing_hotcue_loop_plan(double cue, double end) {
    const double ticks_per_beat = 4096;
    double span = fmin(32 * ticks_per_beat, fmax(128, round((end - cue) * ticks_per_beat)));
    double center = round((cue + end) * 0.5 * ticks_per_beat);
    double step = fmin(span, ticks_per_beat);
    double start = floor((center - floor(span / 2)) / step + 0.5) * step;
    return (tdj_loop_beat_bounds){start / ticks_per_beat, (start + span) / ticks_per_beat};
}

bool tdj_slicing_hotcue_uses_local_clock(double span_beats) {
    double ticks = round(span_beats * 4096);
    return ticks >= 2007 && ticks <= 65945;
}

static void slicing_hotcue_loop_bounds(deck *d, double cue, double end_cue, double *loop_in, double *loop_out) {
    *loop_in = cue;
    *loop_out = end_cue;
    if (d->bpm > 0) {
        tdj_loop_beat_bounds plan = tdj_slicing_hotcue_loop_plan(deck_beat(d, cue), deck_beat(d, end_cue));
        double start = deck_frame(d, plan.start_beat);
        double end = deck_frame(d, plan.end_beat);
        if (isfinite(start) && isfinite(end) && start >= 0 && end <= d->asset->frames && end - start >= 1) {
            *loop_in = start;
            *loop_out = end;
        }
    }
}

static void install_slicing_hotcue_loop(deck *d, double cue, double end_cue) {
    d->loop_enabled = true;
    slicing_hotcue_loop_bounds(d, cue, end_cue, &d->loop_start, &d->loop_end);
}

static bool slicing_hotcue_tracks_phase(deck *d) {
    return d->loop_enabled && d->bpm > 0 && !d->map.count &&
           tdj_slicing_hotcue_uses_local_clock(deck_beat(d, d->loop_end) - deck_beat(d, d->loop_start));
}

static int install_preview(tdj_engine *e, const tdj_command *c, deck *d, deck *proposed, double clock) {
    double bpm = (!e->running && !e->master_chosen && d->bpm > 0) ? d->bpm : e->bpm;
    if (proposed->keylock && !supported_deck_keylock(proposed, bpm))
        return TDJ_KEYLOCK_RANGE;
    int status = stream_validate(e, c->deck, proposed, bpm, c->preparation_ticket, c->generation);
    if (status != TDJ_OK)
        return status;
    if (!e->running) {
        if (!e->master_chosen && d->bpm > 0) {
            e->bpm = bpm;
            e->master_chosen = true;
        }
        anchor_clock(e, clock);
        e->running = true;
    }
    *d = *proposed;
    reset_deck_keylock(e, c->deck);
    transition_request(e, c->deck, 0);
    return TDJ_OK;
}

static bool take_saved_loop_cache_slot(tdj_engine *e, int index, deck *d,
                                       saved_loop_cache_slot *entry, uint64_t ticket, double cue, bool released,
                                       bool *retry) {
    saved_loop_cache *slot = claim_ready_loop_cache(entry, ticket, e->frame);
    if (!slot) {
        if (retry)
            *retry = ticket == atomic_load_explicit(&entry->ticket, memory_order_acquire);
        return false;
    }
    double first = floor(fmax(0, d->position) / slot->source_frames_per_cache_frame);
    double last = ceil(d->loop_end / slot->source_frames_per_cache_frame) + 1;
    slot->released = false;
    slot->waiting_for_tempo = false;
    double cue_error = fabs(cue - slot->request.loop_start);
    bool matches;
    if (released)
        matches = saved_loop_tempo_release_matches(e, d, slot);
    else if (slot->request.loop_end == 0)
        matches = (d->ordinary_freeze ? cue_error < 1e-6 : cue_error == 0) &&
            unlooped_preview_cache_matches(e, d, slot) &&
            saved_loop_cache_covers_tail(slot, d->position, d->position, e->rate);
    else {
        double end = slot->request.first_frame + slot->frames;
        double first_needed = fmin(first, floor(d->loop_start / slot->source_frames_per_cache_frame));
        double opening = fmax(first, ceil(d->loop_start / slot->source_frames_per_cache_frame));
        bool covered = slot->request.loop_prefix
            ? opening + TDJ_KEYLOCK_CACHE_POSTROLL + 1 <= end && end + SAVED_LOOP_CACHE_RETURN_FRAMES <= last
            : last < end;
        matches = saved_loop_cache_matches(e, d, slot) && first_needed >= slot->request.first_frame && covered;
        if (matches && slot->file) {
            double offset = first - slot->request.first_frame;
            matches = saved_loop_file_covers(slot, offset, offset + SAVED_LOOP_CACHE_RETURN_FRAMES + 1);
            if (!matches && retry) {
                request_saved_loop_file_pages(slot, d, d->position, e->rate);
                *retry = true;
            }
        }
    }
    if (matches) {
        slot->released = released;
        e->transitions[index].parked_loop_reference_reads = false;
        e->active_saved_loop_cache[index] = slot;
        return true;
    }
    return_saved_loop_cache(slot);
    return false;
}

static void take_unlooped_preview_cache(tdj_engine *e, int index, deck *d, double cue, unsigned first, unsigned last) {
    saved_loop_cache_slot *slots = e->saved_loop_caches[index];
    for (unsigned i = first; i < last; ++i) {
        uint64_t ticket = atomic_load_explicit(&slots[i].ticket, memory_order_acquire);
        if (take_saved_loop_cache_slot(e, index, d, &slots[i], ticket, cue, false, NULL))
            return;
    }
}

static void take_saved_loop_cache(tdj_engine *e, int index, deck *d, uint64_t ticket, uint64_t alternate, double cue) {
    saved_loop_cache_slot *slots = e->saved_loop_caches[index];
    if (d->loop_enabled) {
        const unsigned loop_slots[] = {0, TDJ_SAVED_LOOP_ALTERNATE_SLOT};
        for (unsigned i = 0; i < sizeof(loop_slots) / sizeof(*loop_slots); ++i) {
            saved_loop_cache_slot *entry = &slots[loop_slots[i]];
            uint64_t expected = atomic_load_explicit(&entry->ticket, memory_order_acquire);
            if (expected && (expected == ticket || expected == alternate) &&
                take_saved_loop_cache_slot(e, index, d, entry, expected, cue, false, NULL))
                return;
        }
    } else if (!take_saved_loop_cache_slot(e, index, d, &slots[0], ticket, cue, false, NULL))
        take_unlooped_preview_cache(e, index, d, cue, 1, FREEZE_WAVEFORM_CACHE_FIRST);
}

static void take_parked_loop_play_cache(tdj_engine *e, int index, deck *d, bool starting) {
    dry_transition *transition = &e->transitions[index];
    if (d->state != TDJ_PLAYING || !d->keylock || !d->loop_enabled || d->touch_active || d->jump_pending ||
        d->position < d->loop_start || d->position >= d->loop_end || e->active_saved_loop_cache[index]) {
        clear_loop_recall_cache(transition);
        return;
    }
    const unsigned slots[] = {0, TDJ_SAVED_LOOP_ALTERNATE_SLOT};
    uint64_t *tickets[] = {&transition->recall_loop_cache_ticket, &transition->recall_loop_alternate_ticket};
    for (unsigned i = 0; i < sizeof(slots) / sizeof(*slots); ++i) {
        saved_loop_cache_slot *entry = &e->saved_loop_caches[index][slots[i]];
        uint64_t ticket = starting ? atomic_load_explicit(&entry->ticket, memory_order_acquire) : *tickets[i];
        bool retry = false;
        if (ticket && take_saved_loop_cache_slot(e, index, d, entry, ticket, d->loop_start, false, &retry)) {
            const saved_loop_cache *slot = e->active_saved_loop_cache[index];
            transition->parked_loop_reference_reads = e->rate > 44100 && (slot->loop_out || slot->request.loop_prefix);
            if (!starting) {
                transition->late_loop_cache_blend = transport_edge_frames(e);
            } else if (transition->last_l == 0 && transition->last_r == 0) {
                transition->pending = false;
                transition->preview_fade = prepared_hotcue_fade_length(e->rate);
            }
            clear_loop_recall_cache(transition);
            return;
        }
        *tickets[i] = retry ? ticket : 0;
    }
    transition->retry_parked_loop_cache =
        transition->recall_loop_cache_ticket || transition->recall_loop_alternate_ticket;
}

static void retry_held_loop_cache(tdj_engine *e, int index) {
    dry_transition *t = &e->transitions[index];
    deck *d = &e->decks[index];
    if (!t->playing || !t->saved_loop_audition || !d->touch_active || d->touch_was_playing ||
        !d->loop_enabled || d->jump_pending || d->tempo_change.deadline || e->active_saved_loop_cache[index])
        return;
    take_saved_loop_cache(e, index, d, t->recall_loop_cache_ticket, t->recall_loop_alternate_ticket, d->loop_start);
    if (!e->active_saved_loop_cache[index])
        return;
    t->late_loop_cache_blend = transport_edge_frames(e);
    clear_loop_recall_cache(t);
}

static int start_hotcue(tdj_engine *e, const tdj_command *c, deck *d, bool preview) {
    double clock = beat_now(e);
    const dry_transition *previous = &e->transitions[c->deck];
    bool waveform_lead_audible = d->state == TDJ_QUEUED && previous->hotcue.waveform_entry && previous->hotcue.age;
    bool replaces_freeze_voice = d->ordinary_freeze && d->touch_active && !d->touch_was_playing &&
        previous->playing && (waveform_lead_audible || (d->state == TDJ_PLAYING && e->frame > d->last_start));
    deck proposed = *d;
    if (c->value2 > 0)
        install_slicing_hotcue_loop(&proposed, c->value, c->value2);
    proposed.position = proposed.loop_enabled ? proposed.loop_start : c->value;
    proposed.target = clock;
    if (d->synced && d->bpm > 0 && c->value3 > 0 && has_audible_reference(e, c->deck, false)) {
        double downbeat = active_grid_downbeat(d);
        tdj_synced_play_entry entry = tdj_hotcue_preview_plan(deck_beat(d, c->value) - downbeat, clock, c->value3);
        double frame = deck_frame(d, entry.source_beat + downbeat);
        if (proposed.loop_enabled || (isfinite(frame) && frame >= 0 && frame < d->asset->frames)) {
            if (!proposed.loop_enabled)
                proposed.position = frame;
            proposed.target = entry.reference_beat;
        }
    }
    proposed.queued_origin = c->value;
    proposed.continuing = c->value;
    if (!preview && c->value2 > 0 && slicing_hotcue_tracks_phase(&proposed))
        proposed.continuing = proposed.position;
    proposed.touch_active = preview;
    proposed.stutter_contact = false;
    proposed.s2mk2_scratch = false;
    proposed.ordinary_freeze = false;
    proposed.touch_was_playing = false;
    proposed.slice_play_promoted = false;
    proposed.slice_play_preparing = false;
    proposed.touch_start = proposed.position;
    proposed.touch_end = 0;
    proposed.stutter.count = proposed.pending_stutter.count = 0;
    proposed.jump_pending = false;
    proposed.jump_loop = false;
    proposed.pending_touch_rate_valid = false;
    proposed.pending_touch_restore_loop = false;
    proposed.performance_rate = 1;
    proposed.state = proposed.target > clock ? TDJ_QUEUED : TDJ_PLAYING;
    if (proposed.state == TDJ_PLAYING)
        proposed.last_start = e->frame;
    bool prepared_loop = c->value2 == 0 && d->loop_enabled && !d->loop_rolling;
    if (prepared_loop) {
        double master = !e->running && !e->master_chosen && d->bpm > 0 ? d->bpm : e->bpm;
        double speed = proposed.map.count ? 1 : deck_source_rate(&proposed, master);
        proposed.position = proposed.map.count ? prepared_hotcue_entry(&proposed, proposed.loop_start, master)
            : prepared_hotcue_preroll(proposed.loop_start, proposed.asset->rate, speed, proposed.keylock);
    }
    hotcue_transition freeze_tail = {0};
    if (replaces_freeze_voice && preview && !proposed.loop_enabled && d->keylock &&
        (d->asset->rate == 44100 || unlooped_preview_cache(e, c->deck))) {
        const hotcue_transition *entry = &e->transitions[c->deck].hotcue;
        unsigned outgoing = entry->waveform_entry && entry->length ? entry->age : 0;
        freeze_tail = playing_voice_tail_at_gain(e, c->deck, 0, outgoing);
    }
    int status = install_preview(e, c, d, &proposed, clock);
    if (status == TDJ_OK && prepared_loop) {
        dry_transition *transition = &e->transitions[c->deck];
        transition->preview_fade = prepared_hotcue_fade_length(e->rate);
        transition->prepared_varispeed = !d->keylock && !d->map.count && !d->groove.mode;
        transition->saved_loop_audition = preview;
    }
    if (status == TDJ_OK && preview && (prepared_loop || !d->loop_enabled)) {
        take_saved_loop_cache(e, c->deck, d, c->saved_loop_cache_ticket, c->saved_loop_alternate_ticket, c->value);
        if (prepared_loop && d->keylock && !e->active_saved_loop_cache[c->deck]) {
            dry_transition *transition = &e->transitions[c->deck];
            transition->recall_loop_cache_ticket = c->saved_loop_cache_ticket;
            transition->recall_loop_alternate_ticket = c->saved_loop_alternate_ticket;
            transition->retry_queued_loop_cache = d->state == TDJ_QUEUED &&
                (c->saved_loop_cache_ticket || c->saved_loop_alternate_ticket);
        }
        saved_loop_cache *pad = replaces_freeze_voice ? pad_preview_cache(e, c->deck) : NULL;
        if (pad && d->state == TDJ_PLAYING && d->position == c->value) {
            // The archived pad starts its prepared read before the cue. Keep the cue for touch release.
            double lead = prepared_hotcue_preroll(c->value, d->asset->rate, pad->request.speed, true);
            if (lead >= 0 && saved_loop_cache_covers_tail(pad, lead, d->position, e->rate)) {
                d->position = lead;
                unsigned tail_frames = freeze_tail.outgoing_fade_frames ? freeze_tail.outgoing_fade_frames : freeze_tail.length;
                if (freeze_tail.tail_count && freeze_tail.tail_count == tail_frames) {
                    dry_transition *transition = &e->transitions[c->deck];
                    freeze_tail.linear_fade = true;
                    transition->pending = false;
                    transition->remaining = 0;
                    transition->hotcue = freeze_tail;
                }
            }
        }
    }
    return status;
}

static double freeze_waveform_read(const tdj_engine *e, const deck *d, double speed, uint64_t elapsed) {
    double first = tdj_prepared_hotcue_preroll(d->touch_start, d->asset->rate, speed, true);
    return first + elapsed * (d->asset->rate / e->rate * speed);
}

static void take_freeze_waveform_entry(tdj_engine *e, int index, deck *d, uint64_t elapsed) {
    take_unlooped_preview_cache(e, index, d, d->touch_start, FREEZE_WAVEFORM_CACHE_FIRST, TDJ_SAVED_LOOP_ALTERNATE_SLOT);
    saved_loop_cache *slot = unlooped_preview_cache(e, index);
    if (!slot)
        return;
    double first = freeze_waveform_read(e, d, slot->request.speed, elapsed);
    if (first >= d->asset->frames || !saved_loop_cache_covers_tail(slot, first, fmax(first, d->position), e->rate)) {
        release_saved_loop_cache(e, index);
        return;
    }
    dry_transition *transition = &e->transitions[index];
    transition->pending = false;
    transition->remaining = 0;
    transition->hotcue = (hotcue_transition){.outgoing_l = transition->last_l, .outgoing_r = transition->last_r,
        .length = prepared_hotcue_fade_length(e->rate), .linear_fade = true, .waveform_entry = true};
}

static int start_ordinary_freeze(tdj_engine *e, const tdj_command *c, deck *d) {
    if (!isfinite(c->value) || c->value < 0 || c->value >= d->asset->frames ||
        !isfinite(c->value2) || c->value2 < 0 || !isfinite(c->value3) || c->value3 < 0 || c->value3 > 32)
        return TDJ_INVALID;
    if (d->loop_enabled || (d->state == TDJ_QUEUED && !d->ordinary_freeze))
        return TDJ_ACTIVE_PERFORMANCE;

    double clock = beat_now(e);
    bool playing = d->state == TDJ_PLAYING && (!d->touch_active || d->touch_was_playing);
    bool queued_play = ordinary_freeze_play_pending(d);
    bool promoted = d->slice_play_preparing || queued_play;
    bool retargets_audition = !queued_play &&
                             ((d->ordinary_freeze && d->touch_active) || c->flag == TDJ_TOUCH_RETARGET_FREEZE);
    deck proposed = *d;
    proposed.position = c->value;
    proposed.target = clock;
    if (d->bpm > 0) {
        double source = tdj_ordinary_freeze_beat(deck_beat(d, c->value), c->value2);
        proposed.position = fmax(0, deck_frame(d, source));
        if (!playing && !retargets_audition && d->synced && c->value3 > 0 && has_audible_reference(e, c->deck, false)) {
            double phase = fmod(source - active_grid_downbeat(d), c->value3);
            proposed.target = fmax(clock, ceil((clock - phase) / c->value3 - 1e-9) * c->value3 + phase);
        }
    }
    proposed.state = proposed.target > clock ? TDJ_QUEUED : TDJ_PLAYING;
    proposed.queued_origin = proposed.position;
    if (!d->touch_active || !d->ordinary_freeze)
        proposed.continuing = playing ? d->position : proposed.position;
    proposed.touch_start = proposed.position;
    proposed.touch_end = 0;
    proposed.touch_active = !promoted;
    proposed.stutter_contact = false;
    proposed.s2mk2_scratch = false;
    proposed.touch_was_playing = playing;
    proposed.ordinary_freeze = true;
    proposed.slice_play_promoted = promoted;
    proposed.slice_play_preparing = false;
    proposed.jump_pending = proposed.jump_loop = proposed.pending_touch_rate_valid = false;
    proposed.pending_touch_restore_loop = false;
    proposed.stutter.count = proposed.pending_stutter.count = 0;
    proposed.performance_rate = 1;
    bool can_prepare_waveform = !playing && !retargets_audition && !promoted && d->keylock &&
        d->bpm > 0 && !d->map.count && !d->groove.mode && !d->braking;
    bool uses_waveform_lead = false;
    if (can_prepare_waveform && d->asset->rate == 44100) {
        double master = !e->running && !e->master_chosen ? d->bpm : e->bpm;
        double speed = deck_source_rate(d, master);
        // Keep the selected touch anchor while the live read starts early.
        uses_waveform_lead = (float)speed != 1;
        if (uses_waveform_lead && proposed.state == TDJ_PLAYING)
            proposed.position = tdj_prepared_hotcue_preroll(proposed.touch_start, d->asset->rate, speed, true);
    }
    if (!playing && proposed.state == TDJ_PLAYING)
        proposed.last_start = e->frame;
    int status = install_preview(e, c, d, &proposed, clock);
    if (status == TDJ_OK && (uses_waveform_lead || (can_prepare_waveform && d->asset->rate != 44100))) {
        dry_transition *transition = &e->transitions[c->deck];
        take_freeze_waveform_entry(e, c->deck, d, 0);
        saved_loop_cache *slot = unlooped_preview_cache(e, c->deck);
        if (slot && !uses_waveform_lead && d->state == TDJ_PLAYING)
            d->position = freeze_waveform_read(e, d, slot->request.speed, 0);
        transition->queued_waveform = d->state == TDJ_QUEUED && (uses_waveform_lead || slot);
        transition->queued_waveform_request = e->frame;
    }
    return status;
}

static void align_cold_freeze_start(tdj_engine *e, deck *d, uint64_t lead) {
    double speed = source_rate(e, d);
    if (!d->keylock || (float)speed == 1 || d->vocal_mode || stem_active(d))
        return;
    double first = prepared_hotcue_preroll(d->touch_start, d->asset->rate, speed, true);
    double position = first + (e->frame - lead) * (d->asset->rate / e->rate * speed);
    if (first < 0 || position >= d->asset->frames)
        return;
    if (d->asset->stream) {
        tdj_stream_target target = stream_target(d, e->bpm);
        target.position = position;
        tdj_stream_request request;
        if (tdj_stream_plan(d->asset, &target, e->frame + 1, d->generation, false, &request) <= 0 ||
            !tdj_stream_covers(d->asset, &request))
            return;
    }
    // The cold voice starts at the queued beat. Its read includes the elapsed lead-in.
    d->position = position;
}

double tdj_promoted_hotcue_exit_beat(double source_beat, double loop_span) {
    double reported = round(source_beat * 4096) / 4096;
    return round(loop_span * 4096) > 2456 ? ceil(reported) : floor(reported);
}

double tdj_synced_loop_exit_frame(double position, double start, double end, double frames_per_beat,
                                  double anchor, double clock, double deadline) {
    double projected = position + (deadline - clock) * frames_per_beat;
    double wrapped = tdj_loop_wrap_position(projected, start, end);
    if (projected >= end && fabs(wrapped - start) < 1e-7)
        wrapped = end;
    double beat = tdj_promoted_hotcue_exit_beat((wrapped - anchor) / frames_per_beat, (end - start) / frames_per_beat);
    return anchor + beat * frames_per_beat;
}

double tdj_promoted_hotcue_unsynced_delay(double elapsed, double bpm, double output_rate) {
    if (bpm <= 0)
        return round(512 * output_rate / 44100);
    double reference_frame = round(elapsed * 44100 / output_rate);
    float scaled = (float)(reference_frame + 512) * 4096 / 44100 * (float)bpm;
    double tick = trunc(scaled / 60.0);
    double deadline = trunc(tick / 4096 * 60 / (double)(float)bpm * 44100);
    return fmax(0, round(deadline * output_rate / 44100) - elapsed);
}

double tdj_prepared_hotcue_reference_position(double position, double source_rate, double speed,
                                              double output_rate, uint64_t frame, uint64_t start) {
    if (output_rate == 44100 || frame <= start)
        return position;
    // Correct the read head for rounding at launch and lift on the output clock.
    double reference = round((double)frame * 44100 / output_rate) - round((double)start * 44100 / output_rate);
    double difference = reference * output_rate - (double)(frame - start) * 44100;
    return position + difference / output_rate * (float)speed * source_rate / 44100;
}

double tdj_prepared_hotcue_report(double position, double loop_in, double loop_out, double sample_rate, double speed,
                                  bool keylock, bool preview) {
    double reference_position = position * 44100 / sample_rate;
    if (keylock && (float)speed != 1) {
        double lead = 0;
        if (preview) {
            double entry = prepared_hotcue_preroll(loop_in, sample_rate, speed, true);
            double rendered = round((position - entry) * 44100 / sample_rate / (float)speed);
            lead = fmax(0, 255 - fmax(0, rendered));
        }
        return (trunc(reference_position + 0.5) + lead) * sample_rate / 44100;
    }
    // Unity-rate Key Lock reports the current read head. Varispeed includes both interpolation taps.
    double report = (keylock ? reference_position : floor(reference_position - speed) + 2) * sample_rate / 44100;
    double minimum_frame = loop_in;
    if (!keylock && fabs(speed - 1) > 1e-12) {
        // The last interpolation tap can wrap the read report before the playhead wraps.
        if (loop_out > loop_in && report >= loop_out)
            return tdj_loop_wrap_position(report, loop_in, loop_out);
        minimum_frame = preview ? prepared_hotcue_preroll(loop_in, sample_rate, speed, false) + 255 * sample_rate / 44100 : 0;
    }
    return fmax(minimum_frame, report);
}

double tdj_promoted_hotcue_unsynced_frame(double report, double source_rate, double speed,
                                         double source_bpm, double anchor, double delay, double output_rate) {
    double report_time = trunc(report * 10000000 / source_rate);
    double projected = report_time + trunc(trunc(delay * 10000000 / output_rate) * (float)speed);
    double anchor_time = source_bpm > 0 ? round(anchor * 10000000 / source_rate) : 0;
    double time_per_tick = 600000000 / ((source_bpm > 0 ? source_bpm : 120) * 4096);
    double tick = trunc((projected - anchor_time) / time_per_tick + 0.5);
    return scratch_grid_frame(tick, anchor_time, time_per_tick) * source_rate / 44100;
}

static double promoted_hotcue_reference_delay(const tdj_engine *e) {
    double elapsed = round((double)(e->frame - e->epoch_frame) * 44100 / e->rate);
    return tdj_promoted_hotcue_unsynced_delay(elapsed, e->bpm, 44100);
}

static double early_preview_exit_frame(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    dry_transition *transition = &e->transitions[index];
    if (!transition->preview_fade || d->map.count || !d->flux_enabled || !d->loop_enabled)
        return NAN;

    double rate = d->asset->rate;
    double speed = source_rate(e, d);
    double projection_rate = d->keylock ? 44100 : e->rate;
    double delay = d->synced ? 0 : d->keylock ? promoted_hotcue_reference_delay(e) :
        tdj_promoted_hotcue_unsynced_delay(e->frame - e->epoch_frame, e->bpm, e->rate);
    double position;
    if (transition->preview_started && prepared_hotcue_waits_for_file(transition, d->position, e->frame)) {
        double head = d->position;
        if (d->keylock && !d->synced && d->state == TDJ_PLAYING)
            head = tdj_prepared_hotcue_reference_position(head, rate, speed, e->rate, e->frame, d->last_start);
        double report = tdj_prepared_hotcue_report(head, d->loop_start, d->loop_end, rate, speed, d->keylock, true);
        if (d->keylock && (float)speed == 1)
            report = fmax(head, d->loop_start + rate / 44100);
        if (d->synced && d->bpm > 0) {
            double span = deck_beat(d, d->loop_end) - deck_beat(d, d->loop_start);
            double ticks = trunc((deck_beat(d, report) - d->downbeat) * 4096 + 0.5);
            double beat = tdj_promoted_hotcue_exit_beat(ticks / 4096, span);
            position = deck_frame(d, beat + d->downbeat);
        } else {
            position = tdj_promoted_hotcue_unsynced_frame(report, rate, speed, d->bpm, d->anchor, delay, projection_rate);
        }
    } else if (!transition->preview_started && d->stopped_report_frame && !d->synced) {
        double elapsed = (double)(e->frame - d->stopped_report_frame);
        if (d->keylock)
            elapsed = round((double)e->frame * 44100 / e->rate) - round((double)d->stopped_report_frame * 44100 / e->rate);
        position = tdj_promoted_hotcue_unsynced_frame(d->stopped_report, rate, speed, d->bpm, d->anchor,
                                                     elapsed + delay, projection_rate);
    } else {
        return NAN;
    }
    return isfinite(position) && position >= 0 && position < d->asset->frames ? position : NAN;
}

static int release_promoted_hotcue_loop(tdj_engine *e, const tdj_command *c, deck *d) {
    if (!deck_active(d) || d->touch_active || d->braking || d->loop_rolling || d->jump_pending ||
        !d->flux_enabled || !d->loop_enabled)
        return TDJ_OK;
    bool keep_loop = c->flag == TDJ_LOOP_RELEASE_PROMOTED_SLICER;
    double loop_start = c->value;
    double loop_end = c->value2;
    // A slicer release carries the stored cue so it can identify a loop that loaded after Play.
    if (keep_loop) {
        if (!isfinite(loop_start) || !isfinite(loop_end) || loop_start < 0 || loop_end > d->asset->frames ||
            loop_end - loop_start < 1)
            return TDJ_INVALID;
        slicing_hotcue_loop_bounds(d, c->value, c->value2, &loop_start, &loop_end);
    }
    if (d->loop_start != loop_start || d->loop_end != loop_end)
        return TDJ_OK;

    bool quantized = d->synced && d->bpm > 0;
    double clock = beat_now(e);
    if (keep_loop) {
        if (d->state != TDJ_PLAYING || e->frame <= d->last_start || !quantized || !slicing_hotcue_tracks_phase(d))
            return TDJ_OK;
        double beat = deck_beat(d, d->continuing) - d->downbeat;
        double corrected = tdj_flux_exit_beat(beat, clock);
        if (corrected == beat)
            return TDJ_OK;
        deck shifted = *d;
        shifted.continuing = deck_frame(d, corrected + d->downbeat);
        shifted.position = frame_in_loop(d, d->position + (shifted.continuing - d->continuing));
        int status = stream_validate(e, c->deck, &shifted, e->bpm, c->preparation_ticket, c->generation);
        if (status == TDJ_OK) {
            *d = shifted;
            reset_deck_keylock(e, c->deck);
            transition_request(e, c->deck, 0);
        }
        return status;
    }
    double delay = quantized ? 0 : tdj_promoted_hotcue_unsynced_delay(e->frame - e->epoch_frame, e->bpm, e->rate);
    double deadline = quantized ? ceil(clock - 1e-9) : clock + delay * e->bpm / (60 * e->rate);
    const scratch_flux_clock *exit_clock = quantized ? promoted_exit_clock(e, c->deck) : NULL;
    if (exit_clock) {
        double elapsed = round((double)e->frame * 44100 / e->rate) - exit_clock->frame;
        double phase = exit_clock->beat + elapsed * exit_clock->bpm / (60 * 44100);
        deadline = ceil(round(phase * 4096) / 4096);
    }
    dry_transition *transition = &e->transitions[c->deck];
    bool prepared_preview = transition->preview_fade || transition->preview_started;
    bool early_preview = prepared_preview && d->position < d->loop_start;
    double position = early_preview ? d->loop_start : d->position;
    double early_exit = early_preview_exit_frame(e, c->deck);
    if (isfinite(early_exit))
        position = early_exit;
    bool preview_waits_for_file = prepared_hotcue_waits_for_file(transition, d->position, e->frame);
    bool audible_queue = d->state == TDJ_QUEUED && transition->preview_started &&
        (!preview_waits_for_file || isfinite(early_exit));
    double speed = deck_source_rate(d, e->bpm);
    bool unequal_rate = !d->map.count && fabs(speed - 1) > 1e-12;
    if (!preview_waits_for_file && ((audible_queue && unequal_rate) ||
        (d->state == TDJ_PLAYING && e->frame > d->last_start))) {
        double report = d->position;
        bool reference_projection = d->keylock && !d->map.count;
        if (reference_projection && !d->synced && d->state == TDJ_PLAYING) {
            saved_loop_cache *slot = e->active_saved_loop_cache[c->deck];
            if (held_saved_loop_uses_reference_clock(e->rate) && slot && saved_loop_cache_matches(e, d, slot))
                report = saved_loop_cache_reference_position(slot, report, e->rate, e->frame,
                                                             transition->saved_loop_preview_phase);
            else
                report = tdj_prepared_hotcue_reference_position(report, d->asset->rate, speed, e->rate, e->frame, d->last_start);
        }
        if (!d->map.count)
            report = tdj_prepared_hotcue_report(report, d->loop_start, d->loop_end, d->asset->rate, source_rate(e, d),
                                               d->keylock, prepared_preview);
        if (quantized) {
            if (unequal_rate)
                position = report;
            double downbeat = active_grid_downbeat(d);
            double span = deck_beat(d, d->loop_end) - deck_beat(d, d->loop_start);
            double beat = tdj_promoted_hotcue_exit_beat(deck_beat(d, position) - downbeat, span);
            position = deck_frame(d, beat + downbeat);
        } else if (!d->map.count) {
            position = tdj_promoted_hotcue_unsynced_frame(report, d->asset->rate, speed, d->bpm,
                                                         d->anchor, reference_projection ? promoted_hotcue_reference_delay(e) : delay,
                                                         reference_projection ? 44100 : e->rate);
        } else {
            position += delay * d->asset->rate / e->rate * speed;
        }
        // Keep the projected EOF destination while Key Lock supplies any readable pre-roll.
        if (!isfinite(position) || position < 0 || (position >= d->asset->frames && !reference_projection))
            position = d->position;
    }

    deck proposed = *d;
    if (d->state == TDJ_QUEUED && !audible_queue) {
        proposed.loop_enabled = false;
        proposed.position = proposed.continuing = position;
        proposed.target = deadline;
    } else {
        // A pending loop change with no end releases the loop at the jump.
        proposed.jump_pending = proposed.jump_loop = true;
        proposed.jump_kind = JUMP_NORMAL;
        proposed.jump_frame = proposed.pending_loop_position = position;
        proposed.pending_loop_end = 0;
        proposed.jump_beat = audible_queue ? fmax(d->target, deadline) : deadline;
        proposed.promoted_exit = PROMOTED_EXIT_QUEUED;
    }
    int status = stream_validate(e, c->deck, &proposed, e->bpm, c->preparation_ticket, c->generation);
    if (status == TDJ_OK) {
        *d = proposed;
        if (e->rate < 44100) {
            // Keep the reference deadline before the output clock rounds it.
            transition->saved_loop_exit_reference = quantized ? promoted_exit_reference_frame(e, c->deck)
                : round((double)e->frame * 44100 / e->rate) + promoted_hotcue_reference_delay(e);
        }
        if (prepared_preview && proposed.state == TDJ_QUEUED && !audible_queue)
            transition_request(e, c->deck, 0);
    }
    return status;
}

static int start_deck(tdj_engine *e, deck *d, int index, uint64_t ticket, uint64_t generation, bool play_pressed,
                      tdj_play_retry *retry) {
    int policy = atomic_load_explicit(&e->sync_entry_policy, memory_order_relaxed);
    double reference = -1;
    deck *solo = NULL;
    unsigned references = 0;
    if (d->synced && d->bpm > 0 && policy == SYNC_LEGACY)
        for (int i = 0; i < e->deck_count; ++i) {
            deck *candidate = &e->decks[i];
            if (i != index && candidate->state == TDJ_PLAYING && candidate->synced && candidate->bpm > 0) {
                double remaining = reference_beats(candidate, e);
                solo = candidate;
                reference = fmax(reference, remaining);
                references++;
            } else if (i != index && candidate->state == TDJ_QUEUED)
                references++;
        }
    double proposed_bpm = (!e->running && !e->master_chosen && d->bpm > 0) ? d->bpm : e->bpm;
    deck starting = *d;
    double clock_wait = 0;
    if (retry && retry->valid) {
        if (policy != SYNC_BAR || !d->synced || d->bpm <= 0 || d->map.count || d->loop_enabled ||
            !e->running || retry->cue_frame != d->position)
            return TDJ_STALE;
        double now = beat_now(e);
        clock_wait = fmax(0, retry->deadline - now);
        starting.position = retry->source_frame + fmax(0, now - retry->deadline) * (60 * d->asset->rate / d->bpm);
        if (!isfinite(starting.position) || starting.position < 0 || starting.position >= d->asset->frames)
            return TDJ_STALE;
    } else if (policy == SYNC_BAR && d->synced && d->bpm > 0 &&
               (play_pressed || (d->state == TDJ_READY && !d->has_started))) {
        for (int i = 0; i < e->deck_count; ++i) {
            deck *peer = &e->decks[i];
            if (i == index || peer->state != TDJ_PLAYING || peer->bpm <= 0)
                continue;
            bool shared_clock = play_pressed && peer->synced && peer->loop_enabled &&
                !peer->touch_active && !peer->loop_rolling;
            double beat = shared_clock ? beat_now(e) : deck_beat(peer, peer->position) - active_grid_downbeat(peer);
            if (play_pressed)
                clock_wait = plan_synced_play(e, &starting, peer, beat, shared_clock, retry);
            else
                bar_aligned_position(d, beat, &starting.position);
            break;
        }
    }
    if (starting.keylock && !supported_deck_keylock(&starting, proposed_bpm))
        return TDJ_KEYLOCK_RANGE;
    starting.state = (solo || clock_wait > 0) ? TDJ_QUEUED : TDJ_PLAYING;
    if (starting.position != d->position)
        starting.continuing = starting.position;
    int stream_status = stream_validate(e, index, &starting, proposed_bpm, ticket, generation);
    if (stream_status != TDJ_OK)
        return stream_status;
    if (play_pressed)
        d->keylock_enable_pending = d->keylock;
    if (clock_wait > 0) {
        d->queued_origin = d->position;
        d->position = starting.position;
        d->target = retry && retry->valid ? retry->deadline : beat_now(e) + clock_wait;
        d->state = TDJ_QUEUED;
    } else if (starting.state == TDJ_QUEUED) {
        if (references == 1 && solo->groove.mode == TDJ_GROOVE_SOLO && !groove_clock_in_use(e)) {
            double phase = groove_bar_phase(solo, solo->position);
            anchor_clock(e, phase + 4 * round((beat_now(e) - phase) / 4));
        }
        d->queued_origin = d->position;
        d->position = starting.position;
        double beat = beat_now(e);
        double source_beat = deck_beat(&starting, starting.position) - starting.downbeat;
        double fraction = source_beat - round(source_beat);
        double phase = starting.map.count && !starting.touch_active && !starting.braking &&
                               starting.performance_rate == 1 && !starting.loop_enabled
                           ? groove_bar_phase(&starting, starting.position) : fraction;
        double bar = (floor((beat - phase) / 4) + 1) * 4 + phase;
        /**
         * Retains the prepared bar phase. Short references use the existing next-beat fallback.
         */
        d->target = bar - beat <= reference + 1e-9 ? bar : floor(beat - phase) + 1 + phase;
        d->state = TDJ_QUEUED;
    } else {
        if (!e->running) {
            if (!e->master_chosen && d->bpm > 0) {
                e->bpm = d->bpm;
                e->master_chosen = true;
            }
            double origin = d->map.count ? groove_bar_phase(d, d->position)
                : d->bpm > 0 ? deck_beat(d, d->position) - d->downbeat : 0;
            anchor_clock(e, origin);
            e->running = true;
        }
        if (starting.position != d->position) {
            d->continuing = starting.position;
            reset_deck_keylock(e, index);
        }
        d->position = starting.position;
        d->state = TDJ_PLAYING;
        d->has_started = true;
        d->last_start = e->frame;
    }
    return TDJ_OK;
}
// Retain tempo-weighted samples between tempo segments. Do not repeatedly
// divide into beats and multiply back when a tempo control updates.
static void advance_clock_epoch(tdj_engine *e) {
    e->epoch_ticks = ticks_now(e);
    e->epoch_frame = e->frame;
}

static void publish_stutter(atomic_stutter *output, const tdj_stutter_sequence *sequence, bool active) {
    unsigned count = active ? sequence->count : 0;
    for (unsigned i = 0; i < count; i++) {
        atomic_store(&output->start[i], sequence->slices[i].start);
        atomic_store(&output->end[i], sequence->slices[i].end);
    }
    atomic_store(&output->count, count);
}

static void publish(tdj_engine *e) {
    /*
     * The render writer fills the other bank before it publishes the revision.
     * A delayed reader checks that revision again to detect reuse of its bank.
     */
    uint64_t revision = atomic_load(&e->snapshot_revision) + 1;
    unsigned bank = revision % SNAPSHOT_BANKS;
    uint8_t bank_bit = 1u << bank;
    snapshot_bank *s = &e->snapshots[bank];
    double beat = beat_now(e);
    atomic_store(&e->published_frame, e->frame);
    atomic_store(&s->frame, e->frame);
    atomic_store(&s->clock_anchor_frame, e->epoch_frame);
    atomic_store(&s->paired_frames, e->paired_frames);
    atomic_store(&s->centred_paired_frames, e->centred_paired_frames);
    atomic_store(&s->bpm, e->bpm);
    atomic_store(&s->beat, beat);
    atomic_store(&e->published_running, e->running);
    atomic_store(&s->running, e->running);
    atomic_store(&s->beat_fix_clock_decks, beat_fix_clock_decks(e));
    atomic_store(&s->live_sync_clock_decks, live_sync_clock_decks(e));
    int visible_decks = microphone_channels(&e->auxiliary) >= 4 ? TDJ_DECK_COUNT : e->deck_count;
    atomic_store(&s->extra, visible_decks > 2);
    atomic_store(&s->crossfader, e->mix.crossfader.target);
    atomic_store(&s->master, e->mix.master.target);
    atomic_store(&s->monitor, e->mix.monitor.target);
    atomic_store(&s->cue_blend, e->mix.cue_mix);
    for (int i = 0; i < visible_decks; ++i) {
        deck *d = &e->decks[i];
        atomic_deck *p = &s->decks[i];
        mixer_deck *m = &e->mix.decks[i];
        atomic_store(&p->volume, m->volume.target);
        atomic_store(&p->gain, m->gain.target);
        atomic_store(&p->low, m->eq.low.position);
        atomic_store(&p->mid, m->eq.mid.position);
        atomic_store(&p->high, m->eq.high.position);
        atomic_store(&p->cue, m->cue.target != 0);
        atomic_store(&p->filter_x, m->filter_x);
        atomic_store(&p->filter_y, m->filter_y);
        atomic_store(&p->filter_enabled, m->filter_enabled);
        atomic_store(&p->crossfader_assignment, (int32_t)m->crossfader_assignment.target);
        atomic_store(&p->peak, m->peak);
        atomic_store(&p->recovery_armed, d->recovery_armed);
        atomic_store(&p->recovery_active, d->recovery_active);
        atomic_store(&p->recovery_mix, d->recovery_mix);
        atomic_store(&p->recovery_start, d->recovery_start);
        atomic_store(&p->recovery_end, d->recovery_end);
        atomic_store(&p->recovery_mix_start, d->recovery_mix_start);
        atomic_store(&p->loop_enabled, d->loop_enabled && !d->terminal_flux_end);
        atomic_store(&p->flux_enabled, d->flux_enabled);
        atomic_store(&p->loop_rolling, d->loop_rolling);
        atomic_store(&p->touch_active, d->touch_active);
        atomic_store(&p->stutter_contact, d->touch_active && d->stutter_contact);
        atomic_store(&p->held_stutter_rate, d->touch_active || stutter_loop_exit_pending(d) ? d->held_stutter_rate : 0);
        atomic_store(&p->stutter_phase_origin, d->stutter_phase_origin);
        atomic_store(&p->jump_pending, d->jump_pending);
        atomic_store(&p->jump_grid_reset, d->jump_pending && d->jump_kind == JUMP_GRID_RESET);
        bool prepares_voice = d->jump_kind == JUMP_GRID_RESET || stripe_uses_prepared_voice(d);
        uint64_t splice = (d->jump_pending && prepares_voice) || ordinary_loop_exit_pending(d) ? d->splice_command : 0;
        atomic_store(&e->published_splice_commands[i], splice);
        atomic_store(&p->splice_command, splice);
        atomic_store(&p->loop_start, d->loop_start);
        atomic_store(&p->loop_end, d->loop_end);
        atomic_store(&p->continuing, d->continuing);
        atomic_store(&p->performance_rate, d->performance_rate);
        atomic_store(&p->free_rate, d->free_rate);
        atomic_store(&p->touch_start, d->touch_start);
        atomic_store(&p->touch_end, d->touch_end);
        atomic_store(&p->touch_loop_frame, d->touch_loop_frame);
        bool replaces_exit = tempo_replaces_loop_exit(d);
        uint64_t release_deadline = d->promoted_exit == PROMOTED_EXIT_MIXING ? d->promoted_exit_frame
            : d->promoted_exit == PROMOTED_EXIT_QUEUED ? d->tempo_change.prior_release_deadline : 0;
        uint64_t jump_deadline = replaces_exit ? d->tempo_change.deadline : release_deadline;
        atomic_store(&p->jump_frame, replaces_exit ? d->tempo_change.cue : d->jump_frame);
        atomic_store(&p->jump_beat, jump_deadline ? ticks_at(e, jump_deadline) / (60 * e->rate) : d->jump_beat);
        atomic_store(&p->pending_touch_end, d->pending_touch_end);
        atomic_store(&p->pending_loop_end, d->pending_loop_end);
        atomic_store(&p->pending_loop_position, replaces_exit ? d->tempo_change.cue : d->pending_loop_position);
        atomic_store(&p->touch_was_playing, d->touch_was_playing);
        atomic_store(&p->ordinary_freeze, d->ordinary_freeze && (d->touch_active || ordinary_freeze_play_pending(d)));
        atomic_store(&p->slice_play_promoted, d->touch_active && d->slice_play_promoted);
        atomic_store(&p->slice_play_preparing, d->slice_play_preparing);
        atomic_store(&p->jump_loop, d->jump_loop);
        atomic_store(&p->pending_touch_rate, d->pending_touch_rate);
        atomic_store(&p->pending_touch_rate_valid, d->pending_touch_rate_valid);
        publish_stutter(&p->stutter, &d->stutter, d->touch_active);
        publish_stutter(&p->pending_stutter, &d->pending_stutter, d->touch_active && d->jump_pending && !d->jump_loop);
        atomic_store(&p->generation, d->generation);
        atomic_store(&p->last_start, d->last_start);
        atomic_store(&p->waveform_jump_revision, d->waveform_jump_revision);
        atomic_store(&p->last_master_audio_frame, d->last_master_audio_frame);
        atomic_store(&p->first_z1_cue_render_ns, d->first_z1_cue_render_ns);
        atomic_store(&p->state, d->state);
        atomic_store(&p->synced, d->synced);
        atomic_store(&p->sync_phase, d->sync_phase);
        atomic_store(&p->groove_sync, d->groove.mode);
        atomic_store(&p->keylock, d->keylock);
        atomic_store(&p->braking, d->braking);
        atomic_store(&p->brake_rate, d->brake_rate);
        const dry_transition *transition = &e->transitions[i];
        const hotcue_transition *hotcue = &transition->hotcue;
        bool preview_hold = deck_active(d) && (transition->preview_fade || transition->preview_started) &&
                            d->position < d->loop_start;
        bool exiting_loop = d->promoted_exit == PROMOTED_EXIT_MIXING;
        bool hotcue_hold = d->state == TDJ_PLAYING && hotcue->hold_cue;
        atomic_store(&p->hotcue_hold, hotcue_hold || preview_hold);
        double visible_position = exiting_loop ? fmax(d->loop_start, hotcue->outgoing_frame) : d->position;
        if (!exiting_loop && hotcue_hold)
            visible_position = hotcue->cue;
        atomic_store(&p->position, preview_hold ? d->loop_start : visible_position);
        bool preview_rendered = transition->preview_started &&
                                !prepared_hotcue_waits_for_file(transition, d->position, e->frame);
        atomic_store(&p->prepared_preview_frame, deck_active(d) && preview_rendered ? d->position : NAN);
        atomic_store(&p->early_preview_exit, deck_active(d) ? early_preview_exit_frame(e, i) : NAN);
        double freeze_entry_report = NAN;
        if (e->rate == 44100 && deck_active(d) && d->ordinary_freeze && hotcue->waveform_entry &&
            hotcue->age && hotcue->length > hotcue->age + 1) {
            const saved_loop_cache *slot = unlooped_preview_cache(e, i);
            if (slot) {
                double scale = d->asset->rate / 44100;
                double read = round(d->position / slot->source_frames_per_cache_frame) * (float)slot->request.speed;
                freeze_entry_report = fmin(d->asset->frames, (round(read) + hotcue->length - 1 - hotcue->age) * scale);
            }
        }
        atomic_store(&p->freeze_entry_report, freeze_entry_report);
        const scratch_motion *motion = &e->transitions[i].motion;
        double scratch_report = NAN, scratch_flux_entry = NAN;
        uint64_t scratch_flux_deadline = 0;
        if (motion->signed_head && uses_scratch_filter(d)) {
            scratch_report = motion->press_report;
            scratch_flux_entry = scratch_flux_resume(e, d, motion, beat, &scratch_flux_deadline);
            if (motion->cursor_valid) {
                double scale = d->asset->rate / 44100;
                double cursor = scratch_report_cursor(motion, scale);
                double remaining = fmax(0, motion->report_lead - fabs(cursor - motion->report_cursor));
                scratch_report = (cursor + remaining) * scale;
            }
        }
        atomic_store(&p->scratch_report, scratch_report);
        atomic_store(&p->scratch_reserve_rate, uses_scratch_filter(d) ? d->scratch_reserve_rate : 0);
        atomic_store(&p->scratch_flux_entry, scratch_flux_entry);
        atomic_store(&p->scratch_flux_deadline, scratch_flux_deadline);
        atomic_store(&p->bpm, d->bpm);
        atomic_store(&p->local_bpm, deck_bpm(d));
        atomic_store(&p->source_sample_rate, d->asset ? d->asset->rate : 0);
        atomic_store(&p->grid_anchor, d->anchor);
        atomic_store(&p->grid_downbeat, (int32_t)d->downbeat);
        if (d->map_dirty_banks & bank_bit) {
            atomic_store(&p->map_count, d->map.count);
            atomic_store(&p->map_rate, d->map.sample_rate);
            atomic_store(&p->map_downbeat, d->map.downbeat);
            for (unsigned k = 0; k < d->map.count; k++) {
                atomic_store(&p->map_beats[k], d->map.beats[k]);
                atomic_store(&p->map_frames[k], d->map.frames[k]);
            }
            d->map_dirty_banks &= ~bank_bit;
        }
        atomic_store(&p->target, d->target);
        atomic_store(&p->rate, deck_source_rate(d, e->bpm));
        double lead = d->position;
        if (d->state == TDJ_QUEUED && d->asset && d->bpm > 0)
            lead = d->map.count ? deck_frame(d, deck_beat(d, d->position) - fmax(0, d->target - beat))
                                : lead - fmax(0, d->target - beat) * 60 * d->asset->rate / d->bpm;
        atomic_store(&p->lead, lead);
    }
    atomic_store(&e->snapshot_revision, revision);
}

tdj_engine *tdj_engine_create(double rate, double gain) {
    if (!valid_rate(rate) || !isfinite(gain) || gain < 0 || gain > 1)
        return NULL;
    tdj_engine *e = calloc(1, sizeof(*e));
    if (!e)
        return NULL;
    if (pthread_mutex_init(&e->saved_loop_worker_lock, NULL)) {
        free(e);
        return NULL;
    }
    if (pthread_mutex_init(&e->command_producer_lock, NULL)) {
        pthread_mutex_destroy(&e->saved_loop_worker_lock);
        free(e);
        return NULL;
    }
    atomic_init(&e->saved_loop_file_published, false);
    // Fault in the fixed fade buffers before the render thread needs them.
    volatile unsigned char *tails = (volatile unsigned char *)e->hotcue_tails;
    for (size_t offset = 0; offset < sizeof(e->hotcue_tails); offset += 4096)
        tails[offset] = 0;
    tails[sizeof(e->hotcue_tails) - 1] = 0;
    volatile unsigned char *overlap = (volatile unsigned char *)&e->held_tempo_overlap;
    for (size_t offset = 0; offset < sizeof(e->held_tempo_overlap); offset += 4096)
        overlap[offset] = 0;
    overlap[sizeof(e->held_tempo_overlap) - 1] = 0;
    e->rate = rate;
    tdj_main_compressor_init(&e->main_compressor, rate, false);
    e->deck_count = 2;
    atomic_init(&e->sync_entry_policy, SYNC_LEGACY);
    atomic_init(&e->extra_prepared, false);
    atomic_init(&e->loop_recorder_buffer, NULL);
    atomic_init(&e->loop_recorder_enabled, false);
    atomic_init(&e->loop_recorder_reset, false);
    atomic_init(&e->loop_recorder_status, 0);
    atomic_init(&e->loop_export_state, LOOP_EXPORT_IDLE);
    atomic_flag_clear(&e->extra_allocating);
    e->gain = gain;
    e->bpm = 120;
    mixer_init(&e->mix, rate, gain);
    bass_assist_init(&e->bass, rate);
    atomic_init(&e->bass_mode, TDJ_BASS_OFF);
    atomic_init(&e->sharp_crossfader, false);
    atomic_init(&e->bass_sequence, 0);
    atomic_init(&e->bass_available, false);
    atomic_init(&e->bass_leader, -1);
    atomic_init(&e->bass_correlation, 0);
    atomic_init(&e->bass_cancellation, 0);
    atomic_init(&e->bass_reduction[0], 0);
    atomic_init(&e->bass_reduction[1], 0);
    auxiliary_init(&e->auxiliary, rate);
    atomic_init(&e->timecode[0], 0);
    atomic_init(&e->timecode[1], 0);
    mk2_reset(&e->mk2[0]);
    mk2_reset(&e->mk2[1]);
    atomic_init(&e->factory_live_inputs, 0);
    atomic_init(&e->factory_s8_input, false);
    for (unsigned i = 0; i < TDJ_DECK_COUNT; ++i) {
        atomic_init(&e->stem_settings[i], TDJ_STEM_DEFAULT);
        atomic_init(&e->stem_send_settings[i], 0);
        atomic_init(&e->stem_keylocks[i], NULL);
        atomic_init(&e->grid_reset_voices[i].state, RESET_VOICE_IDLE);
        e->grid_reset_voices[i].reference = &e->stripe_reference_storage[i][0];
        e->transitions[i].stripe_reference = &e->stripe_reference_storage[i][1];
        for (unsigned slot = 0; slot < SAVED_LOOP_CACHE_SLOTS; ++slot) {
            atomic_init(&e->saved_loop_caches[i][slot].cache, NULL);
            atomic_init(&e->saved_loop_caches[i][slot].ticket, 0);
        }
    }
    for (unsigned i = 0; i < PATTERN_KITS; ++i)
        atomic_init(&e->pattern_kits[i], NULL);
    for (unsigned i = 0; i < TDJ_PATTERN_UNITS; ++i) {
        atomic_init(&e->pattern_settings[i], 0);
        e->patterns[i].step = INT64_MIN;
        e->patterns[i].noise = i + 1;
    }
    atomic_init(&e->master_meter_enabled, false);
    atomic_init(&e->vocal_render_epoch, 0);
    atomic_flag_clear(&e->vocal_writer);
    for (unsigned i = 0; i < TDJ_DECK_COUNT; ++i) {
        atomic_init(&e->vocals[i], NULL);
        atomic_init(&e->vocal_modes[i], 0);
    }
    for (unsigned i = 0; i < 2; ++i) {
        atomic_init(&e->master_peak[i], 0);
        atomic_init(&e->master_clip[i], 0);
    }
    atomic_init(&e->command_write, 0);
    atomic_init(&e->command_read, 0);
    atomic_init(&e->hardware_completed_sequence, 0);
    atomic_init(&e->hardware_failed_sequence, 0);
    atomic_init(&e->message_write, 0);
    atomic_init(&e->message_read, 0);
    atomic_init(&e->snapshot_revision, 0);
    atomic_init(&e->published_frame, 0);
    atomic_init(&e->published_running, 0);
    for (int i = 0; i < TDJ_DECK_COUNT; ++i) {
        e->decks[i].free_rate = 1;
        e->decks[i].performance_rate = 1;
        atomic_init(&e->published_splice_commands[i], 0);
    }
    for (unsigned bank = 0; bank < SNAPSHOT_BANKS; ++bank) {
        snapshot_bank *s = &e->snapshots[bank];
        *s = (snapshot_bank){.crossfader = 0.5, .master = gain, .monitor = 0.5, .bpm = 120};
        for (int i = 0; i < TDJ_DECK_COUNT; ++i) {
            s->decks[i] = (atomic_deck){.scratch_report = NAN, .prepared_preview_frame = NAN,
                                        .early_preview_exit = NAN, .freeze_entry_report = NAN,
                                        .scratch_flux_entry = NAN, .performance_rate = 1,
                                        .volume = i < 2 ? 1 : 0, .gain = 1, .low = 1, .mid = 1,
                                        .high = 1, .crossfader_assignment = (i & 1) == 0 ? -1 : 1,
                                        .rate = 1};
        }
    }
    atomic_flag_clear(&e->render_busy);
    for (int i = 0; i < 2; ++i) {
        e->keylocks[i] = tdj_keylock_create(rate);
        if (!e->keylocks[i]) {
            tdj_engine_destroy(e);
            return NULL;
        }
        for (int slot = 0; slot < 3; ++slot)
            if (!fx_init(&e->effects[i][slot], rate)) {
                tdj_engine_destroy(e);
                return NULL;
            }
    }
    publish(e);
    return e;
}

// The serial control producer prepares C/D before submitting any commands for them.
bool tdj_engine_prepare_extra_decks(tdj_engine *e) {
    if (atomic_load_explicit(&e->extra_prepared, memory_order_acquire))
        return true;
    if (atomic_flag_test_and_set_explicit(&e->extra_allocating, memory_order_acquire))
        return atomic_load_explicit(&e->extra_prepared, memory_order_acquire);
    if (atomic_load_explicit(&e->extra_prepared, memory_order_acquire)) {
        atomic_flag_clear_explicit(&e->extra_allocating, memory_order_release);
        return true;
    }
    for (int i = 2; i < TDJ_DECK_COUNT; ++i) {
        e->keylocks[i] = tdj_keylock_create(e->rate);
        if (!e->keylocks[i])
            goto failed;
        for (int slot = 0; slot < 3; ++slot)
            if (!fx_init(&e->effects[i][slot], e->rate))
                goto failed;
    }
    atomic_store_explicit(&e->extra_prepared, true, memory_order_release);
    atomic_flag_clear_explicit(&e->extra_allocating, memory_order_release);
    return true;
failed:
    for (int i = 2; i < TDJ_DECK_COUNT; ++i) {
        tdj_keylock_destroy(e->keylocks[i]);
        e->keylocks[i] = NULL;
        for (int slot = 0; slot < 3; ++slot) {
            fx_destroy(&e->effects[i][slot]);
            memset(&e->effects[i][slot], 0, sizeof(e->effects[i][slot]));
        }
    }
    atomic_flag_clear_explicit(&e->extra_allocating, memory_order_release);
    return false;
}
bool tdj_engine_prepare_stem_sends(tdj_engine *e, unsigned deck) {
    if (!e || deck >= TDJ_DECK_COUNT)
        return false;
    if (atomic_load_explicit(&e->stem_keylocks[deck], memory_order_acquire))
        return true;
    tdj_keylock *candidate = tdj_keylock_create(e->rate), *empty = NULL;
    if (!candidate)
        return false;
    if (!atomic_compare_exchange_strong_explicit(&e->stem_keylocks[deck], &empty, candidate,
                                                 memory_order_acq_rel, memory_order_acquire))
        tdj_keylock_destroy(candidate);
    return true;
}

// Used only by the diagnostic factory before the engine is returned to its owner.
void tdj_engine_attach_keylock_trace(tdj_engine *e, const tdj_keylock_trace *trace) {
    if (!e || !trace)
        return;
    for (uint32_t i = 0; i < 2; ++i)
        tdj_keylock_set_trace(e->keylocks[i], trace, i);
}

void tdj_engine_destroy(tdj_engine *e) {
    if (!e)
        return;
    for (unsigned i = 0; i < TDJ_STREAM_MAX_TICKETS * TDJ_DECK_COUNT; i++)
        if (e->claims[i].asset)
            tdj_stream_release_claim(e->claims[i].asset, e->claims[i].ticket);
    for (int i = 0; i < e->deck_count; i++)
        tdj_stream_detach(e->decks[i].asset, e);
    for (int i = 0; i < TDJ_DECK_COUNT; ++i) {
        tdj_keylock_destroy(e->keylocks[i]);
        tdj_keylock_destroy(e->grid_reset_voices[i].processor);
        for (unsigned i_slot = 0; i_slot < SAVED_LOOP_CACHE_SLOTS; ++i_slot) {
            saved_loop_cache *slot = atomic_load_explicit(&e->saved_loop_caches[i][i_slot].cache, memory_order_relaxed);
            if (slot) {
                clear_saved_loop_storage(slot);
                free(slot);
            }
        }
        for (int k = 0; k < 3; k++)
            fx_destroy(&e->effects[i][k]);
    }
    for (unsigned i = 0; i < PATTERN_KITS; ++i)
        free(atomic_load_explicit(&e->pattern_kits[i], memory_order_relaxed));
    free(atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire));
    for (unsigned i = 0; i < TDJ_DECK_COUNT; ++i)
        free(atomic_load_explicit(&e->vocals[i], memory_order_relaxed));
    pthread_mutex_destroy(&e->command_producer_lock);
    pthread_mutex_destroy(&e->saved_loop_worker_lock);
    free(e);
}

int32_t tdj_engine_configure_maximum_output_frames(tdj_engine *e, uint32_t frames) {
    if (!e || !frames || frames > 65536)
        return TDJ_INVALID;
    if (atomic_flag_test_and_set_explicit(&e->render_busy, memory_order_acquire))
        return TDJ_PROTECTED;
    int capacity = future_capacity(e, NULL, e->deck_count, e->bpm, frames);
    if (capacity != TDJ_OK) {
        atomic_flag_clear_explicit(&e->render_busy, memory_order_release);
        return capacity;
    }
    e->maximum_output_frames = frames;
    for (int i = 0; i < e->deck_count; i++)
        tdj_stream_set_maximum_output_frames(e->decks[i].asset, frames);
    atomic_flag_clear_explicit(&e->render_busy, memory_order_release);
    return TDJ_OK;
}

int32_t tdj_engine_output_sources_ready(tdj_engine *e) {
    if (!e)
        return TDJ_INVALID;
    if (atomic_flag_test_and_set_explicit(&e->render_busy, memory_order_acquire))
        return TDJ_PROTECTED;
    int result = TDJ_OK;
    for (int i = 0; i < e->deck_count; i++) {
        deck *d = &e->decks[i];
        if (!d->asset || !d->asset->stream || !deck_needs_output(d))
            continue;
        tdj_stream_request required;
        if (deck_request(e, d, e->bpm, false, &required) < 0 || !tdj_stream_covers(d->asset, &required)) {
            result = TDJ_SOURCE_COLD;
            break;
        }
    }
    atomic_flag_clear_explicit(&e->render_busy, memory_order_release);
    return result;
}

static unsigned pending_command_count(const tdj_engine *e, unsigned write) {
    unsigned read = atomic_load_explicit(&e->command_read, memory_order_acquire);
    return (write + COMMAND_CAPACITY - read) % COMMAND_CAPACITY;
}

bool tdj_can_submit_standard_command(const tdj_engine *e) {
    unsigned write = atomic_load_explicit(&e->command_write, memory_order_relaxed);
    return pending_command_count(e, write) < STANDARD_COMMAND_CAPACITY - 1;
}

static bool submit_locked(tdj_engine *e, tdj_command command) {
    unsigned write = atomic_load_explicit(&e->command_write, memory_order_relaxed);
    unsigned next = (write + 1) % COMMAND_CAPACITY;
    // Keep space for preview lifts and Stop in the same FIFO.
    bool stops_playback = command.kind == TDJ_PLAY &&
        (command.flag == TDJ_PLAY_CANCEL_QUEUED || command.flag == TDJ_PLAY_STOP);
    bool touch_lift = command.kind == TDJ_TOUCH && !command.flag &&
        (command.value == TDJ_TOUCH_SUPERSLICER_RELEASE ||
         (command.value == TDJ_TOUCH_CUE_PARK && command.value3 == TDJ_TOUCH_CUE_PREVIEW_ONLY));
    bool slicing_hotcue_lift = command.kind == TDJ_CUE_RECALL && command.flag == TDJ_CUE_RECALL_PARK_SLICING;
    unsigned capacity = STANDARD_COMMAND_CAPACITY;
    if (stops_playback)
        capacity = COMMAND_CAPACITY;
    else if (touch_lift || slicing_hotcue_lift)
        capacity = CONTACT_RELEASE_COMMAND_CAPACITY;
    if (pending_command_count(e, write) >= capacity - 1)
        return false;
    e->commands[write] = command;
    atomic_store_explicit(&e->command_write, next, memory_order_release);
    return true;
}

bool tdj_submit(tdj_engine *e, tdj_command command) {
    if (command.id >> 63)
        return false;
    /* Validation can scan an adaptive map; keep that work outside the producer critical section. */
    if ((command.kind == TDJ_ADAPTIVE_GRID || command.kind == TDJ_LOAD) && command.beatgrid.count &&
        !tdj_beatgrid_validate(command.beatgrid, UINT64_MAX))
        return false;
    pthread_mutex_lock(&e->command_producer_lock);
    bool accepted = submit_locked(e, command);
    pthread_mutex_unlock(&e->command_producer_lock);
    return accepted;
}

uint64_t tdj_submit_hardware_mixer(tdj_engine *e, int32_t deck_index, int32_t parameter, double value) {
    if (!e || deck_index < 0 || deck_index > 1 || !isfinite(value))
        return 0;
    /* Headphone-only controls do not touch playback ownership or recovery. */
    if (parameter == TDJ_MIX_CUE_TOGGLE) {
        if (value != 0) return 0;
    } else if (parameter == TDJ_MIX_CUE || parameter == TDJ_MIX_CUE_BLEND) {
        if (value < 0 || value > 1) return 0;
    } else {
        return 0;
    }
    tdj_command command = {0};
    command.kind = TDJ_MIXER;
    command.deck = deck_index;
    command.flag = parameter;
    command.value = value;
    pthread_mutex_lock(&e->command_producer_lock);
    /* Native hardware IDs occupy a disjoint namespace from Swift source/preparation IDs. */
    if (e->hardware_command_sequence >= (UINT64_MAX >> 1)) {
        pthread_mutex_unlock(&e->command_producer_lock);
        return 0;
    }
    command.id = (UINT64_C(1) << 63) | (e->hardware_command_sequence + 1);
    bool accepted = submit_locked(e, command);
    if (accepted)
        e->hardware_command_sequence += 1;
    pthread_mutex_unlock(&e->command_producer_lock);
    return accepted ? command.id : 0;
}

uint64_t tdj_hardware_completed_command(const tdj_engine *e) {
    return atomic_load_explicit(&e->hardware_completed_sequence, memory_order_acquire);
}
uint64_t tdj_hardware_failed_command(const tdj_engine *e) {
    return atomic_load_explicit(&e->hardware_failed_sequence, memory_order_acquire);
}

static bool message(tdj_engine *e, uint64_t id, uint64_t generation, int status, double cold_slice_deadline,
                    const tdj_play_retry *cold_play) {
    unsigned write = atomic_load_explicit(&e->message_write, memory_order_relaxed);
    unsigned next = (write + 1) % MESSAGE_CAPACITY;
    if (next == atomic_load_explicit(&e->message_read, memory_order_acquire))
        return false;
    e->messages[write] = (tdj_message){id, generation, status, cold_slice_deadline,
                                      cold_play ? *cold_play : (tdj_play_retry){0}};
    atomic_store_explicit(&e->message_write, next, memory_order_release);
    return true;
}
bool tdj_read_message(tdj_engine *e, tdj_message *out) {
    unsigned read = atomic_load_explicit(&e->message_read, memory_order_relaxed);
    if (read == atomic_load_explicit(&e->message_write, memory_order_acquire))
        return false;
    *out = e->messages[read];
    atomic_store_explicit(&e->message_read, (read + 1) % MESSAGE_CAPACITY, memory_order_release);
    return true;
}

// Resolve the smallest beat-phase correction against the current render clock.
// The active loop and file are hard bounds. No command state changes on failure.
static bool nearest_sync_position(deck *d, double beat, double *position) {
    if (!d->asset || !isfinite(d->bpm) || d->bpm <= 0)
        return false;
    double period = 60 * d->asset->rate / d->bpm;
    double low = d->loop_enabled ? fmax(0, d->loop_start) : 0;
    double high = d->loop_enabled ? fmin(d->asset->frames, d->loop_end) : d->asset->frames;
    if (!isfinite(beat) || !isfinite(period) || period <= 0 || !(low < high))
        return false;
    double candidate;
    if (d->map.count) {
        double phase = d->map.downbeat + beat - floor(beat);
        double first = ceil(deck_beat(d, low) - phase), last = ceil(deck_beat(d, high) - phase) - 1;
        double nearest = floor(deck_beat(d, d->position) - phase + 0.5);
        if (first > last)
            return false;
        candidate = deck_frame(d, phase + fmax(first, fmin(last, nearest)));
        if (!isfinite(candidate) || candidate < low || candidate >= high)
            return false;
    } else {
        double origin = d->anchor + (d->downbeat + beat - floor(beat)) * period;
        double first = ceil((low - origin) / period), last = ceil((high - origin) / period) - 1;
        double nearest = floor((d->position - origin) / period + 0.5);
        if (!isfinite(origin) || !isfinite(first) || !isfinite(last) || !isfinite(nearest) || first > last)
            return false;
        double index = fmax(first, fmin(last, nearest));
        candidate = origin + index * period;
        if (candidate < low && index < last)
            candidate = origin + (++index) * period;
        if (candidate >= high && index > first)
            candidate = origin + (--index) * period;
        if (!isfinite(candidate) || candidate < low || candidate >= high)
            return false;
    }
    *position = candidate;
    return true;
}

// Align a playing deck to the render clock when the control requests phase alignment.
static bool align_synced_position(deck *d, double beat) {
    if (d->state != TDJ_PLAYING || !d->synced || d->bpm <= 0 || d->touch_active || d->braking || d->performance_rate != 1)
        return true;
    if (nearest_sync_position(d, beat, &d->position))
        return true;
    // A short active loop can span less than one beat. Align when that effect ends.
    return d->loop_enabled;
}

static bool can_park_starved_stream(const deck *d) {
    return d->state == TDJ_PLAYING && !d->touch_active && !d->braking && d->performance_rate == 1;
}

static void resume_starved_stream(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    if (!d->stream_starved)
        return;
    if (!can_park_starved_stream(d)) {
        d->stream_starved = false;
        return;
    }
    // Refill the missing position before considering a phase-aligned return.
    // This prevents replaying a cached fragment that ends at the same gap.
    tdj_stream_request required;
    if (deck_request(e, d, e->bpm, false, &required) <= 0 || !tdj_stream_covers(d->asset, &required))
        return;
    deck aligned = *d;
    if (!align_synced_position(&aligned, beat_now(e)))
        return;
    if (aligned.position != d->position &&
        (deck_request(e, &aligned, e->bpm, false, &required) <= 0 || !tdj_stream_covers(d->asset, &required)))
        return;
    d->position = aligned.position;
    if (!d->loop_enabled)
        d->continuing = d->position;
    d->stream_starved = false;
    // The stretcher may have consumed missing input before the hold.
    reset_deck_keylock(e, index);
}

static void cancel_recovery(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    d->recovery_armed = false;
    d->recovery_active = false;
    d->recovery_mix = false;
    d->recovery_mixing = false;
    deck *other = &e->decks[(index ^ 1)];
    if (other->recovery_mix) {
        other->recovery_mix = false;
        other->recovery_mixing = false;
    }
}

static uint64_t deck_ticket(const tdj_command *c, int i) {
    switch (i) {
    case 0: return c->preparation_ticket;
    case 1: return c->preparation_ticket_b;
    case 2: return c->preparation_ticket_c;
    default: return c->preparation_ticket_d;
    }
}
static uint64_t tempo_generation(tdj_command c, int i) {
    switch (i) {
    case 0: return c.generation;
    case 1: return c.preparation_generation_b;
    case 2: return c.preparation_generation_c;
    default: return c.preparation_generation_d;
    }
}
static void queue_grid_reset_alignment(tdj_engine *e, int index, deck *proposed, uint64_t command) {
    if (proposed->state != TDJ_PLAYING || !proposed->synced || proposed->touch_active ||
        proposed->braking || proposed->performance_rate != 1 || proposed->jump_pending || proposed->loop_rolling ||
        !deck_audible_in_mix(&e->mix, index, mixer_current_crossfader_response(&e->mix)) ||
        !has_audible_reference(e, index, true))
        return;

    double low = proposed->loop_enabled ? proposed->loop_start : 0;
    double high = proposed->loop_enabled ? proposed->loop_end : proposed->asset->frames;
    double projected = deck_beat(proposed, proposed->position) - proposed->downbeat;
    tdj_synced_play_entry plan = tdj_grid_reset_alignment_plan(
        projected, beat_now(e), deck_beat(proposed, low) - proposed->downbeat,
        deck_beat(proposed, high) - proposed->downbeat, proposed->loop_enabled);
    double target = deck_frame(proposed, plan.source_beat + proposed->downbeat);
    if (proposed->loop_enabled && isfinite(target))
        target = frame_in_loop(proposed, target);
    if (!(target >= low && target < high))
        return;

    proposed->jump_frame = target;
    proposed->jump_beat = plan.reference_beat;
    proposed->jump_pending = true;
    proposed->jump_kind = JUMP_GRID_RESET;
    proposed->jump_request_frame = e->frame;
    proposed->splice_command = command;
    proposed->jump_loop = false;
    proposed->pending_stutter.count = 0;
}

static int prepare_grid_clock(tdj_engine *e, const tdj_command *c, double *master, bool *keep_source) {
    *master = e->bpm;
    *keep_source = false;
    if (c->value3 != TDJ_GRID_EDIT_BEAT_FIX_TEMPO || !(beat_fix_clock_decks(e) & (1u << c->deck)))
        return TDJ_OK;
    double tempo = e->bpm / e->decks[c->deck].bpm * c->value;
    if (!isfinite(tempo) || tempo <= 0 || tempo > 1000)
        return TDJ_INVALID;
    for (int i = 0; i < e->deck_count; ++i) {
        deck *d = &e->decks[i];
        if (i != c->deck && !c->grid_peer_generations[i] && d->asset && d->keylock && d->synced &&
            d->bpm > 0 && !supported_deck_keylock(d, tempo))
            return TDJ_KEYLOCK_RANGE;
    }
    *master = tempo;
    *keep_source = true;
    return TDJ_OK;
}

static void commit_grid_clock(tdj_engine *e, double master) {
    if (master == e->bpm)
        return;
    advance_clock_epoch(e);
    rebase_scratch_flux_clocks(e, master, false);
    clear_loop_exit_clocks(e);
    e->bpm = master;
    e->master_chosen = true;
}

static int prepare_grid_edit(tdj_engine *e, const tdj_command *c, int index, deck *proposed, bool *reanchor,
                             double master, bool keep_source) {
    deck *d = &e->decks[index];
    if (!isfinite(c->value) || c->value <= 0 || !isfinite(c->value2) || c->flag < 0 || c->flag > 3)
        return TDJ_INVALID;
    if (d->keylock && d->synced && !supported_keylock_rate(master / c->value))
        return TDJ_KEYLOCK_RANGE;
    *proposed = *d;
    proposed->bpm = c->value;
    if (proposed->bpm != d->bpm)
        proposed->held_stutter_rate = 0;
    proposed->map.count = 0;
    proposed->anchor = c->value2;
    proposed->downbeat = c->flag;
    *reanchor = false;
    if (keep_source)
        return TDJ_OK;
    if (c->value3 == TDJ_GRID_EDIT_RESET) {
        if (index == c->deck)
            queue_grid_reset_alignment(e, index, proposed, c->id);
        return TDJ_OK;
    }
    bool editor = c->value3 == TDJ_GRID_EDIT_PHASE || c->value3 == TDJ_GRID_EDIT_TEMPO ||
                  c->value3 == TDJ_GRID_EDIT_BEAT_FIX_TEMPO;
    if (editor && d->bpm > 0 && !d->map.count)
        *reanchor = align_grid_edit(e, index, d, proposed, c->value3 == TDJ_GRID_EDIT_PHASE);
    else if (d->state == TDJ_PLAYING && !align_synced_position(proposed, beat_now(e)))
        return TDJ_ALIGNMENT_UNAVAILABLE;
    return TDJ_OK;
}

static void commit_grid_edit(tdj_engine *e, int index, const deck *proposed, bool reanchor) {
    deck *d = &e->decks[index];
    d->held_stutter_rate = proposed->held_stutter_rate;
    if (d->position != proposed->position) {
        d->position = proposed->position;
        reset_deck_keylock(e, index);
        transition_request(e, index, 0);
    }
    if (proposed->jump_pending && !d->jump_pending) {
        d->jump_frame = proposed->jump_frame;
        d->jump_beat = proposed->jump_beat;
        d->jump_pending = true;
        d->jump_kind = proposed->jump_kind;
        d->jump_request_frame = proposed->jump_request_frame;
        d->splice_command = proposed->splice_command;
        d->jump_loop = false;
        d->pending_stutter.count = 0;
    }
    d->continuing = proposed->continuing;
    d->grid_click_position_valid = false;
    d->map.count = 0;
    d->map_dirty_banks = SNAPSHOT_ALL_BANKS;
    d->bpm = proposed->bpm;
    d->anchor = proposed->anchor;
    d->downbeat = proposed->downbeat;
    if (reanchor && !groove_clock_in_use(e)) {
        double clock = beat_now(e);
        double shift = fmod(deck_beat(d, d->position) - d->downbeat - clock, 4);
        if (shift < 0)
            shift += 4;
        if (shift > 1e-9 && shift < 4 - 1e-9)
            anchor_clock(e, clock + shift);
    }
}

static int apply_grid_group(tdj_engine *e, const tdj_command *c) {
    deck proposals[TDJ_DECK_COUNT];
    deck *proposed[TDJ_DECK_COUNT] = {0};
    bool reanchor[TDJ_DECK_COUNT] = {0}, streamed = false;
    for (int i = 0; i < TDJ_DECK_COUNT; ++i) {
        uint64_t generation = i == c->deck ? c->generation : c->grid_peer_generations[i];
        if (generation && (i >= e->deck_count || !e->decks[i].asset || e->decks[i].generation != generation))
            return TDJ_STALE;
    }
    double master;
    bool keep_source;
    int clock_status = prepare_grid_clock(e, c, &master, &keep_source);
    if (clock_status != TDJ_OK)
        return clock_status;
    for (int i = 0; i < e->deck_count; ++i) {
        if (i != c->deck && !c->grid_peer_generations[i])
            continue;
        proposed[i] = &proposals[i];
        int status = prepare_grid_edit(e, c, i, proposed[i], &reanchor[i], master, keep_source);
        if (status != TDJ_OK)
            return status;
        streamed |= proposed[i]->asset->stream != NULL;
        status = stream_validate_change(e, i, proposed[i], master, deck_ticket(c, i), proposed[i]->generation, false);
        if (status != TDJ_OK)
            return status;
    }
    if (streamed || master != e->bpm) {
        int status = future_capacity(e, proposed, e->deck_count, master, 0);
        if (status != TDJ_OK)
            return status;
    }
    for (int i = 0; i < e->deck_count; ++i) {
        if (!proposed[i])
            continue;
        commit_grid_edit(e, i, proposed[i], reanchor[i]);
        cancel_recovery(e, i);
        add_claim(e, e->decks[i].asset, deck_ticket(c, i), (unsigned)i, false);
    }
    commit_grid_clock(e, master);
    return TDJ_OK;
}

static bool retire_playing_voice(tdj_engine *e, int index, deck *d) {
    dry_transition *transition = &e->transitions[index];
    if (d->state != TDJ_PLAYING || !transition->playing || d->braking || d->performance_rate != 1 ||
        d->ordinary_freeze || d->terminal_flux_end || transition->pending || transition->remaining ||
        transition->hotcue.length || transition->hotcue.hold_cue || transition->press_tail.length ||
        transition->preview_fade || transition->preview_started || transition->prepared_varispeed ||
        transition->stripe_reference_active)
        return false;
    hotcue_transition tail = playing_voice_tail(e, index);
    if (!tail.read_outgoing && tail.tail_count != tail.length)
        return false;
    tail.stop_step = d->asset->rate / e->rate * source_rate(e, d);
    if (tail.read_outgoing && d->loop_enabled)
        tail.stop_seam_length = loop_seam_length(e, d, tail.stop_step);
    transition->press_tail = tail;
    transition->playing = false;
    return true;
}

static bool can_drag_pad_preview(const deck *d) {
    return d->state == TDJ_PLAYING && d->touch_active && !d->touch_was_playing &&
           !d->ordinary_freeze && !d->loop_enabled && d->touch_end <= 0 && !d->jump_pending &&
           !d->braking && !d->s2mk2_scratch;
}

static void start_pad_preview_drag(tdj_engine *e, int index, deck *d, double first, uint64_t waited) {
    hotcue_transition tail = playing_voice_tail(e, index);
    if (waited) {
        // Keep the pad audible during the wait, then use the remaining fade time.
        unsigned remaining = waited < tail.length ? tail.length - (unsigned)waited : 0;
        unsigned minimum = transport_edge_frames(e);
        tail.length = remaining > minimum ? remaining : minimum;
        tail.continuous = true;
    }
    d->position = first;
    reposition_pad_preview(e, index, 1, pad_preview_cache(e, index));
    d->pad_preview_drag = true;
    dry_transition *transition = &e->transitions[index];
    transition->scratch = (scratch_filter){0};
    scratch_filter_update(&transition->scratch, source_rate(e, d), e->rate, true);
    transition->motion = (scratch_motion){.gain = SCRATCH_GAIN_ONE};
    if (tail.read_outgoing || tail.tail_count >= tail.length) {
        transition->pending = false;
        transition->remaining = 0;
        transition->hotcue = tail;
    }
}

static int begin_pad_preview_drag(tdj_engine *e, const tdj_command *c, deck *d) {
    dry_transition *transition = &e->transitions[c->deck];
    if (!can_drag_pad_preview(d) || d->pad_preview_drag || transition->pad_scratch_waiting || d->performance_rate != 1 ||
        d->vocal_mode || stem_active(d))
        return TDJ_OK;
    double rate = d->asset->rate;
    double speed = source_rate(e, d);
    if (fabs(speed - 1) > 1e-12 && (d->map.count || d->groove.mode))
        return TDJ_OK;
    double report = tdj_prepared_hotcue_report(d->position, 0, 0, rate, speed, d->keylock, false);
    if (d->bpm > 0)
        report = deck_frame(d, round(deck_beat(d, report) * 4096) / 4096);
    if (!isfinite(report))
        return TDJ_OK;
    double first = (round(report * 44100 / rate) - 255) * rate / 44100;
    if (first >= d->asset->frames)
        return TDJ_OK;
    if (first >= 0 && e->rate > 44100 && !d->map.count && !d->groove.mode) {
        // Keep the scratch read on the reference contact clock at the first output sample.
        double contact = (double)e->frame * 44100 / e->rate;
        double aligned = first + (contact - round(contact)) * (rate / 44100) * speed;
        if (aligned >= 0 && aligned < d->asset->frames)
            first = aligned;
    }
    deck proposed = *d;
    proposed.position = fmax(0, first);
    int status = stream_validate(e, c->deck, &proposed, e->bpm, c->preparation_ticket, c->generation);
    if (status != TDJ_OK)
        return status;

    if (first < 0) {
        transition->pad_scratch_waiting = true;
        transition->pad_scratch_wait_started = e->frame;
        transition->motion = (scratch_motion){.last_position = first};
    } else {
        start_pad_preview_drag(e, c->deck, d, first, 0);
    }
    return TDJ_OK;
}

static void advance_pad_preview_scratch(tdj_engine *e, int index, deck *d, unsigned frames) {
    dry_transition *transition = &e->transitions[index];
    if (d->jump_pending)
        return;
    scratch_motion *motion = &transition->motion;
    if (!can_drag_pad_preview(d) || d->performance_rate != 1 || d->vocal_mode || stem_active(d) ||
        motion->last_position >= d->asset->frames) {
        transition->pad_scratch_waiting = false;
        return;
    }
    if (motion->last_position >= 0) {
        deck proposed = *d;
        proposed.position = motion->last_position;
        if (stream_validate_change(e, index, &proposed, e->bpm, 0, d->generation, false) == TDJ_OK) {
            start_pad_preview_drag(e, index, d, proposed.position, e->frame - transition->pad_scratch_wait_started);
            return;
        }
    }
    // Keep the pad voice audible while the scratch read skips this segment.
    double speed = source_rate(e, d);
    if (motion->last_position < 0) {
        // TDJ1 rounds the skipped span on the 44.1 kHz scratch clock.
        double scale = d->asset->rate / 44100;
        float step = (float)(44100 / e->rate * speed);
        double cursor = round(motion->last_position / scale);
        motion->last_position = (cursor + roundf(step * frames) + 4) * scale;
    } else {
        float step = (float)(d->asset->rate / e->rate * speed);
        motion->last_position += frames * (double)step;
    }
}

static void stop_deck_playback(tdj_engine *e, int index, deck *d) {
    dry_transition *transition = &e->transitions[index];
    transition->queued_waveform = false;
    transition->pad_scratch_waiting = false;
    bool preview_waits_for_file = prepared_hotcue_waits_for_file(transition, d->position, e->frame);
    if (d->state == TDJ_PLAYING && e->frame > d->last_start && !preview_waits_for_file) {
        d->stopped_report_frame = 0;
        if (!d->synced && !d->map.count && !d->stream_failed && !d->braking && !d->touch_active &&
            d->performance_rate == 1 && d->position >= 0 && d->position < d->asset->frames) {
            d->stopped_report = d->keylock ? round(d->position * 44100 / d->asset->rate) * d->asset->rate / 44100
                : tdj_prepared_hotcue_report(d->position, 0, 0, d->asset->rate, source_rate(e, d), false, false);
            d->stopped_report_frame = e->frame;
        }
    }
    if (!d->touch_active)
        retire_playing_voice(e, index, d);
    release_saved_loop_cache(e, index);
    release_stripe_reference(e, index);
    brake_clear(e, index);
    d->hotcue_loop_tail = false;
    if (preview_waits_for_file)
        d->position = d->loop_start;
    if (transition->hotcue.length || transition->hotcue.hold_cue || preview_waits_for_file || transition->prepared_varispeed)
        transition_request(e, index, 0);
    d->state = TDJ_PAUSED;
    stop_terminal_flux_tail(e, index);
    d->stopped_slice_contact = d->touch_active && d->slice_play_promoted &&
        d->loop_enabled && !d->ordinary_freeze;
    d->touch_active = false;
    d->scratch_resume_at = 0;
    d->ordinary_freeze = false;
    d->slice_play_preparing = false;
    d->slice_play_promoted = false;
    d->touch_end = 0;
    d->stutter.count = d->pending_stutter.count = 0;
    d->jump_pending = false;
    d->pending_touch_rate_valid = false;
    d->pending_touch_restore_loop = false;
    set_performance_rate(e, index, 1, false);
    d->scratch_keylock_return = false;
    d->keylock_enable_pending = false;
    d->continuing = d->position;
    if (!any_deck_active(e)) {
        advance_clock_epoch(e);
        e->running = false;
    }
}

static int apply(tdj_engine *e, tdj_command c, double *cold_slice_deadline, tdj_play_retry *cold_play) {
    if (c.kind == TDJ_PAD_GAIN) {
        if (!isfinite(c.value) || c.value < 0 || c.value > 1)
            return TDJ_INVALID;
        ramp_set(&e->auxiliary.pad_gain, c.value, e->mix.smoothing);
        return TDJ_OK;
    }
    if (c.kind == TDJ_PAD_LOAD || c.kind == TDJ_PAD_PLAY) {
        if (c.deck < 0 || c.deck >= TDJ_PAD_COUNT)
            return TDJ_INVALID;
        pad_voice *pad = &e->auxiliary.pads[c.deck];
        uint32_t bit = UINT32_C(1) << c.deck;
        if (c.kind == TDJ_PAD_LOAD) {
            if (c.asset && (c.asset->stream || !c.asset->samples || !c.generation))
                return TDJ_INVALID;
            if (pad->asset)
                message(e, 0, pad->generation, TDJ_RETIRED, NAN, NULL);
            pad_transition(pad, e->rate);
            pad->asset = c.asset;
            pad->generation = c.generation;
            pad->reading = false;
            if (!pad->tail_remaining)
                e->auxiliary.playing &= ~bit;
        } else {
            if (!pad->asset || pad->generation != c.generation)
                return TDJ_STALE;
            pad_transition(pad, e->rate);
            pad->position = 0;
            pad->reading = c.flag != 0;
            if (pad->reading || pad->tail_remaining)
                e->auxiliary.playing |= bit;
            else
                e->auxiliary.playing &= ~bit;
        }
        return TDJ_OK;
    }
    if (c.kind == TDJ_FX) {
        int slot = (c.flag & ~TDJ_FX_DOTTED_DELAY) >> 8, kind = c.flag & 127;
        if (!valid_deck_command(e, c.deck) || slot < 0 || slot > 2 || kind < 0 || kind >= TDJ_EFFECT_COUNT ||
            !isfinite(c.value) || c.value < 0 || c.value > 1 || !isfinite(c.value2) || c.value2 < 0 || c.value2 > 1 ||
            (c.value3 != 0 && c.value3 != 1))
            return TDJ_INVALID;
        performance_fx *f = &e->effects[c.deck][slot];
        bool enabled = c.value3 != 0;
        bool changed_kind = f->kind != kind;
        bool was_enabled = !changed_kind && f->enabled;
        bool reengaging = enabled && !was_enabled;
        if (changed_kind || (kind == TDJ_EFFECT_DELAY && reengaging && !f->dormant))
            fx_reset(f);
        if (kind == TDJ_EFFECT_REVERB)
            fx_set_room_feed(f, enabled, c.value2);
        f->kind = kind;
        f->x = c.value;
        f->y = c.value2;
        f->enabled = enabled;
        f->free_delay = (c.flag & TDJ_FX_FREE_DELAY) != 0;
        f->dotted_delay = kind == TDJ_EFFECT_DELAY && (c.flag & TDJ_FX_DOTTED_DELAY) != 0;
        if (kind == TDJ_EFFECT_DELAY) {
            if (reengaging)
                ramp_set(&f->delay_feed, 1, f->smoothing);
            else if (!enabled && was_enabled) {
                // Close the feed on lift. Return the repeats already in the ring.
                f->delay_tail_frames = (unsigned)(20 * e->rate);
                ramp_set(&f->delay_feed, 0, f->smoothing);
            }
        }
        if (kind == TDJ_EFFECT_FLANGER || kind == TDJ_EFFECT_GATER || kind == TDJ_EFFECT_BEATMASHER ||
            kind == TDJ_EFFECT_DIGITAL_LOFI) {
            ramp_set(&f->wet, 0, 0);
        } else if (kind == TDJ_EFFECT_REVERSE_GRAIN || kind == TDJ_EFFECT_TRANSPOSE_STRETCH) {
            if (changed_kind)
                ramp_set(&f->wet, 0, 0);
        } else if (fx_is_dedicated_filter(kind)) {
            if (changed_kind)
                ramp_set(&f->wet, 0, 0);
            fx_filter_enable(&f->wet, e->rate, enabled);
        } else if (kind != TDJ_EFFECT_DELAY || enabled || changed_kind) {
            double amount = kind == TDJ_EFFECT_ICEVERB ? fmin(0.5, f->y) : f->y;
            ramp_set(&f->wet, enabled ? amount : 0, e->mix.smoothing);
        }
        return TDJ_OK;
    }
    if (c.kind == TDJ_FILTER_SET) {
        int fields = TDJ_FILTER_POSITION | TDJ_FILTER_RESONANCE | TDJ_FILTER_ENABLE;
        if (!valid_deck_command(e, c.deck) || !c.flag || (c.flag & ~fields) ||
            ((c.flag & TDJ_FILTER_POSITION) && !(c.value >= -1 && c.value <= 1)) ||
            ((c.flag & TDJ_FILTER_RESONANCE) && !(c.value2 >= 0 && c.value2 <= 1)) ||
            ((c.flag & TDJ_FILTER_ENABLE) && c.value3 != 0 && c.value3 != 1))
            return TDJ_INVALID;
        mixer_deck *d = &e->mix.decks[c.deck];
        if (c.flag & TDJ_FILTER_POSITION)
            d->filter_x = c.value;
        if (c.flag & TDJ_FILTER_RESONANCE)
            d->filter_y = c.value2;
        if (c.flag & TDJ_FILTER_ENABLE)
            d->filter_enabled = c.value3 != 0;
        channel_filter_target(&d->filter, d->filter_x, d->filter_y, d->filter_enabled);
        return TDJ_OK;
    }
    if (c.kind == TDJ_EQ_SET) {
        const int bands = TDJ_EQ_LOW | TDJ_EQ_MID | TDJ_EQ_HIGH;
        if (!valid_deck_command(e, c.deck) || !c.flag || (c.flag & ~bands) ||
            ((c.flag & TDJ_EQ_LOW) && !(c.value >= 0 && c.value <= 2)) ||
            ((c.flag & TDJ_EQ_MID) && !(c.value2 >= 0 && c.value2 <= 2)) ||
            ((c.flag & TDJ_EQ_HIGH) && !(c.value3 >= 0 && c.value3 <= 2)))
            return TDJ_INVALID;
        deck_eq *eq = &e->mix.decks[c.deck].eq;
        if (c.flag & TDJ_EQ_LOW)
            eq_set_band(&eq->low, c.value);
        if (c.flag & TDJ_EQ_MID)
            eq_set_band(&eq->mid, c.value2);
        if (c.flag & TDJ_EQ_HIGH)
            eq_set_band(&eq->high, c.value3);
        return TDJ_OK;
    }
    if (c.kind == TDJ_MIXER) {
        if (!isfinite(c.value) || !valid_deck_command(e, c.deck))
            return TDJ_INVALID;
        mixer *m = &e->mix;
        mixer_deck *d = &m->decks[c.deck];
        if (c.flag == TDJ_MIX_CUE_TOGGLE) {
            if (c.value != 0)
                return TDJ_INVALID;
            c.value = d->cue.target == 0 ? 1 : 0;
            c.flag = TDJ_MIX_CUE;
        }
        ramp *r = NULL;
        eq_band *band = NULL;
        double *output = NULL;
        double lower = 0, upper = 1;
        switch (c.flag) {
        case TDJ_MIX_CROSSFADE:
            r = &m->crossfader;
            break;
        case TDJ_MIX_MASTER:
            output = &m->master.target;
            break;
        case TDJ_MIX_MONITOR:
            output = &m->monitor.target;
            break;
        case TDJ_MIX_CUE_BLEND:
            output = &m->cue_mix;
            break;
        case TDJ_MIX_VOLUME:
            r = &d->volume;
            break;
        case TDJ_MIX_GAIN:
            output = &d->gain.target;
            upper = 4;
            break;
        case TDJ_MIX_LOW:
            band = &d->eq.low;
            upper = 2;
            break;
        case TDJ_MIX_MID:
            band = &d->eq.mid;
            upper = 2;
            break;
        case TDJ_MIX_HIGH:
            band = &d->eq.high;
            upper = 2;
            break;
        case TDJ_MIX_CUE:
            output = &d->cue.target;
            break;
        case TDJ_MIX_FILTER_X:
            lower = -1;
            break;
        case TDJ_MIX_FILTER_Y:
            break;
        case TDJ_MIX_FILTER_ENABLED:
            break;
        case TDJ_MIX_CROSSFADE_ASSIGNMENT:
            if (c.value != -1 && c.value != 0 && c.value != 1)
                return TDJ_INVALID;
            r = &d->crossfader_assignment;
            lower = -1;
            break;
        default:
            return TDJ_INVALID;
        }
        if (c.value < lower || c.value > upper)
            return TDJ_INVALID;
        if ((c.flag == TDJ_MIX_CUE || c.flag == TDJ_MIX_FILTER_ENABLED) && c.value != 0 && c.value != 1)
            return TDJ_INVALID;
        if (r)
            ramp_set(r, c.value, m->smoothing);
        else if (band)
            eq_set_band(band, c.value);
        else if (output)
            *output = c.flag == TDJ_MIX_CUE ? 0.85 * c.value : c.value;
        else {
            if (c.flag == TDJ_MIX_FILTER_X)
                d->filter_x = c.value;
            if (c.flag == TDJ_MIX_FILTER_Y)
                d->filter_y = c.value;
            if (c.flag == TDJ_MIX_FILTER_ENABLED)
                d->filter_enabled = c.value != 0;
            channel_filter_target(&d->filter, d->filter_x, d->filter_y, d->filter_enabled);
        }
        return TDJ_OK;
    }
    if (c.kind == TDJ_TEMPO) {
        if (!isfinite(c.value) || c.value <= 0 || c.value > 1000)
            return TDJ_INVALID;
        deck *reference = NULL;
        if (c.flag == 1) {
            if (!valid_deck_command(e, c.deck))
                return TDJ_INVALID;
            reference = &e->decks[c.deck];
            if (!reference->asset || reference->generation != c.reference_generation || reference->bpm <= 0)
                return TDJ_UNRESOLVED;
        }
        for (int i = 0; i < e->deck_count; ++i) {
            deck *d = &e->decks[i];
            if (d->asset && d->keylock && d->synced && d->bpm > 0 && !supported_deck_keylock(d, c.value))
                return TDJ_KEYLOCK_RANGE;
        }
        saved_loop_tempo_change changes[TDJ_DECK_COUNT] = {0};
        saved_loop_tempo_queue next_changes[TDJ_DECK_COUNT] = {0};
        for (int i = 0; i < e->deck_count; i++) {
            deck *d = &e->decks[i];
            if (!d->asset)
                continue;
            uint64_t ticket = deck_ticket(&c, i);
            uint64_t generation = tempo_generation(c, i);
            if (ticket && generation != d->generation)
                return TDJ_STALE;
            changes[i] = plan_saved_loop_tempo_change(e, i, deck_source_rate(d, c.value), c.value, &next_changes[i]);
            deck proposed;
            if (changes[i].deadline || d->tempo_change.deadline) {
                proposed = *d;
                proposed.tempo_change = changes[i];
                proposed.queued_tempo_changes = next_changes[i];
                d = &proposed;
            }
            double reserve_tempo = keeps_stutter_rate_during_tempo_edit(d) ? fmax(e->bpm, c.value) : c.value;
            int status = stream_validate(e, i, d, reserve_tempo, ticket, d->generation);
            if (status != TDJ_OK)
                return status;
        }
        scratch_flux_clock old_clock = scratch_flux_master_clock(e);
        advance_clock_epoch(e);
        bool replace_phase = false;
        if (reference) {
            loop_recorder *r = atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire);
            bool keep_phase = r && (r->armed || r->recording || r->playing);
            for (int i = 0; i < e->deck_count; ++i)
                if (i != c.deck && e->decks[i].synced && deck_active(&e->decks[i]))
                    keep_phase = true;
            if (!keep_phase) {
                double beat = deck_beat(reference, reference->position)
                    - (reference->map.count ? reference->map.downbeat : reference->downbeat);
                if (isfinite(beat)) {
                    e->epoch_ticks = beat * 60 * e->rate;
                    replace_phase = true;
                }
            }
        }
        rebase_scratch_flux_clocks(e, c.value, replace_phase);
        const double reference_frame = round((double)e->frame * 44100 / e->rate);
        for (int i = 0; i < e->deck_count; ++i) {
            deck *d = &e->decks[i];
            dry_transition *t = &e->transitions[i];
            scratch_flux_clock *clock = &t->loop_exit_clock;
            if (replace_phase)
                clock->bpm = 0;
            else if (d->synced && c.value != e->bpm &&
                     (changes[i].deadline ||
                      (clock->bpm > 0 && (t->saved_loop_audition || d->promoted_exit == PROMOTED_EXIT_QUEUED)))) {
                rebase_saved_loop_clock(clock, old_clock, reference_frame, c.value);
            }
            if ((c.value != e->bpm || replace_phase) && keeps_stutter_rate_during_tempo_edit(d)) {
                // Keep the audible repeat at its current rate until the touch selects another range.
                if (!d->held_stutter_rate)
                    d->held_stutter_rate = source_rate(e, d);
                d->stutter_phase_origin = beat_now(e) - deck_beat(d, d->position);
            } else if (d->synced && !changes[i].deadline)
                note_live_keylock_rate_change(d, d, e->bpm, c.value);
            d->tempo_change = changes[i];
            d->queued_tempo_changes = next_changes[i];
        }
        e->bpm = c.value;
        e->master_chosen = true;
        return TDJ_OK;
    }
    if (c.kind == TDJ_LOOP_RECORDER) {
        if ((c.flag == TDJ_LOOP_REC_RECORD || c.flag == TDJ_LOOP_REC_UNDO) &&
            atomic_load_explicit(&e->loop_export_state, memory_order_acquire) == LOOP_EXPORT_READY)
            return TDJ_ACTIVE_PERFORMANCE;
        loop_recorder *r = atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire);
        if (!r || !atomic_load_explicit(&e->loop_recorder_enabled, memory_order_acquire) ||
            !loop_recorder_control(r, c.flag, c.value, beat_now(e), e->rate, e->bpm))
            return TDJ_INVALID;
        if (r->armed || r->playing) {
            if (!e->running)
                e->epoch_frame = e->frame;
            e->running = true;
        }
        return TDJ_OK;
    }
    if (c.kind == TDJ_PANIC) {
        loop_recorder *r = atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire);
        if (r) {
            if (atomic_load_explicit(&e->loop_export_state, memory_order_acquire) == LOOP_EXPORT_READY) {
                r->playing = false;
                r->mix = (ramp){0};
                atomic_store_explicit(&e->loop_recorder_reset, true, memory_order_release);
            } else {
                loop_recorder_clear(r);
            }
        }
        e->auxiliary.playing = 0;
        tdj_preview_set_generation(e, 0);
        for (int i = 0; i < TDJ_PAD_COUNT; ++i) {
            pad_voice *pad = &e->auxiliary.pads[i];
            pad->reading = false;
            pad->tail_remaining = 0;
            pad->last_l = pad->last_r = 0;
        }
        e->auxiliary.mic_gain = 0;
        tdj_microphone_set_enabled(e, false);
        advance_clock_epoch(e);
        e->running = false;
        for (int i = 0; i < e->deck_count; ++i) {
            deck *d = &e->decks[i];
            if (d->state == TDJ_QUEUED)
                d->position = d->queued_origin;
            if (d->state == TDJ_PLAYING || d->state == TDJ_QUEUED)
                d->state = TDJ_PAUSED;
            stop_terminal_flux_tail(e, i);
            brake_clear(e, i);
            d->hotcue_loop_tail = false;
            const dry_transition *transition = &e->transitions[i];
            if (transition->hotcue.length || transition->hotcue.hold_cue ||
                transition->preview_fade || transition->preview_started)
                transition_request(e, i, 0);
            if (d->loop_rolling)
                d->loop_enabled = d->loop_rolling = false;
            d->grid_click = false;
            d->touch_active = false;
            d->stopped_slice_contact = false;
            d->scratch_resume_at = 0;
            d->slice_play_preparing = false;
            d->stutter.count = d->pending_stutter.count = 0;
            d->jump_pending = false;
            d->performance_rate = 1;
            d->scratch_keylock_return = false;
            d->keylock_enable_pending = false;
            release_deck_claims(e, (unsigned)i);
        }
        return TDJ_OK;
    }
    if (!valid_deck_command(e, c.deck))
        return TDJ_INVALID;
    deck *d = &e->decks[c.deck], *other = &e->decks[(c.deck ^ 1)];
    if (c.kind == TDJ_LOAD) {
        if (d->state == TDJ_PLAYING || d->state == TDJ_QUEUED)
            return TDJ_PROTECTED;
        if (!c.asset || c.flag < 0 || c.flag > (15 | TDJ_LOAD_RESET_IDLE_TEMPO | TDJ_LOAD_FLUX | TDJ_LOAD_INACTIVE_LOOP) ||
            !isfinite(c.value) || c.value < 0 ||
            c.value >= c.asset->frames || !isfinite(c.value2) || c.value2 < 0 || !isfinite(c.value3))
            return TDJ_INVALID;
        bool loop = c.load_loop_start != 0 || c.load_loop_end != 0;
        if (loop && (!isfinite(c.load_loop_start) || !isfinite(c.load_loop_end) || c.load_loop_start < 0 ||
                     c.load_loop_end > c.asset->frames || c.load_loop_end - c.load_loop_start < 1))
            return TDJ_INVALID;
        deck proposed = (deck){.asset = c.asset,
                               .generation = c.generation,
                               .state = TDJ_READY,
                               .synced = (c.flag & 1) != 0,
                               .keylock = (c.flag & 8) != 0,
                               .flux_enabled = (c.flag & TDJ_LOAD_FLUX) != 0,
                               .position = c.value,
                               .loop_enabled = loop && !(c.flag & TDJ_LOAD_INACTIVE_LOOP),
                               .loop_start = c.load_loop_start,
                               .loop_end = c.load_loop_end,
                               .bpm = c.value2,
                               .anchor = c.value3,
                               .downbeat = (c.flag >> 1) & 3,
                               .free_rate = 1,
                               .performance_rate = 1,
                               .continuing = c.value,
                               .stream_fade = 1,
                               .map_dirty_banks = SNAPSHOT_ALL_BANKS};
        if (c.beatgrid.count) {
            if (!tdj_beatgrid_validate(c.beatgrid, c.asset->frames) || c.beatgrid.sample_rate != c.asset->rate ||
                c.value2 <= 0)
                return TDJ_INVALID;
            proposed.map = c.beatgrid;
        }
        bool choose_on_play = !e->running && !e->master_chosen;
        bool reset_tempo = (c.flag & TDJ_LOAD_RESET_IDLE_TEMPO) && !e->running && !any_deck_active(e) &&
                           proposed.bpm > 0 && proposed.bpm <= 1000;
        for (int i = 0; reset_tempo && i < e->deck_count; ++i) {
            deck *existing = &e->decks[i];
            if (i != c.deck && existing->keylock && existing->synced && !supported_deck_keylock(existing, proposed.bpm))
                reset_tempo = false;
        }
        if (proposed.keylock) {
            double master = reset_tempo || choose_on_play ? proposed.bpm : e->bpm;
            if (!supported_deck_keylock(&proposed, master) ||
                (!reset_tempo && !choose_on_play && proposed.synced && proposed.bpm > 0 &&
                 !supported_keylock_rate(master / proposed.bpm)))
                return TDJ_KEYLOCK_RANGE;
        }
        bool already = asset_is_used(e, c.asset, 0, e->deck_count, -1);
        int attachment = tdj_stream_attach(c.asset, e);
        if (attachment != TDJ_OK)
            return attachment;
        if (e->maximum_output_frames)
            tdj_stream_set_maximum_output_frames(c.asset, e->maximum_output_frames);
        tdj_stream_render_begin(c.asset, e->frame);
        double master = reset_tempo || (choose_on_play && proposed.bpm > 0) ? proposed.bpm : e->bpm;
        int status = stream_validate(e, c.deck, &proposed, master, c.preparation_ticket, c.generation);
        if (status != TDJ_OK) {
            if (!already)
                tdj_stream_detach(c.asset, e);
            return status;
        }
        release_deck_claims(e, (unsigned)c.deck);
        if (d->asset) {
            if (c.asset != d->asset && !asset_is_used(e, d->asset, 0, e->deck_count, c.deck))
                tdj_stream_detach(d->asset, e);
            message(e, 0, d->generation, TDJ_RETIRED, NAN, NULL);
        }
        if (c.deck < 2)
            e->paired_frames = e->centred_paired_frames = 0;
        *d = proposed;
        e->transitions[c.deck].hotcue = (hotcue_transition){0};
        e->transitions[c.deck].press_tail.length = 0;
        e->transitions[c.deck].loop_playback_frame = 0;
        e->transitions[c.deck].loop_exit_clock.bpm = 0;
        d->stem_mix = TDJ_STEM_DEFAULT;
        d->stem_sends = UINT32_MAX;
        d->stem_split = false;
        atomic_store_explicit(&e->stem_settings[c.deck], TDJ_STEM_DEFAULT, memory_order_relaxed);
        if (c.deck >= e->deck_count)
            e->deck_count = TDJ_DECK_COUNT;
        if (reset_tempo) {
            e->bpm = master;
            e->master_chosen = true;
        }
        tdj_stream_mark_started(c.asset);
        reset_deck_keylock(e, c.deck);
        mixer_clear_track(&e->mix.decks[c.deck]);
        for (unsigned slot = 0; slot < 3; slot++)
            fx_new_track(&e->effects[c.deck][slot]);
        return TDJ_OK;
    }
    if (!d->asset || c.generation != d->generation)
        return TDJ_STALE;
    if (c.kind == TDJ_EJECT) {
        if (d->state == TDJ_PLAYING || d->state == TDJ_QUEUED)
            return TDJ_PROTECTED;
        release_deck_claims(e, (unsigned)c.deck);
        if (!asset_is_used(e, d->asset, 0, e->deck_count, c.deck))
            tdj_stream_detach(d->asset, e);
        message(e, 0, d->generation, TDJ_RETIRED, NAN, NULL);
        *d = (deck){.map_dirty_banks = SNAPSHOT_ALL_BANKS};
        e->transitions[c.deck].hotcue = (hotcue_transition){0};
        e->transitions[c.deck].press_tail.length = 0;
        if (c.deck < 2)
            e->paired_frames = e->centred_paired_frames = 0;
        reset_deck_keylock(e, c.deck);
        mixer_clear_track(&e->mix.decks[c.deck]);
        for (unsigned slot = 0; slot < 3; slot++)
            fx_new_track(&e->effects[c.deck][slot]);
        return TDJ_OK;
    }
    if (c.kind == TDJ_GRID_METRONOME) {
        if ((c.flag != 0 && c.flag != 1) || (c.flag && (!isfinite(c.value) || d->bpm <= 0)))
            return TDJ_INVALID;
        d->grid_click = c.flag != 0;
        d->grid_click_offset = c.value;
        d->grid_click_position_valid = false;
        d->grid_click_age = 0;
        return TDJ_OK;
    }
    if (d->loop_rolling && (c.kind == TDJ_TOUCH || c.kind == TDJ_RATE || c.kind == TDJ_JUMP ||
                            c.kind == TDJ_LOOP || c.kind == TDJ_SEEK || c.kind == TDJ_BRAKE ||
                            c.kind == TDJ_CUE_RECALL || c.kind == TDJ_GRID))
        return TDJ_ACTIVE_PERFORMANCE;
    if (c.kind == TDJ_RECOVERY_CANCEL) {
        cancel_recovery(e, c.deck);
        return TDJ_OK;
    }
    if (c.kind == TDJ_RECOVERY_REPLAY) {
        if (d->state != TDJ_PLAYING || d->braking || d->loop_enabled || d->touch_active || d->jump_pending ||
            d->performance_rate != 1)
            return TDJ_PROTECTED;
        if (!isfinite(c.value) || !isfinite(c.value2) || c.value < 0 || c.value2 > d->asset->frames ||
            c.value2 - c.value < 1 || d->position >= c.value2 || d->bpm <= 0)
            return TDJ_INVALID;
        deck proposed = *d;
        proposed.recovery_armed = true;
        proposed.recovery_active = false;
        proposed.recovery_start = c.value;
        proposed.recovery_end = c.value2;
        int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        *d = proposed;
        return TDJ_OK;
    }
    if (c.kind == TDJ_RECOVERY_MIX) {
        for (int i = 0; i < e->deck_count; ++i)
            if (i != c.deck && deck_active(&e->decks[i]))
                return TDJ_PROTECTED;
        if (!d->synced || d->bpm <= 0 || d->state != TDJ_PLAYING || d->braking || d->loop_enabled || d->touch_active ||
            d->jump_pending || d->performance_rate != 1)
            return TDJ_PROTECTED;
        if (!other->asset || other->generation != c.preparation_generation_b)
            return TDJ_STALE;
        if (!other->synced)
            return TDJ_PROTECTED;
        mixer_deck *channel = &e->mix.decks[(c.deck ^ 1)];
        double outgoing_side = (c.deck & 1) == 0 ? -1 : 1;
        if (e->mix.decks[c.deck].crossfader_assignment.target != outgoing_side ||
            channel->crossfader_assignment.target != -outgoing_side ||
            channel->volume.target <= 0.001 || channel->gain.target <= 0.001 ||
            (channel->filter_enabled && fabs(channel->filter_x) > 0.99))
            return TDJ_PROTECTED;
        if (other->state == TDJ_PLAYING || other->state == TDJ_QUEUED || other->loop_enabled || other->touch_active ||
            other->jump_pending || other->bpm <= 0)
            return TDJ_PROTECTED;
        if (!isfinite(c.value) || !isfinite(c.value2) || !isfinite(c.value3) || c.value <= d->position ||
            c.value >= c.value2 || c.value2 > d->asset->frames || (d->recovery_armed && c.value2 != d->recovery_end) ||
            c.value3 < 0 || c.value3 >= other->asset->frames)
            return TDJ_INVALID;
        deck proposed = *other;
        proposed.position = c.value3;
        proposed.continuing = c.value3;
        proposed.synced = true;
        proposed.performance_rate = 1;
        double beats = deck_beat(d, c.value2) - deck_beat(d, c.value);
        if (deck_frame(&proposed, deck_beat(&proposed, c.value3) + beats) >= other->asset->frames)
            return TDJ_INVALID;
        if (proposed.keylock && !supported_deck_keylock(&proposed, e->bpm))
            return TDJ_KEYLOCK_RANGE;
        int status = stream_validate(e, (c.deck ^ 1), &proposed, e->bpm, c.preparation_ticket_b, other->generation);
        if (status != TDJ_OK)
            return status;
        *other = proposed;
        reset_deck_keylock(e, c.deck ^ 1);
        if (!d->recovery_armed)
            d->recovery_start = -1;
        d->recovery_armed = true;
        d->recovery_end = c.value2;
        d->recovery_mix = true;
        d->recovery_mix_start = c.value;
        d->recovery_incoming = c.value3;
        d->recovery_incoming_generation = other->generation;
        return TDJ_OK;
    }
    if (c.kind == TDJ_BRAKE) {
        if (c.flag == 1) {
            if (!isfinite(c.value) || c.value < 0.2 || c.value > 5)
                return TDJ_INVALID;
            if (d->state != TDJ_PLAYING)
                return TDJ_UNRESOLVED;
            if (d->scratch_resume_at && !d->jump_pending) {
                d->scratch_resume_at = 0;
                d->touch_active = false;
                d->continuing = d->position;
                set_performance_rate(e, c.deck, 1, false);
            }
            if (d->touch_active || d->performance_rate != 1 || d->jump_pending)
                return TDJ_ACTIVE_PERFORMANCE;
            if (d->braking)
                return TDJ_OK;
            // Capture the audible speed without changing the user's Sync choice.
            d->free_rate = source_rate(e, d);
            d->braking = true;
            d->brake_primed = false;
            d->brake_rate = 1;
            d->brake_seconds = c.value;
            d->brake_strength = d->brake_target_strength = 1;
            return TDJ_OK;
        }
        if (c.flag == 2) {
            if (!isfinite(c.value) || c.value < 0.25 || c.value > 4)
                return TDJ_INVALID;
            if (d->braking)
                d->brake_target_strength = c.value;
            return TDJ_OK;
        }
        if (c.flag == 3) {
            if (!d->braking) {
                if (d->state == TDJ_PAUSED)
                    return start_deck(e, d, c.deck, c.preparation_ticket, c.generation, false, NULL);
                return TDJ_OK;
            }
            deck proposed = *d;
            proposed.braking = false;
            if (!align_synced_position(&proposed, beat_now(e)))
                return TDJ_ALIGNMENT_UNAVAILABLE;
            int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
            if (status != TDJ_OK)
                return status;
            d->position = proposed.position;
            brake_clear(e, c.deck);
            return TDJ_OK;
        }
        return TDJ_INVALID;
    }
    if (c.kind == TDJ_CUE_RECALL && c.flag == 0 && c.value2 > 0 && d->state == TDJ_PLAYING) {
        c.kind = TDJ_LOOP;
        c.flag = TDJ_LOOP_RECALL;
    }
    bool waveform_drop = c.kind == TDJ_TOUCH && c.flag == 0 && c.value == TDJ_TOUCH_WAVEFORM_DROP;
    if (d->braking && !waveform_drop && (c.kind == TDJ_TOUCH || c.kind == TDJ_RATE || c.kind == TDJ_JUMP || c.kind == TDJ_LOOP ||
                       c.kind == TDJ_FLUX || c.kind == TDJ_FREE_RATE || c.kind == TDJ_KEYLOCK || c.kind == TDJ_GRID))
        return TDJ_ACTIVE_PERFORMANCE;
    if (c.kind == TDJ_CUE_RECALL && c.flag == TDJ_CUE_RECALL_PARK_MEMORY) {
        if (!isfinite(c.value) || c.value < 0 || c.value >= d->asset->frames ||
            !isfinite(c.value2) || c.value2 < 0 || c.value2 > d->asset->frames ||
            (c.value2 > 0 && c.value2 - c.value < 1))
            return TDJ_INVALID;
        if (d->state == TDJ_QUEUED || d->touch_active || d->braking || d->slice_play_preparing)
            return TDJ_ACTIVE_PERFORMANCE;
        // Park the stored file position. Play prepares audio when the DJ starts the deck.
        stop_deck_playback(e, c.deck, d);
        d->position = d->continuing = c.value;
        d->stopped_report_frame = 0;
        d->jump_loop = false;
        d->loop_enabled = c.value2 > 0;
        d->loop_start = d->loop_enabled ? c.value : 0;
        d->loop_end = c.value2;
        reset_deck_keylock(e, c.deck);
        return TDJ_OK;
    }
    bool slicing_park = c.kind == TDJ_CUE_RECALL && c.flag == TDJ_CUE_RECALL_PARK_SLICING;
    if (c.kind == TDJ_CUE_RECALL && !slicing_park) {
        bool waiting = waiting_for_slice(d);
        bool replaces_contact = c.flag == TDJ_CUE_RECALL_PREVIEW && d->touch_active && !d->touch_was_playing;
        bool takes_freeze = replaces_contact && c.value2 == 0 && d->ordinary_freeze && !d->loop_enabled;
        bool replaces_slice = takes_freeze || (replaces_contact && c.value2 > 0 && (d->state == TDJ_PLAYING || waiting));
        if (((d->state == TDJ_PLAYING || waiting) && !replaces_slice) || (d->state == TDJ_QUEUED && !takes_freeze))
            return TDJ_UNRESOLVED;
        if ((c.flag != 0 && c.flag != TDJ_CUE_RECALL_PREVIEW) || !isfinite(c.value) || c.value < 0 ||
            c.value >= d->asset->frames || !isfinite(c.value2) ||
            c.value2 < 0 || c.value2 > d->asset->frames || (c.value2 > 0 && c.value2 - c.value < 1) ||
            !isfinite(c.value3) || c.value3 < 0 || c.value3 > 32)
            return TDJ_INVALID;
        if (c.flag == TDJ_CUE_RECALL_PREVIEW) {
            if (d->braking || (d->touch_active && !replaces_slice))
                return TDJ_ACTIVE_PERFORMANCE;
            int status = start_hotcue(e, &c, d, true);
            if (status == TDJ_SOURCE_COLD && takes_freeze && d->state == TDJ_QUEUED)
                stop_deck_playback(e, c.deck, d);
            return status;
        }
        deck proposed = *d;
        proposed.jump_loop = false;
        proposed.jump_pending = false;
        proposed.slice_play_preparing = false;
        bool restarting = d->state == TDJ_ENDED;
        if (restarting) {
            proposed.state = TDJ_PAUSED;
            proposed.continuing = c.value;
        }
        if (c.value2 > 0) {
            if (!restarting && !d->loop_enabled && !d->touch_active)
                proposed.continuing = d->position;
            proposed.loop_start = c.value;
            proposed.loop_end = c.value2;
            proposed.loop_enabled = true;
            proposed.position = c.value;
            proposed.state = TDJ_PAUSED;
        } else {
            proposed.position = c.value;
        }
        int status = start_deck(e, &proposed, c.deck, c.preparation_ticket, c.generation, false, NULL);
        if (status != TDJ_OK)
            return status;
        *d = proposed;
        reset_deck_keylock(e, c.deck);
        transition_request(e, c.deck, 0);
        return TDJ_OK;
    }
    if (c.kind == TDJ_PLAY) {
        if (c.flag == TDJ_PLAY_STOP) {
            if (d->state == TDJ_PLAYING || (d->slice_play_promoted && waiting_for_slice(d)))
                stop_deck_playback(e, c.deck, d);
            return TDJ_OK;
        }
        if (c.flag == TDJ_PLAY_CANCEL_QUEUED && !deck_active(d))
            return TDJ_OK;
        bool preparation_play = c.flag == TDJ_PLAY_SLICE_PREPARATION;
        if (preparation_play && c.value == 0) {
            // A prepared slice can reach the renderer just before Stop.
            bool stops_slice = c.value2 != 0 &&
                               ((d->touch_active && (!d->touch_was_playing || d->slice_play_promoted)) ||
                                (d->ordinary_freeze && d->slice_play_promoted));
            if (d->slice_play_preparing || stops_slice)
                stop_deck_playback(e, c.deck, d);
            return TDJ_OK;
        }
        if (c.flag == TDJ_PLAY_PROMOTE_HOTCUE) {
            if (!isfinite(c.value) || c.value < 0 || c.value >= d->asset->frames ||
                !isfinite(c.value2) || c.value2 < 0 || c.value2 > d->asset->frames ||
                (c.value2 > 0 && c.value2 - c.value < 1) ||
                !isfinite(c.value3) || c.value3 < 0 || c.value3 > 32)
                return TDJ_INVALID;
            if (deck_active(d)) {
                if (!d->touch_active || d->touch_was_playing)
                    return TDJ_ACTIVE_PERFORMANCE;
                if (c.value2 > 0 && slicing_hotcue_tracks_phase(d))
                    d->continuing = d->position;
                d->touch_active = false;
                e->transitions[c.deck].saved_loop_audition = false;
                d->stutter.count = d->pending_stutter.count = 0;
                return TDJ_OK;
            }
            if (d->braking || d->touch_active)
                return TDJ_ACTIVE_PERFORMANCE;
            return start_hotcue(e, &c, d, false);
        }
        if (d->touch_active && d->ordinary_freeze && !d->touch_was_playing) {
            // Play takes ownership of the same position and deadline.
            d->touch_active = false;
            d->slice_play_promoted = true;
            if (d->state == TDJ_PLAYING)
                d->last_start = e->frame;
            return TDJ_OK;
        }
        bool promotes_slice = d->touch_active && !d->touch_was_playing && d->loop_enabled && slice_touch(d);
        bool prepares_slice_play = preparation_play && !d->touch_active && !deck_active(d);
        if (promotes_slice || prepares_slice_play) {
            if (!d->slice_play_preparing) {
                d->continuing = d->position;
                d->touch_loop_frame = frame_in_loop(d, d->position);
            }
            d->slice_play_preparing = prepares_slice_play;
            d->ordinary_freeze = false;
            if (promotes_slice) {
                d->touch_was_playing = true;
                d->slice_play_promoted = true;
                if (d->state == TDJ_PLAYING)
                    d->last_start = e->frame;
            }
            if (!e->running) {
                anchor_clock(e, beat_now(e));
                e->running = true;
            }
            return TDJ_OK;
        }
        if (preparation_play)
            return TDJ_OK;
        if (d->state == TDJ_QUEUED) {
            d->position = d->queued_origin;
            d->target = 0;
            if (d->ordinary_freeze) {
                stop_deck_playback(e, c.deck, d);
            } else {
                d->state = TDJ_PAUSED;
                bool cancels_exit = d->promoted_exit != PROMOTED_EXIT_IDLE;
                if (cancels_exit)
                    d->jump_pending = d->jump_loop = false;
                if (cancels_exit || e->transitions[c.deck].preview_fade || e->transitions[c.deck].preview_started)
                    transition_request(e, c.deck, 0);
                if (!any_deck_active(e)) {
                    advance_clock_epoch(e);
                    e->running = false;
                }
            }
            return TDJ_OK;
        }
        if (d->state == TDJ_PLAYING || waiting_for_slice(d) || d->slice_play_preparing) {
            stop_deck_playback(e, c.deck, d);
            return TDJ_OK;
        }
        if (d->state == TDJ_ENDED) {
            deck restarting = *d;
            restarting.state = TDJ_PAUSED;
            restarting.position = 0;
            restarting.continuing = 0;
            restarting.jump_pending = false;
            restarting.jump_loop = false;
            int status = start_deck(e, &restarting, c.deck, c.preparation_ticket, c.generation, true, cold_play);
            if (status != TDJ_OK)
                return status;
            *d = restarting;
            reset_deck_keylock(e, c.deck);
            transition_request(e, c.deck, 0);
            return TDJ_OK;
        }
        return start_deck(e, d, c.deck, c.preparation_ticket, c.generation, true, cold_play);
    }
    if (c.kind == TDJ_TOUCH && c.flag == 0 && c.value == TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG)
        return begin_pad_preview_drag(e, &c, d);
    if (c.kind == TDJ_TOUCH && c.flag == 0 && c.value == TDJ_TOUCH_RESTART_PAD_PREVIEW) {
        if (!can_drag_pad_preview(d))
            return TDJ_OK;
        // TDJ1 projects the current voice to a 512-frame lookahead on its 44.1 kHz clock.
        double step_ticks = trunc((float)e->bpm * (float)(512.0 * 4096 / 44100) / 60.0);
        double deadline = (floor(beat_now(e) * 4096) + step_ticks) / 4096;
        uint64_t output = output_frame_for_beat(e, deadline, true);
        double elapsed = output > e->frame ? (double)(output - e->frame) : 0;
        double speed = source_rate(e, d);
        dry_transition *transition = &e->transitions[c.deck];
        bool scratch_waiting = transition->pad_scratch_waiting;
        bool dragging = d->pad_preview_drag || scratch_waiting;
        saved_loop_cache *slot = dragging && d->keylock ? pad_preview_cache(e, c.deck) : NULL;
        bool stretched = dragging && d->keylock && ((float)speed != 1 || slot);
        double step = d->asset->rate / e->rate * (stretched ? (float)speed : speed);
        double source = scratch_waiting ? transition->motion.last_position : d->position;
        if (stretched) {
            // The raw voice reports a whole 44.1 kHz frame before projection.
            source = trunc(source * 44100 / d->asset->rate) * d->asset->rate / 44100;
        }
        double entry = source + elapsed * step;
        if (d->bpm > 0) {
            double scale = d->asset->rate / 44100;
            double grid_frame = deck_frame(d, round(deck_beat(d, entry) * 4096) / 4096);
            entry = round(grid_frame / scale) * scale;
        }
        bool terminal = entry >= d->asset->frames;
        if (!isfinite(entry) || entry < 0 || (terminal && !d->pad_preview_drag)) {
            transition->pad_scratch_waiting = false;
            return TDJ_OK;
        }
        deck proposed = *d;
        proposed.jump_frame = entry;
        proposed.jump_beat = ticks_at(e, output) / (60 * e->rate);
        proposed.jump_pending = true;
        proposed.jump_loop = false;
        proposed.jump_kind = JUMP_NORMAL;
        proposed.pending_touch_end = 0;
        proposed.pending_touch_rate_valid = false;
        proposed.pending_stutter.count = 0;
        if (dragging) {
            unsigned lead_frames = prepared_hotcue_fade_length(e->rate) - 1;
            bool at_unity = !slot && fabs(speed - 1) <= 1e-12;
            double lead = !at_unity
                ? prepared_hotcue_preroll(entry, d->asset->rate, speed, d->keylock) : entry - lead_frames * step;
            double position = at_unity ? entry : lead + lead_frames * step;
            bool cached = slot && saved_loop_cache_covers_tail(slot, lead, position, e->rate);
            if (!terminal && !at_unity && e->rate > 44100 && !d->map.count && !d->groove.mode &&
                (!d->keylock || cached)) {
                // Align the return read to the reference fade start and keep the output deadline.
                double reference_end = scratch_flux_clock_frame(scratch_flux_master_clock(e), deadline * 4096);
                double reference_age = (double)output * 44100 / e->rate - reference_end + PREPARED_HOTCUE_FADE_LEAD;
                double aligned = lead + reference_age * (step * e->rate / 44100);
                if (aligned >= 0 && aligned < d->asset->frames &&
                    (!cached || saved_loop_cache_covers_tail(slot, aligned - lead_frames * step, aligned, e->rate)))
                    position = aligned;
            }
            if (terminal) {
                double outgoing = source + fmax(0, elapsed - lead_frames) * step;
                bool raw_return = lead < d->asset->frames && outgoing < d->asset->frames;
                if (lead < 0 || (!raw_return && !cached) ||
                    lead + lead_frames * d->asset->rate / e->rate <= d->asset->frames)
                    return TDJ_OK;
                proposed.jump_frame = d->asset->frames;
            }
            if (terminal || (position >= 0 && position < d->asset->frames)) {
                proposed.pad_preview_return_frame = output;
                proposed.pad_preview_return_position = position;
                proposed.pad_preview_return_step = step;
                proposed.pad_preview_terminal_return = terminal;
                proposed.pad_preview_retire_age = 0;
                proposed.pad_preview_cached_return = cached;
                proposed.pad_preview_reference_start = terminal && cached && e->rate != 44100 && !d->map.count && !d->groove.mode
                    ? scratch_flux_clock_frame(scratch_flux_master_clock(e), deadline * 4096) - PREPARED_HOTCUE_FADE_LEAD : 0;
                proposed.pad_preview_reference_lift = round((double)e->frame * 44100 / e->rate);
                if (stretched) {
                    if (!terminal)
                        proposed.jump_frame = position;
                    if (!terminal && !cached) {
                        proposed.jump_kind = JUMP_GRID_RESET;
                        proposed.splice_command = c.id;
                        proposed.jump_request_frame = e->frame;
                    }
                }
            }
        }
        int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
        if (status == TDJ_OK)
            *d = proposed;
        return status;
    }
    if (slicing_park || waveform_drop || (c.kind == TDJ_TOUCH && c.flag == 0 &&
                          (c.value == TDJ_TOUCH_CUE_PARK || c.value == TDJ_TOUCH_CUE_CONTINUE))) {
        double cue = slicing_park ? c.value : c.value2;
        if (!isfinite(cue) || cue < 0 || cue >= d->asset->frames ||
            (slicing_park && (!isfinite(c.value2) || c.value2 > d->asset->frames || c.value2 - cue < 1)))
            return TDJ_INVALID;
        if ((slicing_park || (!waveform_drop && c.value3 == TDJ_TOUCH_CUE_PREVIEW_ONLY)) && deck_active(d) &&
            (!d->touch_active || d->touch_was_playing))
            return TDJ_ACTIVE_PERFORMANCE;
        deck proposed = *d;
        proposed.touch_active = false;
        proposed.slice_play_preparing = false;
        proposed.touch_end = 0;
        proposed.stutter.count = proposed.pending_stutter.count = 0;
        proposed.pending_touch_rate_valid = false;
        proposed.pending_touch_restore_loop = false;
        proposed.jump_pending = false;
        proposed.performance_rate = 1;
        if (waveform_drop) {
            bool live = d->state == TDJ_PLAYING && !d->braking && (!d->touch_active || d->touch_was_playing);
            proposed.state = live ? TDJ_PLAYING : TDJ_PAUSED;
            bool released_synced_waveform = live && d->synced && d->touch_active && !d->loop_enabled &&
                !d->ordinary_freeze && !d->s2mk2_scratch && d->touch_end <= d->touch_start && c.value3 == 0;
            proposed.sync_phase = released_synced_waveform ? TDJ_SYNC_PHASE_WAVEFORM_RELEASE :
                TDJ_SYNC_PHASE_FROM_POSITION;
            proposed.position = c.value2;
            if (live && c.value3 == 1)
                nearest_sync_position(&proposed, d->synced ? beat_now(e) : 0, &proposed.position);
            proposed.continuing = proposed.position;
            if (live) {
                int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
                if (status != TDJ_OK)
                    return status;
            }
        } else if (slicing_park || c.value == TDJ_TOUCH_CUE_PARK) {
            if (slicing_park && !deck_active(d))
                install_slicing_hotcue_loop(&proposed, cue, c.value2);
            proposed.state = TDJ_PAUSED;
            proposed.position = cue;
            proposed.continuing = proposed.position;
        } else if (d->touch_active && d->state == TDJ_PLAYING) {
            if (!align_synced_position(&proposed, beat_now(e)))
                return TDJ_ALIGNMENT_UNAVAILABLE;
            int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
            if (status != TDJ_OK)
                return status;
        } else if (!deck_active(d)) {
            proposed.position = c.value2;
            int status = start_deck(e, &proposed, c.deck, c.preparation_ticket, c.generation, false, NULL);
            if (status != TDJ_OK)
                return status;
        }
        bool retired_preview = slicing_park && d->touch_active && !d->touch_was_playing &&
            d->touch_end == 0 && !d->jump_pending && retire_playing_voice(e, c.deck, d);
        *d = proposed;
        if (waveform_drop) {
            brake_clear(e, c.deck);
            d->keylock_enable_pending = d->state == TDJ_PLAYING && d->keylock;
        }
        if (!any_deck_active(e) && e->running) {
            advance_clock_epoch(e);
            e->running = false;
        }
        reset_deck_keylock(e, c.deck);
        if (!retired_preview)
            transition_request(e, c.deck, 0);
        return TDJ_OK;
    }
    if (c.kind == TDJ_LOOP &&
        (c.flag == TDJ_LOOP_RELEASE_PROMOTED_HOTCUE || c.flag == TDJ_LOOP_RELEASE_PROMOTED_SLICER))
        return release_promoted_hotcue_loop(e, &c, d);
    if (c.kind == TDJ_TOUCH && (c.flag == TDJ_TOUCH_ORDINARY_FREEZE || c.flag == TDJ_TOUCH_RETARGET_FREEZE)) {
        int status = start_ordinary_freeze(e, &c, d);
        if (status == TDJ_SOURCE_COLD && d->state == TDJ_QUEUED && d->ordinary_freeze) {
            // A replacement may need audio. Cancel the discarded read before its deadline.
            if (ordinary_freeze_play_pending(d)) {
                d->state = TDJ_PAUSED;
                d->target = 0;
                d->slice_play_preparing = true;
            } else {
                stop_deck_playback(e, c.deck, d);
            }
        }
        if (status == TDJ_SOURCE_COLD && ordinary_freeze_play_pending(d))
            return TDJ_FREEZE_PLAY_SOURCE_COLD;
        return status;
    }
    if (c.kind == TDJ_TOUCH && c.flag == 0 && d->ordinary_freeze &&
        (c.value == TDJ_TOUCH_SUPERSLICER_RELEASE || c.value == TDJ_TOUCH_PARK_RELEASE || c.value == 0)) {
        // Lift after Play leaves a scheduled or running read under Play's ownership.
        if (!d->touch_active)
            return TDJ_OK;
        if (!d->touch_was_playing || c.value == TDJ_TOUCH_PARK_RELEASE) {
            stop_deck_playback(e, c.deck, d);
            return TDJ_OK;
        }
        if (!d->flux_enabled) {
            d->touch_active = false;
            d->ordinary_freeze = false;
            d->continuing = d->position;
            return TDJ_OK;
        }
    }
    if (d->state == TDJ_QUEUED && !(c.kind == TDJ_RATE && c.value == 1))
        return TDJ_UNRESOLVED;
    // Performance policies are explicit development choices pending paired TDJ1 captures.
    if (c.kind == TDJ_JUMP) {
        bool hotcue = c.flag == TDJ_JUMP_HOTCUE;
        bool requested_bar = c.flag == TDJ_JUMP_STRIPE_PREVIEW_REQUESTED_BAR;
        bool stripe = c.flag == TDJ_JUMP_STRIPE_PREVIEW || requested_bar;
        bool exit_loop = stripe && d->loop_enabled && !d->touch_active;
        bool exit_hotcue_loop = hotcue && tdj_playing_hotcue_exits_loop(
            c.value, d->loop_enabled && !d->loop_rolling && !d->touch_active, d->loop_start, d->loop_end);
        if (hotcue && d->state != TDJ_PLAYING)
            return TDJ_UNRESOLVED;
        if (!isfinite(c.value) || c.value < 0 || c.value >= d->asset->frames || !isfinite(c.value2) || c.value2 < 0 ||
            c.value2 > 32 || (requested_bar && (c.value2 != 4 || !isfinite(c.value3))))
            return TDJ_INVALID;
        if (stripe && (d->state != TDJ_PLAYING || d->terminal_flux_end))
            return TDJ_OK;
        bool pending_slice = hotcue && d->touch_active && d->jump_pending && !d->jump_loop &&
                             d->pending_touch_end > d->jump_frame;
        bool preroll_hotcue = hotcue && !d->touch_active && !d->braking && d->performance_rate == 1;
        double hotcue_entry = 0;
        deck proposed = *d;
        proposed.position = c.value;
        proposed.jump_pending = pending_slice;
        proposed.jump_loop = false;
        if (!pending_slice)
            proposed.pending_touch_restore_loop = false;
        double clock_beat = d->state == TDJ_PLAYING ? beat_now(e) : 0;
        double execution_beat = clock_beat;
        bool queued_jump = false;
        if (stripe) {
            if (exit_loop) {
                proposed.loop_enabled = false;
                proposed.loop_rolling = false;
                proposed.hotcue_loop_tail = false;
            }
            if (d->state == TDJ_PLAYING && d->bpm > 0) {
                double downbeat = active_grid_downbeat(d);
                double reference_beat = requested_bar && d->synced ? c.value3 : clock_beat;
                tdj_synced_play_entry entry = tdj_stripe_preview_jump_plan(
                    deck_beat(d, c.value) - downbeat, reference_beat, d->synced, c.value2 == 4);
                double frame = deck_frame(d, entry.source_beat + downbeat);
                double low = proposed.loop_enabled ? fmax(0, d->loop_start) : 0;
                double high = proposed.loop_enabled ? fmin(d->asset->frames, d->loop_end) : d->asset->frames;
                if (isfinite(frame) && frame >= low && frame < high) {
                    proposed.position = frame;
                    execution_beat = entry.reference_beat;
                    queued_jump = execution_beat > clock_beat;
                }
            }
        } else if (hotcue) {
            if (pending_slice) {
                // The pad can read the selected slice before its scheduled effect begins.
                proposed.touch_start = d->jump_frame;
                proposed.touch_end = d->pending_touch_end;
                proposed.stutter.count = 0;
                proposed.performance_rate = 1;
            }
            if (exit_hotcue_loop) {
                proposed.loop_enabled = false;
                proposed.hotcue_loop_tail = false;
            }
            bool held_slice = d->touch_active && proposed.touch_end > proposed.touch_start;
            proposed.position = tdj_playing_hotcue_frame(c.value, held_slice || proposed.loop_enabled,
                held_slice ? proposed.touch_start : d->loop_start, held_slice ? proposed.touch_end : d->loop_end);
            if (preroll_hotcue) {
                hotcue_entry = proposed.loop_enabled && c.value == d->loop_end ? c.value : proposed.position;
                proposed.position = tdj_playing_hotcue_preroll(hotcue_entry, d->asset->rate);
                proposed.hotcue_loop_tail = proposed.loop_enabled && d->loop_end < d->asset->frames &&
                    (!d->keylock || fabs(source_rate(e, d) - 1) <= 1e-12);
            }
            if (held_slice && proposed.stutter.count) {
                proposed.stutter_index = stutter_slice_at(&proposed.stutter, proposed.position);
                tdj_stutter_slice slice = proposed.stutter.slices[proposed.stutter_index];
                if (proposed.position < slice.start || proposed.position >= slice.end)
                    proposed.position = slice.start;
            }
        } else if (d->state == TDJ_PLAYING) {
            queued_jump = c.value2 > 0 && d->synced;
            if (queued_jump)
                execution_beat = (floor(clock_beat / c.value2) + 1) * c.value2;
            if (!align_synced_position(&proposed, execution_beat))
                return TDJ_ALIGNMENT_UNAVAILABLE;
        }
        double destination = proposed.position;
        if (queued_jump) {
            proposed.position = d->position;
            if (exit_loop) {
                double release = d->loop_rolling ? d->continuing : loop_exit_position(d, clock_beat);
                if (release < d->asset->frames) {
                    proposed.position = release;
                } else if (!d->loop_rolling) {
                    double tick = round(clock_beat * 4096) + round(0.012 * e->bpm * 4096 / 60);
                    double start = scratch_flux_clock_frame(scratch_flux_master_clock(e), tick) - 255;
                    d->terminal_flux_fade_start = (uint64_t)fmax(e->frame, round(start * e->rate / 44100));
                    d->terminal_flux_end = d->terminal_flux_fade_start + prepared_hotcue_fade_length(e->rate);
                    d->jump_pending = d->jump_loop = false;
                    d->pending_stutter.count = 0;
                    return TDJ_OK;
                }
            }
            proposed.jump_frame = destination;
            proposed.jump_beat = execution_beat;
            proposed.jump_pending = true;
            proposed.jump_kind = JUMP_NORMAL;
            proposed.pending_stutter.count = 0;
        }
        if (exit_loop)
            proposed.continuing = proposed.position;
        // A stopped cursor needs no samples. Play admits the source at this position.
        if (d->state == TDJ_PLAYING) {
            int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
            if (status != TDJ_OK)
                return status;
        }
        if (pending_slice) {
            proposed.terminal_flux_end = 0;
            *d = proposed;
            reset_deck_keylock(e, c.deck);
            transition_request(e, c.deck, 0);
            return TDJ_OK;
        }
        d->terminal_flux_end = 0;
        d->jump_loop = false;
        d->pending_touch_restore_loop = false;
        d->pending_stutter.count = 0;
        if (exit_loop) {
            d->loop_enabled = false;
            d->loop_rolling = false;
            d->hotcue_loop_tail = false;
            d->continuing = proposed.continuing;
            if (queued_jump) {
                d->position = proposed.position;
                reset_deck_keylock(e, c.deck);
                transition_request(e, c.deck, 0);
            }
        }
        if (queued_jump) {
            if (e->transitions[c.deck].stripe_fade_frames)
                transition_request(e, c.deck, 0);
            d->jump_frame = destination;
            d->jump_beat = execution_beat;
            d->jump_pending = true;
            d->jump_kind = stripe && c.value2 == 4 ? JUMP_STRIPE : JUMP_NORMAL;
            d->splice_command = d->jump_kind == JUMP_STRIPE ? c.id : 0;
        } else {
            if (preroll_hotcue) {
                dry_transition *transition = &e->transitions[c.deck];
                hotcue_transition fade = playing_voice_tail(e, c.deck);
                fade.cue = hotcue_entry;
                fade.hold_cue = destination < hotcue_entry;
                fade.continuous = hotcue_entry < 255 * d->asset->rate / 44100;
                transition->pending = false;
                transition->remaining = 0;
                transition->hotcue = fade;
                d->hotcue_loop_tail = proposed.hotcue_loop_tail;
                d->keylock_enable_pending = d->keylock;
            } else {
                transition_request(e, c.deck, 0);
            }
            if (exit_hotcue_loop) {
                d->loop_enabled = d->hotcue_loop_tail = false;
                d->continuing = destination;
            }
            d->position = destination;
            if (hotcue)
                ++d->waveform_jump_revision;
            d->stutter_index = proposed.stutter_index;
            d->jump_pending = false;
            if (d->state == TDJ_ENDED)
                d->state = TDJ_PAUSED;
            reset_deck_keylock(e, c.deck);
        }
        return TDJ_OK;
    }
    if (c.kind == TDJ_LOOP_ROLL) {
        if (c.flag != 0 && c.flag != 1)
            return TDJ_INVALID;
        deck proposed = *d;
        bool park = !c.flag && c.value == -1;
        if (c.flag) {
            if (d->state != TDJ_PLAYING || d->loop_enabled || d->touch_active || d->braking ||
                d->jump_pending || d->performance_rate != 1 || d->bpm <= 0)
                return TDJ_ACTIVE_PERFORMANCE;
            if (!isfinite(c.value) || !isfinite(c.value2) || c.value < 0 || c.value2 > d->asset->frames ||
                c.value2 - c.value < 1)
                return TDJ_INVALID;
            proposed.loop_start = c.value;
            proposed.loop_end = c.value2;
            proposed.continuing = d->position;
            if (d->position < c.value || d->position >= c.value2)
                proposed.position = c.value;
        } else {
            if (!d->loop_rolling)
                return TDJ_OK;
            if (d->continuing >= d->asset->frames) {
                proposed.position = d->asset->frames;
                proposed.state = TDJ_ENDED;
            } else {
                proposed.position = d->continuing;
                if (park)
                    proposed.state = TDJ_PAUSED;
            }
        }
        proposed.loop_enabled = proposed.loop_rolling = c.flag != 0;
        proposed.hotcue_loop_tail = false;
        if (proposed.state != TDJ_ENDED) {
            if (!align_synced_position(&proposed, proposed.state == TDJ_PLAYING ? beat_now(e) : 0) && !park)
                return TDJ_ALIGNMENT_UNAVAILABLE;
            if (!park) {
                int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
                if (status != TDJ_OK)
                    return status;
            }
        }
        *d = proposed;
        reset_deck_keylock(e, c.deck);
        transition_request(e, c.deck, 0);
        return TDJ_OK;
    }
    if (c.kind == TDJ_LOOP) {
        bool recall = c.flag == TDJ_LOOP_RECALL;
        if ((c.flag != 0 && c.flag != 1 && !recall) || !isfinite(c.value3) || c.value3 < 0 || c.value3 > 32)
            return TDJ_INVALID;
        if (c.flag && (!isfinite(c.value) || !isfinite(c.value2) || c.value < 0 || c.value2 > d->asset->frames ||
                       c.value2 - c.value < 1))
            return TDJ_INVALID;
        bool releases_loop = !c.flag && d->loop_enabled && !d->touch_active;
        bool releases_stutter = !c.flag && d->touch_active && d->stutter_contact && d->touch_was_playing &&
            d->state == TDJ_PLAYING;
        if (releases_loop && c.value3 == 1 && !d->flux_enabled && !d->loop_rolling &&
            d->state == TDJ_PLAYING && d->synced && d->bpm > 0 && !d->map.count &&
            d->position >= d->loop_start && d->position < d->loop_end && !d->braking &&
            d->performance_rate == 1 && !d->groove.mode && !d->hotcue_loop_tail) {
            double clock = beat_now(e);
            double deadline = fmax(clock, ceil(clock - 1e-9));
            double destination = tdj_synced_loop_exit_frame(d->position, d->loop_start, d->loop_end,
                d->asset->rate * 60 / d->bpm, d->anchor, clock, deadline);
            if (destination >= 0 && destination < d->asset->frames) {
                deck scheduled = *d;
                scheduled.jump_pending = scheduled.jump_loop = true;
                scheduled.jump_kind = JUMP_NORMAL;
                scheduled.jump_frame = scheduled.pending_loop_position = destination;
                scheduled.pending_loop_end = 0;
                scheduled.jump_beat = deadline;
                scheduled.jump_request_frame = e->frame;
                scheduled.splice_command = c.id;
                int status = stream_validate(e, c.deck, &scheduled, e->bpm, c.preparation_ticket, c.generation);
                if (status == TDJ_OK)
                    *d = scheduled;
                return status;
            }
        }
        deck proposed = *d;
        proposed.terminal_flux_end = 0;
        proposed.loop_enabled = c.flag != 0;
        proposed.hotcue_loop_tail = false;
        proposed.jump_pending = false;
        proposed.jump_loop = false;
        proposed.pending_touch_restore_loop = false;
        if (releases_stutter) {
            proposed.touch_active = false;
            proposed.stutter_contact = false;
            proposed.touch_end = 0;
            proposed.stutter.count = proposed.pending_stutter.count = 0;
            proposed.pending_touch_rate_valid = false;
            proposed.slice_play_promoted = false;
            proposed.performance_rate = 1;
            proposed.continuing = d->position;
            proposed.held_stutter_rate = 0;
            if (d->held_stutter_rate > 0 && d->synced && d->bpm > 0 && !d->map.count && !d->groove.mode) {
                double now = beat_now(e);
                tdj_synced_play_entry exit = tdj_stutter_loop_exit_plan(d->stutter_phase_origin, now);
                double position = deck_frame(d, exit.source_beat);
                double tail = (exit.reference_beat - now) * 60 * d->asset->rate * d->held_stutter_rate / e->bpm;
                if (position >= 0 && position < d->asset->frames && d->position + tail < d->asset->frames) {
                    proposed.held_stutter_rate = d->held_stutter_rate;
                    proposed.jump_pending = proposed.jump_loop = true;
                    proposed.jump_kind = JUMP_NORMAL;
                    proposed.jump_frame = proposed.pending_loop_position = position;
                    proposed.pending_loop_end = 0;
                    proposed.jump_beat = exit.reference_beat;
                    proposed.jump_request_frame = e->frame;
                    proposed.splice_command = c.id;
                }
            }
        }
        if (c.flag) {
            proposed.loop_start = c.value;
            proposed.loop_end = c.value2;
            if (!d->loop_enabled && !d->touch_active)
                proposed.continuing = d->position;
            if (recall || c.value3 > 0 || proposed.position < c.value || proposed.position >= c.value2)
                proposed.position = c.value;
            if (d->touch_active && (!d->loop_enabled ||
                d->touch_loop_frame < c.value || d->touch_loop_frame >= c.value2))
                proposed.touch_loop_frame = c.value;
        } else if (releases_loop) {
            if (d->flux_enabled) {
                proposed.position = loop_exit_position(d, beat_now(e));
                if (proposed.position >= d->asset->frames)
                    proposed.state = TDJ_ENDED;
            }
            proposed.continuing = proposed.position;
        }
        double execution_beat = d->state == TDJ_PLAYING ? beat_now(e) : 0;
        if (c.flag && c.value3 > 0 && d->state == TDJ_PLAYING && d->synced)
            execution_beat = (floor(beat_now(e) / c.value3) + 1) * c.value3;
        if (c.flag && !recall && !align_synced_position(&proposed, execution_beat))
            return TDJ_ALIGNMENT_UNAVAILABLE;
        double destination = proposed.position;
        if (c.flag && c.value3 > 0 && d->state == TDJ_PLAYING && d->synced) {
            proposed = *d;
            proposed.pending_touch_restore_loop = false;
            if (proposed.terminal_flux_end) {
                proposed.terminal_flux_end = 0;
                proposed.loop_enabled = false;
            }
            proposed.jump_frame = c.value;
            proposed.pending_loop_end = c.value2;
            proposed.pending_loop_position = destination;
            proposed.jump_beat = (floor(beat_now(e) / c.value3) + 1) * c.value3;
            proposed.jump_pending = true;
            proposed.jump_kind = JUMP_NORMAL;
            proposed.jump_loop = true;
        }
        if (c.flag || proposed.state != TDJ_ENDED) {
            int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
            if (status != TDJ_OK)
                return status;
        }
        if (c.flag && c.value3 > 0 && d->state == TDJ_PLAYING && d->synced) {
            bool interrupts_tail = d->terminal_flux_end != 0;
            stop_terminal_flux_tail(e, c.deck);
            if (interrupts_tail)
                transition_request(e, c.deck, 0);
            d->jump_frame = c.value;
            d->pending_loop_end = c.value2;
            d->pending_loop_position = destination;
            d->jump_beat = (floor(beat_now(e) / c.value3) + 1) * c.value3;
            d->jump_pending = true;
            d->jump_kind = JUMP_NORMAL;
            d->jump_loop = true;
            d->pending_touch_restore_loop = false;
            return TDJ_OK;
        }
        bool reset_loop = releases_stutter || d->terminal_flux_end || d->loop_enabled != (c.flag != 0) ||
                          (c.flag && (d->loop_start != c.value || d->loop_end != c.value2)) ||
                          proposed.position != d->position;
        stop_terminal_flux_tail(e, c.deck);
        *d = proposed;
        if (reset_loop) {
            reset_deck_keylock(e, c.deck);
            if (releases_loop && !d->loop_rolling)
                d->keylock_enable_pending = d->state == TDJ_PLAYING && d->keylock;
            transition_request(e, c.deck, 0);
        }
        return TDJ_OK;
    }
    if (c.kind == TDJ_FLUX) {
        if (c.flag != 0 && c.flag != 1)
            return TDJ_INVALID;
        deck proposed = *d;
        proposed.flux_enabled = c.flag != 0;
        if (!d->loop_rolling)
            proposed.continuing = d->position;
        if (c.flag && (d->loop_enabled || d->touch_active)) {
            int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
            if (status != TDJ_OK)
                return status;
        }
        d->flux_enabled = proposed.flux_enabled;
        d->continuing = proposed.continuing;
        return TDJ_OK;
    }
    if (c.kind == TDJ_TOUCH) {
        bool keep_prepared_return = false;
        bool absolute_rate = c.flag == TDJ_TOUCH_S2MK2_ABSOLUTE_RATE;
        bool s2mk2_contact = c.flag == TDJ_TOUCH_S2MK2_CONTACT || absolute_rate;
        bool s2mk2_scratch = s2mk2_contact || c.flag == TDJ_TOUCH_S2MK2_RATE;
        bool fixed_rate_slice = c.flag == TDJ_TOUCH_FIXED_RATE_SLICE;
        bool restore_loop_touch = c.flag == TDJ_TOUCH_RESTORE_LOOP;
        if (c.flag != 0 && c.flag != 1 && c.flag != TDJ_TOUCH_WITH_RATE &&
            c.flag != TDJ_TOUCH_FOLLOWS_POSITION && !s2mk2_scratch && !fixed_rate_slice && !restore_loop_touch)
            return TDJ_INVALID;
        if (s2mk2_scratch && (c.value2 != 0 || c.value3 != 0 || c.stutter.count))
            return TDJ_INVALID;
        bool follows_position = c.flag == TDJ_TOUCH_FOLLOWS_POSITION;
        bool with_rate = c.flag == TDJ_TOUCH_WITH_RATE || follows_position || s2mk2_scratch ||
                         fixed_rate_slice || restore_loop_touch;
        if (with_rate && (!isfinite(c.touch_rate) || (!absolute_rate && fabs(c.touch_rate) > 4)))
            return TDJ_INVALID;
        double scratch_speed = s2mk2_scratch ? source_rate(e, d) : 1;
        double platter_rate = absolute_rate ? c.touch_rate : c.touch_rate * scratch_speed;
        if (absolute_rate) {
            if (fabs(platter_rate) > 512.0 * 96000 / 555)
                return TDJ_INVALID;
            c.touch_rate = fmax(-4, fmin(4, platter_rate / scratch_speed));
        }
        double reserve_rate = absolute_rate ? tdj_controller_scratch_reserve_rate(platter_rate) : 0;
        if (!c.flag) d->stopped_slice_contact = false;
        if (!c.flag && !d->touch_active && !d->slice_play_preparing) {
            d->pending_touch_rate_valid = false;
            return TDJ_OK;
        }
        if (c.flag) {
            if (!isfinite(c.value) || c.value < 0 || c.value >= d->asset->frames || !isfinite(c.value2) ||
                c.value2 < 0 || c.value2 > d->asset->frames || (c.value2 > 0 && c.value2 <= c.value) ||
                !isfinite(c.value3) || c.value3 < 0 || c.value3 > 32 ||
                !valid_stutter(&c.stutter, c.value, c.value2) ||
                (c.stutter.count && (!with_rate || follows_position || c.touch_rate != 1)))
                return TDJ_INVALID;
            bool same_pending = with_rate && d->touch_active && d->jump_pending && !d->jump_loop &&
                                c.value == d->jump_frame && c.value2 == d->pending_touch_end &&
                                same_stutter(&c.stutter, &d->pending_stutter);
            // Keep the cursor for Scratch and rate changes within the same slice.
            bool same_active = with_rate && d->touch_active && !d->jump_pending && c.value2 == d->touch_end &&
                               (c.value2 == 0 || c.value == d->touch_start) && same_stutter(&c.stutter, &d->stutter);
            if (same_pending || same_active) {
                deck proposed = *d;
                proposed.s2mk2_scratch = s2mk2_scratch;
                if (s2mk2_scratch && d->s2mk2_scratch)
                    proposed.scratch_reserve_rate = fmax(reserve_rate, d->scratch_reserve_rate);
                else
                    proposed.scratch_reserve_rate = reserve_rate;
                if (same_pending) {
                    proposed.pending_touch_rate = c.touch_rate;
                    proposed.pending_touch_rate_valid = true;
                } else {
                    proposed.performance_rate = c.touch_rate;
                    if (follows_position) {
                        proposed.position = c.value;
                        proposed.state = TDJ_PLAYING;
                    }
                }
                int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
                if (status != TDJ_OK)
                    return status;
                d->stutter_contact = restore_loop_touch;
                bool keeps_scratch = d->s2mk2_scratch && s2mk2_scratch;
                if (s2mk2_scratch) {
                    if (!keeps_scratch) {
                        e->transitions[c.deck].scratch = (scratch_filter){0};
                        e->transitions[c.deck].motion = (scratch_motion){0};
                        d->scratch_encoder_position = 0;
                    }
                    d->scratch_source_rate = platter_rate;
                    d->scratch_reserve_rate = proposed.scratch_reserve_rate;
                    if (c.scratch_encoder_position_valid)
                        d->scratch_encoder_position = c.scratch_encoder_position;
                }
                d->s2mk2_scratch = s2mk2_scratch;
                if (same_pending) {
                    d->pending_touch_rate = c.touch_rate;
                    d->pending_touch_rate_valid = true;
                } else {
                    // Direct drags own position. Keep the existing output-edge ramp.
                    if (follows_position && d->position != c.value) {
                        d->position = c.value;
                        d->touch_start = c.value;
                        reset_deck_keylock(e, c.deck);
                        transition_request(e, c.deck, 0);
                    }
                    if (follows_position) {
                        d->state = TDJ_PLAYING;
                        if (!e->running) {
                            anchor_clock(e, beat_now(e));
                            e->running = true;
                        }
                    }
                    if (keeps_scratch && uses_scratch_filter(d))
                        d->performance_rate = c.touch_rate;
                    else
                        set_performance_rate(e, c.deck, c.touch_rate, false);
                }
                return TDJ_OK;
            }
            bool switches_sequence = d->stutter.count || c.stutter.count;
            dry_transition *transition = &e->transitions[c.deck];
            bool scratch_press = s2mk2_contact && d->state == TDJ_PLAYING && !d->touch_active &&
                !d->jump_pending && !d->braking && !d->vocal_mode && !stem_active(d) &&
                !d->stream_failed && d->performance_rate == 1 && transition->playing && !transition->hotcue.length;
            deck proposed = *d;
            double scratch_entry = scratch_press ? tdj_controller_scratch_press_frame(d->position, d->asset->rate, d->bpm, d->anchor)
                                                 : touch_entry(c.value, c.value2, with_rate ? c.touch_rate : 1);
            double entry = fmax(0, scratch_entry);
            proposed.position = entry;
            proposed.touch_active = true;
            proposed.s2mk2_scratch = s2mk2_scratch;
            proposed.scratch_reserve_rate = reserve_rate;
            proposed.touch_start = c.value;
            proposed.touch_end = c.value2;
            proposed.stutter = c.stutter;
            proposed.held_stutter_rate = 0;
            proposed.jump_pending = false;
            if (with_rate)
                proposed.performance_rate = c.touch_rate;
            if (!d->touch_active) {
                if (!d->loop_enabled)
                    proposed.continuing = d->position;
                proposed.touch_was_playing = d->state == TDJ_PLAYING || d->slice_play_preparing;
                proposed.slice_play_promoted = d->slice_play_preparing;
                proposed.touch_loop_frame = d->slice_play_preparing ? d->touch_loop_frame : d->position;
            }
            proposed.slice_play_preparing = false;
            proposed.state = TDJ_PLAYING;
            bool timed_slice = c.value3 > 0 && d->synced;
            double now = timed_slice ? beat_now(e) : 0;
            bool reentry = timed_slice && d->stopped_slice_contact && d->state == TDJ_PAUSED &&
                !d->slice_play_preparing && d->loop_enabled && !d->map.count && d->bpm > 0 &&
                c.value2 > c.value && with_rate && (c.touch_rate == 1 || fixed_rate_slice) &&
                !c.stutter.count && !follows_position;
            bool retry_reentry = reentry && c.has_slice_deadline && isfinite(c.slice_deadline);
            double slice_deadline = 0;
            if (timed_slice)
                slice_deadline = retry_reentry ? c.slice_deadline : ceil(now / c.value3) * c.value3;
            if (retry_reentry && slice_deadline < now) {
                double elapsed = (now - slice_deadline) * 60 * d->asset->rate / d->bpm;
                entry = tdj_slice_phase_position(c.value, c.value2, elapsed, c.touch_rate);
                proposed.position = entry;
                timed_slice = false;
            }
            bool retargets_restore = d->jump_pending && !d->jump_loop && d->pending_touch_restore_loop;
            bool restore_loop = restore_loop_touch && c.value2 > c.value && !d->loop_enabled &&
                (!d->touch_active || retargets_restore) &&
                d->state == TDJ_PLAYING && d->loop_start >= 0 && d->loop_end <= d->asset->frames &&
                d->loop_end - d->loop_start >= 1;
            proposed.pending_touch_restore_loop = restore_loop;
            if (restore_loop) {
                proposed.loop_enabled = !timed_slice;
                proposed.touch_loop_frame = frame_in_loop(d, d->position);
            }
            if (timed_slice) {
                // Keep a stopped deck at its cue until the first read of the slice.
                proposed.state = d->state;
                proposed.position = d->position;
                proposed.touch_start = d->touch_start;
                proposed.touch_end = d->touch_end;
                proposed.stutter = d->stutter;
                proposed.held_stutter_rate = d->held_stutter_rate;
                proposed.performance_rate = d->performance_rate;
                proposed.jump_loop = false;
                proposed.jump_frame = c.value;
                proposed.jump_beat = slice_deadline;
                proposed.jump_pending = true;
                proposed.jump_kind = JUMP_NORMAL;
                proposed.pending_touch_end = c.value2;
                proposed.pending_stutter = c.stutter;
                proposed.pending_touch_rate_valid = with_rate;
                proposed.pending_touch_rate = c.touch_rate;
            }
            int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
            if (status != TDJ_OK) {
                if (status == TDJ_SOURCE_COLD && reentry && cold_slice_deadline)
                    *cold_slice_deadline = slice_deadline;
                return status;
            }
            d->stopped_slice_contact = false;
            d->pending_touch_restore_loop = restore_loop && timed_slice;
            if (!d->touch_active) {
                if (!d->loop_enabled)
                    d->continuing = d->position;
                d->touch_was_playing = proposed.touch_was_playing;
                d->slice_play_promoted = proposed.slice_play_promoted;
            }
            d->touch_loop_frame = proposed.touch_loop_frame;
            hotcue_transition press_tail = {0};
            if (scratch_press) {
                press_tail = playing_voice_tail(e, c.deck);
                if (press_tail.read_outgoing && d->loop_enabled && !d->keylock &&
                    !d->map.count && !d->groove.mode && e->frame && transition->loop_playback_frame == e->frame) {
                    uint32_t step = loop_resample_step(e, d);
                    if (step) {
                        press_tail.outgoing_frame = floor(d->position);
                        press_tail.loop_voice = (retired_loop_voice){.resampler = transition->loop_playback,
                            .start = d->loop_start, .end = d->loop_end, .step = step};
                    }
                }
            }
            d->touch_active = true;
            d->stutter_contact = restore_loop_touch;
            d->loop_enabled = proposed.loop_enabled;
            d->s2mk2_scratch = s2mk2_scratch;
            if (s2mk2_scratch) {
                d->scratch_source_rate = platter_rate;
                d->scratch_reserve_rate = reserve_rate;
                transition->scratch = (scratch_filter){0};
                transition->motion = (scratch_motion){.last_position = scratch_entry, .signed_head = scratch_press,
                    .press_report = d->position, .report_cursor = round(scratch_entry * 44100 / d->asset->rate),
                    .report_lead = scratch_press ? 255 : 0};
                if (scratch_press)
                    anchor_scratch_flux(e, d, &transition->motion);
                d->scratch_encoder_position = c.scratch_encoder_position_valid ? c.scratch_encoder_position : 0;
            }
            d->ordinary_freeze = false;
            if (d->slice_play_preparing && !timed_slice)
                d->last_start = e->frame;
            d->slice_play_preparing = false;
            d->jump_loop = false;
            if (timed_slice) {
                d->jump_frame = c.value;
                d->jump_beat = slice_deadline;
                d->jump_pending = true;
                d->jump_kind = JUMP_NORMAL;
                d->pending_touch_end = c.value2;
                d->pending_stutter = c.stutter;
                d->pending_touch_rate_valid = with_rate;
                d->pending_touch_rate = c.touch_rate;
            } else {
                d->position = entry;
                d->jump_pending = false;
                d->touch_start = c.value;
                d->touch_end = c.value2;
                d->stutter = c.stutter;
                d->held_stutter_rate = 0;
                d->stutter_index = 0;
                d->pending_stutter.count = 0;
                if (with_rate)
                    set_performance_rate(e, c.deck, c.touch_rate, false);
                d->pending_touch_rate_valid = false;
            }
            // A contact can relocate the source or switch its playback pipeline.
            // Keep the musical action immediate and correct only its output edge.
            if (!d->jump_pending) {
                if (switches_sequence) {
                    reset_deck_keylock(e, c.deck);
                    d->keylock_enable_pending = d->keylock;
                }
                transition_request(e, c.deck, 0);
            }
            if (scratch_press) {
                press_tail.scratch_press = true;
                transition->pending = false;
                transition->remaining = 0;
                transition->hotcue = press_tail;
            }
            d->state = proposed.state;
            if (!e->running) {
                anchor_clock(e, beat_now(e));
                e->running = true;
            }
        } else if (d->touch_active || d->slice_play_preparing) {
            const scratch_motion *motion = &e->transitions[c.deck].motion;
            bool loop_scratch_release = d->loop_enabled && !d->loop_rolling && uses_scratch_filter(d) &&
                motion->signed_head && (!d->flux_enabled ||
                    (scheduled_scratch_release(c.value) && motion->flux_tempo > 0 && fixed_scratch_loop(d)));
            bool controller_scratch_release =
                (c.value == TDJ_TOUCH_CONTROLLER_SCRATCH_RELEASE || scheduled_scratch_release(c.value)) &&
                isfinite(c.value2) && fabs(c.value2) <= (d->s2mk2_scratch ? 3 : 1) &&
                d->touch_active && d->touch_was_playing &&
                (!d->loop_enabled || loop_scratch_release) && !d->ordinary_freeze &&
                !d->slice_play_preparing && !slice_touch(d);
            bool synced_resume = c.value == TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME;
            bool projected_scratch_release = controller_scratch_release && scheduled_scratch_release(c.value) &&
                synced_resume == d->synced && (!synced_resume || (!d->map.count && d->bpm > 0)) &&
                !d->jump_pending && isfinite(c.value3) && (synced_resume || c.value3 >= 0 || uses_scratch_filter(d));
            bool ends_file = projected_scratch_release && c.value3 >= d->asset->frames;
            bool signed_entry = projected_scratch_release && c.value3 < 0;
            bool before_file = signed_entry && synced_resume && !loop_scratch_release;
            uint64_t deadline = c.scratch_resume_output_frame;
            if (before_file && deadline <= e->frame)
                deadline = e->frame ? e->frame : 1;
            if (projected_scratch_release && d->state == TDJ_PLAYING &&
                (before_file || deadline > e->frame)) {
                double until = (double)(deadline - e->frame);
                double last_scratch_frame = d->position + c.value2 * until * d->asset->rate / e->rate;
                bool signed_scratch = uses_scratch_filter(d) && e->transitions[c.deck].motion.signed_head;
                if (loop_scratch_release ||
                    ((signed_entry || signed_scratch || last_scratch_frame >= 0) && last_scratch_frame < d->asset->frames)) {
                    deck waiting = *d;
                    waiting.scratch_resume_at = deadline;
                    waiting.scratch_resume_position = c.value3;
                    waiting.scratch_resume_rate = c.value2;
                    waiting.performance_rate = c.value2 / source_rate(e, d);
                    int status = stream_validate(e, c.deck, &waiting, e->bpm, c.preparation_ticket, c.generation);
                    if (status == TDJ_OK) {
                        d->scratch_resume_at = waiting.scratch_resume_at;
                        d->scratch_resume_position = waiting.scratch_resume_position;
                        d->scratch_resume_rate = waiting.scratch_resume_rate;
                        d->scratch_resume_synced = synced_resume;
                        if (uses_scratch_filter(d)) {
                            if (c.scratch_encoder_position_valid)
                                d->scratch_encoder_position = c.scratch_encoder_position;
                            d->scratch_source_rate = c.value2;
                            d->performance_rate = waiting.performance_rate;
                        } else {
                            set_performance_rate(e, c.deck, waiting.performance_rate, false);
                        }
                    }
                    if (status != TDJ_SOURCE_CAPACITY)
                        return status;
                }
            }
            projected_scratch_release = projected_scratch_release && !before_file;
            deck proposed = *d;
            proposed.scratch_resume_at = 0;
            proposed.touch_active = false;
            proposed.s2mk2_scratch = false;
            proposed.ordinary_freeze = false;
            proposed.slice_play_preparing = false;
            proposed.performance_rate = 1;
            proposed.touch_end = 0;
            proposed.stutter.count = proposed.pending_stutter.count = 0;
            proposed.held_stutter_rate = 0;
            proposed.jump_pending = false;
            proposed.pending_touch_rate_valid = false;
            proposed.pending_touch_restore_loop = false;
            bool promoted = d->slice_play_promoted || d->slice_play_preparing;
            bool stays_playing = d->touch_was_playing || d->slice_play_preparing;
            bool releasing_slice = d->ordinary_freeze || d->slice_play_preparing || c.value == TDJ_TOUCH_SUPERSLICER_RELEASE ||
                                   (c.value == 0 && slice_touch(d));
            if (promoted) {
                proposed.state = TDJ_PLAYING;
                proposed.slice_play_promoted = false;
                if (waiting_for_slice(d) || d->slice_play_preparing)
                    proposed.last_start = e->frame;
            }
            if (projected_scratch_release) {
                if (ends_file) {
                    proposed.position = d->asset->frames;
                    proposed.state = TDJ_ENDED;
                } else {
                    proposed.position = fmax(0, c.value3);
                }
                if (!loop_scratch_release)
                    proposed.continuing = proposed.position;
            } else if (releasing_slice && stays_playing) {
                if (d->loop_enabled) {
                    // Keep the parent loop's playhead separate from the continuing track.
                    double frame = d->flux_enabled || promoted ? d->touch_loop_frame : d->position;
                    if (promoted && d->synced && d->bpm > 0 && !d->map.count) {
                        double beat = deck_beat(d, frame) - d->downbeat;
                        double corrected = tdj_flux_exit_beat(beat, beat_now(e));
                        if (beat != corrected)
                            frame = deck_frame(d, corrected + d->downbeat);
                    }
                    proposed.position = frame_in_loop(d, frame);
                } else {
                    if (d->flux_enabled) {
                        double frame = d->continuing;
                        if (d->ordinary_freeze && d->synced && d->bpm > 0 && !d->map.count) {
                            double beat = deck_beat(d, frame) - d->downbeat;
                            double corrected = tdj_flux_exit_beat(beat, beat_now(e));
                            if (corrected != beat)
                                frame = fmax(0, deck_frame(d, corrected + d->downbeat));
                        }
                        proposed.position = fmin(d->asset->frames, frame);
                    }
                    proposed.continuing = proposed.position;
                    if (proposed.position >= d->asset->frames)
                        proposed.state = TDJ_ENDED;
                }
            } else if (d->touch_was_playing && d->flux_enabled && !d->loop_enabled) {
                proposed.position = fmin(d->asset->frames - 1, d->continuing);
            }
            if (!stays_playing || c.value == TDJ_TOUCH_PARK_RELEASE)
                proposed.state = TDJ_PAUSED;
            if (!projected_scratch_release && !releasing_slice && d->touch_was_playing &&
                !align_synced_position(&proposed, proposed.state == TDJ_PLAYING ? beat_now(e) : 0)) {
                if (proposed.state == TDJ_PLAYING && align_synced_position(&proposed, 0)) {
                    proposed.state = TDJ_QUEUED;
                    proposed.queued_origin = proposed.position;
                    proposed.target = floor(beat_now(e)) + 1;
                } else {
                    proposed.state = TDJ_PAUSED;
                }
            }
            if (proposed.state == TDJ_PLAYING || proposed.state == TDJ_QUEUED) {
                int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
                if (status != TDJ_OK)
                    return status;
            } else if (ends_file) {
                deck outgoing = *d;
                outgoing.scratch_resume_at = 0;
                outgoing.touch_active = uses_scratch_filter(d);
                outgoing.flux_enabled = false;
                outgoing.keylock = false;
                outgoing.performance_rate = c.value2 / source_rate(e, d);
                int status = stream_validate(e, c.deck, &outgoing, e->bpm, c.preparation_ticket, c.generation);
                if (status != TDJ_OK)
                    return status;
            }
            bool filtered_scratch = uses_scratch_filter(d);
            if (filtered_scratch && c.scratch_encoder_position_valid)
                proposed.scratch_encoder_position = c.scratch_encoder_position;
            proposed.scratch_keylock_return = proposed.state == TDJ_PLAYING &&
                (d->scratch_keylock_return || d->performance_rate != 1 || filtered_scratch);
            if (d->performance_rate != 1 || filtered_scratch)
                proposed.scratch_keylock_return_frame = e->frame;
            keep_prepared_return = projected_scratch_release && filtered_scratch && !signed_entry &&
                proposed.state == TDJ_PLAYING && d->keylock && !d->stem_split && !d->stream_failed &&
                matching_scratch_prime(e, d, e->frame, proposed.position);
            if (keep_prepared_return) {
                proposed.scratch_keylock_return = false;
                proposed.scratch_prime.deadline = 0;
            }
            dry_transition *transition = &e->transitions[c.deck];
            hotcue_transition *previous_fade = &transition->hotcue;
            bool scratch_press_fade = filtered_scratch && previous_fade->scratch_press && previous_fade->length;
            bool fade_scratch = controller_scratch_release && (proposed.state == TDJ_PLAYING || ends_file) &&
                transition->playing && (!previous_fade->length || scratch_press_fade) && !d->stream_failed && !d->vocal_mode &&
                !stem_active(d) && !tdj_keylock_spectral(e->keylocks[c.deck]);
            double scratch_frame = filtered_scratch && transition->motion.signed_head && d->position == 0
                ? fmin(0, transition->motion.last_position) : d->position;
            if (loop_scratch_release && d->position == d->asset->frames - 1)
                scratch_frame = fmax(scratch_frame, transition->motion.last_position);
            *d = proposed;
            if (!any_deck_active(e) && e->running) {
                advance_clock_epoch(e);
                e->running = false;
            }
            if (fade_scratch) {
                if (scratch_press_fade && previous_fade->age + 1 < previous_fade->length) {
                    transition->press_tail = *previous_fade;
                    if (!transition->motion.press_release_length) {
                        transition->motion.press_release_remaining = previous_fade->age;
                        transition->motion.press_release_length = previous_fade->length;
                    }
                }
                transition->playing = !ends_file;
                transition->pending = false;
                transition->remaining = 0;
                transition->hotcue = (hotcue_transition){
                    .outgoing_frame = scratch_frame,
                    .outgoing_l = filtered_scratch ? (double)transition->scratch.left.x1 / SCRATCH_FILTER_SCALE
                                                   : transition->last_l,
                    .outgoing_r = filtered_scratch ? (double)transition->scratch.right.x1 / SCRATCH_FILTER_SCALE
                                                   : transition->last_r,
                    .scratch_rate = c.value2,
                    .scratch_reserve_rate = d->scratch_reserve_rate,
                    .scratch_step = (filtered_scratch ? transition->motion.read_rate : c.value2) *
                                    d->asset->rate / e->rate,
                    .incoming_preroll = signed_entry && !before_file ? c.value3 : 0,
                    .length = (unsigned)fmax(2, round(256 * e->rate / 44100)),
                    .read_outgoing = true, .scratch_release = true, .filtered_scratch = filtered_scratch,
                    .incoming_silent = signed_entry && !before_file,
                };
            } else {
                transition_request(e, c.deck, 0);
            }
        }
        if ((!with_rate || !d->jump_pending) && !keep_prepared_return)
            reset_deck_keylock(e, c.deck);
        return TDJ_OK;
    }
    if (c.kind == TDJ_RATE) {
        if (!isfinite(c.value) || c.value < -4 || c.value > 4)
            return TDJ_INVALID;
        deck proposed = *d;
        proposed.performance_rate = c.value;
        if (c.value == 1 && !align_synced_position(&proposed, d->state == TDJ_PLAYING ? beat_now(e) : 0))
            return TDJ_ALIGNMENT_UNAVAILABLE;
        int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        d->position = proposed.position;
        if (uses_scratch_filter(d))
            d->scratch_source_rate = c.value * source_rate(e, d);
        set_performance_rate(e, c.deck, c.value, false);
        return TDJ_OK;
    }
    if (c.kind == TDJ_FREE_RATE) {
        // Unsynced tempo fader: value is the speed ratio, limited to ±50 %.
        if (!valid_deck_command(e, c.deck) || !isfinite(c.value) || c.value < 0.5 || c.value > 1.5)
            return TDJ_INVALID;
        deck *d = &e->decks[c.deck];
        if (d->keylock && !supported_keylock_rate(c.value))
            return TDJ_KEYLOCK_RANGE;
        deck proposed = *d;
        proposed.free_rate = c.value;
        proposed.tempo_change = plan_saved_loop_tempo_change(e, c.deck, deck_source_rate(&proposed, e->bpm), e->bpm,
                                                           &proposed.queued_tempo_changes);
        int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        if (!proposed.tempo_change.deadline)
            note_live_keylock_rate_change(d, &proposed, e->bpm, e->bpm);
        d->free_rate = c.value;
        d->tempo_change = proposed.tempo_change;
        d->queued_tempo_changes = proposed.queued_tempo_changes;
        return TDJ_OK;
    }
    if (c.kind == TDJ_KEYLOCK) {
        if (c.flag != 0 && c.flag != 1)
            return TDJ_INVALID;
        if (c.flag && !supported_deck_keylock(d, e->bpm))
            return TDJ_KEYLOCK_RANGE;
        deck proposed = *d;
        proposed.keylock = c.flag != 0;
        if (d->keylock != proposed.keylock)
            clear_saved_loop_tempo_changes(&proposed);
        int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        if (d->keylock != proposed.keylock) {
            release_saved_loop_cache(e, c.deck);
            clear_saved_loop_tempo_changes(d);
            d->keylock_enable_pending = proposed.keylock && d->state == TDJ_PLAYING;
        }
        d->keylock = proposed.keylock;
        return TDJ_OK;
    }
    if (c.kind == TDJ_SYNC_RESTORE) {
        if (d->state != TDJ_PLAYING || !e->running || d->bpm <= 0)
            return TDJ_INVALID;
        // An active waveform contact retains its ownership until release.
        if (d->braking || d->touch_active || d->performance_rate != 1)
            return TDJ_ACTIVE_PERFORMANCE;
        bool take_clock = c.flag == 1 && (live_sync_clock_decks(e) & (1u << c.deck));
        double master = take_clock ? d->bpm : e->bpm;
        if (d->keylock && !supported_keylock_rate(master / deck_bpm(d)))
            return TDJ_KEYLOCK_RANGE;
        double position = d->position;
        if (!take_clock && c.flag == 1) {
            if (!bar_aligned_position(d, bar_sync_reference(e, c.deck), &position))
                return TDJ_ALIGNMENT_UNAVAILABLE;
        } else if (!take_clock && !nearest_sync_position(d, beat_now(e), &position))
            return TDJ_ALIGNMENT_UNAVAILABLE;
        deck proposed = *d;
        proposed.synced = true;
        proposed.position = position;
        if (proposed.keylock && !supported_deck_keylock(&proposed, master))
            return TDJ_KEYLOCK_RANGE;
        int status = stream_validate(e, c.deck, &proposed, master, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        double previous_rate = source_rate(e, d);
        bool voice_changed = !take_clock ||
            fabs(deck_source_rate(&proposed, master) - previous_rate) > 1e-12;
        hotcue_transition fade = {0};
        if (c.flag == 1 && (fabs(position - d->position) > 1e-6 || (take_clock && voice_changed))) {
            fade = playing_voice_tail(e, c.deck);
            fade.stop_step = d->asset->rate / e->rate * previous_rate;
            fade.continuous = true;
        }
        if (take_clock) {
            double current = beat_now(e);
            double phase_position = d->loop_enabled && d->flux_enabled ? d->continuing : position;
            double phase = deck_beat(d, phase_position) - active_grid_downbeat(d);
            double shift = fmod(phase - current, 4);
            if (fabs(shift) < 1e-9)
                shift = 0;
            else if (shift < 0)
                shift += 4;
            anchor_clock(e, current + shift);
            e->bpm = master;
            e->master_chosen = true;
        }
        d->synced = true;
        d->position = position;
        if (voice_changed) {
            reset_deck_keylock(e, c.deck);
            d->keylock_enable_pending = d->keylock;
            transition_request(e, c.deck, 0);
        }
        if (fade.read_outgoing || fade.tail_count) {
            dry_transition *transition = &e->transitions[c.deck];
            transition->pending = false;
            transition->remaining = 0;
            transition->hotcue = fade;
        }
        return TDJ_OK;
    }
    if (c.kind == TDJ_SYNC) {
        if (c.flag != 0 && c.flag != 1)
            return TDJ_INVALID;
        if (c.flag && d->bpm > 0 && d->keylock && !supported_keylock_rate(e->bpm / deck_bpm(d)))
            return TDJ_KEYLOCK_RANGE;
        if (d->synced == (c.flag != 0))
            return TDJ_OK;
        deck proposed = *d;
        if (!c.flag)
            proposed.free_rate = 1;
        proposed.synced = c.flag != 0;
        clear_saved_loop_tempo_changes(&proposed);
        proposed.held_stutter_rate = 0;
        if (proposed.keylock && !supported_deck_keylock(&proposed, e->bpm))
            return TDJ_KEYLOCK_RANGE;
        int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        note_live_keylock_rate_change(d, &proposed, e->bpm, e->bpm);
        d->free_rate = proposed.free_rate;
        d->synced = proposed.synced;
        clear_saved_loop_tempo_changes(d);
        d->held_stutter_rate = 0;
        return TDJ_OK;
    }
    if (c.kind == TDJ_ADAPTIVE_GRID) {
        bool live = c.flag == 1 && d->state == TDJ_PLAYING;
        if ((!live && d->state == TDJ_PLAYING) || d->state == TDJ_QUEUED || d->touch_active ||
            d->loop_enabled || d->jump_pending || d->braking || d->performance_rate != 1 ||
            d->stream_starved || d->stream_failed || d->recovery_active || d->recovery_mixing)
            return TDJ_PROTECTED;
        if (live && (!(d->bpm > 0) || d->groove.flex_release || d->vocal_mode || d->stem_split))
            return TDJ_PROTECTED;
        if (c.beatgrid.count &&
            (!tdj_beatgrid_validate(c.beatgrid, d->asset->frames) || c.beatgrid.sample_rate != d->asset->rate))
            return TDJ_INVALID;
        if (d->keylock && d->synced && c.beatgrid.count)
            for (unsigned k = 1; k < c.beatgrid.count; k++) {
                double bpm = 60 * c.beatgrid.sample_rate * (c.beatgrid.beats[k] - c.beatgrid.beats[k - 1]) /
                             (c.beatgrid.frames[k] - c.beatgrid.frames[k - 1]);
                if (!supported_keylock_rate(e->bpm / bpm))
                    return TDJ_KEYLOCK_RANGE;
            }
        deck proposed = *d;
        proposed.map = c.beatgrid;
        if (live) {
            double old_rate = source_rate(e, d);
            proposed.groove = (groove_sync){0};
            if (d->synced && c.beatgrid.count) {
                bool paired = false;
                int reference = flex_reference(e, d, &paired);
                double beat = beat_now(e);
                double target = (floor(beat / 4) + 1) * 4;
                if (reference >= 0) {
                    deck *peer = &e->decks[reference];
                    double offset = active_grid_downbeat(peer);
                    double next = (floor((deck_beat(peer, peer->position) - offset) / 4) + 1) * 4 + offset;
                    double frame = deck_frame(peer, next);
                    double delay = (frame - peer->position) * e->bpm / (60 * peer->asset->rate * source_rate(e, peer));
                    if (delay < 0.25) {
                        frame = deck_frame(peer, next + 4);
                        delay = (frame - peer->position) * e->bpm / (60 * peer->asset->rate * source_rate(e, peer));
                    }
                    if (isfinite(delay) && delay > 0 && frame < peer->asset->frames)
                        target = beat + delay;
                }
                double seconds = (target - beat) * 60 / e->bpm;
                double offset = active_grid_downbeat(&proposed);
                double prediction = d->position + old_rate * d->asset->rate * seconds;
                double projected = deck_beat(&proposed, prediction) - offset;
                double next = floor(projected / 4 + 0.5) * 4 + offset;
                double frame = deck_frame(&proposed, next);
                proposed.groove = (groove_sync){
                    .mode = paired ? TDJ_GROOVE_ACQUIRING : TDJ_GROOVE_SOLO,
                    .reference_deck = reference, .reference_generation = reference >= 0 ? e->decks[reference].generation : 0,
                    .rate = old_rate, .master_bpm = e->bpm, .solo_ratio = old_rate / e->bpm,
                    .target_valid = paired && frame > d->position && frame < d->asset->frames,
                    .target_beat = target, .target_source_beat = next, .target_frame = frame
                };
            } else if (d->synced && d->map.count && !c.beatgrid.count) {
                double beat = beat_now(e), target = (floor(beat / 4) + 1) * 4;
                if (target - beat < 0.25) target += 4;
                proposed.groove = (groove_sync){.mode = TDJ_GROOVE_ACQUIRING, .flex_release = true,
                    .rate = old_rate, .master_bpm = e->bpm, .solo_ratio = old_rate / e->bpm,
                    .last_beat = beat, .target_beat = target};
            }
            if (proposed.keylock && !supported_deck_keylock(&proposed, e->bpm))
                return TDJ_KEYLOCK_RANGE;
            int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
            if (status != TDJ_OK)
                return status;
            d->groove = proposed.groove;
        }
        d->grid_click_position_valid = false;
        d->map = c.beatgrid;
        d->map_dirty_banks = SNAPSHOT_ALL_BANKS;
        return TDJ_OK;
    }
    if (c.kind == TDJ_GRID_GROUP)
        return apply_grid_group(e, &c);
    if (c.kind == TDJ_GRID) {
        deck proposed;
        bool reanchor, keep_source;
        double master;
        int status = prepare_grid_clock(e, &c, &master, &keep_source);
        if (status != TDJ_OK)
            return status;
        status = prepare_grid_edit(e, &c, c.deck, &proposed, &reanchor, master, keep_source);
        if (status != TDJ_OK)
            return status;
        status = stream_validate(e, c.deck, &proposed, master, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        commit_grid_edit(e, c.deck, &proposed, reanchor);
        commit_grid_clock(e, master);
        return TDJ_OK;
    }
    if (c.kind == TDJ_SEEK) {
        if (c.flag && ((d->state != TDJ_READY && d->state != TDJ_PAUSED) || d->touch_active))
            return TDJ_UNRESOLVED;
        if (d->state == TDJ_PLAYING)
            return TDJ_UNRESOLVED;
        if (!isfinite(c.value) || c.value < 0 || c.value >= d->asset->frames)
            return TDJ_INVALID;
        deck proposed = *d;
        proposed.position = c.value;
        int status = stream_validate(e, c.deck, &proposed, e->bpm, c.preparation_ticket, c.generation);
        if (status != TDJ_OK)
            return status;
        d->position = proposed.position;
        if (c.flag) d->continuing = proposed.position;
        else d->state = TDJ_PAUSED;
        reset_deck_keylock(e, c.deck);
        mixer_clear_track(&e->mix.decks[c.deck]);
        transition_request(e, c.deck, 0);
        return TDJ_OK;
    }
    return TDJ_INVALID;
}

static bool preserves_sync_phase(const deck *d, tdj_command c) {
    bool hotcue = c.kind == TDJ_JUMP && c.flag == TDJ_JUMP_HOTCUE;
    bool waveform_drag = c.kind == TDJ_TOUCH && c.flag == TDJ_TOUCH_FOLLOWS_POSITION &&
        c.value2 == 0 && c.value3 == 0;
    if (!hotcue && !waveform_drag)
        return false;
    if (d->state != TDJ_PLAYING || !d->synced || d->bpm <= 0 || d->loop_enabled || d->braking)
        return false;
    if (hotcue)
        return !d->touch_active && d->performance_rate == 1;
    return !d->ordinary_freeze && !d->s2mk2_scratch &&
        (!d->touch_active || (d->touch_was_playing && d->touch_end == 0));
}

static uint8_t sync_phase_before_gesture(tdj_engine *e, int index) {
    deck *d = &e->decks[index];
    if (d->state != TDJ_PLAYING || !d->synced || d->bpm <= 0)
        return TDJ_SYNC_PHASE_FROM_POSITION;
    if (d->sync_phase == TDJ_SYNC_PHASE_ALIGNED || d->sync_phase == TDJ_SYNC_PHASE_OFFSET)
        return d->sync_phase;
    bool use_flux = d->loop_enabled && d->flux_enabled && (live_sync_clock_decks(e) & (1u << index));
    double position = use_flux ? d->continuing : d->position;
    double phase = deck_beat(d, position) - active_grid_downbeat(d) - bar_sync_reference(e, index);
    return fabs(remainder(phase, 4)) > 0.01 ? TDJ_SYNC_PHASE_OFFSET : TDJ_SYNC_PHASE_ALIGNED;
}

static bool refreshes_sync_phase(tdj_command c) {
    return c.kind == TDJ_TOUCH || c.kind == TDJ_PLAY || c.kind == TDJ_SEEK || c.kind == TDJ_JUMP ||
        c.kind == TDJ_CUE_RECALL || c.kind == TDJ_LOOP || c.kind == TDJ_LOOP_ROLL || c.kind == TDJ_BRAKE ||
        c.kind == TDJ_GRID || c.kind == TDJ_ADAPTIVE_GRID || c.kind == TDJ_SYNC_RESTORE ||
        (c.kind == TDJ_SYNC && c.flag == 0);
}

static void controls(tdj_engine *e) {
    unsigned read = atomic_load_explicit(&e->command_read, memory_order_relaxed);
    unsigned handled = 0;
    while (handled++ < COMMAND_CAPACITY && read != atomic_load_explicit(&e->command_write, memory_order_acquire)) {
        tdj_command c = e->commands[read];
        bool hardware = (c.id >> 63) != 0;
        // Ordinary commands retain their exact acknowledgement and asset
        // retirement contract. Hardware headphone selections have no asset
        // ownership; their independent completion watermark never needs UI drain.
        if (!hardware) {
            unsigned mw = atomic_load_explicit(&e->message_write, memory_order_relaxed);
            unsigned mr = atomic_load_explicit(&e->message_read, memory_order_acquire);
            if ((mr + MESSAGE_CAPACITY - mw - 1) % MESSAGE_CAPACITY < 2)
                break;
        }
        // A pad drag shares the current preview's source during both fades.
        bool same_touch = c.kind == TDJ_TOUCH && c.flag == 0 &&
            (c.value == TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG || c.value == TDJ_TOUCH_RESTART_PAD_PREVIEW);
        bool touch_noop = false;
        if (c.kind == TDJ_TOUCH && c.flag == 0 && c.value > TDJ_TOUCH_CUE_PARK && valid_deck_command(e, c.deck))
            touch_noop = !e->decks[c.deck].touch_active && !e->decks[c.deck].slice_play_preparing;
        bool s2mk2_scratch = c.flag == TDJ_TOUCH_S2MK2_RATE || c.flag == TDJ_TOUCH_S2MK2_CONTACT ||
                             c.flag == TDJ_TOUCH_S2MK2_ABSOLUTE_RATE;
        if (c.kind == TDJ_TOUCH && (c.flag == TDJ_TOUCH_WITH_RATE || c.flag == TDJ_TOUCH_FIXED_RATE_SLICE ||
            c.flag == TDJ_TOUCH_RESTORE_LOOP || s2mk2_scratch) &&
            valid_deck_command(e, c.deck)) {
            deck *d = &e->decks[c.deck];
            same_touch =
                d->touch_active &&
                ((d->jump_pending && !d->jump_loop && c.value == d->jump_frame && c.value2 == d->pending_touch_end) ||
                 (!d->jump_pending && c.value2 == d->touch_end &&
                  (c.value == d->touch_start || s2mk2_scratch)));
        }
        double cold_slice_deadline = NAN;
        tdj_play_retry cold_play = c.play_retry;
        bool retain_phase = valid_deck_command(e, c.deck) && preserves_sync_phase(&e->decks[c.deck], c);
        uint8_t phase_before[TDJ_DECK_COUNT];
        if (retain_phase) {
            for (int i = 0; i < e->deck_count; ++i)
                phase_before[i] = sync_phase_before_gesture(e, i);
        }
        int status = apply(e, c, &cold_slice_deadline, &cold_play);
        if (status == TDJ_OK) {
            if (valid_deck_command(e, c.deck)) {
                deck *d = &e->decks[c.deck];
                if (retain_phase) {
                    for (int i = 0; i < e->deck_count; ++i)
                        e->decks[i].sync_phase = phase_before[i];
                } else if (refreshes_sync_phase(c) &&
                           !(c.kind == TDJ_TOUCH && c.flag == 0 && c.value == TDJ_TOUCH_WAVEFORM_DROP)) {
                    d->sync_phase = TDJ_SYNC_PHASE_FROM_POSITION;
                }
                if (d->scratch_resume_at && c.kind == TDJ_TOUCH &&
                    (c.flag || !scheduled_scratch_release(c.value))) {
                    d->scratch_resume_at = 0;
                    if (d->scratch_prime.deadline)
                        reset_deck_keylock(e, c.deck);
                }
                if (d->scratch_resume_at && (c.kind == TDJ_JUMP || c.kind == TDJ_SEEK)) {
                    d->scratch_resume_at = 0;
                    d->touch_active = false;
                    d->continuing = d->position;
                    set_performance_rate(e, c.deck, 1, false);
                }
            }
            if (c.kind == TDJ_PANIC || c.kind == TDJ_PLAY ||
                (c.kind == TDJ_MIXER &&
                 (c.flag == TDJ_MIX_CROSSFADE || c.flag == TDJ_MIX_CROSSFADE_ASSIGNMENT || c.flag == TDJ_MIX_VOLUME))) {
                for (int i = 0; i < e->deck_count; ++i)
                    cancel_recovery(e, i);
            } else if (valid_deck_command(e, c.deck) &&
                       (c.kind == TDJ_LOAD || c.kind == TDJ_EJECT || c.kind == TDJ_SEEK || c.kind == TDJ_JUMP ||
                        c.kind == TDJ_LOOP || c.kind == TDJ_LOOP_ROLL ||
                        c.kind == TDJ_TOUCH || c.kind == TDJ_CUE_RECALL || c.kind == TDJ_GRID ||
                        (c.kind == TDJ_BRAKE && c.flag == 1) || c.kind == TDJ_ADAPTIVE_GRID || c.kind == TDJ_RATE ||
                        c.kind == TDJ_BRAKE || c.kind == TDJ_FREE_RATE || c.kind == TDJ_SYNC_RESTORE ||
                        c.kind == TDJ_SYNC)) {
                cancel_recovery(e, c.deck);
            }
            if (c.kind == TDJ_RECOVERY_MIX)
                add_claim(e, e->decks[(c.deck ^ 1)].asset, c.preparation_ticket_b, (unsigned)((c.deck ^ 1)), false);
            if (c.kind == TDJ_TEMPO) {
                for (int i = 0; i < e->deck_count; ++i)
                    add_claim(e, e->decks[i].asset, deck_ticket(&c, i), (unsigned)i, false);
            } else if (c.kind != TDJ_GRID_GROUP && valid_deck_command(e, c.deck)) {
                bool source_action = c.kind == TDJ_JUMP || c.kind == TDJ_LOOP || c.kind == TDJ_LOOP_ROLL ||
                                     c.kind == TDJ_TOUCH ||
                                     c.kind == TDJ_SEEK || c.kind == TDJ_CUE_RECALL || c.kind == TDJ_SYNC_RESTORE;
                if (source_action && !same_touch && !touch_noop)
                    release_deck_claims(e, (unsigned)c.deck);
                add_claim(e, e->decks[c.deck].asset, c.preparation_ticket, (unsigned)c.deck,
                          source_action && (e->decks[c.deck].jump_pending || e->decks[c.deck].scratch_resume_at));
            }
        }
        if (hardware) {
            if (status != TDJ_OK)
                atomic_store_explicit(&e->hardware_failed_sequence, c.id, memory_order_release);
            atomic_store_explicit(&e->hardware_completed_sequence, c.id, memory_order_release);
        } else {
            message(e, c.id, c.generation, status, cold_slice_deadline,
                    status == TDJ_SOURCE_COLD ? &cold_play : NULL);
        }
        if ((c.kind == TDJ_LOAD || (c.kind == TDJ_PAD_LOAD && c.asset)) && status != TDJ_OK)
            message(e, 0, c.generation, TDJ_RETIRED, NAN, NULL);
        read = (read + 1) % COMMAND_CAPACITY;
        atomic_store_explicit(&e->command_read, read, memory_order_release);
    }
}

void tdj_sync_set_beat_lock(tdj_engine *e, bool enabled) {
    atomic_store_explicit(&e->sync_entry_policy, enabled ? SYNC_BAR : SYNC_TEMPO_ONLY, memory_order_relaxed);
}

void tdj_mixer_set_sharp_crossfader(tdj_engine *e, bool enabled) {
    atomic_store_explicit(&e->sharp_crossfader, enabled, memory_order_relaxed);
}

void tdj_bass_assist_set_mode(tdj_engine *e, int32_t mode) {
    if (mode >= TDJ_BASS_OFF && mode <= TDJ_BASS_HANDOVER)
        atomic_store_explicit(&e->bass_mode, mode, memory_order_relaxed);
}
tdj_bass_assist_meter tdj_bass_assist_read(tdj_engine *e) {
    if (atomic_load_explicit(&e->bass_mode, memory_order_relaxed) == TDJ_BASS_OFF)
        return (tdj_bass_assist_meter){.leader = -1};
    for (unsigned attempt = 0; attempt < 4; ++attempt) {
        uint64_t before = atomic_load(&e->bass_sequence);
        if (before & 1)
            continue;
        tdj_bass_assist_meter result = {
            .available = atomic_load(&e->bass_available),
            .leader = atomic_load(&e->bass_leader),
            .correlation = atomic_load(&e->bass_correlation),
            .cancellation_db = atomic_load(&e->bass_cancellation),
            .reduction_a_db = atomic_load(&e->bass_reduction[0]),
            .reduction_b_db = atomic_load(&e->bass_reduction[1]),
        };
        if (before == atomic_load(&e->bass_sequence))
            return result;
    }
    return (tdj_bass_assist_meter){.leader = -1};
}
/**
 * Publishes bass measurements once per callback, outside the sample loop.
 */
static void publish_bass_assist(tdj_engine *e) {
    bass_assist *b = &e->bass;
    double a = b->power[0][0] + b->power[0][1], c = b->power[1][0] + b->power[1][1];
    double correlation = a > 0 && c > 0 ? b->covariance / sqrt(a * c) : 0;
    double ratio = a + c > 0 ? fmax(1e-6, 1 + 2 * b->covariance / (a + c)) : 1;
    atomic_fetch_add(&e->bass_sequence, 1);
    atomic_store(&e->bass_available, b->available);
    atomic_store(&e->bass_leader, b->leader);
    atomic_store(&e->bass_correlation, b->available ? fmax(-1, fmin(1, correlation)) : 0);
    atomic_store(&e->bass_cancellation, b->available ? fmax(0, -10 * log10(ratio)) : 0);
    for (unsigned i = 0; i < 2; ++i)
        atomic_store(&e->bass_reduction[i], -20 * log10(fmax(0.251188643150958, b->applied[i])));
    atomic_fetch_add(&e->bass_sequence, 1);
}
/**
 * Keeps bass decisions outside manual control and unavailable source states.
 */
static bool bass_decks_ready(const tdj_engine *e, bool pair) {
    return pair && e->decks[0].state == TDJ_PLAYING && e->decks[1].state == TDJ_PLAYING &&
        !e->decks[0].touch_active && !e->decks[1].touch_active &&
        !e->decks[0].braking && !e->decks[1].braking &&
        !e->decks[0].stream_starved && !e->decks[1].stream_starved;
}
void tdj_master_meter_enable(tdj_engine *e, bool enabled) {
    atomic_store_explicit(&e->master_meter_enabled, enabled, memory_order_relaxed);
}
tdj_master_meter tdj_master_meter_read(tdj_engine *e) {
    if (!atomic_load_explicit(&e->master_meter_enabled, memory_order_relaxed))
        return (tdj_master_meter){0};
    return (tdj_master_meter){
        atomic_load_explicit(&e->master_peak[0], memory_order_relaxed),
        atomic_load_explicit(&e->master_peak[1], memory_order_relaxed),
        atomic_load_explicit(&e->master_clip[0], memory_order_relaxed) != 0,
        atomic_load_explicit(&e->master_clip[1], memory_order_relaxed) != 0,
    };
}
static void update_master_meter(tdj_engine *e, const float *left, const float *right, uint32_t count) {
    if (!count || !atomic_load_explicit(&e->master_meter_enabled, memory_order_relaxed))
        return;
    float peak[2] = {0, 0};
    for (uint32_t i = 0; i < count; ++i) {
        peak[0] = fmaxf(peak[0], fabsf(left[i]));
        peak[1] = fmaxf(peak[1], fabsf(right[i]));
    }
    double decay = exp(-5 * count / e->rate);
    for (unsigned i = 0; i < 2; ++i) {
        double previous = atomic_load_explicit(&e->master_peak[i], memory_order_relaxed);
        atomic_store_explicit(&e->master_peak[i], fmax(peak[i], previous * decay), memory_order_relaxed);
        uint32_t clip = atomic_load_explicit(&e->master_clip[i], memory_order_relaxed);
        clip = peak[i] >= 1 ? (uint32_t)(e->rate * 0.4) : clip > count ? clip - count : 0;
        atomic_store_explicit(&e->master_clip[i], clip, memory_order_relaxed);
    }
}
void tdj_preview_set_generation(tdj_engine *e, uint64_t generation) {
    atomic_store_explicit(&e->auxiliary.preview.generation, generation, memory_order_release);
}
uint64_t tdj_preview_generation(tdj_engine *e) {
    return atomic_load_explicit(&e->auxiliary.preview.generation, memory_order_acquire);
}
uint64_t tdj_preview_consumed(tdj_engine *e) {
    preview_ring *preview = &e->auxiliary.preview;
    uint64_t generation = atomic_load_explicit(&preview->consumed_generation, memory_order_acquire);
    return generation == tdj_preview_generation(e) ? atomic_load_explicit(&preview->consumed, memory_order_relaxed) : 0;
}
bool tdj_preview_push(tdj_engine *e, const float *stereo, uint32_t count, double rate, uint64_t generation) {
    return preview_push(&e->auxiliary.preview, stereo, count, rate, generation);
}
uint32_t tdj_playing_pads(tdj_engine *e) {
    return atomic_load_explicit(&e->auxiliary.published_playing, memory_order_acquire);
}

void tdj_microphone_set_enabled(tdj_engine *e, bool enabled) {
    microphone_configure(&e->auxiliary, enabled ? 2 : 0);
}

void tdj_microphone_push(tdj_engine *e, const float *samples, uint32_t count, uint32_t stride, double rate) {
    tdj_external_input_push(e, samples, samples, count, stride, rate);
}
void tdj_external_input_push(tdj_engine *e, const float *left, const float *right, uint32_t count, uint32_t stride,
                             double rate) {
    const float *input[] = {left, right};
    const uint32_t strides[] = {stride, stride};
    microphone_push(&e->auxiliary, input, strides, count, 2, rate);
}
bool tdj_loop_recorder_prepare(tdj_engine *e) {
    if (atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire))
        return true;
    loop_recorder *r = loop_recorder_create(e->rate);
    if (!r)
        return false;
    loop_recorder *empty = NULL;
    if (!atomic_compare_exchange_strong_explicit(&e->loop_recorder_buffer, &empty, r,
                                                 memory_order_release, memory_order_relaxed))
        free(r);
    return true;
}
void tdj_loop_recorder_enable(tdj_engine *e, bool enabled) {
    if (!enabled) {
        atomic_store_explicit(&e->loop_recorder_enabled, false, memory_order_release);
        atomic_store_explicit(&e->loop_recorder_reset, true, memory_order_release);
    } else {
        atomic_store_explicit(&e->loop_recorder_enabled, true, memory_order_release);
    }
}
int32_t tdj_loop_recorder_state(tdj_engine *e) {
    return atomic_load_explicit(&e->loop_recorder_enabled, memory_order_acquire)
        ? atomic_load_explicit(&e->loop_recorder_status, memory_order_relaxed) : 0;
}

bool tdj_loop_recorder_request_export(tdj_engine *e) {
    int32_t state = LOOP_EXPORT_IDLE;
    return atomic_compare_exchange_strong_explicit(&e->loop_export_state, &state, LOOP_EXPORT_WAITING,
                                                   memory_order_release, memory_order_relaxed);
}
int32_t tdj_loop_recorder_export_frames(tdj_engine *e) {
    int32_t state = atomic_load_explicit(&e->loop_export_state, memory_order_acquire);
    if (state != LOOP_EXPORT_READY)
        return state == LOOP_EXPORT_WAITING ? 0 : -1;
    loop_recorder *r = atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire);
    return r ? (int32_t)r->count : -1;
}
bool tdj_loop_recorder_export(tdj_engine *e, float *stereo, uint32_t count) {
    if (!stereo || !count || tdj_loop_recorder_export_frames(e) != count)
        return false;
    loop_recorder *r = atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire);
    for (uint32_t i = 0; i < count; ++i) {
        double l, rr;
        loop_recorder_read(r, &r->samples[i], &l, &rr);
        stereo[2 * i] = (float)l;
        stereo[2 * i + 1] = (float)rr;
    }
    return true;
}
void tdj_loop_recorder_finish_export(tdj_engine *e) {
    atomic_store_explicit(&e->loop_export_state, LOOP_EXPORT_IDLE, memory_order_release);
}

void tdj_s4_mk1_input_set_enabled(tdj_engine *e, bool enabled) {
    atomic_store_explicit(&e->factory_s8_input, false, memory_order_relaxed);
    if (!enabled || atomic_load_explicit(&e->extra_prepared, memory_order_acquire))
        microphone_configure(&e->auxiliary, enabled ? (8 | 4) : 0);
}
void tdj_s4_input_set_channels(tdj_engine *e, uint32_t channels) {
    atomic_store_explicit(&e->factory_s8_input, false, memory_order_relaxed);
    if (channels == 0 || ((channels == 4 || channels == 6) &&
                         atomic_load_explicit(&e->extra_prepared, memory_order_acquire)))
        microphone_configure(&e->auxiliary, channels);
}
void tdj_s4_mic_set_level(tdj_engine *e, double level) {
    if (isfinite(level) && level >= 0 && level <= 1)
        atomic_store_explicit(&e->auxiliary.s4_mic_level, level, memory_order_relaxed);
}
void tdj_s4_input_push(tdj_engine *e, const float *const *input, const uint32_t *strides, uint32_t count,
                       uint32_t channels, double rate) {
    if (!input || !strides || (channels != 4 && channels != 6))
        return;
    uint64_t layout = atomic_load_explicit(&e->auxiliary.mic_configuration, memory_order_acquire);
    if (channels == 6 && (layout & 15) == 14) {
        if (e->mk2_capture_configuration != layout) {
            e->mk2_capture_configuration = layout;
            mk2_reset(&e->mk2[0]);
            mk2_reset(&e->mk2[1]);
        }
        const bool positioned = atomic_load_explicit(&mk2_index_ready, memory_order_acquire);
        for (unsigned side = 0; side < 2; ++side) {
            double speed = 0;
            unsigned pair = side * 2;
            bool valid = input[pair] && input[pair + 1] &&
                         timecode_speed(input[pair], input[pair + 1], strides[pair], strides[pair + 1], count, rate, &speed);
            mk2_decoder *decoder = &e->mk2[side];
            if (valid && positioned)
                mk2_scan(decoder, input[pair], strides[pair], count);
            else
                mk2_reset(decoder);
            uint64_t position = 0;
            if (decoder->position >= 0) {
                position = (uint64_t)decoder->position + 1;
                speed = copysign(speed, decoder->forward ? 1 : -1);
            }
            uint64_t previous = atomic_load_explicit(&e->timecode[side], memory_order_relaxed);
            uint64_t stamp = (previous >> 39) + 1;
            uint64_t sample = valid ? UINT64_C(65536) | (uint16_t)(int16_t)lrint(speed * 4096) : 0;
            atomic_store_explicit(&e->timecode[side], (stamp << 39) | (position << 17) | sample, memory_order_release);
        }
    }
    microphone_push(&e->auxiliary, input, strides, count, channels, rate);
}
void tdj_external_input_mix(tdj_engine *e, double level, double cue_gain) {
    if (isfinite(level) && level >= 0 && level <= 4)
        atomic_store_explicit(&e->auxiliary.input_level, level, memory_order_relaxed);
    if (isfinite(cue_gain) && cue_gain >= 0 && cue_gain <= 4)
        atomic_store_explicit(&e->auxiliary.input_cue, cue_gain, memory_order_relaxed);
}

bool tdj_render(tdj_engine *e, uint32_t count, float *left, float *right) {
    return tdj_render_buses(e, count, left, right, NULL, NULL);
}
typedef enum { MAIN_OUTPUT_RAW, MAIN_OUTPUT_BYPASS, MAIN_OUTPUT_COMPRESS } main_output_mode;
uint64_t tdj_cue_timing_now_ns(void) {
    struct timespec time;
    if (clock_gettime(CLOCK_MONOTONIC, &time) != 0)
        return 0;
    return (uint64_t)time.tv_sec * 1000000000u + (uint64_t)time.tv_nsec;
}
static bool render_buses_internal(tdj_engine *e, tdj_recording *recording, uint32_t count, float *left, float *right,
                                  float *cue_left, float *cue_right, main_output_mode main_output, bool measure_z1_cue);
bool tdj_render_buses(tdj_engine *e, uint32_t count, float *left, float *right, float *cue_left, float *cue_right) {
    return tdj_render_recorded_buses(e, NULL, count, left, right, cue_left, cue_right);
}
static bool render_recorded_buses(tdj_engine *e, tdj_recording *recording, uint32_t count, float *left, float *right,
                                  float *cue_left, float *cue_right, main_output_mode main_output, bool measure_z1_cue) {
#if defined(__aarch64__) || defined(__arm64__)
    if (!count)
        return render_buses_internal(e, recording, count, left, right, cue_left, cue_right, main_output, measure_z1_cue);
    uint64_t saved_fpcr;
    __asm__ volatile("mrs %0, fpcr" : "=r"(saved_fpcr));
    const uint64_t render_fpcr = saved_fpcr | (UINT64_C(1) << 24);
    if (render_fpcr != saved_fpcr)
        __asm__ volatile("msr fpcr, %0" ::"r"(render_fpcr) : "memory");
    const bool rendered = render_buses_internal(e, recording, count, left, right, cue_left, cue_right, main_output, measure_z1_cue);
    if (render_fpcr != saved_fpcr)
        __asm__ volatile("msr fpcr, %0" ::"r"(saved_fpcr) : "memory");
    return rendered;
#else
    return render_buses_internal(e, recording, count, left, right, cue_left, cue_right, main_output, measure_z1_cue);
#endif
}

bool tdj_render_recorded_buses(tdj_engine *e, tdj_recording *recording, uint32_t count, float *left, float *right,
                               float *cue_left, float *cue_right) {
    return render_recorded_buses(e, recording, count, left, right, cue_left, cue_right, MAIN_OUTPUT_RAW, false);
}
bool tdj_render_device_buses(tdj_engine *e, tdj_recording *recording, uint32_t count, float *left, float *right,
                            float *cue_left, float *cue_right, bool main_compressor_enabled, bool measure_z1_cue) {
    return render_recorded_buses(e, recording, count, left, right, cue_left, cue_right,
                                 main_compressor_enabled ? MAIN_OUTPUT_COMPRESS : MAIN_OUTPUT_BYPASS, measure_z1_cue);
}

static uint64_t saved_loop_file_block(const saved_loop_cache *slot, double position, double rate) {
    double offset = saved_loop_cache_offset(slot, position, rate);
    return (uint64_t)fmax(0, fmin(offset, slot->frames - 1)) / TDJ_STREAM_BLOCK_FRAMES;
}

static void request_saved_loop_file_pages(saved_loop_cache *slot, const deck *d, double cursor, double rate) {
    const uint64_t block = TDJ_STREAM_BLOCK_FRAMES;
    uint64_t position = saved_loop_file_block(slot, cursor, rate);
    uint64_t jump = d->jump_pending ? saved_loop_file_block(slot, d->jump_frame, rate) : UINT64_MAX;
    if (position == slot->file_block && jump == slot->file_jump_block)
        return;

    tdj_stream_request request = {.deck_generation = slot->request.generation};
    add_saved_loop_file_edges(&request, slot);
    add_saved_loop_file_range(&request, slot, position * block, (position + 1) * block);
    tdj_stream_render_require(slot->file, &request);
    add_saved_loop_file_range(&request, slot, (position ? position - 1 : 0) * block, (position + 5) * block);
    if (jump != UINT64_MAX)
        add_saved_loop_file_range(&request, slot, (jump ? jump - 1 : 0) * block, (jump + 2) * block);
    tdj_stream_render_request(slot->file, &request);
    slot->file_block = position;
    slot->file_jump_block = jump;
    atomic_store_explicit(&slot->file_read_ahead, true, memory_order_release);
}

static void update_saved_loop_file_pages(tdj_engine *e, unsigned index) {
    saved_loop_cache *active = e->active_saved_loop_cache[index];
    deck *d = &e->decks[index];
    const dry_transition *transition = &e->transitions[index];
    const prepared_loop_end *end = &transition->prepared_end;
    if (active && active->file)
        request_saved_loop_file_pages(active, d, end->active ? end->cursor : d->position, e->rate);
    if (!d->touch_active || !transition->saved_loop_audition || !d->loop_enabled || !d->keylock ||
        !atomic_load_explicit(&e->saved_loop_file_published, memory_order_acquire))
        return;
    const unsigned indices[] = {0, TDJ_SAVED_LOOP_ALTERNATE_SLOT};
    for (unsigned j = 0; j < sizeof(indices) / sizeof(*indices); ++j) {
        saved_loop_cache_slot *entry = &e->saved_loop_caches[index][indices[j]];
        uint64_t ticket = atomic_load_explicit(&entry->ticket, memory_order_acquire);
        saved_loop_cache *slot = claim_ready_loop_cache(entry, ticket, e->frame);
        if (!slot)
            continue;
        if (slot->file && slot->request.generation == d->generation &&
            slot->request.loop_start == d->loop_start && slot->request.loop_end == d->loop_end)
            request_saved_loop_file_pages(slot, d, d->position, e->rate);
        return_saved_loop_cache(slot);
    }
}

static bool render_buses_internal(tdj_engine *e, tdj_recording *recording, uint32_t count, float *left, float *right,
                                  float *cue_left, float *cue_right, main_output_mode main_output, bool measure_z1_cue) {
    if (count && (!left || !right || ((cue_left == NULL) != (cue_right == NULL))))
        return false;
    if (atomic_flag_test_and_set_explicit(&e->render_busy, memory_order_acquire)) {
        if (count) {
            memset(left, 0, count * sizeof(float));
            memset(right, 0, count * sizeof(float));
            if (cue_left) {
                memset(cue_left, 0, count * sizeof(float));
                memset(cue_right, 0, count * sizeof(float));
            }
        }
        return false;
    }
    // Retire a replaced window only after a callback that could have borrowed it ends.
    // Refresh borrowed pointers before any control can read the prior deck state.
    atomic_fetch_add_explicit(&e->vocal_render_epoch, 1, memory_order_seq_cst);
    const live_vocal *vocals[TDJ_DECK_COUNT] = {0};
    for (int i = 0; i < e->deck_count; ++i) {
        deck *d = &e->decks[i];
        const live_vocal *vocal = atomic_load_explicit(&e->vocals[i], memory_order_seq_cst);
        vocals[i] = vocal;
        d->vocal = vocal;
        int mode = 0;
        d->vocal_end = 0;
        if (vocal && d->asset && d->generation == vocal->generation) {
            d->vocal_end = vocal->first + atomic_load_explicit(&vocal->published, memory_order_acquire);
            if (d->position >= vocal->first && d->position + 4096 < d->vocal_end)
                mode = atomic_load_explicit(&e->vocal_modes[i], memory_order_relaxed);
        }
        if (mode != d->vocal_mode) {
            d->vocal_mode = mode;
            d->brake_primed = false;
            reset_deck_keylock(e, i);
            transition_request(e, i, 0);
        }
    }
    for (int i = 0; i < e->deck_count; i++) {
        if (e->decks[i].asset && !asset_is_used(e, e->decks[i].asset, 0, i, -1))
            tdj_stream_render_begin(e->decks[i].asset, e->frame);
        saved_loop_cache *slot = e->active_saved_loop_cache[i];
        if (slot && slot->file)
            tdj_stream_render_begin(slot->file, e->frame);
    }
    loop_recorder *loop = atomic_load_explicit(&e->loop_recorder_buffer, memory_order_acquire);
    int32_t export_state = atomic_load_explicit(&e->loop_export_state, memory_order_acquire);
    if (loop && export_state != LOOP_EXPORT_READY &&
        atomic_exchange_explicit(&e->loop_recorder_reset, false, memory_order_acquire))
        loop_recorder_clear(loop);
    controls(e);
    bool groove_auxiliary_clock = groove_clock_in_use(e);
    for (int i = 0; i < e->deck_count; ++i)
        groove_update(e, &e->decks[i], false, groove_auxiliary_clock);
    if (!atomic_load_explicit(&e->loop_recorder_enabled, memory_order_acquire))
        loop = NULL;
    if (export_state == LOOP_EXPORT_WAITING) {
        int32_t result = loop && loop->count && !loop->armed && !loop->recording && !loop->overdub
            ? LOOP_EXPORT_READY : LOOP_EXPORT_UNAVAILABLE;
        atomic_compare_exchange_strong_explicit(&e->loop_export_state, &export_state, result,
                                                memory_order_release, memory_order_relaxed);
    }
    auxiliary_mix *aux = &e->auxiliary;
    mic_block mic = microphone_begin(aux, e->rate);
    if (mic.channels == 2) {
        double input_level = atomic_load_explicit(&aux->input_level, memory_order_relaxed);
        double input_cue = atomic_load_explicit(&aux->input_cue, memory_order_relaxed);
        if (input_level != aux->input_master_ramp.target)
            ramp_set(&aux->input_master_ramp, input_level, e->mix.smoothing);
        if (input_cue != aux->input_cue_ramp.target)
            ramp_set(&aux->input_cue_ramp, input_cue, e->mix.smoothing);
    } else if (mic.channels == 6 || mic.shared_aux) {
        double level = atomic_load_explicit(&aux->s4_mic_level, memory_order_relaxed);
        if (level != aux->s4_mic_ramp.target)
            ramp_set(&aux->s4_mic_ramp, level, e->mix.smoothing);
    }
    preview_block preview = preview_begin(&aux->preview, e->rate);
    uint32_t preview_read = preview.read;
    bool capacity = !e->maximum_output_frames || count <= e->maximum_output_frames;
    for (int i = 0; capacity && i < e->deck_count; ++i)
        capacity = tdj_stream_can_render(e->decks[i].asset, count);
    if (!capacity) {
        if (count) {
            memset(left, 0, count * sizeof(float));
            memset(right, 0, count * sizeof(float));
            if (cue_left) {
                memset(cue_left, 0, count * sizeof(float));
                memset(cue_right, 0, count * sizeof(float));
            }
        }
        atomic_fetch_add_explicit(&e->vocal_render_epoch, 1, memory_order_seq_cst);
        atomic_flag_clear_explicit(&e->render_busy, memory_order_release);
        return false;
    }
    if (count)
        for (int i = 0; i < e->deck_count; i++)
            resume_starved_stream(e, i);
    uint64_t missing[TDJ_DECK_COUNT] = {0};
    uint64_t recorded_generations[TDJ_DECK_COUNT] = {0};
    uint32_t recorded_offsets[TDJ_DECK_COUNT] = {UINT32_MAX, UINT32_MAX, UINT32_MAX, UINT32_MAX};
    for (int index = 0; index < e->deck_count; index++) {
        deck *d = &e->decks[index];
        const live_vocal *vocal = vocals[index];
        int mode = 0;
        d->vocal = vocal;
        d->vocal_end = 0;
        if (vocal && d->asset && d->generation == vocal->generation) {
            d->vocal_end = vocal->first + atomic_load_explicit(&vocal->published, memory_order_acquire);
            if (d->position >= vocal->first && d->position + 4096 < d->vocal_end)
                mode = atomic_load_explicit(&e->vocal_modes[index], memory_order_relaxed);
        }
        if (mode != d->vocal_mode) {
            d->vocal_mode = mode;
            d->brake_primed = false;
            reset_deck_keylock(e, index);
            transition_request(e, index, 0);
        }
        if (d->asset && d->asset->stems[0]) {
            uint64_t mix = atomic_load_explicit(&e->stem_settings[index], memory_order_relaxed);
            uint64_t packet = atomic_load_explicit(&e->stem_send_settings[index], memory_order_relaxed);
            uint32_t sends = (packet >> 32) == (uint32_t)d->generation ? (uint32_t)packet : UINT32_MAX;
            bool split = false;
            if (sends != UINT32_MAX && atomic_load_explicit(&e->stem_keylocks[index], memory_order_acquire))
                for (unsigned slot = 0; slot < 3; ++slot) {
                    performance_fx *fx = &e->effects[index][slot];
                    split |= fx->enabled || fx->wet.value > 0 || fx->reverb_tail_active ||
                             fx_transpose_has_mix(fx) ||
                             (fx->kind == TDJ_EFFECT_FLANGER && flanger_has_mix(&fx->flanger)) ||
                             (fx->kind == TDJ_EFFECT_GATER && gater_has_mix(&fx->gater)) ||
                             (fx->kind == TDJ_EFFECT_BEATMASHER && (fx->beatmasher.latched || fx->beatmasher.release)) ||
                             (fx->kind == TDJ_EFFECT_DIGITAL_LOFI && lofi_has_mix(&fx->lofi)) ||
                             (fx->kind == TDJ_EFFECT_REVERB && fx->reverb_was_enabled);
                }
            if (mix != d->stem_mix || split != d->stem_split || (split && sends != d->stem_sends)) {
                bool reset = mix != d->stem_mix || split != d->stem_split;
                d->stem_mix = mix;
                d->stem_sends = sends;
                d->stem_split = split;
                if (reset) {
                    d->brake_primed = false;
                    reset_deck_keylock(e, index);
                }
                transition_request(e, index, 0);
            }
        }
        if (count && e->transitions[index].late_flux_cache_speed)
            retry_late_flux_cache(e, index);
        else if (count && e->transitions[index].retry_parked_loop_cache)
            take_parked_loop_play_cache(e, index, d, false);
        else if (count && (e->transitions[index].recall_loop_cache_ticket ||
                           e->transitions[index].recall_loop_alternate_ticket))
            retry_held_loop_cache(e, index);
        double bpm, beat;
        effect_clock(e, index, &bpm, &beat);
        for (int slot = 0; slot < 3; slot++) {
            performance_fx *fx = &e->effects[index][slot];
            fx_prepare(fx, e->rate, fx->dotted_delay ? e->bpm : bpm);
            fx_begin_block(fx, fx->y, count);
        }
    }
    unsigned preview_fade_length = prepared_hotcue_fade_length(e->rate);
    const bool reference_held_fade = held_saved_loop_uses_reference_clock(e->rate);
    const uint64_t retire_lead = (uint64_t)ceil((PREPARED_HOTCUE_FADE_LEAD + 1) * e->rate / 44100);
    uint64_t target_frames[TDJ_DECK_COUNT] = {UINT64_MAX, UINT64_MAX, UINT64_MAX, UINT64_MAX};
    uint64_t waveform_leads[TDJ_DECK_COUNT] = {UINT64_MAX, UINT64_MAX, UINT64_MAX, UINT64_MAX};
    unsigned waveform_begin[TDJ_DECK_COUNT] = {0};
    unsigned prepared_gain_until[TDJ_DECK_COUNT] = {0};
    uint64_t exit_frames[TDJ_DECK_COUNT] = {UINT64_MAX, UINT64_MAX, UINT64_MAX, UINT64_MAX};
    double prepared_step[TDJ_DECK_COUNT] = {0};
    for (int i = 0; i < e->deck_count; ++i) {
        deck *d = &e->decks[i];
        if (d->state == TDJ_QUEUED) {
            target_frames[i] = output_frame_for_beat(e, d->target, false);
            dry_transition *transition = &e->transitions[i];
            if (transition->queued_waveform && d->ordinary_freeze && (d->touch_active || d->slice_play_promoted)) {
                // TDJ1 rounds the audio read deadline down. Keep the queued beat clock.
                uint64_t deadline = output_frame_for_beat(e, d->target, true);
                unsigned lead = preview_fade_length - 1;
                uint64_t first = deadline >= lead ? deadline - lead : 0;
                waveform_leads[i] = first < transition->queued_waveform_request ? transition->queued_waveform_request : first;
                // Use audio published by this block while the queued voice is still silent.
                uint64_t first_read = e->frame > waveform_leads[i] ? e->frame : waveform_leads[i];
                if (!e->active_saved_loop_cache[i] && !transition->playing && first_read <= target_frames[i] &&
                    first_read - e->frame < count)
                    take_freeze_waveform_entry(e, i, d, first_read - waveform_leads[i]);
            }
        }
        bool releasing_loop = d->jump_pending && d->jump_loop && d->pending_loop_end <= 0;
        if (!releasing_loop)
            d->promoted_exit = PROMOTED_EXIT_IDLE;
        if (d->tempo_change.keeps_loop) {
            if (d->state != TDJ_PLAYING || !d->loop_enabled || (d->jump_pending && d->promoted_exit == PROMOTED_EXIT_IDLE))
                clear_saved_loop_tempo_changes(d);
        } else if (d->tempo_change.follows_exit) {
            bool keeps_queued_exit = d->promoted_exit == PROMOTED_EXIT_QUEUED && d->tempo_change.prior_release_deadline;
            if (!playing_saved_loop_exit(d) && !keeps_queued_exit)
                clear_saved_loop_tempo_changes(d);
        } else if (!releasing_loop)
            clear_saved_loop_tempo_changes(d);
        if (d->promoted_exit == PROMOTED_EXIT_MIXING)
            exit_frames[i] = d->promoted_exit_frame;
        else if (d->promoted_exit == PROMOTED_EXIT_QUEUED)
            exit_frames[i] = promoted_exit_output_frame(e, i);
        else if (d->jump_pending && (d->jump_kind == JUMP_GRID_RESET || d->jump_kind == JUMP_STRIPE || ordinary_loop_exit_pending(d)))
            exit_frames[i] = d->pad_preview_return_frame ? d->pad_preview_return_frame
                : output_frame_for_beat(e, d->jump_beat, false);
        grid_reset_voice *reset_voice = &e->grid_reset_voices[i];
        if (atomic_load_explicit(&reset_voice->state, memory_order_acquire) == RESET_VOICE_MIXING &&
            (reset_voice->cut_frame != exit_frames[i] || !splice_voice_matches(e, i)))
            atomic_store_explicit(&reset_voice->state, RESET_VOICE_IDLE, memory_order_release);
        if (e->transitions[i].prepared_varispeed && d->asset && d->loop_enabled && !d->keylock &&
            !d->map.count && !d->groove.mode && !d->vocal_mode && !stem_active(d) &&
            fabs(source_rate(e, d) - 1) > 1e-12)
            prepared_step[i] = (double)loop_resample_step(e, d) / LOOP_RESAMPLE_ONE;
    }
    unsigned active_patterns[TDJ_PATTERN_UNITS], pattern_count = 0;
    for (unsigned i = 0; i < TDJ_PATTERN_UNITS; ++i) {
        uint64_t settings = atomic_load_explicit(&e->pattern_settings[i], memory_order_relaxed);
        pattern_voice *voice = &e->patterns[i];
        voice->settings = settings;
        if ((settings & 0x1f0000) > 0x100000 && e->running) {
            unsigned slot = (settings >> 51) & 31;
            const pattern_kit *kit = slot >= 1 && slot <= PATTERN_KITS
                ? atomic_load_explicit(&e->pattern_kits[slot - 1], memory_order_acquire) : NULL;
            pattern_prepare_pcm(voice, kit ? &kit->sounds[(settings >> 56) & 7] : NULL, e->rate);
            if (!slot || kit)
                active_patterns[pattern_count++] = i;
        } else {
            voice->step = INT64_MIN;
            voice->remaining = 0;
            voice->sound = NULL;
            voice->preset = NULL;
        }
    }
    bool s4 = mic.channels >= 4;
    bool s8 = atomic_load_explicit(&e->factory_s8_input, memory_order_relaxed);
    uint32_t live_inputs = atomic_load_explicit(&e->factory_live_inputs, memory_order_relaxed);
    int mix_decks = s4 && !mic.z2 ? TDJ_DECK_COUNT : e->deck_count;
    int bass_mode = atomic_load_explicit(&e->bass_mode, memory_order_relaxed);
    bool bass_running = bass_assist_begin(&e->bass, bass_mode, e->decks[0].generation, e->decks[1].generation);
    bool bass_pair = e->deck_count == 2 && mix_decks == 2 && !live_inputs &&
        e->mix.decks[0].crossfader_assignment.target == -1 &&
        e->mix.decks[1].crossfader_assignment.target == 1;
    if (bass_running && !bass_decks_ready(e, bass_pair))
        bass_assist_suspend(&e->bass);
    if (!count && bass_running)
        publish_bass_assist(e);
    mixer_prepare_output_levels(&e->mix, count);
    // Give an earlier scratch return priority over new returns in this callback.
    int waiting_keylock_deck = -1;
    uint64_t oldest_keylock_return = e->frame;
    for (int i = 0; i < mix_decks; ++i) {
        e->mix.decks[i].peak = 0;
        eq_prepare(&e->mix.decks[i].eq, count, e->mix.eq_blend_step);
        gain_sweep_prepare(&e->mix.decks[i].gain, count, true);
        gain_sweep_prepare(&e->mix.decks[i].cue, count, true);
        deck *d = &e->decks[i];
        if (count <= 128 && !uses_scratch_filter(d) && d->scratch_keylock_return &&
            d->scratch_keylock_return_frame < oldest_keylock_return &&
            d->state == TDJ_PLAYING && !d->stream_starved && !d->braking && d->performance_rate == 1 &&
            d->keylock && !d->stem_split && fabs(source_rate(e, d) - 1) > 1e-12) {
            waiting_keylock_deck = i;
            oldest_keylock_return = d->scratch_keylock_return_frame;
        }
    }
    if (waiting_keylock_deck < 0 && count && count <= 128 && mix_decks == 2 &&
        (e->decks[0].scratch_keylock_return || e->decks[0].scratch_resume_at) &&
        audible_second_return_first(e, count, cue_left != NULL))
        waiting_keylock_deck = 1;
    bool keylock_rebuild_started = false;
    uint64_t prime_counts[2];
    bool may_prepare_return = count && count <= 128 && mix_decks == 2 &&
        !e->decks[0].stem_split && !e->decks[1].stem_split && should_prepare_scratch_pair(e, e->frame + count);
    if (may_prepare_return)
        for (int i = 0; i < 2; ++i)
            prime_counts[i] = tdj_keylock_prime_count(e->keylocks[i]);
    // Retain a master contribution through control-only drains. Zero means no contribution.
    uint64_t master_audio_frames[TDJ_DECK_COUNT] = {0};
    unsigned centred_frames = 0;
    bool sharp_crossfader = atomic_load_explicit(&e->sharp_crossfader, memory_order_relaxed);
    bool automatic_faders = false;
    for (int i = 0; i < e->deck_count; ++i)
        automatic_faders |= e->decks[i].recovery_mix;
    if (!automatic_faders)
        mixer_prepare_master_levels(&e->mix, mix_decks, count, sharp_crossfader);
    crossfader_attenuation crossfader = {0};
    unsigned hotcue_segment_frames = (unsigned)fmax(1, round(HOTCUE_SEGMENT_FRAMES * e->rate / 44100));
    double cache_reference_step = 44100 / e->rate;
    unsigned eof_taper_frames = transport_edge_frames(e);
    uint32_t next_hotcue_segment = 0;
    tdj_recording_block capture = tdj_recording_begin_block(recording, count);
    bool measuring_b_cue = measure_z1_cue && cue_left && !e->decks[1].first_z1_cue_render_ns;
    for (uint32_t f = 0; f < count; ++f) {
        bool segment_boundary = f == next_hotcue_segment;
        if (segment_boundary)
            next_hotcue_segment += hotcue_segment_frames;
        double l = 0, r = 0, cl = 0, cr = 0, b_cue_peak = 0;
        double bass_samples[2][2], bass_levels[2];
        double duck[TDJ_DECK_COUNT];
        if (pattern_count) {
            for (unsigned i = 0; i < TDJ_DECK_COUNT; ++i)
                duck[i] = 1;
            double clock_step = beat_now(e) * 4;
            int64_t step = (int64_t)floor(clock_step);
            for (unsigned n = 0; n < pattern_count; ++n) {
                pattern_voice *voice = &e->patterns[active_patterns[n]];
                if (voice->step == INT64_MIN && clock_step - (double)step > e->bpm * 4 / (60 * e->rate))
                    voice->step = step;
                double sample = voice->sound
                    ? pattern_sample_pcm(voice, step, clock_step * 0.25) : pattern_sample(voice, step, e->rate);
                l += sample;
                r += sample;
                if (voice->settings & UINT64_C(0x200000)) {
                    for (unsigned i = 0; i < TDJ_DECK_COUNT; ++i)
                        if (voice->settings & (UINT64_C(0x10000) << i))
                            duck[i] = fmin(duck[i], 1 - fabs(sample) * 0.8);
                }
            }
        }
        double live[6];
        if (s4)
            microphone_next(aux, &mic, live);
        bool audible[TDJ_DECK_COUNT] = {false};
        bool automatic_crossfade = false;
        for (int i = 0; i < e->deck_count; i++) {
            deck *d = &e->decks[i], *other = &e->decks[(i ^ 1)];
            if (!d->recovery_mix || d->state != TDJ_PLAYING || d->stream_starved)
                continue;
            if (other->generation != d->recovery_incoming_generation) {
                d->recovery_mix = false;
                continue;
            }
            if (d->position >= d->recovery_mix_start) {
                if (!d->recovery_mixing) {
                    mixer_deck *channel = &e->mix.decks[(i ^ 1)];
                    if (other->state == TDJ_PLAYING || other->state == TDJ_QUEUED || channel->volume.target <= 0.001 ||
                        channel->gain.target <= 0.001 || (channel->filter_enabled && fabs(channel->filter_x) > 0.99)) {
                        d->recovery_mix = false;
                        continue;
                    }
                    other->state = TDJ_PLAYING;
                    other->last_start = e->frame;
                    d->recovery_mixing = true;
                    ramp_set(&e->mix.sharp_mix, 0, 0);
                }
                double first = deck_beat(d, d->recovery_mix_start), last = deck_beat(d, d->recovery_end);
                double progress = fmax(0, fmin(1, (deck_beat(d, d->position) - first) / (last - first)));
                ramp_set(&e->mix.crossfader, (i & 1) == 0 ? progress : 1 - progress, 0);
                automatic_crossfade = true;
            }
        }
        double cross = ramp_next(&e->mix.crossfader);
        crossfader = mixer_crossfader_response(&e->mix, cross, sharp_crossfader && !automatic_crossfade);
        double master = gain_sweep_next(&e->mix.master, e->mix.gain_table);
        for (int i = 0; i < mix_decks; ++i) {
            deck *d = &e->decks[i];
            if (d->scratch_resume_at && e->frame >= d->scratch_resume_at) {
                d->scratch_resume_at = 0;
                if (d->state == TDJ_PLAYING && d->touch_active && d->scratch_resume_position < 0 &&
                    d->synced && !d->map.count && !d->loop_enabled) {
                    // Advance the pre-roll clock. Keep the scratch audible until a file read can start.
                    unsigned segment = count - f < next_hotcue_segment - f ? count - f : next_hotcue_segment - f;
                    d->scratch_resume_position += segment * d->asset->rate / e->rate * source_rate(e, d);
                    d->scratch_resume_at = e->frame + segment;
                } else if (d->state == TDJ_PLAYING && d->touch_active) {
                    tdj_command release = {.kind = TDJ_TOUCH, .deck = i, .generation = d->generation,
                                           .value = d->scratch_resume_synced ? TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME
                                                                             : TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME,
                                           .value2 = d->scratch_resume_rate, .value3 = d->scratch_resume_position};
                    int status = apply(e, release, NULL, NULL);
                    if (status == TDJ_SOURCE_CAPACITY) {
                        release.value3 = d->position;
                        status = apply(e, release, NULL, NULL);
                    }
                    if (status == TDJ_SOURCE_COLD) {
                        e->transitions[i].motion.press_release_length = 0;
                        d->scratch_resume_at = e->frame + count - f;
                    } else if (status != TDJ_OK) {
                        d->touch_active = false;
                        set_performance_rate(e, i, 1, false);
                    }
                }
            }
            bool line = !d->asset && (mic.z2 ? i < 2 && (live_inputs & (1u << i))
                : s4 && i >= 2 && !(mic.shared_aux && i == 3) && (!s8 || (live_inputs & (1u << i))));
            if (i >= 2 && !line && !d->asset && !e->transitions[i].playing && !e->transitions[i].remaining)
                continue;
            dry_transition *transition = &e->transitions[i];
            if (segment_boundary && transition->pad_scratch_waiting) {
                unsigned frames = count - f < next_hotcue_segment - f ? count - f : next_hotcue_segment - f;
                advance_pad_preview_scratch(e, i, d, frames);
            }
            if (d->terminal_flux_end && (d->state != TDJ_PLAYING || !d->loop_enabled || d->touch_active))
                stop_terminal_flux_tail(e, i);
            saved_loop_cache *queued_waveform = d->state == TDJ_QUEUED && transition->hotcue.waveform_entry &&
                e->frame >= waveform_leads[i]
                ? unlooped_preview_cache(e, i) : NULL;
            if (queued_waveform && !transition->hotcue.age) {
                d->position = freeze_waveform_read(e, d, queued_waveform->request.speed, e->frame - waveform_leads[i]);
                waveform_begin[i] = f;
            }
            if (d->state == TDJ_QUEUED && e->frame >= target_frames[i]) {
                if (d->position != d->queued_origin && !queued_waveform) {
                    bool prepared_preview = transition->preview_fade || transition->preview_started ||
                        d->promoted_exit == PROMOTED_EXIT_MIXING;
                    d->continuing = prepared_preview ? fmax(d->loop_start, d->position) : d->position;
                    if (!prepared_preview && !pad_preview_cache(e, i))
                        reset_deck_keylock(e, i);
                } else if (!queued_waveform && !transition->playing && waveform_leads[i] != UINT64_MAX)
                    align_cold_freeze_start(e, d, waveform_leads[i]);
                transition->queued_waveform = false;
                d->state = TDJ_PLAYING;
                d->last_start = e->frame;
            }
            bool terminal_pad = d->pad_preview_terminal_return && d->pad_preview_drag && d->jump_pending &&
                d->pad_preview_return_frame;
            bool terminal_poll = segment_boundary;
            bool terminal_before_fade = d->pad_preview_return_frame >= e->frame + preview_fade_length - 1;
            double terminal_reference_age = 0, terminal_reference_poll_age = 0;
            if (terminal_pad && d->pad_preview_reference_start) {
                const double reference_frame = (double)e->frame * cache_reference_step;
                terminal_reference_age = reference_frame - d->pad_preview_reference_start;
                terminal_before_fade = terminal_reference_age <= 0;
                terminal_reference_poll_age = round(terminal_reference_age);
                if (!d->pad_preview_retire_age && (f || cache_reference_step > 1)) {
                    // An extra output sample at the end of a callback is part of its last reference segment.
                    const double callback = cache_reference_step > 1
                        ? clipped_pad_reference_callback(d, e->frame - f, count, cache_reference_step)
                        : round((double)(e->frame - f) * cache_reference_step);
                    const double segment = f ? round((reference_frame - callback) / HOTCUE_SEGMENT_FRAMES) : 0;
                    const double boundary = callback + segment * HOTCUE_SEGMENT_FRAMES;
                    terminal_poll = !f || (segment > 0 && round(boundary / cache_reference_step) == (double)e->frame);
                    if (terminal_poll && cache_reference_step > 1) {
                        terminal_reference_poll_age = round(boundary - d->pad_preview_reference_start);
                        terminal_before_fade = terminal_reference_poll_age <= 0;
                    }
                }
            }
            if (terminal_pad && terminal_poll && terminal_before_fade && d->position >= d->asset->frames) {
                // The file-end report cancels a return that has not started in this segment.
                d->continuing = d->position = d->asset->frames;
                transition->pad_scratch_tail = preview_fade_length;
                end_deck_source(d);
                reset_deck_keylock(e, i);
                terminal_pad = false;
            }
            bool ordinary_loop_exit = ordinary_loop_exit_pending(d);
            bool jump_due = d->jump_pending && (d->pad_preview_return_frame ? e->frame >= d->pad_preview_return_frame
                : (d->promoted_exit != PROMOTED_EXIT_IDLE || d->jump_kind == JUMP_GRID_RESET || ordinary_loop_exit)
                    ? e->frame >= exit_frames[i] : beat_now(e) >= d->jump_beat);
            bool completes_loop_fade = jump_due && ordinary_loop_exit &&
                transition->loop_exit_blended_until == e->frame && e->frame > d->jump_request_frame;
            bool first_slice_read = jump_due && waiting_for_slice(d);
            if (first_slice_read) {
                d->state = TDJ_PLAYING;
                if (d->slice_play_promoted)
                    d->last_start = e->frame;
            }
            mixer_deck *channel = &e->mix.decks[i];
            double level = mixer_next_master_level(&e->mix, channel, crossfader, automatic_faders);
            double cue = gain_sweep_next(&channel->cue, e->mix.gain_table);
            hotcue_transition *fade = &transition->hotcue;
            prepared_loop_end *prepared_end = &transition->prepared_end;
            bool terminal_release = d->asset && fade->promoted_release && fade->cue >= d->asset->frames;
            bool eof_taper = tapers_unity_saved_loop_end(e, d, fade);
            scratch_motion *motion = &transition->motion;
            bool scratch_loop = motion->signed_head && d->loop_enabled && uses_scratch_filter(d);
            if (segment_boundary && fade->length) {
                if ((fade->scratch_press && fade->age == fade->length) ||
                    (fade->scratch_release && fade->incoming_age == fade->length)) {
                    fade->length = 0;
                } else if (fade->scratch_release && (fade->age + 1 >= fade->length ||
                           (fade->filtered_scratch && transition->motion.press_release_length &&
                            !transition->motion.press_release_remaining))) {
                    fade->filtered_scratch = false;
                    fade->read_outgoing = false;
                    fade->outgoing_l = fade->outgoing_r = 0;
                }
            }
            if (transition->press_tail.length && transition->press_tail.age == transition->press_tail.length)
                transition->press_tail.length = 0;
            if (d->state == TDJ_PLAYING && !first_slice_read &&
                (!isfinite(d->position) || (!scratch_loop && !prepared_end->active && d->position >= d->asset->frames &&
                 !terminal_pad && !((terminal_release || eof_taper) && fade->length) &&
                 !(jump_due && direct_jump_at_file_end(d)))))
                end_deck_source(d);
            if (d->braking && d->state != TDJ_PLAYING)
                brake_clear(e, i);
            groove_update(e, d, true, groove_auxiliary_clock);
            bool preview_lead = d->state == TDJ_QUEUED && (queued_waveform || d->promoted_exit == PROMOTED_EXIT_MIXING ||
                transition->preview_started ||
                (transition->preview_fade && target_frames[i] - e->frame < preview_fade_length));
            bool playing = d->state == TDJ_PLAYING || preview_lead;
            bool scratch_fade = transition->hotcue.length && transition->hotcue.scratch_release;
            bool ended_scratch_fade = d->asset && d->state == TDJ_ENDED && scratch_fade;
            bool ended_pad_scratch = d->state == TDJ_ENDED && transition->pad_scratch_tail;
            if (playing)
                d->has_started = true;
            if (playing && transition->preview_fade && !transition->preview_started) {
                if (transition->retry_queued_loop_cache) {
                    if (transition->saved_loop_audition && d->loop_enabled && !e->active_saved_loop_cache[i])
                        take_saved_loop_cache(e, i, d, transition->recall_loop_cache_ticket,
                                              transition->recall_loop_alternate_ticket, d->loop_start);
                    transition->retry_queued_loop_cache = false;
                }
                if (transition->saved_loop_audition && preview_lead &&
                    e->rate != 44100 && d->keylock && synced_fixed_grid(d) &&
                    target_frames[i] >= preview_fade_length - 1) {
                    transition->saved_loop_preview_phase = queued_loop_preview_phase(e, d, target_frames[i],
                                                                                    preview_fade_length);
                }
                transition->preview_started = true;
            }
            if (playing != transition->playing && !ended_scratch_fade && !ended_pad_scratch) {
                if (!transition->preview_fade) {
                    if (!playing || !unlooped_preview_cache(e, i)) {
                        transition_request(e, i, 0);
                        if (playing && !first_slice_read && d->last_start == e->frame)
                            take_parked_loop_play_cache(e, i, d, true);
                    }
                } else if (playing && transition->last_l == 0 && transition->last_r == 0)
                    transition->pending = false;
            }
            transition->playing = playing;
            bool held_scratch = playing && uses_scratch_filter(d);
            if (segment_boundary && playing && d->asset && d->loop_enabled && !d->touch_active && !d->keylock &&
                !d->braking && !d->stream_starved && (!d->jump_pending || ordinary_loop_exit) &&
                !d->map.count && !d->groove.mode &&
                d->performance_rate == 1) {
                unsigned frames = count - f < hotcue_segment_frames ? count - f : hotcue_segment_frames;
                loop_resampler *resampler = &transition->loop_playback;
                if (transition->loop_playback_frame != e->frame || e->frame == 0)
                    resampler->phase = (uint32_t)((d->position - floor(d->position)) * LOOP_RESAMPLE_ONE);
                uint32_t step = loop_resample_step(e, d);
                if (step) {
                    advance_loop_resampler(resampler, step, frames);
                    transition->loop_playback_frame = e->frame + frames;
                }
            }
            if (segment_boundary && (held_scratch || (fade->length && fade->filtered_scratch))) {
                unsigned frames = count - f < hotcue_segment_frames ? count - f : hotcue_segment_frames;
                if (held_scratch && !d->scratch_resume_at)
                    motion->press_release_length = 0;
                if (held_scratch && fade->scratch_press && fade->age + 1 < fade->length &&
                    d->scratch_resume_at > e->frame &&
                    (d->scratch_resume_position >= 0 || !d->scratch_resume_synced) && !d->stream_failed) {
                    uint64_t until = d->scratch_resume_at - e->frame;
                    if (until < frames) {
                        // Reverse the scratch gain at the start of this segment.
                        motion->press_release_remaining = fade->age;
                        motion->press_release_length = fade->length;
                    }
                }
                if (!f) {
                    double counts = (double)d->scratch_encoder_position - motion->consumed_position;
                    motion->consumed_position = d->scratch_encoder_position;
                    motion->reference = (float)(counts * (128 * e->rate / 44100) / count);
                }
                double speed = source_rate(e, d);
                double platter = held_scratch ? d->scratch_source_rate : fade->scratch_rate;
                double source_step = d->asset->rate / e->rate;
                double reserve_rate = held_scratch ? d->scratch_reserve_rate : fade->scratch_reserve_rate;
                scratch_segment(motion, platter, fmax(4 * speed, reserve_rate), source_step, frames);
                scratch_filter_update(&transition->scratch, platter, e->rate, false);
                float read_step = (float)(motion->read_rate * source_step);
                double position = held_scratch ? d->position : fade->outgoing_frame;
                if (motion->signed_head && position == 0)
                    position = fmin(0, motion->last_position);
                bool wrap_scratch_voice = motion->signed_head && d->loop_enabled &&
                    (scratch_loop || (fade->scratch_release && fade->filtered_scratch));
                if (wrap_scratch_voice && position == d->asset->frames - 1)
                    position = fmax(position, motion->last_position);
                if (held_scratch && motion->report_lead > 0 && motion->cursor_valid) {
                    double cursor = scratch_report_cursor(motion, d->asset->rate / 44100);
                    motion->report_lead = fmax(0, motion->report_lead - fabs(cursor - motion->report_cursor));
                    motion->report_cursor = cursor;
                }
                if (wrap_scratch_voice) {
                    double wrapped = wrap_scratch_cursor(motion, d, position, read_step);
                    if (wrapped != position) {
                        position = wrapped;
                        if (held_scratch)
                            d->position = position;
                        else
                            fade->outgoing_frame = position;
                    }
                }
                scratch_cursor_begin(motion, position, read_step);
                scratch_file_head(motion, frames);
                if (!held_scratch)
                    fade->scratch_step = read_step;
            }
            if (!playing) {
                if (d->slice_play_preparing || (d->slice_play_promoted && waiting_for_slice(d))) {
                    double step = d->asset->rate / e->rate * source_rate(e, d);
                    advance_playback_timelines(e, d, step, true);
                }
                d->grid_click_position_valid = false;
                int pair = mic.z2 ? i : i - 2;
                double zero_l = line ? live[pair * 2] : 0;
                double zero_r = line ? live[pair * 2 + 1] : 0;
                if (ended_pad_scratch)
                    mix_pad_scratch_tail(transition, &zero_l, &zero_r);
                if (ended_scratch_fade)
                    mix_hotcue(transition, fade, &e->hotcue_tails[i], d, count - f, f, hotcue_segment_frames,
                               0, segment_boundary, true, &zero_l, &zero_r);
                if (transition->press_tail.length)
                    mix_hotcue(transition, &transition->press_tail, &e->hotcue_tails[i], d, count - f, f,
                               hotcue_segment_frames, d->asset->rate / e->rate * source_rate(e, d),
                               segment_boundary, true, &zero_l, &zero_r);
                transition_sample(transition, &zero_l, &zero_r);
                process_deck_signal(e, i, &zero_l, &zero_r, 0, 0);
                l += zero_l * level;
                r += zero_r * level;
                if (bass_running && i < 2) {
                    bass_samples[i][0] = zero_l;
                    bass_samples[i][1] = zero_r;
                    bass_levels[i] = level;
                }
                cl += zero_l * cue;
                cr += zero_r * cue;
                continue;
            }
            bool can_retire_tempo_voice = fade->weighted_tempo_tail && fade->length &&
                (reference_held_fade ? e->frame + retire_lead >= d->tempo_change.deadline : segment_boundary);
            if (d->tempo_change.keeps_loop &&
                (e->frame + preview_fade_length > d->tempo_change.deadline || can_retire_tempo_voice) &&
                (d->promoted_exit == PROMOTED_EXIT_IDLE ||
                 exit_frames[i] >= d->tempo_change.deadline + preview_fade_length)) {
                unsigned segment = count - f < next_hotcue_segment - f ? count - f : next_hotcue_segment - f;
                uint64_t segment_deadline = e->frame + segment - 1 + preview_fade_length;
                if (segment_deadline > d->tempo_change.deadline) {
                    unsigned skip = coalesced_saved_loop_tempo_changes(d, segment_deadline, exit_frames[i],
                                                                       preview_fade_length);
                    // TDJ1 starts only the last replacement due in this segment.
                    saved_loop_tempo_change selected = skip ? queued_saved_loop_tempo(d, skip - 1) : d->tempo_change;
                    if (can_retire_tempo_voice && selected.overlaps_fade && !selected.starts_past_loop) {
                        if (!reference_held_fade) {
                            fade->tempo_retire_age = fade->age + 1;
                        } else if (!fade->tempo_retire_age) {
                            // The retire ramp starts one reference frame before the incoming ramp.
                            double deadline = held_loop_reference_deadline(selected, e->rate);
                            uint64_t retire = (uint64_t)round((deadline - PREPARED_HOTCUE_FADE_LEAD - 1) * e->rate / 44100);
                            if (e->frame >= retire) {
                                uint64_t late = e->frame - retire;
                                fade->tempo_retire_age = fade->age - (late < fade->age ? (unsigned)late : fade->age) + 1;
                            }
                        }
                    }
                    if (e->frame + preview_fade_length > d->tempo_change.deadline) {
                        if (skip)
                            consume_saved_loop_tempo_changes(d, skip, d->tempo_change.outgoing_speed);
                        if (e->frame + preview_fade_length > d->tempo_change.deadline)
                            begin_saved_loop_tempo_change(e, i, preview_fade_length, segment, 0);
                    }
                }
            }
            if (d->promoted_exit == PROMOTED_EXIT_QUEUED) {
                if (tempo_replaces_loop_exit(d) && e->frame + preview_fade_length > exit_frames[i]) {
                    unsigned segment = count - f < next_hotcue_segment - f ? count - f : next_hotcue_segment - f;
                    uint64_t segment_deadline = e->frame + segment - 1 + preview_fade_length;
                    unsigned skip = coalesced_saved_loop_tempo_changes(d, segment_deadline, exit_frames[i],
                                                                       preview_fade_length);
                    if (skip) {
                        saved_loop_cache *slot = e->active_saved_loop_cache[i];
                        if (!transition->preview_fade && slot && saved_loop_cache_matches(e, d, slot)) {
                            // The first due handoff starts retiring the loop even if a later voice takes over.
                            transition->preview_fade = 1;
                            transition->preview_retiring = true;
                            if (e->rate > 44100) {
                                double phase = saved_loop_tempo_phase(e, d->tempo_change.deadline, preview_fade_length,
                                                                      d->tempo_change.adjacent_reference);
                                transition->preview_retire_end_reference = (double)e->frame * cache_reference_step +
                                    phase + PREPARED_HOTCUE_FADE_LEAD;
                            }
                        }
                        /**
                         * If the first replacement is skipped, the selected voice owns the release.
                         */
                        consume_saved_loop_tempo_changes(d, skip, d->tempo_change.outgoing_speed);
                        d->tempo_change.follows_exit = false;
                        d->tempo_change.prior_release_deadline = 0;
                        exit_frames[i] = d->tempo_change.deadline;
                        jump_due = e->frame >= exit_frames[i];
                    }
                }
                uint64_t until_exit = exit_frames[i] - e->frame;
                if (jump_due || until_exit < preview_fade_length) {
                    begin_promoted_loop_exit(e, i, exit_frames[i], preview_fade_length, prepared_step[i]);
                    terminal_release = fade->cue >= d->asset->frames;
                    eof_taper = tapers_unity_saved_loop_end(e, d, fade);
                } else if (segment_boundary) {
                    unsigned frames = count - f < hotcue_segment_frames ? count - f : hotcue_segment_frames;
                    retire_prepared_preview(e, i, until_exit - preview_fade_length + 1, frames, preview_fade_length);
                }
            }
            bool can_retire_released_voice = segment_boundary && fade->length &&
                (fade->weighted_tempo_tail || prepared_loop_release_has_tail(transition));
            if (d->tempo_change.follows_exit &&
                (e->frame + preview_fade_length > d->tempo_change.deadline || can_retire_released_voice) &&
                (d->promoted_exit == PROMOTED_EXIT_IDLE ||
                 (d->promoted_exit == PROMOTED_EXIT_MIXING && d->tempo_change.overlaps_fade))) {
                unsigned segment = count - f < next_hotcue_segment - f ? count - f : next_hotcue_segment - f;
                uint64_t segment_deadline = e->frame + segment - 1 + preview_fade_length;
                unsigned skip = coalesced_saved_loop_tempo_changes(d, segment_deadline, exit_frames[i],
                                                                   preview_fade_length);
                if (segment_deadline > d->tempo_change.deadline) {
                    saved_loop_tempo_change selected = skip ? queued_saved_loop_tempo(d, skip - 1) : d->tempo_change;
                    if (can_retire_released_voice && selected.overlaps_fade && !selected.needs_postroll) {
                        uint64_t fade_clock = e->frame + preview_fade_length - 1;
                        unsigned until_swap = selected.deadline > fade_clock ? (unsigned)(selected.deadline - fade_clock) : 0;
                        /**
                         * Keep the retiring gain until the next voice starts in this segment.
                         */
                        fade->tempo_retire_age = fade->age + 1;
                        fade->tempo_retire_until_age = fade->age + until_swap;
                    }
                    if (e->frame + preview_fade_length > d->tempo_change.deadline) {
                        if (skip)
                            consume_saved_loop_tempo_changes(d, skip, d->tempo_change.outgoing_speed);
                        if (e->frame + preview_fade_length > d->tempo_change.deadline)
                            begin_saved_loop_tempo_change(e, i, preview_fade_length, 0, f % hotcue_segment_frames);
                    }
                }
            }
            if (jump_due && d->promoted_exit == PROMOTED_EXIT_MIXING) {
                d->loop_enabled = false;
                d->continuing = d->position;
                d->jump_pending = d->jump_loop = false;
                d->promoted_exit = PROMOTED_EXIT_IDLE;
                if (!d->tempo_change.follows_exit)
                    clear_saved_loop_tempo_changes(d);
            } else if (jump_due) {
                bool finished_pad_preroll = d->pad_preview_return_frame && d->pad_preview_return_frame == e->frame &&
                    transition->pad_preview_mixed_through == e->frame;
                bool stripe_fade_reached_bar = d->jump_kind == JUMP_STRIPE && transition->stripe_fade_frames &&
                    transition->stripe_fade_deadline == e->frame && d->synced && !d->loop_enabled &&
                    transition->stripe_fade_step == d->asset->rate / e->rate * source_rate(e, d);
                bool pad_keylock_return = d->pad_preview_return_frame && d->keylock && (float)source_rate(e, d) != 1;
                saved_loop_cache *pad_cache = (finished_pad_preroll || transition->pad_scratch_waiting) &&
                    d->pad_preview_cached_return
                    ? pad_preview_cache(e, i) : NULL;
                grid_reset_voice *reset_voice = &e->grid_reset_voices[i];
                bool ordinary_jump = !d->jump_loop && d->jump_kind != JUMP_GRID_RESET && !d->touch_active &&
                    !d->ordinary_freeze && d->promoted_exit == PROMOTED_EXIT_IDLE;
                bool use_prepared_reset =
                    atomic_load_explicit(&reset_voice->state, memory_order_acquire) == RESET_VOICE_MIXING &&
                    reset_voice->cut_frame == e->frame && splice_voice_matches(e, i) &&
                    (d->jump_kind == JUMP_GRID_RESET || stripe_fade_reached_bar || completes_loop_fade);
                bool finished_stripe_preroll = stripe_fade_reached_bar && (use_prepared_reset || grid_reset_uses_pcm(e, i));
                hotcue_transition reset_tail = {0};
                uint64_t reset_age = e->frame - (use_prepared_reset
                    ? reset_voice->fade_start : d->jump_request_frame);
                if (d->jump_kind == JUMP_GRID_RESET && reset_age < preview_fade_length - 1 && grid_reset_can_blend(e, i) &&
                    (use_prepared_reset || grid_reset_uses_pcm(e, i) ||
                     (reset_age == 0 && tdj_keylock_spectral(e->keylocks[i])))) {
                    reset_tail = playing_voice_tail(e, i);
                    reset_tail.linear_fade = true;
                    reset_tail.age = (unsigned)reset_age;
                    reset_tail.length = preview_fade_length;
                }
                bool keep_sequence = d->jump_loop && d->touch_active && d->stutter.count;
                double destination = d->jump_loop ? d->pending_loop_position
                    : d->touch_active ? pending_touch_entry(d) : d->jump_frame;
                if (!d->jump_loop && d->touch_active && d->pending_touch_restore_loop) {
                    d->loop_enabled = true;
                    d->touch_loop_frame = frame_in_loop(d, d->position);
                }
                d->pending_touch_restore_loop = false;
                if (d->jump_loop) {
                    if (d->pending_loop_end > 0) {
                        if (!d->loop_enabled && !d->touch_active)
                            d->continuing = d->position;
                        if (d->touch_active && (!d->loop_enabled ||
                            d->touch_loop_frame < d->jump_frame || d->touch_loop_frame >= d->pending_loop_end))
                            d->touch_loop_frame = destination;
                        d->loop_start = d->jump_frame;
                        d->loop_end = d->pending_loop_end;
                        d->loop_enabled = true;
                    } else {
                        d->loop_enabled = false;
                        d->continuing = destination;
                    }
                    d->jump_loop = false;
                }
                if (!keep_sequence)
                    d->position = destination;
                if (ordinary_loop_exit && !d->touch_active)
                    d->held_stutter_rate = 0;
                d->jump_pending = false;
                d->jump_kind = JUMP_NORMAL;
                if (d->touch_active && !keep_sequence) {
                    if (d->stutter.count || d->pending_stutter.count)
                        d->keylock_enable_pending = d->keylock;
                    d->touch_start = d->jump_frame;
                    d->touch_end = d->pending_touch_end;
                    d->stutter = d->pending_stutter;
                    d->held_stutter_rate = 0;
                    d->stutter_index = 0;
                }
                d->pending_stutter.count = 0;
                double rate = d->performance_rate;
                if (d->touch_active && d->pending_touch_rate_valid) {
                    rate = d->pending_touch_rate;
                    d->pending_touch_rate_valid = false;
                }
                unsigned scratch_tail = finished_pad_preroll ? transition->pad_scratch_tail : 0;
                reposition_pad_preview(e, i, rate, pad_cache);
                transition->pad_scratch_tail = scratch_tail;
                transition->pad_preview_returned = finished_pad_preroll;
                if (completes_loop_fade) {
                    transition->pending = false;
                    transition->remaining = 0;
                }
                if (ordinary_jump || ordinary_loop_exit)
                    d->keylock_enable_pending = d->state == TDJ_PLAYING && d->keylock;
                if (use_prepared_reset) {
                    tdj_keylock *old = e->keylocks[i];
                    tdj_keylock_inherit_trace(reset_voice->processor, old);
                    e->keylocks[i] = reset_voice->processor;
                    reset_voice->processor = old;
                    transition->stripe_reference_active = finished_stripe_preroll && reset_voice->reference_ready;
                    if (transition->stripe_reference_active) {
                        // Swap buffers so the next jump can prepare while this one plays.
                        stripe_reference_pcm *spare = transition->stripe_reference;
                        transition->stripe_reference = reset_voice->reference;
                        transition->stripe_reference->cut_frame = e->frame;
                        reset_voice->reference = spare;
                    }
                    atomic_store_explicit(&reset_voice->state, RESET_VOICE_IDLE, memory_order_release);
                } else if (pad_keylock_return && !pad_cache) {
                    // Keep the raw replacement audible while Key Lock fades in.
                    tdj_keylock_fade_in(e->keylocks[i]);
                    d->keylock_enable_pending = true;
                }
                if (reset_tail.read_outgoing ||
                    (reset_tail.length && reset_tail.tail_count >= reset_tail.length - reset_tail.age)) {
                    transition->pending = false;
                    transition->remaining = 0;
                    transition->hotcue = reset_tail;
                } else if (finished_stripe_preroll || finished_pad_preroll ||
                           (use_prepared_reset && reset_age >= preview_fade_length - 1)) {
                    transition->pending = false;
                    transition->remaining = 0;
                }
            }
            if (d->hotcue_loop_tail && segment_boundary) {
                double speed = source_rate(e, d);
                bool use_loop_tail = d->loop_enabled && (!d->keylock || fabs(speed - 1) <= 1e-12);
                // The audible cursor leads the archive read by one interpolation tap.
                bool end_of_tail = d->position > d->loop_end + d->asset->rate / 44100;
                if (!use_loop_tail || end_of_tail) {
                    d->hotcue_loop_tail = false;
                    if (d->loop_enabled && d->position >= d->loop_end) {
                        d->position = frame_in_loop(d, d->position);
                        smooth_loop_seam(e, i, d->asset->rate / e->rate * speed);
                    }
                }
            }
            double wrap_start = 0, wrap_end = 0;
            bool stuttering = d->touch_active && d->stutter.count;
            double timeline_rate = source_rate(e, d);
            double render_rate = (active_stutter_slice(d) || stutter_loop_exit_pending(d)) && d->held_stutter_rate
                ? d->held_stutter_rate : timeline_rate;
            if (stuttering) {
                tdj_stutter_slice slice = d->stutter.slices[d->stutter_index];
                wrap_start = slice.start;
                wrap_end = slice.end;
            } else if (d->touch_active && d->touch_end > d->touch_start) {
                wrap_start = d->touch_start;
                wrap_end = d->touch_end;
            } else if (d->loop_enabled && !d->hotcue_loop_tail && d->promoted_exit != PROMOTED_EXIT_MIXING) {
                wrap_start = d->loop_start;
                wrap_end = d->loop_end;
            } else if (d->recovery_armed && d->recovery_start >= 0 && !d->recovery_mixing &&
                       d->position >= d->recovery_start) {
                wrap_start = d->recovery_start;
                wrap_end = d->recovery_end;
            }
            bool render_keylock = d->keylock && !d->scratch_resume_at && !d->pad_preview_drag;
            if (fade->length && fade->incoming_silent && (segment_boundary || !fade->age)) {
                if (fade->incoming_preroll < 0) {
                    // A partial mixer segment cannot read across the start of the file.
                    unsigned frames = count - f < next_hotcue_segment - f ? count - f : next_hotcue_segment - f;
                    fade->incoming_preroll += frames * d->asset->rate / e->rate * source_rate(e, d);
                } else {
                    d->position = fade->incoming_preroll;
                    if (!d->loop_enabled)
                        d->continuing = d->position;
                    fade->incoming_silent = false;
                }
            }
            if (transition->preview_fade && e->frame >= transition->preview_silent_until &&
                (d->position < -1e-9 || transition->preview_silent_until)) {
                unsigned frames = count - f < next_hotcue_segment - f ? count - f : next_hotcue_segment - f;
                // The outgoing preview skips its first file read if retirement starts in this segment.
                bool retires_in_segment = d->promoted_exit == PROMOTED_EXIT_QUEUED &&
                    exit_frames[i] - e->frame - (preview_fade_length - 1) < frames;
                transition->preview_silent_until = d->position < -1e-9 || retires_in_segment ? e->frame + frames : 0;
            }
            bool preview_silent = e->frame < transition->preview_silent_until;
            if (segment_boundary && prepared_end->active)
                report_prepared_loop_end(e, d, transition, preview_fade_length);
            bool incoming_silent = (fade->length && fade->incoming_silent) || preview_silent ||
                ((terminal_pad || terminal_release || eof_taper) && !prepared_end->active && d->position >= d->asset->frames);
            // Keep the current audio running until a short callback can rebuild this processor.
            if ((d->scratch_keylock_return || d->keylock_enable_pending) && !held_scratch &&
                !incoming_silent && !d->stream_starved && !d->braking && d->performance_rate == 1) {
                if (count <= 128 && render_keylock && !d->stem_split && fabs(render_rate - 1) > 1e-12 &&
                    (d->scratch_keylock_return || !tdj_keylock_primed(e->keylocks[i]))) {
                    render_keylock = !keylock_rebuild_started &&
                                     (waiting_keylock_deck < 0 || waiting_keylock_deck == i);
                    keylock_rebuild_started |= render_keylock;
                }
                if (render_keylock || !d->keylock) {
                    d->scratch_keylock_return = false;
                    d->keylock_enable_pending = false;
                }
            }
            if (held_scratch) {
                double visible = motion->signed_head ? fmax(0, motion->last_position) : motion->last_position;
                if (scratch_loop)
                    visible = fmin(visible, d->asset->frames - 1);
                if (d->position != visible)
                    scratch_cursor_begin(motion, d->position, motion->source_step);
            }
            float source_l = 0, source_r = 0, bypass_l = 0, bypass_r = 0, cache_l, cache_r;
            double cache_gain = 0;
            if (incoming_silent || (d->stream_starved && !prepared_end->active) ||
                (held_scratch && (!motion->source_step || motion->silent_frames)))
                source_l = source_r = 0;
            else if (d->braking)
                brake_sample(e, i, wrap_start, wrap_end, &source_l, &source_r, &bypass_l, &bypass_r);
            else if (held_scratch)
                scratch_read(d, motion, wrap_start, scratch_loop ? 0 : wrap_end, true, &source_l, &source_r);
            else if (d->performance_rate != 1) {
                uint64_t at = (uint64_t)fmax(0, fmin(d->asset->frames - 1, floor(d->position)));
                uint64_t next = at + 1 < d->asset->frames ? at + 1 : at;
                double fraction = d->position - floor(d->position);
                if (wrap_end > wrap_start && next >= wrap_end)
                    next = (uint64_t)wrap_start;
                if (d->vocal_mode || d->asset->stream || stem_active(d)) {
                    float al = 0, ar = 0, bl = 0, br = 0;
                    if (d->vocal_mode) {
                        vocal_read(d, at, &al, &ar);
                        vocal_read(d, next, &bl, &br);
                    } else if (d->asset->stream) {
                        tdj_stream_render_read_stereo(d->asset, at, &al, &ar);
                        tdj_stream_render_read_stereo(d->asset, next, &bl, &br);
                    } else {
                        stem_read(d, at, &al, &ar);
                        stem_read(d, next, &bl, &br);
                    }
                    source_l = al * (1 - fraction) + bl * fraction;
                    source_r = ar * (1 - fraction) + br * fraction;
                } else {
                    source_l = d->asset->samples[2 * at] * (1 - fraction) + d->asset->samples[2 * next] * fraction;
                    source_r =
                        d->asset->samples[2 * at + 1] * (1 - fraction) + d->asset->samples[2 * next + 1] * fraction;
                }
                if (d->performance_rate == 0)
                    source_l = source_r = 0;
                else if (d->stem_split) {
                    float al, ar, bl, br;
                    stem_bypass_read(d, at, &al, &ar);
                    stem_bypass_read(d, next, &bl, &br);
                    bypass_l = al * (1 - fraction) + bl * fraction;
                    bypass_r = ar * (1 - fraction) + br * fraction;
                }
            } else if ((!render_keylock ||
                        (cache_gain = sample_saved_loop_cache(e, i, d, wrap_start, wrap_end, f - waveform_begin[i],
                                                              hotcue_segment_frames, cache_reference_step,
                                                              &cache_l, &cache_r)) < 1) &&
                       !read_pad_preview_scratch(e, d, motion, &source_l, &source_r)) {
                if (d->vocal_mode)
                    tdj_keylock_sample_stream(e->keylocks[i], d, vocal_read, d->asset->frames, d->asset->rate,
                                              d->position, render_rate, render_keylock, wrap_start, wrap_end,
                                              &source_l, &source_r);
                else if (stem_active(d)) {
                    tdj_keylock_sample_stream(e->keylocks[i], d, stem_read, d->asset->frames, d->asset->rate,
                                              d->position, render_rate, render_keylock, wrap_start, wrap_end,
                                              &source_l, &source_r);
                    if (d->stem_split)
                        stem_bypass_sample(atomic_load_explicit(&e->stem_keylocks[i], memory_order_relaxed),
                                           d, d->position, render_rate, wrap_start, wrap_end, &bypass_l, &bypass_r);
                } else if (d->asset->stream)
                    tdj_keylock_sample_stream_spans(e->keylocks[i], d->asset, tdj_stream_render_read_stereo,
                                                    tdj_stream_render_span, d->asset->frames, d->asset->rate, d->position,
                                                    render_rate, render_keylock, wrap_start, wrap_end, &source_l,
                                                    &source_r);
                else
                    tdj_keylock_sample_loop(e->keylocks[i], d->asset->samples, d->asset->frames, d->asset->rate,
                                            d->position, render_rate, render_keylock, wrap_start, wrap_end,
                                            &source_l, &source_r);
            }
            if (cache_gain > 0) {
                source_l = source_l * (1 - cache_gain) + cache_l * cache_gain;
                source_r = source_r * (1 - cache_gain) + cache_r * cache_gain;
            }
            if (transition->stripe_reference_active)
                mix_stripe_reference(e, i, render_keylock, &source_l, &source_r);
            bool raw_freeze_return = transition->pad_preview_returned && !d->keylock && d->touch_active && !wrap_end;
            if (raw_freeze_return && d->position > d->asset->frames - 1) {
                // At EOF the last sample interpolates towards zero.
                double gain = fmax(0, d->asset->frames - d->position);
                source_l *= gain;
                source_r *= gain;
            }
            if (prepared_end->active) {
                double gain = prepared_loop_end_gain(transition, e->frame, preview_fade_length);
                source_l *= gain;
                source_r *= gain;
            }
            bool incoming_ready = true;
            if (d->asset->stream && !incoming_silent && !prepared_end->active) {
                bool failed = d->stream_starved || tdj_stream_read_failed(d->asset);
                incoming_ready = !failed;
                if (failed) {
                    if (!missing[i])
                        tdj_stream_missing_frame(d->asset, e->frame);
                    missing[i]++;
                    d->stream_starved = can_park_starved_stream(d);
                    d->stream_failed = true;
                    d->stream_fade = fmax(0, d->stream_fade - 1 / (e->rate * 0.005));
                    source_l = d->stream_last_l * d->stream_fade;
                    source_r = d->stream_last_r * d->stream_fade;
                } else {
                    d->stream_last_l = source_l;
                    d->stream_last_r = source_r;
                    if (d->stream_failed) {
                        d->stream_fade = fmin(1, d->stream_fade + 1 / (e->rate * 0.005));
                        source_l *= d->stream_fade;
                        source_r *= d->stream_fade;
                    }
                    if (d->stream_fade == 1)
                        d->stream_failed = false;
                }
            }
            if (eof_taper) {
                double remaining = (d->asset->frames - d->position) * e->rate / d->asset->rate;
                if (remaining < eof_taper_frames) {
                    // Fade the incoming voice within the file. The outgoing handoff keeps its own gain.
                    double phase = fmax(0, remaining) / eof_taper_frames;
                    double gain = phase * phase * (3 - 2 * phase);
                    source_l *= gain;
                    source_r *= gain;
                    bypass_l *= gain;
                    bypass_r *= gain;
                }
            }
            double dl = source_l + bypass_l, dr = source_r + bypass_r;
            if (transition->preview_fade && incoming_ready && !preview_silent) {
                double gain = 1 - (double)transition->preview_fade / preview_fade_length;
                if (transition->preview_retire_end_reference) {
                    double steps = transition->preview_retire_end_reference - (double)e->frame * 44100 / e->rate;
                    gain = fmax(0, fmin(PREPARED_HOTCUE_FADE_LEAD, steps)) / (PREPARED_HOTCUE_FADE_LEAD + 1);
                }
                dl *= gain;
                dr *= gain;
                bypass_l *= gain;
                bypass_r *= gain;
                if (!transition->preview_retiring)
                    --transition->preview_fade;
                else if (transition->preview_fade < preview_fade_length)
                    ++transition->preview_fade;
            }
            if (held_scratch) {
                int entry_gain = SCRATCH_GAIN_ONE + 1;
                if (fade->scratch_press && fade->length) {
                    unsigned age = fade->age < fade->length ? fade->age : fade->length - 1;
                    entry_gain = (SCRATCH_GAIN_ONE + 1) * age / fade->length;
                }
                scratch_filter_pair(transition, &dl, &dr, entry_gain);
            }
            double ratio = d->asset->rate / e->rate;
            double step = ratio * render_rate;
            if (transition->stripe_fade_frames || (d->jump_pending && d->jump_kind == JUMP_STRIPE &&
                exit_frames[i] > e->frame && exit_frames[i] - e->frame < preview_fade_length))
                mix_stripe_preroll(e, i, exit_frames[i], preview_fade_length, step, incoming_ready, &dl, &dr);
            if (d->jump_pending && d->jump_kind == JUMP_GRID_RESET && exit_frames[i] > e->frame &&
                exit_frames[i] - e->frame < preview_fade_length && incoming_ready && grid_reset_can_blend(e, i)) {
                uint64_t remaining = exit_frames[i] - e->frame;
                unsigned age = preview_fade_length - 1 - (unsigned)remaining;
                uint64_t since_request = e->frame - d->jump_request_frame;
                if (since_request < age)
                    age = (unsigned)since_request;
                if (grid_reset_uses_pcm(e, i))
                    (void)mix_jump_preroll(d, d->jump_frame, d->loop_enabled, remaining, age, preview_fade_length, step, NULL, &dl, &dr);
                else if (d->keylock)
                    (void)mix_prepared_grid_reset(e, i, exit_frames[i], preview_fade_length, NULL, &dl, &dr);
            }
            if (ordinary_loop_exit && !jump_due && exit_frames[i] - e->frame < preview_fade_length &&
                incoming_ready && grid_reset_can_blend(e, i)) {
                uint64_t remaining = exit_frames[i] - e->frame;
                unsigned age = preview_fade_length - 1 - (unsigned)remaining;
                if (age == 0 || transition->loop_exit_blended_until == e->frame) {
                    bool blended = grid_reset_uses_pcm(e, i)
                        ? mix_jump_preroll(d, d->jump_frame, false, remaining, age, preview_fade_length,
                                           ratio * timeline_rate, NULL, &dl, &dr)
                        : d->keylock && mix_prepared_grid_reset(e, i, exit_frames[i], preview_fade_length, NULL, &dl, &dr);
                    if (blended)
                        transition->loop_exit_blended_until = e->frame + 1;
                }
            }
            if (completes_loop_fade) {
                double gain = (double)(preview_fade_length - 1) / preview_fade_length;
                dl *= gain;
                dr *= gain;
            }
            bool pad_filtered_on_entry = d->pad_preview_drag && fade->length;
            bool prepared_segment_fade = e->rate == 44100 && (fade->weighted_tempo_tail ||
                (fade->prepared_release && !fade->promoted_signed_entry && !prepared_end->active));
            if (prepared_segment_fade && fade->tempo_retire_until_age < fade->length &&
                fade->age + 1 == fade->length && segment_boundary)
                fade->length = 0;
            if (fade->length) {
                unsigned first_block = d->pad_preview_drag ? fade->length : hotcue_segment_frames;
                mix_hotcue(transition, fade, &e->hotcue_tails[i], d, count - f, f, first_block,
                           step, segment_boundary, incoming_ready, &dl, &dr);
                if (e->rate == 44100 && fade->waveform_entry && !fade->length) {
                    // TDJ1 keeps the last entry gain through the current waveform segment.
                    unsigned segment_age = (f - waveform_begin[i]) % hotcue_segment_frames;
                    prepared_gain_until[i] = f + hotcue_segment_frames - segment_age;
                } else if (prepared_segment_fade && !fade->length) {
                    prepared_gain_until[i] = next_hotcue_segment;
                }
            } else if ((fade->waveform_entry || prepared_segment_fade) && f < prepared_gain_until[i]) {
                dl *= 255.0 / 256;
                dr *= 255.0 / 256;
            }
            if (transition->press_tail.length)
                mix_hotcue(transition, &transition->press_tail, &e->hotcue_tails[i], d, count - f, f,
                           hotcue_segment_frames, step, segment_boundary, true, &dl, &dr);
            if (d->pad_preview_drag) {
                uint64_t remaining = d->pad_preview_return_frame > e->frame
                    ? d->pad_preview_return_frame - e->frame : 0;
                bool mixed = false;
                bool reference_lead = terminal_pad && terminal_reference_age > 0;
                if (d->jump_pending && (incoming_ready || terminal_pad) && remaining &&
                    (remaining < preview_fade_length || reference_lead)) {
                    unsigned age = remaining < preview_fade_length ? preview_fade_length - 1 - (unsigned)remaining : 0;
                    dry_transition *scratch = pad_filtered_on_entry ? NULL : transition;
                    // Select one incoming voice for the fade.
                    if (terminal_pad) {
                        mix_terminal_pad_preroll(e, i, preview_fade_length, terminal_poll, terminal_reference_age,
                                                  terminal_reference_poll_age, incoming_ready, scratch, &dl, &dr);
                        mixed = true;
                    } else if (d->pad_preview_cached_return)
                        mixed = mix_cached_pad_preroll(e, i, remaining, age, preview_fade_length, scratch, &dl, &dr);
                    else if (d->jump_kind == JUMP_GRID_RESET && (!age || atomic_load_explicit(&e->grid_reset_voices[i].state,
                                                                            memory_order_acquire) == RESET_VOICE_MIXING))
                        mixed = mix_prepared_grid_reset(e, i, d->pad_preview_return_frame, preview_fade_length,
                                                        scratch, &dl, &dr);
                    if (!mixed)
                        mixed = mix_jump_preroll(d, d->pad_preview_return_position, d->loop_enabled, remaining, age, preview_fade_length,
                                                d->pad_preview_return_step, scratch, &dl, &dr);
                    if (mixed) {
                        transition->pad_preview_mixed_through = e->frame + 1;
                        if (scratch && d->pad_preview_cached_return && remaining == 1) {
                            // The outgoing filter runs with zero input through this mixer segment.
                            unsigned end = next_hotcue_segment < count ? next_hotcue_segment : count;
                            transition->pad_scratch_tail = end - f - 1;
                        }
                    }
                }
                if (!mixed && !pad_filtered_on_entry)
                    scratch_filter_pair(transition, &dl, &dr, SCRATCH_GAIN_ONE + 1);
            } else if (transition->pad_scratch_tail) {
                mix_pad_scratch_tail(transition, &dl, &dr);
            }
            transition_sample(transition, &dl, &dr);
            if (d->terminal_flux_end && e->frame >= d->terminal_flux_fade_start) {
                double gain = terminal_flux_gain(d, e->frame);
                dl *= gain;
                dr *= gain;
                bypass_l *= gain;
                bypass_r *= gain;
            }
            process_deck_signal(e, i, &dl, &dr, bypass_l, bypass_r);
            if (pattern_count)
                level *= duck[i];
            l += dl * level;
            r += dr * level;
            if (bass_running && i < 2) {
                bass_samples[i][0] = dl;
                bass_samples[i][1] = dr;
                bass_levels[i] = level;
            }
            cl += dl * cue;
            cr += dr * cue;
            if (measuring_b_cue && i == 1 && d->state == TDJ_PLAYING && !d->touch_active && !preview_lead && cue > 0)
                b_cue_peak = fmax(fabs(dl), fabs(dr)) * cue;
            audible[i] = level > 1e-7 && (fabs(dl) + fabs(dr)) > 1e-7;
            if (!master_audio_frames[i] && audible[i] && master > 1e-7 && !d->touch_active && !preview_lead)
                master_audio_frames[i] = e->frame + 1;
            if (f < capture.frames && recorded_offsets[i] == UINT32_MAX && audible[i]) {
                recorded_offsets[i] = f;
                recorded_generations[i] = d->generation;
            }
            advance_playback_timelines(e, d, ratio * timeline_rate, d->touch_active && d->touch_was_playing);
            if (d->stream_starved && !prepared_end->active) {
                d->grid_click_position_valid = false;
                continue;
            }
            if (!incoming_silent && cue_left && d->grid_click && channel->cue.target > 0 && d->performance_rate > 0) {
                double tick = grid_click_sample(d, e->rate, step) * cue;
                cl += tick;
                cr += tick;
            } else if (d->grid_click)
                d->grid_click_position_valid = false;
            bool loop_lead_in = !held_scratch && d->loop_enabled && d->position < d->loop_start && d->performance_rate == 1;
            if (held_scratch) {
                d->position = fmax(0, scratch_cursor_next(motion));
                if (scratch_loop)
                    d->position = fmin(d->position, d->asset->frames - 1);
            } else if (prepared_end->active) {
                prepared_end->cursor += step;
                d->position = fmin(d->asset->frames, prepared_end->cursor);
            } else if (!incoming_silent || preview_silent) {
                double playback_step = transition->prepared_varispeed && prepared_step[i] ? prepared_step[i] : step;
                d->position += playback_step * d->performance_rate * (d->braking ? d->brake_rate : 1);
            }
            if (transition->hotcue.hold_cue && d->position >= transition->hotcue.cue)
                transition->hotcue.hold_cue = false;
            if (transition->preview_started && !transition->preview_fade &&
                d->state != TDJ_QUEUED && d->position >= d->loop_start)
                transition->preview_started = false;
            if (d->hotcue_loop_tail && d->position >= d->asset->frames)
                d->hotcue_loop_tail = false;
            if (d->braking) {
                double smoothing = fmin(1, 1 / (e->rate * 0.01));
                d->brake_strength += (d->brake_target_strength - d->brake_strength) * smoothing;
                d->brake_rate = fmax(0, d->brake_rate - d->brake_strength / (e->rate * d->brake_seconds));
                if (d->brake_rate < 1e-10) {
                    d->state = TDJ_PAUSED;
                    d->continuing = d->position;
                    brake_clear(e, i);
                }
            }
            if (stuttering) {
                if (d->position >= wrap_end) {
                    advance_stutter(d);
                    reset_deck_keylock(e, i);
                    d->keylock_enable_pending = d->keylock;
                    transition_request(e, i, 0);
                } else if (d->position < wrap_start) {
                    d->position = wrap_start;
                }
            } else if (d->touch_active && d->touch_end > d->touch_start) {
                double length = d->touch_end - d->touch_start;
                double offset = fmod(d->position - d->touch_start, length);
                d->position = d->touch_start + (offset < 0 ? offset + length : offset);
            } else if (d->loop_enabled && !scratch_loop && !d->hotcue_loop_tail &&
                       d->promoted_exit != PROMOTED_EXIT_MIXING &&
                       (!loop_lead_in || d->position >= d->loop_end)) {
                bool wrapped = d->position < d->loop_start || d->position >= d->loop_end;
                d->position = frame_in_loop(d, d->position);
                if (wrapped)
                    smooth_loop_seam(e, i, step);
            } else if (d->position < 0 && !preview_silent)
                d->position = 0;
            if (d->recovery_armed && d->position >= d->recovery_end) {
                if (d->recovery_mixing || d->recovery_start < 0) {
                    if (d->recovery_mixing)
                        ramp_set(&e->mix.crossfader, (i & 1) == 0 ? 1 : 0, 0);
                    d->position = d->recovery_end;
                    d->state = TDJ_ENDED;
                    d->recovery_armed = false;
                    d->recovery_mix = false;
                    d->recovery_mixing = false;
                } else {
                    double length = d->recovery_end - d->recovery_start;
                    d->position = d->recovery_start + fmod(d->position - d->recovery_end, length);
                    d->recovery_active = true;
                    transition_request(e, i, 0);
                }
            }
            bool prepared_end_finished = prepared_end->active && prepared_end->stop_frame && !d->jump_pending &&
                (!fade->length || (fade->retire_eof_tail &&
                  (!fade->weighted_tempo_tail || fade->tail_read >= fade->tempo_tail_frames))) &&
                e->frame - prepared_end->stop_frame + 1 >= prepared_end->stop_gain;
            if (prepared_end_finished || (d->terminal_flux_end && e->frame + 1 >= d->terminal_flux_end) ||
                (terminal_pad && e->frame + 1 >= d->pad_preview_return_frame)) {
                if (prepared_end_finished)
                    fade->length = 0;
                d->position = d->continuing = d->asset->frames;
                d->hotcue_loop_tail = false;
                transition->last_l = transition->last_r = 0;
                d->loop_enabled = false;
                end_deck_source(d);
                reset_deck_keylock(e, i);
            } else if (!scratch_loop && !prepared_end->active && d->position >= d->asset->frames) {
                bool ties_jump = direct_jump_at_file_end(d) &&
                                ticks_at(e, e->frame + 1) / (60 * e->rate) >= d->jump_beat;
                saved_loop_cache *returned_pad = transition->pad_preview_returned ? pad_preview_cache(e, i) : NULL;
                if (returned_pad && saved_loop_cache_covers_end(e, d, returned_pad, d->position))
                    *prepared_end = (prepared_loop_end){.cursor = d->position, .active = true, .freeze_return = true};
                d->position = d->asset->frames;
                if (!prepared_end->active && !ties_jump && !terminal_pad && !((terminal_release || eof_taper) && fade->length)) {
                    if (d->pad_preview_drag && !fade->length)
                        transition->pad_scratch_tail = preview_fade_length;
                    if (scratch_fade || terminal_release || eof_taper || raw_freeze_return || transition->pad_scratch_tail)
                        d->continuing = d->position;
                    if (eof_taper || raw_freeze_return)
                        transition->last_l = transition->last_r = 0;
                    end_deck_source(d);
                    brake_clear(e, i);
                }
            }
        }
        if (bass_running && e->bass.running) {
            bool pair = bass_decks_ready(e, bass_pair);
            int preferred = e->decks[0].last_start <= e->decks[1].last_start ? 0 : 1;
            double change_l, change_r;
            if (bass_assist_sample(&e->bass, bass_samples, bass_levels, pair, cross, preferred, &change_l, &change_r)) {
                l += change_l;
                r += change_r;
            }
        }
        if (audible[0] && audible[1] && master > 1e-7) {
            e->paired_frames++;
            centred_frames += cross > 0.25 && cross < 0.75;
        }
        if (aux->playing || aux->pad_gain.remaining)
            mix_pads(aux, e->rate, &l, &r);
        if (mic.channels == 2) {
            double input[2];
            microphone_next(aux, &mic, input);
            double level = ramp_next(&aux->input_master_ramp), cue = ramp_next(&aux->input_cue_ramp);
            l += input[0] * level;
            r += input[1] * level;
            cl += input[0] * cue;
            cr += input[1] * cue;
        } else if (mic.shared_aux) {
            double level = ramp_next(&aux->s4_mic_ramp);
            l += live[2] * level;
            r += live[3] * level;
        } else if (mic.z2) {
            double level = ramp_next(&aux->s4_mic_ramp);
            l += live[4] * level;
            r += live[5] * level;
        } else if (mic.channels == 6) {
            double mono = (live[4] + live[5]) * 0.5 * ramp_next(&aux->s4_mic_ramp);
            l += mono;
            r += mono;
        }
        if (loop && (loop->armed || loop->recording || loop->playing || loop->mix.remaining || loop->mix.target != 0))
            loop_recorder_render(loop, beat_now(e), e->bpm / (60 * e->rate), e->mix.smoothing, &l, &r);
        if (f < capture.frames)
            tdj_recording_write_frame(&capture, (float)l, (float)r);
        left[f] = (float)(l * master);
        right[f] = (float)(r * master);
        if (cue_left) {
            double cue_mix = gain_sweep_next(&e->mix.phones_cue, e->mix.gain_table);
            double master_mix = gain_sweep_next(&e->mix.phones_master, e->mix.gain_table);
            double monitor = gain_sweep_next(&e->mix.monitor, e->mix.gain_table);
            double hl = cl * cue_mix + l * master_mix;
            double hr = cr * cue_mix + r * master_mix;
            if (preview.generation)
                preview_next(&aux->preview, &preview, &hl, &hr);
            cue_left[f] = (float)(hl * monitor);
            cue_right[f] = (float)(hr * monitor);
            if (measuring_b_cue && b_cue_peak * cue_mix * monitor >= 0.0001) {
                e->decks[1].first_z1_cue_render_ns = tdj_cue_timing_now_ns();
                measuring_b_cue = false;
            }
        }
        e->frame++;
        if (e->running && !any_deck_active(e) && !(loop && (loop->armed || loop->recording || loop->playing))) {
            advance_clock_epoch(e);
            e->running = false;
        }
    }
    if (capture.samples) {
        tdj_recording_tracklist_input tracklist = {.eligibility_frames = (uint64_t)(5 * e->rate)};
        for (int i = 0; i < e->deck_count; ++i) {
            deck *d = &e->decks[i];
            mixer_deck *channel = &e->mix.decks[i];
            double cross_gain = mixer_crossfader_gain_at(channel->crossfader_assignment.value, crossfader);
            tracklist.generations[i] = d->asset ? d->generation : 0;
            if (d->state == TDJ_PLAYING && channel->volume.value * cross_gain > 0.005)
                tracklist.active_decks |= 1u << i;
        }
        tdj_recording_finish_block(recording, &capture, recorded_generations, recorded_offsets,
                                   (unsigned)e->deck_count, &tracklist);
    }
    if (may_prepare_return && !keylock_rebuild_started &&
        prime_counts[0] == tdj_keylock_prime_count(e->keylocks[0]) &&
        prime_counts[1] == tdj_keylock_prime_count(e->keylocks[1]) &&
        should_prepare_scratch_pair(e, e->frame))
        prepare_second_scratch_return(e);
    if (loop)
        atomic_store_explicit(&e->loop_recorder_status, loop_recorder_state(loop), memory_order_relaxed);
    if (count && bass_running)
        publish_bass_assist(e);
    update_master_meter(e, left, right, count);
    if (preview.read != preview_read)
        atomic_fetch_add_explicit(&aux->preview.consumed, preview.read - preview_read, memory_order_relaxed);
    atomic_store_explicit(&aux->preview.read, preview.read, memory_order_release);
    atomic_store_explicit(&aux->mic_read, mic.read, memory_order_release);
    atomic_store_explicit(&aux->published_playing, aux->playing, memory_order_release);
    for (int i = 0; i < e->deck_count; i++) {
        deck *d = &e->decks[i];
        if (!d->asset || !d->asset->stream || asset_is_used(e, d->asset, 0, i, -1))
            continue;
        tdj_stream_request desired = {0}, required = {0};
        for (int j = i; j < e->deck_count; j++)
            if (e->decks[j].asset == d->asset) {
                tdj_stream_request part;
                if (deck_request(e, &e->decks[j], e->bpm, true, &part) > 0) {
                    if (!desired.count)
                        desired = part;
                    else
                        (void)append_request(&desired, &part);
                }
                if (deck_request(e, &e->decks[j], e->bpm, false, &part) > 0) {
                    const dry_transition *transition = &e->transitions[j];
                    const hotcue_transition *fades[] = {&transition->hotcue, &transition->press_tail};
                    for (unsigned m = 0; m < 2; ++m) {
                        const hotcue_transition *hotcue = fades[m];
                        if (!hotcue->length || !hotcue->read_outgoing || hotcue->outgoing_frame >= d->asset->frames)
                            continue;
                        // Keep the fading source in the live request after the preparation ticket is consumed.
                        tdj_stream_target outgoing = stream_target(&e->decks[j], e->bpm);
                        outgoing.position = fmax(0, hotcue->outgoing_frame);
                        outgoing.keylock = false;
                        outgoing.reserve_continuing = false;
                        if (hotcue->promoted_release) {
                            outgoing.loop_start = e->decks[j].loop_start;
                            outgoing.loop_end = e->decks[j].loop_end;
                        }
                        if (hotcue->scratch_press) {
                            outgoing.performance_rate = 1;
                            outgoing.bidirectional_scratch = false;
                        }
                        if (hotcue->scratch_release) {
                            outgoing.performance_rate = hotcue->scratch_step < 0 ? -1 : 1;
                            outgoing.bidirectional_scratch = hotcue->filtered_scratch;
                            outgoing.scratch_reserve_rate = hotcue->scratch_reserve_rate;
                        }
                        tdj_stream_request tail;
                        if (tdj_stream_plan(d->asset, &outgoing, e->frame + 1, e->decks[j].generation, false, &tail) > 0)
                            (void)append_request(&part, &tail);
                    }
                    if (!required.count)
                        required = part;
                    else
                        (void)append_request(&required, &part);
                }
            }
        for (unsigned r = 0; r < desired.count; r++)
            desired.ranges[r].priority = 1;
        if (!append_request(&desired, &required))
            desired = required;
        tdj_stream_render_require(d->asset, &required);
        tdj_stream_render_request(d->asset, &desired);
        bool low = !tdj_stream_covers(d->asset, &required);
        tdj_stream_observe_reserve(d->asset, d->position, low);
        uint64_t missed = missing[i];
        for (int j = i + 1; j < e->deck_count; ++j)
            if (e->decks[j].asset == d->asset) {
                tdj_stream_observe_reserve(d->asset, e->decks[j].position, false);
                missed += missing[j];
            }
        tdj_stream_render_end(d->asset, missed);
    }
    for (unsigned n = 0; n < TDJ_STREAM_MAX_TICKETS * (unsigned)e->deck_count; n++) {
        stream_claim *c = &e->claims[n];
        if (!c->asset)
            continue;
        if (c->pending) {
            bool pending = false;
            for (int i = 0; i < e->deck_count; i++)
                if ((c->decks & (1u << i)) && (e->decks[i].jump_pending || e->decks[i].scratch_resume_at))
                    pending = true;
            if (!pending) {
                c->pending = false;
                c->serial = tdj_stream_latest_request(c->asset);
            }
        }
        if (!c->pending && tdj_stream_acknowledged_request(c->asset) >= c->serial) {
            tdj_stream_release_claim(c->asset, c->ticket);
            memset(c, 0, sizeof(*c));
        }
    }
    e->centred_paired_frames += centred_frames;
    for (int i = 0; i < e->deck_count; ++i) {
        if (master_audio_frames[i])
            e->decks[i].last_master_audio_frame = master_audio_frames[i];
        groove_update(e, &e->decks[i], false, groove_auxiliary_clock);
        update_saved_loop_file_pages(e, (unsigned)i);
    }
    publish(e);
    // Keep the envelope with the transport when the output graph is rebuilt.
    if (count && main_output != MAIN_OUTPUT_RAW) {
        const bool enabled = main_output == MAIN_OUTPUT_COMPRESS;
        if (!e->main_compressor_started) {
            e->main_compressor.blend = enabled ? 1.0f : 0.0f;
            e->main_compressor_started = true;
        }
        tdj_main_compressor_process(&e->main_compressor, left, right, count, enabled);
    }
    atomic_fetch_add_explicit(&e->vocal_render_epoch, 1, memory_order_seq_cst);
    atomic_flag_clear_explicit(&e->render_busy, memory_order_release);
    return true;
}

static tdj_stutter_sequence read_stutter(const atomic_stutter *input) {
    tdj_stutter_sequence sequence = {.count = atomic_load(&input->count)};
    for (unsigned i = 0; i < sequence.count; i++) {
        sequence.slices[i].start = atomic_load(&input->start[i]);
        sequence.slices[i].end = atomic_load(&input->end[i]);
    }
    return sequence;
}

static tdj_deck_snapshot read_deck(const atomic_deck *p) {
    tdj_deck_snapshot result = {.recovery_armed = atomic_load(&p->recovery_armed),
                                .recovery_active = atomic_load(&p->recovery_active),
                                .recovery_mix = atomic_load(&p->recovery_mix),
                                .recovery_start = atomic_load(&p->recovery_start),
                                .recovery_end = atomic_load(&p->recovery_end),
                                .recovery_mix_start = atomic_load(&p->recovery_mix_start),
                                .loop_enabled = atomic_load(&p->loop_enabled),
                                .flux_enabled = atomic_load(&p->flux_enabled),
                                .loop_rolling = atomic_load(&p->loop_rolling),
                                .touch_active = atomic_load(&p->touch_active),
                                .stutter_contact = atomic_load(&p->stutter_contact),
                                .held_stutter_rate = atomic_load(&p->held_stutter_rate),
                                .stutter_phase_origin = atomic_load(&p->stutter_phase_origin),
                                .jump_pending = atomic_load(&p->jump_pending),
                                .jump_grid_reset = atomic_load(&p->jump_grid_reset),
                                .splice_command = atomic_load(&p->splice_command),
                                .loop_start = atomic_load(&p->loop_start),
                                .loop_end = atomic_load(&p->loop_end),
                                .braking = atomic_load(&p->braking),
                                .brake_rate = atomic_load(&p->brake_rate),
                                .continuing_frame = atomic_load(&p->continuing),
                                .performance_rate = atomic_load(&p->performance_rate),
                                .free_rate = atomic_load(&p->free_rate),
                                .touch_start = atomic_load(&p->touch_start),
                                .touch_end = atomic_load(&p->touch_end),
                                .touch_loop_frame = atomic_load(&p->touch_loop_frame),
                                .jump_frame = atomic_load(&p->jump_frame),
                                .jump_beat = atomic_load(&p->jump_beat),
                                .pending_touch_end = atomic_load(&p->pending_touch_end),
                                .pending_loop_end = atomic_load(&p->pending_loop_end),
                                .pending_loop_position = atomic_load(&p->pending_loop_position),
                                .touch_was_playing = atomic_load(&p->touch_was_playing),
                                .ordinary_freeze = atomic_load(&p->ordinary_freeze),
                                .slice_play_promoted = atomic_load(&p->slice_play_promoted),
                                .slice_play_preparing = atomic_load(&p->slice_play_preparing),
                                .jump_loop = atomic_load(&p->jump_loop),
                                .pending_touch_rate = atomic_load(&p->pending_touch_rate),
                                .pending_touch_rate_valid = atomic_load(&p->pending_touch_rate_valid),
                                .stutter = read_stutter(&p->stutter),
                                .pending_stutter = read_stutter(&p->pending_stutter),
                                .generation = atomic_load(&p->generation),
                                .last_start_frame = atomic_load(&p->last_start),
                                .last_master_audio_frame = atomic_load(&p->last_master_audio_frame),
                                .first_z1_cue_render_ns = atomic_load(&p->first_z1_cue_render_ns),
                                .state = atomic_load(&p->state),
                                .synced = atomic_load(&p->synced),
                                .sync_phase = atomic_load(&p->sync_phase),
                                .groove_sync = atomic_load(&p->groove_sync),
                                .keylock = atomic_load(&p->keylock),
                                .volume = atomic_load(&p->volume),
                                .gain = atomic_load(&p->gain),
                                .low = atomic_load(&p->low),
                                .mid = atomic_load(&p->mid),
                                .high = atomic_load(&p->high),
                                .cue = atomic_load(&p->cue),
                                .filter_x = atomic_load(&p->filter_x),
                                .filter_y = atomic_load(&p->filter_y),
                                .filter_enabled = atomic_load(&p->filter_enabled),
                                .crossfader_assignment = atomic_load(&p->crossfader_assignment),
                                .peak = atomic_load(&p->peak),
                                .source_frame = atomic_load(&p->position),
                                .scratch_report_frame = atomic_load(&p->scratch_report),
                                .prepared_preview_frame = atomic_load(&p->prepared_preview_frame),
                                .early_preview_exit_frame = atomic_load(&p->early_preview_exit),
                                .freeze_entry_report_frame = atomic_load(&p->freeze_entry_report),
                                .scratch_reserve_rate = atomic_load(&p->scratch_reserve_rate),
                                .scratch_flux_entry = atomic_load(&p->scratch_flux_entry),
                                .scratch_flux_deadline = atomic_load(&p->scratch_flux_deadline),
                                .source_bpm = atomic_load(&p->bpm),
                                .local_bpm = atomic_load(&p->local_bpm),
                                .source_sample_rate = atomic_load(&p->source_sample_rate),
                                .grid_anchor = atomic_load(&p->grid_anchor),
                                .grid_downbeat = atomic_load(&p->grid_downbeat),
                                .target_beat = atomic_load(&p->target),
                                .source_rate = atomic_load(&p->rate),
                                .lead_in_source_frame = atomic_load(&p->lead)};
    result.beatgrid.count = atomic_load(&p->map_count);
    result.beatgrid.sample_rate = atomic_load(&p->map_rate);
    result.beatgrid.downbeat = atomic_load(&p->map_downbeat);
    for (unsigned k = 0; k < result.beatgrid.count && k < TDJ_MAX_GRID_ANCHORS; k++) {
        result.beatgrid.beats[k] = atomic_load(&p->map_beats[k]);
        result.beatgrid.frames[k] = atomic_load(&p->map_frames[k]);
    }
    return result;
}
uint64_t tdj_rendered_output_frame(const tdj_engine *e) {
    return atomic_load_explicit(&e->published_frame, memory_order_relaxed);
}

bool tdj_read_headphone_cues(const tdj_engine *e, uint32_t *deck_mask) {
    if (!e || !deck_mask)
        return false;
    for (int attempt = 0; attempt < 3; ++attempt) {
        uint64_t before = atomic_load(&e->snapshot_revision);
        const snapshot_bank *s = &e->snapshots[before % SNAPSHOT_BANKS];
        int decks = atomic_load(&s->extra) ? TDJ_DECK_COUNT : 2;
        uint32_t mask = 0;
        for (int i = 0; i < decks; ++i)
            if (atomic_load(&s->decks[i].cue))
                mask |= UINT32_C(1) << i;
        if (before == atomic_load(&e->snapshot_revision)) {
            *deck_mask = mask;
            return true;
        }
    }
    return false;
}

bool tdj_read_deck_phase(const tdj_engine *e, int deck, int32_t *phase) {
    if (!e || !phase || deck < 0 || deck >= TDJ_DECK_COUNT)
        return false;
    for (int attempt = 0; attempt < 8; ++attempt) {
        uint64_t before = atomic_load(&e->snapshot_revision);
        const snapshot_bank *s = &e->snapshots[before % SNAPSHOT_BANKS];
        bool enabled = deck < 2 || atomic_load(&s->extra);
        int32_t state = enabled ? atomic_load(&s->decks[deck].state) : TDJ_EMPTY;
        if (before == atomic_load(&e->snapshot_revision)) {
            *phase = state;
            return true;
        }
    }
    return false;
}

bool tdj_read_waveform_position(tdj_engine *e, int deck, uint64_t generation, double *position, double *frames_per_second,
                                uint64_t *jump_revision) {
    if (!e || deck < 0 || deck >= TDJ_DECK_COUNT || !position || !frames_per_second || !jump_revision)
        return false;
    for (int attempt = 0; attempt < 3; ++attempt) {
        uint64_t before = atomic_load(&e->snapshot_revision);
        const snapshot_bank *s = &e->snapshots[before % SNAPSHOT_BANKS];
        const atomic_deck *p = &s->decks[deck];
        bool follows = atomic_load(&p->generation) == generation && atomic_load(&p->state) == TDJ_PLAYING &&
                       !atomic_load(&p->touch_active);
        double frame = atomic_load(&p->position);
        uint64_t revision = atomic_load(&p->waveform_jump_revision);
        double performance_rate = atomic_load(&p->performance_rate);
        double rate = atomic_load(&p->source_sample_rate) * atomic_load(&p->rate) * performance_rate;
        if (atomic_load(&p->hotcue_hold))
            rate = 0;
        bool braking = atomic_load(&p->braking);
        if (braking)
            rate *= atomic_load(&p->brake_rate);
        double freeze_entry_report = atomic_load(&p->freeze_entry_report);
        if (follows && isfinite(freeze_entry_report)) {
            frame = freeze_entry_report;
            // The report loses one frame of its entry correction per output frame.
            rate -= e->rate;
        } else if (follows && !braking && performance_rate == 1 && atomic_load(&p->loop_enabled))
            frame = tdj_loop_display_position(frame, atomic_load(&p->loop_start), atomic_load(&p->loop_end));
        if (before == atomic_load(&e->snapshot_revision)) {
            *position = frame;
            *frames_per_second = rate;
            *jump_revision = revision;
            return follows;
        }
    }
    return false;
}

bool tdj_read_snapshot(tdj_engine *e, tdj_snapshot *out) {
    for (int attempt = 0; attempt < 8; ++attempt) {
        uint64_t before = atomic_load(&e->snapshot_revision);
        const snapshot_bank *s = &e->snapshots[before % SNAPSHOT_BANKS];
        tdj_snapshot value = {.paired_frames = atomic_load(&s->paired_frames),
                              .centred_paired_frames = atomic_load(&s->centred_paired_frames),
                              .sample_rate = e->rate,
                              .output_frame = atomic_load(&s->frame),
                              .clock_anchor_frame = atomic_load(&s->clock_anchor_frame),
                              .crossfader = atomic_load(&s->crossfader),
                              .master_gain = atomic_load(&s->master),
                              .monitor_gain = atomic_load(&s->monitor),
                              .cue_blend = atomic_load(&s->cue_blend),
                              .master_bpm = atomic_load(&s->bpm),
                              .master_beat = atomic_load(&s->beat),
                              .clock_running = atomic_load(&s->running),
                              .beat_fix_clock_decks = atomic_load(&s->beat_fix_clock_decks),
                              .live_sync_clock_decks = atomic_load(&s->live_sync_clock_decks),
                              .a = read_deck(&s->decks[0]),
                              .b = read_deck(&s->decks[1])};
        value.extra_decks = atomic_load(&s->extra);
        if (value.extra_decks) {
            value.c = read_deck(&s->decks[2]);
            value.d = read_deck(&s->decks[3]);
        }
        if (before == atomic_load(&e->snapshot_revision)) {
            *out = value;
            return true;
        }
    }
    return false;
}

void tdj_stem_sends_set(tdj_engine *e, unsigned deck, uint64_t generation, uint32_t levels) {
    if (!e || deck >= TDJ_DECK_COUNT)
        return;
    _Atomic uint64_t *settings = &e->stem_send_settings[deck];
    uint64_t packet = (generation << 32) | levels;
    uint64_t previous = atomic_load_explicit(settings, memory_order_relaxed);
    while ((previous >> 32) <= (packet >> 32) &&
           !atomic_compare_exchange_weak_explicit(settings, &previous, packet, memory_order_relaxed,
                                                  memory_order_relaxed)) {}

}

void tdj_stem_mix_set(tdj_engine *e, unsigned deck, uint64_t mix) {
    if (e && deck < TDJ_DECK_COUNT)
        atomic_store_explicit(&e->stem_settings[deck], mix, memory_order_relaxed);
}

bool tdj_pattern_register_kit(tdj_engine *e, unsigned slot, const uint8_t *pcm, size_t bytes,
                              const uint32_t *frames, const uint8_t *counts, const float *notes) {
    if (!e || slot >= PATTERN_KITS || !pcm || !frames || !counts || !notes)
        return false;
    if (atomic_load_explicit(&e->pattern_kits[slot], memory_order_acquire))
        return true;
    size_t total = 0;
    for (unsigned sound = 0; sound < PATTERN_SOUNDS; ++sound) {
        if (!frames[sound] || frames[sound] > 44100 * 5)
            return false;
        total += frames[sound];
    }
    if (bytes != total * sizeof(float))
        return false;
    pattern_kit *kit = malloc(sizeof(*kit) + bytes);
    if (!kit)
        return false;
    memcpy(kit->pcm, pcm, bytes);
    for (size_t i = 0; i < total; ++i)
        if (!isfinite(kit->pcm[i]) || fabsf(kit->pcm[i]) > 1.001f)
            goto failed;
    size_t offset = 0;
    for (unsigned sound = 0; sound < PATTERN_SOUNDS; ++sound) {
        pattern_sound *out = &kit->sounds[sound];
        out->pcm = kit->pcm + offset;
        out->frames = frames[sound];
        offset += frames[sound];
        for (unsigned p = 0; p < PATTERN_SOUNDS; ++p) {
            unsigned index = sound * PATTERN_SOUNDS + p;
            unsigned count = counts[index];
            if (!count || count > PATTERN_NOTES)
                goto failed;
            out->presets[p].count = count;
            float previous = -1;
            for (unsigned n = 0; n < count; ++n) {
                float beat = notes[index * PATTERN_NOTES + n];
                if (!isfinite(beat) || beat < 0 || beat >= 4 || beat <= previous)
                    goto failed;
                out->presets[p].notes[n] = beat;
                previous = beat;
            }
        }
    }
    pattern_kit *empty = NULL;
    if (!atomic_compare_exchange_strong_explicit(&e->pattern_kits[slot], &empty, kit,
                                                 memory_order_acq_rel, memory_order_acquire))
        free(kit);
    return true;
failed:
    free(kit);
    return false;
}

void tdj_pattern_set(tdj_engine *e, unsigned unit, uint64_t settings) {
    if (e && unit < TDJ_PATTERN_UNITS)
        atomic_store_explicit(&e->pattern_settings[unit], settings, memory_order_relaxed);
}

void tdj_factory_input_set(tdj_engine *e, unsigned layout, uint32_t input_mask) {
    if (layout == 4 && !atomic_load_explicit(&e->extra_prepared, memory_order_acquire))
        return;
    atomic_store_explicit(&e->factory_live_inputs, input_mask & 15, memory_order_relaxed);
    if (layout == 6) {
        atomic_store_explicit(&e->factory_s8_input, false, memory_order_relaxed);
        microphone_configure(&e->auxiliary, 14);
    } else if (layout == 4) {
        atomic_store_explicit(&e->factory_s8_input, true, memory_order_relaxed);
        microphone_configure(&e->auxiliary, 4);
    } else {
        microphone_configure(&e->auxiliary, 0);
        atomic_store_explicit(&e->factory_s8_input, false, memory_order_relaxed);
    }
}

bool tdj_mk2_prepare(void) {
    pthread_once(&mk2_index_once, mk2_build_index);
    return atomic_load_explicit(&mk2_index_ready, memory_order_acquire);
}

uint64_t tdj_timecode_read(tdj_engine *e, unsigned side) {
    return side < 2 ? atomic_load_explicit(&e->timecode[side], memory_order_acquire) : 0;
}

bool tdj_timecode_speed(const float *left, const float *right, unsigned count, double sample_rate, double *speed) {
    return left && right && speed && timecode_speed(left, right, 1, 1, count, sample_rate, speed);
}

// Only preparation workers acquire the writer lock. The renderer never waits for them.
static void live_vocal_lock(tdj_engine *e) {
    while (atomic_flag_test_and_set_explicit(&e->vocal_writer, memory_order_acquire))
        usleep(1000);
}

static void live_vocal_unlock(tdj_engine *e) {
    atomic_flag_clear_explicit(&e->vocal_writer, memory_order_release);
}

bool tdj_live_vocal_publish(tdj_engine *e, unsigned deck, uint64_t generation, uint64_t first,
                            uint64_t capacity, const float *samples, uint64_t frames) {
    if (!e || deck >= TDJ_DECK_COUNT || !generation || !capacity ||
        capacity > 90 * 44100 || first > UINT64_MAX - capacity || frames > capacity || (frames && !samples))
        return false;
    live_vocal *vocal = malloc(sizeof(*vocal) + capacity * 2 * sizeof(float));
    if (!vocal)
        return false;
    vocal->generation = generation;
    vocal->deck = deck;
    vocal->first = first;
    vocal->capacity = capacity;
    if (frames)
        memcpy(vocal->samples, samples, frames * 2 * sizeof(float));
    atomic_init(&vocal->published, frames);
    live_vocal_lock(e);
    live_vocal *old = atomic_exchange_explicit(&e->vocals[deck], vocal, memory_order_seq_cst);
    // A callback that started before the exchange may still read the old window.
    // An even epoch means none is active; an odd epoch must change before reclaiming.
    uint64_t epoch = atomic_load_explicit(&e->vocal_render_epoch, memory_order_seq_cst);
    if (old && (epoch & 1)) {
        while (atomic_load_explicit(&e->vocal_render_epoch, memory_order_seq_cst) == epoch)
            usleep(1000);
    }
    free(old);
    live_vocal_unlock(e);
    return true;
}

bool tdj_live_vocal_append(tdj_engine *e, unsigned deck, uint64_t generation, uint64_t first,
                           const float *samples, uint64_t frames) {
    if (!e || deck >= TDJ_DECK_COUNT || !samples)
        return false;
    live_vocal_lock(e);
    live_vocal *vocal = atomic_load_explicit(&e->vocals[deck], memory_order_acquire);
    bool valid = vocal && vocal->generation == generation && vocal->first == first;
    if (valid) {
        uint64_t published = atomic_load_explicit(&vocal->published, memory_order_relaxed);
        valid = frames <= vocal->capacity - published;
        if (valid) {
            memcpy(vocal->samples + 2 * published, samples, frames * 2 * sizeof(float));
            atomic_store_explicit(&vocal->published, published + frames, memory_order_release);
        }
    }
    live_vocal_unlock(e);
    return valid;
}

void tdj_live_vocal_mode(tdj_engine *e, unsigned deck, int mode) {
    if (e && deck < TDJ_DECK_COUNT)
        atomic_store_explicit(&e->vocal_modes[deck], mode >= 0 && mode <= 2 ? mode : 0, memory_order_relaxed);
}

bool tdj_asset_read_resident(const tdj_asset *asset, uint64_t first, uint32_t frames, float *stereo) {
    if (!asset || !asset->samples || !stereo || first > asset->frames || frames > asset->frames - first)
        return false;
    memcpy(stereo, asset->samples + 2 * first, (size_t)frames * 2 * sizeof(float));
    return true;
}

#ifndef TDJ_TRANSPORT_H
#define TDJ_TRANSPORT_H
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#include "TDJRecording.h"
#include "TDJCallbackMetrics.h"
#include "TDJStreaming.h"
#ifdef __cplusplus
extern "C" {
#endif

typedef struct tdj_asset tdj_asset;
tdj_asset *tdj_asset_create_stems(const tdj_asset *master, const tdj_asset *const *stems);
typedef struct tdj_engine tdj_engine;
#define TDJ_BASS_OFF 0
#define TDJ_BASS_MEASURE 1
#define TDJ_BASS_HANDOVER 2
typedef struct {
    bool available;
    int32_t leader;
    double correlation, cancellation_db, reduction_a_db, reduction_b_db;
} tdj_bass_assist_meter;
/**
 * Selects optional A/B bass analysis or handover without using the command queue.
 */
void tdj_bass_assist_set_mode(tdj_engine *engine, int32_t mode);
/**
 * Reads a bounded snapshot of bass evidence and current gain reductions.
 */
tdj_bass_assist_meter tdj_bass_assist_read(tdj_engine *engine);
bool tdj_engine_prepare_stem_sends(tdj_engine *engine, unsigned deck);
void tdj_stem_sends_set(tdj_engine *engine, unsigned deck, uint64_t generation, uint32_t levels);
void tdj_stem_mix_set(tdj_engine *engine, unsigned deck, uint64_t mix);
bool tdj_pattern_register_kit(tdj_engine *engine, unsigned slot, const uint8_t *pcm, size_t bytes,
                              const uint32_t *frames, const uint8_t *counts, const float *notes);
void tdj_pattern_set(tdj_engine *engine, unsigned unit, uint64_t settings);
void tdj_factory_input_set(tdj_engine *engine, unsigned layout, uint32_t input_mask);
bool tdj_mk2_prepare(void);
uint64_t tdj_timecode_read(tdj_engine *engine, unsigned side);
bool tdj_timecode_speed(const float *left, const float *right, unsigned count, double sample_rate, double *speed);

#define TDJ_DECK_COUNT 4
#define TDJ_GROOVE_INTERVAL_BEATS 4
#define TDJ_GROOVE_CORRECTION_PERCENT 6
#define TDJ_GROOVE_SLEW_PERCENT_PER_SECOND 6
#define TDJ_GROOVE_SOLO 1
#define TDJ_GROOVE_ACQUIRING 2
#define TDJ_GROOVE_ALIGNED 3
#define TDJ_GROOVE_LIMITED 4
#define TDJ_LOAD 1
#define TDJ_LOAD_RESET_IDLE_TEMPO 16
#define TDJ_LOAD_FLUX 32
#define TDJ_LOAD_INACTIVE_LOOP 64
#define TDJ_PLAY 2
#define TDJ_PLAY_ALIGN_ENTRY 1
#define TDJ_PLAY_PROMOTE_HOTCUE 2
#define TDJ_PLAY_SLICE_PREPARATION 3
#define TDJ_PLAY_CANCEL_QUEUED 4
#define TDJ_PLAY_STOP 5
#define TDJ_TEMPO 3
#define TDJ_SYNC 4
#define TDJ_GRID 5
#define TDJ_GRID_EDIT_PHASE 1
#define TDJ_GRID_EDIT_TEMPO 2
#define TDJ_GRID_EDIT_RESET 3
#define TDJ_GRID_EDIT_BEAT_FIX_TEMPO 4
#define TDJ_PANIC 6
#define TDJ_SEEK 7
#define TDJ_KEYLOCK 8
#define TDJ_MIXER 9
#define TDJ_JUMP 10
#define TDJ_JUMP_STRIPE_PREVIEW 2
#define TDJ_JUMP_HOTCUE 3
#define TDJ_JUMP_STRIPE_PREVIEW_REQUESTED_BAR 4
#define TDJ_LOOP 11
#define TDJ_LOOP_RECALL 2
#define TDJ_LOOP_RELEASE_PROMOTED_HOTCUE 3
#define TDJ_LOOP_RELEASE_PROMOTED_SLICER 4
#define TDJ_FLUX 12
#define TDJ_TOUCH 13
// Disabled touch commands can park the deck if release audio is unavailable.
#define TDJ_TOUCH_PARK_RELEASE -1
#define TDJ_TOUCH_CUE_PARK -2
#define TDJ_TOUCH_CUE_CONTINUE -3
#define TDJ_TOUCH_CUE_PREVIEW_ONLY 1
#define TDJ_TOUCH_WAVEFORM_DROP -4
#define TDJ_TOUCH_SUPERSLICER_RELEASE -5
#define TDJ_TOUCH_CONTROLLER_SCRATCH_RELEASE -6
#define TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME -7
#define TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME -8
#define TDJ_TOUCH_RESTART_PAD_PREVIEW -9
#define TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG -10
#define TDJ_TOUCH_WITH_RATE 3
#define TDJ_TOUCH_FOLLOWS_POSITION 4
#define TDJ_TOUCH_ORDINARY_FREEZE 5
#define TDJ_TOUCH_RETARGET_FREEZE 6
#define TDJ_TOUCH_S2MK2_RATE 7
#define TDJ_TOUCH_S2MK2_CONTACT 8
#define TDJ_TOUCH_S2MK2_ABSOLUTE_RATE 9
#define TDJ_TOUCH_FIXED_RATE_SLICE 10
#define TDJ_TOUCH_RESTORE_LOOP 11
#define TDJ_RATE 14
#define TDJ_FX 15
#define TDJ_FX_FREE_DELAY 128
#define TDJ_FX_DOTTED_DELAY 1024
#define TDJ_CUE_RECALL 16
#define TDJ_CUE_RECALL_PREVIEW 1
#define TDJ_CUE_RECALL_PARK_SLICING 2
#define TDJ_CUE_RECALL_PARK_MEMORY 3
#define TDJ_SYNC_RESTORE 17
#define TDJ_SYNC_PHASE_FROM_POSITION 0
#define TDJ_SYNC_PHASE_ALIGNED 1
#define TDJ_SYNC_PHASE_OFFSET 2
#define TDJ_SYNC_PHASE_WAVEFORM_RELEASE 3
#define TDJ_FREE_RATE 18
#define TDJ_ADAPTIVE_GRID 19
#define TDJ_RECOVERY_REPLAY 20
#define TDJ_RECOVERY_MIX 21
#define TDJ_RECOVERY_CANCEL 22
#define TDJ_BRAKE 23
#define TDJ_PAD_LOAD 24
#define TDJ_PAD_PLAY 25
#define TDJ_PAD_GAIN 26
#define TDJ_LOOP_ROLL 27
#define TDJ_EJECT 28
#define TDJ_GRID_METRONOME 29
#define TDJ_LOOP_RECORDER 30
#define TDJ_GRID_GROUP 31
#define TDJ_FILTER_SET 32
#define TDJ_FILTER_POSITION 1
#define TDJ_FILTER_RESONANCE 2
#define TDJ_FILTER_ENABLE 4
#define TDJ_EQ_SET 33
#define TDJ_EQ_LOW 1
#define TDJ_EQ_MID 2
#define TDJ_EQ_HIGH 4
#define TDJ_LOOP_REC_RECORD 0
#define TDJ_LOOP_REC_PLAY 1
#define TDJ_LOOP_REC_UNDO 2
#define TDJ_LOOP_REC_SIZE 3
#define TDJ_LOOP_REC_WET 4
#define TDJ_PAD_COUNT 16
#define TDJ_EFFECT_DELAY 0
#define TDJ_EFFECT_REVERB 1
#define TDJ_EFFECT_FLANGER 2
#define TDJ_EFFECT_GATER 3
#define TDJ_EFFECT_BEATMASHER 4
#define TDJ_EFFECT_DIGITAL_LOFI 5
#define TDJ_EFFECT_HIGH_PASS 6
#define TDJ_EFFECT_LOW_PASS 7
#define TDJ_EFFECT_ICEVERB 8
#define TDJ_EFFECT_TRANSPOSE_STRETCH 9
#define TDJ_EFFECT_REVERSE_GRAIN 10
#define TDJ_EFFECT_COUNT 11
double tdj_flanger_period_beats(double x);
double tdj_gater_period_beats(double x);
double tdj_beatmasher_period_beats(double x);
double tdj_transpose_semitones(double x);
double tdj_transpose_position(double semitones);
#define TDJ_MIX_CROSSFADE 0
#define TDJ_MIX_MASTER 1
#define TDJ_MIX_MONITOR 2
#define TDJ_MIX_CUE_BLEND 3
#define TDJ_MIX_VOLUME 4
#define TDJ_MIX_GAIN 5
#define TDJ_MIX_LOW 6
#define TDJ_MIX_MID 7
#define TDJ_MIX_HIGH 8
#define TDJ_MIX_CUE 9
#define TDJ_MIX_FILTER_X 10
#define TDJ_MIX_FILTER_Y 11
#define TDJ_MIX_FILTER_ENABLED 12
#define TDJ_MIX_CROSSFADE_ASSIGNMENT 13
#define TDJ_MIX_CUE_TOGGLE 14

#define TDJ_EMPTY 0
#define TDJ_READY 1
#define TDJ_QUEUED 2
#define TDJ_PLAYING 3
#define TDJ_PAUSED 4
#define TDJ_ENDED 5

#define TDJ_OK 0
#define TDJ_STALE 1
#define TDJ_UNRESOLVED 2
#define TDJ_INVALID 3
#define TDJ_PROTECTED 4
#define TDJ_RETIRED 5
#define TDJ_KEYLOCK_RANGE 6
#define TDJ_SOURCE_COLD 7
#define TDJ_SOURCE_CAPACITY 8
#define TDJ_ALIGNMENT_UNAVAILABLE 9
#define TDJ_ACTIVE_PERFORMANCE 10
#define TDJ_FREEZE_PLAY_SOURCE_COLD 11

#define TDJ_MAX_GRID_ANCHORS 256
typedef struct {
    uint32_t count;
    int32_t downbeat;
    double sample_rate;
    double beats[TDJ_MAX_GRID_ANCHORS], frames[TDJ_MAX_GRID_ANCHORS];
} tdj_beatgrid_map;
bool tdj_beatgrid_validate(tdj_beatgrid_map map, uint64_t frame_count);
double tdj_beatgrid_frame(tdj_beatgrid_map map, double beat);
double tdj_beatgrid_beat(tdj_beatgrid_map map, double frame);

typedef struct {
    double source_frame, cue_frame, deadline;
    bool valid;
} tdj_play_retry;

typedef struct {
    int32_t kind, deck, flag;
    uint64_t id, generation, reference_generation, scratch_resume_output_frame;
    double value, value2, value3;
    double touch_rate, slice_deadline;
    bool has_slice_deadline;
    tdj_play_retry play_retry;
    int64_t scratch_encoder_position;
    bool scratch_encoder_position_valid;
    tdj_stutter_sequence stutter;
    double load_loop_start, load_loop_end;
    tdj_asset *asset;
    tdj_beatgrid_map beatgrid;
    uint64_t preparation_ticket, preparation_ticket_b, preparation_generation_b;
    uint64_t preparation_ticket_c, preparation_generation_c, preparation_ticket_d, preparation_generation_d;
    uint64_t grid_peer_generations[TDJ_DECK_COUNT];
    uint64_t saved_loop_cache_ticket, saved_loop_alternate_ticket;
} tdj_command;

typedef struct {
    uint64_t command_id, generation;
    int32_t status;
    double cold_slice_deadline;
    tdj_play_retry cold_play;
} tdj_message;

typedef struct {
    uint64_t generation, last_start_frame, last_master_audio_frame, first_z1_cue_render_ns;
    int32_t state, synced, keylock, groove_sync;
    uint8_t sync_phase;
    double source_frame, scratch_report_frame, scratch_reserve_rate, source_bpm, local_bpm, target_beat, source_rate, lead_in_source_frame;
    double prepared_preview_frame, early_preview_exit_frame, freeze_entry_report_frame;
    double source_sample_rate, grid_anchor;
    double scratch_flux_entry;
    uint64_t scratch_flux_deadline;
    tdj_beatgrid_map beatgrid;
    int32_t grid_downbeat;
    double volume, gain, low, mid, high, cue, filter_x, filter_y, peak;
    int32_t filter_enabled, crossfader_assignment;
    int32_t loop_enabled, flux_enabled, touch_active, jump_pending, loop_rolling;
    double loop_start, loop_end, continuing_frame, performance_rate;
    double free_rate, touch_start, touch_end, touch_loop_frame, jump_frame, jump_beat, pending_touch_end, pending_loop_end;
    double pending_loop_position;
    uint64_t splice_command;
    bool stutter_contact;
    double held_stutter_rate, stutter_phase_origin;
    int32_t touch_was_playing, jump_loop, jump_grid_reset, slice_play_promoted, slice_play_preparing, ordinary_freeze;
    double pending_touch_rate;
    int32_t pending_touch_rate_valid;
    tdj_stutter_sequence stutter, pending_stutter;
    int32_t recovery_armed, recovery_active, recovery_mix;
    double recovery_start, recovery_end, recovery_mix_start;
    int32_t braking;
    double brake_rate;
} tdj_deck_snapshot;

typedef struct {
    uint64_t output_frame, paired_frames, centred_paired_frames;
    uint64_t clock_anchor_frame;
    double sample_rate, master_bpm, master_beat;
    double crossfader, master_gain, monitor_gain, cue_blend;
    int32_t clock_running;
    uint32_t beat_fix_clock_decks, live_sync_clock_decks;
    bool extra_decks;
    tdj_deck_snapshot a, b, c, d;
} tdj_snapshot;

bool tdj_live_vocal_publish(tdj_engine *, unsigned deck, uint64_t generation, uint64_t first, uint64_t capacity,
                            const float *samples, uint64_t frames);
bool tdj_live_vocal_append(tdj_engine *, unsigned deck, uint64_t generation, uint64_t first,
                           const float *samples, uint64_t frames);
void tdj_live_vocal_mode(tdj_engine *, unsigned deck, int mode);
bool tdj_asset_read_resident(const tdj_asset *, uint64_t first, uint32_t frames, float *stereo);

typedef struct {
    uint64_t command, generation, preparation_deadline;
    double position, speed, loop_start, loop_end;
} tdj_grid_reset_voice_request;
typedef bool (*tdj_grid_reset_read_frames)(void *, uint64_t first, uint32_t count, float *stereo);
// Prepare on a worker with the engine, asset and reader alive for the duration of the call.
bool tdj_prepare_grid_reset_voice(tdj_engine *, unsigned deck, const tdj_asset *, tdj_grid_reset_voice_request,
                                 tdj_grid_reset_read_frames, void *reader);
bool tdj_grid_reset_preparation_current(tdj_engine *, unsigned deck, tdj_grid_reset_voice_request);
bool tdj_prepare_grid_reset_voice_with_reference(tdj_engine *, unsigned deck, const tdj_asset *,
    tdj_grid_reset_voice_request, tdj_grid_reset_read_frames, void *reader,
    tdj_grid_reset_read_frames read_reference, void *reference_reader);
// The optional reference reader supplies the reference decoder's source PCM.
bool tdj_prepare_stripe_reset_voice(tdj_engine *, unsigned deck, const tdj_asset *, tdj_grid_reset_voice_request,
    tdj_grid_reset_read_frames, void *reader, uint64_t reference_frames, double reference_rate,
    tdj_grid_reset_read_frames read_reference, void *reference_reader);

#define TDJ_SAVED_LOOP_CACHE_MAX_FRAMES 141055
#define TDJ_FREEZE_PAD_CACHE_COUNT 8
#define TDJ_FREEZE_PAD_CACHE_CHUNKS 12
#define TDJ_FREEZE_WAVEFORM_CACHE_COUNT 8
enum { TDJ_SAVED_LOOP_ALTERNATE_SLOT = 1 + TDJ_FREEZE_PAD_CACHE_COUNT + TDJ_FREEZE_WAVEFORM_CACHE_COUNT };
typedef struct {
    uint64_t ticket, generation, first_frame;
    // A zero loop_end prepares an unlooped preview at loop_start.
    double speed, loop_start, loop_end;
    // Native source rate. Zero denotes a 44.1 kHz source.
    double source_rate;
    // Core Audio supplied the worker input at 44.1 kHz.
    bool normalised_input;
    // The prepared span ends before Loop Out on an oversized loop.
    bool loop_prefix;
} tdj_saved_loop_cache_request;
float tdj_saved_loop_cache_rate(double speed, double source_rate);
/**
 * Sets the ticket a future preview can adopt. Zero invalidates pending preparation.
 */
void tdj_saved_loop_cache_expect(tdj_engine *, unsigned deck, uint64_t ticket);
/**
 * Checks whether optional preparation can continue between worker steps.
 */
bool tdj_saved_loop_cache_can_prepare(const tdj_engine *, unsigned deck, uint64_t ticket);
/**
 * Copies prepared, interleaved 44.1 kHz PCM on the preparation worker.
 * A matching preview can take ownership at command application.
 * The caller retains the engine and PCM until this call returns.
 */
bool tdj_publish_saved_loop_cache(tdj_engine *, unsigned deck, tdj_saved_loop_cache_request, const float *pcm,
                                  uint32_t frames);
/**
 * Slot zero holds the armed loop. The remaining slots hold saved pads and then Freeze waveform columns.
 */
void tdj_saved_loop_cache_expect_at(tdj_engine *, unsigned deck, unsigned slot, uint64_t ticket);
bool tdj_saved_loop_cache_can_prepare_at(const tdj_engine *, unsigned deck, unsigned slot, uint64_t ticket);
bool tdj_publish_saved_loop_cache_at(tdj_engine *, unsigned deck, unsigned slot, tdj_saved_loop_cache_request,
                                     const float *pcm, uint32_t frames);
/**
 * Copies packed records into a saved-loop slot on the preparation worker.
 * The byte count must include the final overlap and each record's scale.
 */
bool tdj_publish_saved_loop_packed_cache_at(tdj_engine *, unsigned deck, unsigned slot, tdj_saved_loop_cache_request,
                                           const uint8_t *pcm, size_t size, uint32_t frames, unsigned format);
/**
 * Opens a complete float PCM file and prepares its opening and wrap ranges on a worker.
 * The caller can remove the path after this call. The engine owns any published reader.
 */
bool tdj_publish_saved_loop_file_at(tdj_engine *, unsigned deck, unsigned slot, tdj_saved_loop_cache_request,
                                    const char *pcm_path, uint32_t frames);
/**
 * Services active saved-loop readers and reclaims stale readers outside the render callback.
 * Stop service before destroying the engine.
 */
void tdj_service_saved_loop_files(tdj_engine *);

tdj_asset *tdj_asset_create(const float *interleaved_stereo, uint64_t frames, double sample_rate);
// Map and prepare the first read of its pages on the loader, never the audio callback.
tdj_asset *tdj_asset_map(const char *path, uint64_t frames, double sample_rate);
void tdj_asset_destroy(tdj_asset *asset);

tdj_engine *tdj_engine_create(double sample_rate, double output_gain);
void tdj_sync_set_beat_lock(tdj_engine *engine, bool enabled);
void tdj_mixer_set_sharp_crossfader(tdj_engine *engine, bool enabled);
typedef struct {
    double source_beat, reference_beat;
} tdj_synced_play_entry;
typedef struct {
    double start_beat, end_beat;
} tdj_loop_beat_bounds;
// Beat coordinates are relative to each grid's downbeat.
tdj_synced_play_entry tdj_synced_play_plan(double source_beat, double reference_beat);
tdj_synced_play_entry tdj_stutter_loop_exit_plan(double origin, double clock);
tdj_synced_play_entry tdj_hotcue_preview_plan(double cue_beat, double reference_beat, double quantum);
double tdj_ordinary_freeze_beat(double region_beat, double subdivision);
tdj_loop_beat_bounds tdj_slicing_hotcue_loop_plan(double cue_beat, double end_beat);
bool tdj_slicing_hotcue_uses_local_clock(double span_beats);
tdj_synced_play_entry tdj_stripe_preview_jump_plan(double tapped_beat, double reference_beat, bool synced,
                                                 bool bar_quantized);
// Beat coordinates are relative to beat one. The end bound is exclusive.
double tdj_grid_edit_beat_plan(double projected_beat, double clock_beat, double first_beat, double end_beat, bool looping);
double tdj_grid_edit_loop_frame(double frame, double start, double end);
tdj_synced_play_entry tdj_grid_reset_alignment_plan(double source_beat, double clock_beat, double first_beat,
                                                   double end_beat, bool looping);
bool tdj_playing_hotcue_exits_loop(double frame, bool ordinary_loop, double loop_start, double loop_end);
double tdj_playing_hotcue_frame(double frame, bool loop_enabled, double loop_start, double loop_end);
double tdj_playing_hotcue_preroll(double cue, double sample_rate);
double tdj_prepared_hotcue_preroll(double loop_in, double sample_rate, double speed, bool keylock);
double tdj_prepared_hotcue_report(double position, double loop_in, double loop_out, double sample_rate, double speed,
                                  bool keylock, bool preview);
double tdj_prepared_hotcue_reference_position(double position, double source_rate, double speed,
                                              double output_rate, uint64_t frame, uint64_t start);
double tdj_controller_scratch_press_frame(double position, double sample_rate, double bpm, double anchor);
double tdj_controller_scratch_resume_frame(double position, double sample_rate, double speed, bool keylock);
double tdj_controller_unsynced_scratch_resume_frame(double position, double sample_rate, double bpm,
                                                   double anchor, double speed, bool keylock);
double tdj_controller_unsynced_scratch_resume_delay(double beat, double bpm, double output_rate);
double tdj_controller_synced_scratch_resume_frame(double position, double sample_rate, double bpm,
                                                 double anchor, double speed, bool keylock);
double tdj_controller_loop_scratch_resume_frame(double position, double sample_rate, double bpm, double anchor,
                                                double speed, bool keylock, bool synced, double start, double end);
double tdj_controller_synced_scratch_resume_delay(double beat, double bpm, double output_rate);
double tdj_loop_wrap_position(double frame, double start, double end);
double tdj_slice_phase_position(double start, double end, double elapsed, double rate);
double tdj_loop_display_position(double frame, double start, double end);
double tdj_flux_exit_beat(double continuing_beat, double clock_beat);
double tdj_synced_loop_exit_frame(double position, double start, double end, double frames_per_beat,
                                  double anchor, double clock, double deadline);
double tdj_promoted_hotcue_exit_beat(double source_beat, double loop_span);
double tdj_promoted_hotcue_unsynced_delay(double elapsed, double bpm, double output_rate);
double tdj_promoted_hotcue_unsynced_frame(double report, double source_rate, double speed,
                                         double source_bpm, double anchor, double delay, double output_rate);
// The metrics owner must outlive the returned engine. No clocks are added to the ordinary factory.
tdj_engine *tdj_engine_create_keylock_traced(double sample_rate, double output_gain, tdj_callback_metrics *metrics);
void tdj_engine_destroy(tdj_engine *engine);
bool tdj_engine_prepare_extra_decks(tdj_engine *engine);
// Call only with device output stopped. This never waits for the render consumer.
int32_t tdj_engine_configure_maximum_output_frames(tdj_engine *engine, uint32_t frames);
// With device output stopped, check CURRENT minimum coverage for playing/queued
// decks, including pending targets and Flux. Does not adopt tables or change state.
// One guard attempt: OK, SOURCE_COLD or PROTECTED; null engine is INVALID.
int32_t tdj_engine_output_sources_ready(tdj_engine *engine);
// Multiple serialized producers; the audio callback is the sole consumer during output.
bool tdj_can_submit_standard_command(const tdj_engine *engine);
bool tdj_submit(tdj_engine *engine, tdj_command command);
/* Hardware headphone controls share the ordered render FIFO. Zero means not accepted.
 * The callback never takes the producer lock, and completion uses a monotonic
 * watermark independent of the ordinary UI-drained acknowledgement ring. */
uint64_t tdj_submit_hardware_mixer(tdj_engine *engine, int32_t deck_index, int32_t parameter, double value);
uint64_t tdj_hardware_completed_command(const tdj_engine *engine);
uint64_t tdj_hardware_failed_command(const tdj_engine *engine);
uint32_t tdj_playing_pads(tdj_engine *engine);
void tdj_microphone_set_enabled(tdj_engine *engine, bool enabled);
void tdj_microphone_push(tdj_engine *engine, const float *samples, uint32_t count, uint32_t stride, double rate);
bool tdj_read_message(tdj_engine *engine, tdj_message *message);
uint64_t tdj_rendered_output_frame(const tdj_engine *engine);
bool tdj_read_headphone_cues(const tdj_engine *engine, uint32_t *deck_mask);
// Reads one deck from the same published bank as the full snapshot.
bool tdj_read_deck_phase(const tdj_engine *engine, int deck, int32_t *phase);
bool tdj_read_waveform_position(tdj_engine *engine, int deck, uint64_t generation, double *position,
                                double *frames_per_second, uint64_t *jump_revision);
bool tdj_read_snapshot(tdj_engine *engine, tdj_snapshot *snapshot);
// No allocation, file API calls, logging or explicit waiting occurs here.
// Clean mapped pages remain subject to host-managed reclamation and paging.
// A zero-frame call processes controls while device output is stopped.
bool tdj_render(tdj_engine *engine, uint32_t count, float *left, float *right);
// Same render pass, with a separate stereo headphone bus. Null monitor pointers discard that bus.
void tdj_external_input_push(tdj_engine *engine, const float *left, const float *right, uint32_t count,
                             uint32_t stride, double rate);
bool tdj_loop_recorder_prepare(tdj_engine *engine);
void tdj_loop_recorder_enable(tdj_engine *engine, bool enabled);
int32_t tdj_loop_recorder_state(tdj_engine *engine);
bool tdj_loop_recorder_request_export(tdj_engine *engine);
int32_t tdj_loop_recorder_export_frames(tdj_engine *engine);
bool tdj_loop_recorder_export(tdj_engine *engine, float *stereo, uint32_t count);
void tdj_loop_recorder_finish_export(tdj_engine *engine);
void tdj_s4_mk1_input_set_enabled(tdj_engine *engine, bool enabled);
void tdj_s4_input_set_channels(tdj_engine *engine, uint32_t channels);
void tdj_s4_mic_set_level(tdj_engine *engine, double level);
void tdj_s4_input_push(tdj_engine *engine, const float *const *input, const uint32_t *strides,
                       uint32_t count, uint32_t channels, double rate);
void tdj_external_input_mix(tdj_engine *engine, double level, double cue_gain);
typedef struct {
    double left, right;
    bool clip_left, clip_right;
} tdj_master_meter;
void tdj_master_meter_enable(tdj_engine *engine, bool enabled);
tdj_master_meter tdj_master_meter_read(tdj_engine *engine);
void tdj_preview_set_generation(tdj_engine *engine, uint64_t generation);
uint64_t tdj_preview_generation(tdj_engine *engine);
uint64_t tdj_preview_consumed(tdj_engine *engine);
bool tdj_preview_push(tdj_engine *engine, const float *stereo, uint32_t count, double rate, uint64_t generation);
bool tdj_render_buses(tdj_engine *engine, uint32_t count, float *left, float *right, float *cue_left, float *cue_right);
bool tdj_render_recorded_buses(tdj_engine *engine, tdj_recording *recording, uint32_t count, float *left, float *right,
                               float *cue_left, float *cue_right);
bool tdj_render_device_buses(tdj_engine *engine, tdj_recording *recording, uint32_t count, float *left, float *right,
                            float *cue_left, float *cue_right, bool main_compressor_enabled, bool measure_z1_cue);
uint64_t tdj_cue_timing_now_ns(void);
#ifdef __cplusplus
}
#endif
#endif

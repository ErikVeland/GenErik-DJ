#ifndef TDJ_KEYLOCK_H
#define TDJ_KEYLOCK_H
#include <stdint.h>
#include <stdbool.h>
#include "TDJCallbackMetrics.h"
#ifdef __cplusplus
extern "C" {
#endif
typedef struct tdj_keylock tdj_keylock;
typedef struct {
    tdj_callback_metrics *metrics;
    uint64_t (*ticks)(void);
    bool (*cpu_now)(uint64_t *);
    void (*record)(tdj_callback_metrics *, const tdj_keylock_prime_measurement *);
} tdj_keylock_trace;
// Configure a fresh engine before publishing it to an audio consumer.
typedef struct tdj_engine tdj_engine;
void tdj_engine_attach_keylock_trace(tdj_engine *engine, const tdj_keylock_trace *trace);
void tdj_keylock_set_trace(tdj_keylock *processor, const tdj_keylock_trace *trace, uint32_t deck);
void tdj_keylock_inherit_trace(tdj_keylock *processor, const tdj_keylock *previous);

typedef bool (*tdj_source_reader)(void *, uint64_t, float *, float *);
// Immutable interleaved stereo, valid for the current render call. NULL uses the scalar reader.
typedef const float *(*tdj_source_span_reader)(void *, uint64_t, uint32_t *);
void tdj_keylock_sample_stream_spans(tdj_keylock *processor, void *context, tdj_source_reader reader,
                                     tdj_source_span_reader spans, uint64_t frames, double source_rate, double position,
                                     double speed, bool enabled, double loop_start, double loop_end, float *left,
                                     float *right);
uint64_t tdj_keylock_prime_count(const tdj_keylock *processor);
bool tdj_keylock_primed(const tdj_keylock *processor);
void tdj_keylock_prepare_return(tdj_keylock *processor, const float *samples, void *context,
                                tdj_source_reader reader, tdj_source_span_reader spans, uint64_t frames,
                                double source_rate, double position, double speed, double loop_start, double loop_end);
bool tdj_keylock_limits(double rate, int *input, int *output, int *seek);
tdj_keylock *tdj_keylock_create(double output_rate);
void tdj_keylock_destroy(tdj_keylock *processor);
void tdj_keylock_reset(tdj_keylock *processor);
// After a reset, start with the raw input and ramp in the stretched output.
void tdj_keylock_fade_in(tdj_keylock *processor);
// Render-consumer queries.
bool tdj_keylock_spectral(const tdj_keylock *processor);
bool tdj_keylock_fully_spectral(const tdj_keylock *processor);
// Copy prepared stereo output from a fully stretched voice before a Hotcue resets it.
unsigned tdj_keylock_copy_tail(tdj_keylock *processor, unsigned count, float *left, float *right);
void tdj_keylock_sample(tdj_keylock *processor, const float *stereo, uint64_t frames, double source_rate,
                        double position, double speed, bool enabled, float *left, float *right);
void tdj_keylock_sample_loop(tdj_keylock *processor, const float *stereo, uint64_t frames, double source_rate,
                             double position, double speed, bool enabled, double loop_start, double loop_end,
                             float *left, float *right);
void tdj_keylock_sample_stream(tdj_keylock *processor, void *context, tdj_source_reader reader, uint64_t frames,
                               double source_rate, double position, double speed, bool enabled, double loop_start,
                               double loop_end, float *left, float *right);
#ifdef __cplusplus
}
#endif
#endif

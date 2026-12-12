#ifndef TDJ_KEYLOCK_CACHE_H
#define TDJ_KEYLOCK_CACHE_H

#include "TDJTransport.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct tdj_keylock_cache tdj_keylock_cache;

enum {
    TDJ_KEYLOCK_CACHE_HOP = 2200,
    TDJ_KEYLOCK_CACHE_OVERLAP = 255,
    TDJ_KEYLOCK_CACHE_RECORD = TDJ_KEYLOCK_CACHE_HOP + TDJ_KEYLOCK_CACHE_OVERLAP,
    TDJ_KEYLOCK_CACHE_POSTROLL = 4096,
};

typedef enum {
    TDJ_KEYLOCK_CACHE_RETRY = -1,
    TDJ_KEYLOCK_CACHE_WORK = 0,
    TDJ_KEYLOCK_CACHE_READY = 1,
    TDJ_KEYLOCK_CACHE_END = 2,
} tdj_keylock_cache_status;

/**
 * Creates a worker for stereo PCM at a fixed count of source frames per cache frame.
 * One preparation worker owns the state until destruction.
 */
tdj_keylock_cache *tdj_keylock_cache_create(uint64_t source_frames, uint64_t first_chunk, double speed);
void tdj_keylock_cache_destroy(tdj_keylock_cache *cache);

/**
 * Processes at most one stereo FFT block on the preparation worker.
 * READY writes TDJ_KEYLOCK_CACHE_RECORD interleaved frames. RETRY retains the current source span.
 * After EOF, the worker uses zero input within the post-roll window.
 */
tdj_keylock_cache_status tdj_keylock_cache_step(tdj_keylock_cache *cache, tdj_grid_reset_read_frames read,
                                               void *context, float *output);

#ifdef __cplusplus
}
#endif

#endif

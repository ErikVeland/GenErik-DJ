#ifndef TDJ_PACKED_LOOP_PCM_H
#define TDJ_PACKED_LOOP_PCM_H

#include "TDJKeylockCache.h"
#include <string.h>

static inline unsigned tdj_packed_loop_frame_bytes(unsigned format) {
    return format == TDJ_KEYLOCK_CACHE_PACKED_12 ? 3 : 2 * format;
}

static inline size_t tdj_packed_loop_stride(unsigned format) {
    return sizeof(float) + tdj_packed_loop_frame_bytes(format) * TDJ_KEYLOCK_CACHE_HOP;
}

static inline int32_t tdj_packed_loop_sample_limit(unsigned format) {
    return format == TDJ_KEYLOCK_CACHE_PACKED_12 ? 2048 : 1 << (8 * format - 1);
}

static inline float tdj_packed_loop_scale(const uint8_t *record) {
    float scale;
    memcpy(&scale, record, sizeof(scale));
    return scale;
}

static inline int32_t tdj_packed_loop_sample(const uint8_t *sample, unsigned format) {
    if (format == 2)
        return sample[0] + ((sample[1] ^ 128) << 8) - 32768;
    return sample[0] + (sample[1] << 8) + ((sample[2] ^ 128) << 16) - 8388608;
}

#endif

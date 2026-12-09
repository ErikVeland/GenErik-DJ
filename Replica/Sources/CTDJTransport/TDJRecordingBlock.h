#ifndef TDJ_RECORDING_BLOCK_H
#define TDJ_RECORDING_BLOCK_H

#include "TDJRecording.h"

typedef struct {
    float *samples, *next, *end;
    uint64_t start;
    uint32_t frames;
} tdj_recording_block;

// Reserve the available prefix. Call finish after writing every reserved frame.
tdj_recording_block tdj_recording_begin_block(tdj_recording *ring, uint32_t frames);
static inline void tdj_recording_write_frame(tdj_recording_block *block, float left, float right) {
    block->next[0] = left;
    block->next[1] = right;
    block->next += 2;
    if (block->next == block->end)
        block->next = block->samples;
}
void tdj_recording_finish_block(tdj_recording *ring, const tdj_recording_block *block,
                                const uint64_t *generations, const uint32_t *offsets, unsigned decks,
                                const tdj_recording_tracklist_input *tracklist);

#endif

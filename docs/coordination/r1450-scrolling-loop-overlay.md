# R1450 · Compare a shape for the scrolling loop overlay

[R1449](r1449-display-phase-cadence.md) found a synchronous RenderBox wait during the first Music waveform handoff. The playing deck also keeps an active loop visible during the load. The trial draws that scrolling overlay with filled paths. It uses the existing green fill and the three-point inner border. The trial clips the original geometry at the tile edges and moves it with the waveform.

The Mac comparison loads the saved R1235 mix after the 448-step catalogue walk. The other deck keeps its four-second loop. The comparison uses the same 512-frame buffer and requests headphone cue 4 ms after selection. Each renderer runs first once at each browser position. The display probe ranks intervals by their overlap with the selection-to-commit phase.

## Render checks

The focused Swift tests kept frame positions across tile changes and checked loop edges at different zoom levels. The exact pixel check failed six of 28 comparisons. The failures covered the normal-height loop and the loops clipped at either side, at both display scales. The same six cases failed when the test excluded image row padding.

A separate offscreen probe rendered the same overlay functions. Whole-pixel loop edges matched there. A fractional edge changed colour in the boundary pixels. The discrepancy between the two Mac rendering checks remains open. The private timing comparison uses the archived shape despite the failed render check. It records timing evidence for the trial.

## Private timing comparison

Each cell gives the Canvas result followed by the shape result. The display measurements use the largest overlap within the selection-to-commit phase. The headphone buffer times start at the cue deadline.

| Browser and order | First load display gap | Longest repeat display gap | First headphone buffer |
| --- | ---: | ---: | ---: |
| Partly open, Canvas first | 37.23 → 40.71 ms | 46.36 → 46.22 ms | 33.97 → 40.03 ms |
| Partly open, shape first | 39.27 → 26.18 ms | 44.23 → 45.89 ms | 41.43 → 28.65 ms |
| Closed, shape first | 26.23 → 37.42 ms | 29.52 → 29.61 ms | 22.35 → 26.99 ms |
| Closed, Canvas first | 32.73 → 35.57 ms | 28.81 → 27.97 ms | 34.51 → 25.64 ms |

All 32 loads reopened the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer matched 7,948,288 stereo frames with zero read misses, missing frames or I/O errors. All 32 early headphone buffers exceeded 16.67 ms. The timing checks covered all 96 display phase windows.

Set aside the shape. The first selection-to-commit display gap grew in three of four pairs. The render differences also remain open. The reported freeze and physical A10X response remain open.

`TestBuilds/r1450` holds the two trial patches, render check failures, offscreen probes, executable digests and private replay results. The iOS SDK parsed the candidate source.

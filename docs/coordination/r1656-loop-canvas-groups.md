# R1656 · Group the existing scrolling loop Canvas

[R1652](r1652-peer-waveform-paint.md) traced a 10.49 ms source handoff wait to the playing deck's loop Canvas. [R1653](r1653-retained-loop-pixels.md) found that an independent bitmap changed pixels during motion. This comparison keeps the existing Canvas and groups it before applying the scrolling offset.

## Pixel checks

Both SwiftUI groups preserve the draw operations, fill, inner border and clip. A Mac ImageRenderer probe checked 1,080 cases for each group. It included fractional offsets, four heights, two scales, transparent and coloured backgrounds, and clipped loop edges. Every case matched the original.

Sixty offscreen AppKit captures per group also matched. The captures include fractional offsets and a visible loop. A separate hosted loop used the same 180 offset updates with each group and with the original. All three modes reused the Canvas throughout that simple motion.

## Private mix replay

The app source uses `7382f422` and a temporary grouping modifier. One Mac Release executable runs the original Canvas, a compositing group and a non-linear drawing group. The original runs before and after the grouped modes.

Each process walks 448 catalogue steps on the 103,277-row fixture. The mounted slider loads the 64-minute R1235 mix 12 times from the expanded playlist while the same four-second loop plays. The Music reply holds for 100 ms. The probe records slow layer displays, source handoff and the early Cue on the 512-frame clock. Seven focused tests passed.

| Paint mode | Recorded peer draws | Draws over 4 ms | Longest draw | Longest repeat worker-to-main wait |
| --- | ---: | ---: | ---: | ---: |
| Original, first | 57 | 51 | 8.41 ms | 8.94 ms |
| Compositing group | 72 | 66 | 8.39 ms | 2.00 ms |
| Drawing group | 104 | 66 | 12.79 ms | 4.78 ms |
| Original, last | 104 | 93 | 6.26 ms | 4.78 ms |

Both grouped counts fell within the range of the original runs. The drawing group had the longest single draw. The compositing group's first Cue buffer took 43.56 ms. The original runs took 30.98 and 34.57 ms.

Keep the original Canvas. All 48 loads missed the 16.67 ms Cue limit and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 7,098,368 stereo frames with zero stream faults. All 1,159 checked headphone buffers matched after the fade.

## Hold the fill still when the loop covers the viewport

The visible fill and horizontal borders stay in the same place while both vertical loop edges lie beyond the viewport. A second probe kept the same Canvas paint at a fixed horizontal position during this part of the loop. It allowed four points at each viewport edge for the inner border and antialiasing.

The fixed overlay matched all 1,376 image comparisons across display scales, viewport sizes, fractional positions and tile seams. It also matched all 72 offscreen AppKit captures. The check covers the interior of the loop. The existing moving Canvas still supplies the visible start and end edges.

These pixel comparisons qualify the fixed interior for a mounted timing check. They record no Load timings for that approach.

`TestBuilds/r1656` holds the probes, exact test patch, binary digests and settings-bound results. The reported freeze, physical A10X response and eight-hour set remain open.

# R1657 · Check a fixed loop interior during Load

[R1656](r1656-loop-canvas-groups.md) found that a fixed Canvas matched the moving fill while both vertical loop borders stayed offscreen. This candidate fixes only that part of the overlay. It uses the existing moving tile when either loop edge reaches the viewport margin.

The margin is four points on each side of the viewport. It covers the three-point inner border and its antialiasing. The fixed Canvas uses the same fill and border operations. The real loop stays the source of the visible edges and playback bounds.

The nine focused Mac Release tests passed. They cover the margin, geometry, Cue timing and 30 pixel comparisons of the app overlay. The iOS SDK parsed both application files.

## Private mix comparison

One Mac Release executable switches between the moving and fixed interior. The layer probe uses the same display calls in both modes. The large catalogue has 103,277 Songs rows, and both modes select the same occurrence in the same 208-entry playlist.

Each process walks 448 catalogue steps and makes one first Load and 11 repeats. It opens the authorised 64-minute R1235 mix while the peer plays its four-second loop. Music holds its reply for 100 ms. Cue uses the 512-frame clock and its 16.67 ms limit. The pre-roll frame estimates the peer loop position before release.

## Slow draws and waveform handoff

| Browser and order | Peer draws over 4 ms, moving → fixed | Worst repeat source handoff, moving → fixed | Worst repeat full waveform, moving → fixed |
| --- | ---: | ---: | ---: |
| Expanded, moving first | 31 → 5 | 8.45 → 1.30 ms | 124.07 → 116.75 ms |
| Expanded, fixed first | 69 → 22 | 3.73 → 0.47 ms | 118.11 → 114.39 ms |
| Partly open, moving first | 66 → 49 | 3.80 → 3.51 ms | 118.03 → 116.33 ms |
| Partly open, fixed first | 60 → 11 | 3.63 → 0.42 ms | 117.10 → 114.21 ms |

The control recorded 78 slow draws during the estimated loop interior. The candidate recorded zero. This estimate uses the pre-roll frame and the draw time. It excludes the region near either interior boundary.

The worst repeat waveform arrived 1.70–7.33 ms sooner. In the fixed-first partly open pair, the first waveform took 14.38 ms longer. A moving-edge draw occupied 12.80 ms of that load's 12.89 ms source handoff wait.

## Cue and display

Each cell gives fixed minus moving in milliseconds. The first result and the slowest repeat appear in that order.

| Browser and order | First changed Cue buffer | Longest display interval | Transport commit |
| --- | ---: | ---: | ---: |
| Expanded, moving first | −14.94 / +2.82 | −14.72 / +1.76 | −7.61 / −7.98 |
| Expanded, fixed first | −1.97 / +1.58 | −8.07 / −4.15 | +0.30 / −5.81 |
| Partly open, moving first | +0.15 / 0.00 | −4.68 / −1.15 | −4.52 / −8.48 |
| Partly open, fixed first | +2.79 / −3.95 | −3.39 / +0.08 | +15.28 / +0.69 |

Archive this candidate. The slowest repeat Cue took longer in both expanded runs. The slowest peer draws had zero measured overlap with the early Cue wait in those runs. The extra Cue delay still needs attribution.

An additional pixel probe kept the Canvas at its original tile width during the fixed interior. It matched all 1,376 image comparisons. This gives a way to hold the fill still with the same width on both sides of the transition. The Load results above use the viewport-width candidate.

All 96 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 14,283,776 stereo frames with zero stream faults. All 2,236 checked headphone buffers matched after the fade. One expanded control Cue met 16.67 ms. The other 95 missed it.

`TestBuilds/r1657` holds the build record, binary digest and paired results. Both modes use `ecc000c8` plus the same experiment patch. The moving control uses the tile width and offset. The reported freeze, physical A10X response and eight-hour set remain open.

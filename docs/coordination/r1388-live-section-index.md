# R1388 Index the live section readouts

The waveform header and cue readouts repeatedly searched the full section list during playback. The header also tested every section against the visible waveform. A long recorded mix can have more than a hundred sections.

The deck now checks section order once when it prepares the bar-aligned arrangement. The header, deck tint and cue readout share that result. For ordered sections, the lookup can skip the sections before the playhead and pass only the visible range to the header. Arrangements with overlapping or unordered sections use the original search. A header with no sections still skips the moving playhead read.

## Private recording check

The Release Mac check used the saved arrangement for the private R1235 mix. It has 168 sections and 119 landmarks. The check sampled 4,939 playhead positions, including exact section boundaries and nearby frames. All 19,756 cue timelines and 19,756 header viewports matched. The waveform comparison included the clipped rectangles and colours.

The same Release executable compared the full scan and the indexed readouts in 16 alternating pairs. The median CPU time for a cue lookup, header colour lookup and visible header geometry fell from 12.98 to 1.80 µs per update. The highest batch average fell from 13.16 to 1.81 µs. The one-time order check took 12.67 µs. These measurements cover the readouts on the Mac.

## Focused checks

All 17 core cases passed, including gaps, exact section ends, overlaps and cue priority within one frame. Eight deck and waveform cases passed. They cover the peer waveform, the pending Music replacement, readout updates, raster headroom, the matching overview, waveform margins and the moving raster. The iOS SDK parsed all five changed source files.

The six text-recognition cases stopped at the Apple Vision runtime error on both builds. The clipped-pixel check recorded the same five differences on both builds at the same 1× positions as the [R1383 control](r1383-waveform-contour-buffer.md).

## Private mix handoff

The private R1235 Mac replay compares the Release build from `79129e05` with the indexed readouts. Each process walks 448 catalogue steps before it selects the 64-minute mix once and then repeats the load three times. The browser starts closed or partly open. Both builds run first in each browser position. The four-second peer loop plays throughout.

The replay schedules a headphone cue 5 ms after the deck request or 18 ms after transport commit. It keeps the 16.67 ms response limit and 512-frame software buffers.

The table shows the control followed by the indexed readouts. Cue times run from the scheduled cue to the end of the first changed headphone buffer. Each time is the worst across both run orders.

| Browser and cue schedule | First cue | Worst repeat cue | Late cues |
| --- | ---: | ---: | ---: |
| Closed, 5 ms after deck request | 24.15 → 24.93 ms | 22.44 → 24.52 ms | 6/8 → 4/8 |
| Partly open, 5 ms after deck request | 25.12 → 22.64 ms | 13.96 → 19.18 ms | 2/8 → 4/8 |
| Closed, 18 ms after commit | 22.02 → 25.02 ms | 11.57 → 10.89 ms | 1/8 → 1/8 |
| Partly open, 18 ms after commit | 22.60 → 16.13 ms | 11.65 → 12.66 ms | 2/8 → 0/8 |

The two extra late cues during the partly open deck request occurred in the same run. Across all partly open deck-request repeats, the worst cue-to-command wait rose from 9.30 to 9.51 ms. All 32 cues due after the deck request still fell before the transport request. The slowest first deck-to-transport interval in that group rose from 27.60 to 28.59 ms with the browser closed and from 21.18 to 21.47 ms with it partly open.

All 64 loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,322,624 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Decision

Keep the index for the lower CPU cost and matching cue and header output. Both first post-commit cues met the limit with the browser partly open. The deck-to-transport wait still exceeds one frame on the first load. The reported 13-second freeze, A10X response and eight-hour set remain open.

`TestBuilds/r1388` holds the source patches, benchmark, executable digests and replay logs. It includes the incomplete run from before the early exit for an empty header and the build that stopped when the sandbox blocked debug symbols. The repository check reported the same ten historical links.

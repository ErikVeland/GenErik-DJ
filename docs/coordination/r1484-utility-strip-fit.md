# R1484 · Measure the utility strip during browser dismissal

[R1483](r1483-performance-dock-resize-isolation.md) found that most resize time remained when the performance rail was absent. One surviving SwiftUI sizing stack passed through the peer deck's utility strip. This trial changes only the strip's layout selection.

The trial uses the width of the deck overlay and the enabled Cue and Headphone controls to choose a layout. It uses the fixed-width row directly when the controls fit. Narrower decks use the same horizontal scroll row. The rail, browser and waveform handoff use the same code in both builds.

## Layout checks

The row needs 450 points with no optional buttons, 504 with either button and 558 with both. Four focused Release tests passed, including the fit boundary and browser dismissal with held transport. The changed sources passed an iOS SDK parse.

The offscreen Mac probe mounted the production deck with eight points of outer insets. It found one horizontal scroll view one point below each fit boundary and zero at each boundary. At 360 points with both buttons enabled, the scroll travelled 206 points and exposed the end of the row. A mounted click toggled the headphone cue there and in the 700-point direct row.

## Private mix replay

The baseline uses app and test source `b4e370f9`. The trial applies the utility strip patch to `14d6ff7b`, which has the same app and test source before the patch. The playlist, fixture, controls and timing limits match [R1482](r1482-deck-resize-phases.md).

Each run walks 448 catalogue steps and uses the mounted load slider in the same 208-entry playlist. The browser starts at 346 points. A mounted headphone button is due 4 ms after selection while the peer plays a four-second loop. Each run covers one first load and three repeats with 512-frame blocks. Two pairs use a 100 ms Music reply hold. Two pairs use an immediate reply. The order reverses for the second pair in each case.

Times are in milliseconds. Resize measures the step from expanded to partly open before selection. Each run reports the first load and the slowest repeat.

| Run | Worst resize | Cue signal, first and repeat | Display gap, first and repeat | Full waveform, first and repeat |
| --- | ---: | ---: | ---: | ---: |
| Held A, baseline | 47.25 | 56.19 / 53.98 | 51.53 / 51.95 | 120.28 / 112.92 |
| Held A, trial | 33.72 | 51.27 / 53.40 | 47.36 / 51.08 | 129.53 / 123.24 |
| Held B, trial | 36.81 | 46.69 / 49.41 | 48.91 / 47.74 | 117.95 / 117.55 |
| Held B, baseline | 41.34 | 47.42 / 51.19 | 48.39 / 50.98 | 117.27 / 120.26 |
| Immediate A, trial | 30.66 | 46.46 / 51.89 | 45.78 / 51.54 | 82.40 / 62.81 |
| Immediate A, baseline | 45.25 | 29.03 / 43.29 | 29.53 / 43.32 | 78.59 / 65.80 |
| Immediate B, baseline | 48.68 | 52.16 / 46.65 | 58.07 / 46.44 | 97.00 / 66.67 |
| Immediate B, trial | 38.01 | 46.23 / 46.55 | 42.35 / 46.48 | 87.17 / 66.26 |

The worst resize fell by 4.52 to 14.59 ms in all four pairs. The first resize fell by 4.57 to 6.37 ms in those pairs. Timing after selection varied by run. The first immediate cue arrived 17.43 ms later in pair A and 5.93 ms sooner in pair B. The first full waveform varied from 9.24 ms later in held pair A to 9.83 ms sooner in immediate pair B.

All 32 loads recovered the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,501,760 stereo frames with zero streaming faults. All 32 early cues exceeded the existing 16.67 ms limit.

## Time Profiler

One additional held-reply pair sampled the main thread over the same four loads per build. Scroll stacks fell from 288 of 1,248 running samples to 63 of 1,217 during the resize. Between selection and the first host layout, the scroll count fell from 87 to 15 while the total rose from 817 to 1,130. The remaining time needs further attribution. All eight profiled loads kept the peer exact across 2,118,144 stereo frames.

## Decision

Keep the direct layout for the repeatable resize saving. The next timing target is the main-thread interval between selection and the first host layout. The reported freeze, the cue deadline and physical A10X acceptance remain open. The device hold remains in effect.

Local evidence is in `TestBuilds/r1484`. It includes the source patch, binary digests, focused checks, offscreen probe and replay logs. The repository check has the same ten historical archive links as the baseline.

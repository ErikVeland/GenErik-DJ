# R1533 · Compare surface waits by detail waveform renderer

[R1532](r1532-opening-scheduler-trace.md) identified a wait for render surfaces during Core Animation commit. This comparison tests whether the wait also occurs with the stationary detail waveform.

## Replay setup

Both renderer modes use the same Mac Release executable. It uses application source from `53e4b27c` and one replay change. Catalogue cadence measurements now require the audio and display clocks. Both renderer modes provide those clocks.

Each offline run walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts at 346 points. The mounted Load slider selects the private R1235 mix once and repeats the load three times. The playing deck keeps its four-second loop. The replay schedules a headphone cue with a 4 ms delay just before it releases the slider. The audio block remains 512 frames and the cue limit remains 16.67 ms.

The scrolling mode uses the shared tablet raster implementation. It checks for one prepared raster before selection and two after handoff. The stationary mode uses the Mac detail waveform and checks for zero prepared rasters. Both modes use AppKit presentation and a software display clock at a target of 120 Hz.

Instruments records Time Profiler, Thread Activity and Points of Interest together. Each source-reply condition compares both renderers in both orders. The hold is 100 ms. The immediate reply has no artificial hold.

## Mounted replay results

Each timing cell shows the first load and the slowest repeat. The display interval overlaps the selection-to-commit window. The cue time starts at its deadline. Full waveform time starts at selection.

| Reply and run order | Renderer | Changed headphone signal | Display interval | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held, stationary first | Stationary | 42.85 / 49.20 ms | 42.36 / 48.12 ms | 123.28 / 121.03 ms |
| Held, stationary first | Scrolling | 51.10 / 43.28 ms | 45.57 / 41.68 ms | 117.88 / 114.58 ms |
| Held, scrolling first | Scrolling | 34.22 / 48.58 ms | 36.51 / 48.53 ms | 121.29 / 115.13 ms |
| Held, scrolling first | Stationary | 46.60 / 53.26 ms | 40.41 / 53.05 ms | 124.89 / 118.45 ms |
| Immediate, scrolling first | Scrolling | 43.24 / 52.25 ms | 43.95 / 40.85 ms | 84.67 / 59.37 ms |
| Immediate, scrolling first | Stationary | 29.06 / 52.33 ms | 27.14 / 47.10 ms | 62.03 / 59.47 ms |
| Immediate, stationary first | Stationary | 26.15 / 49.01 ms | 25.94 / 47.09 ms | 63.76 / 66.88 ms |
| Immediate, stationary first | Scrolling | 29.42 / 42.52 ms | 20.10 / 38.37 ms | 61.19 / 49.61 ms |

The scrolling renderer shortened the worst repeat display interval by 4.53 to 8.72 ms in all four pairs. Its first immediate cue arrived later in both orders. All 32 cues exceeded the deadline. All 32 loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched 8,459,776 stereo frames with zero stream faults.

## Opening handoff

The times below run from worker resume to main-thread receipt. Each range covers eight loads.

| Music reply | Stationary | Scrolling |
| --- | ---: | ---: |
| Held | 0.019–0.031 ms | 0.019–3.657 ms |
| Immediate | 18.278–44.309 ms | 16.991–40.014 ms |

With immediate replies, both modes waited for the main thread. Receipt to opening return took at most 0.012 ms.

The scheduler analysis trims 0.20 ms from both ends of each reconstructed handoff window. It uses the held-source signpost for held replies and the cue signpost for immediate replies. The stack check matches a blocked interval of at least 0.50 ms to a context switch. It counts only the overlap with that window.

In all 16 immediate handoff windows, the main thread ran for 93.47–99.82% of the measured time. Every window had samples in SwiftUI graph updates, host layout and Core Animation commit. The stack check found zero matching render-surface waits in those windows.

With held replies, RenderBox accounted for 3.22 ms of one scrolling repeat handoff and 0.90 ms of one scrolling first handoff. The three repeats in the second scrolling run had no matched surface waits between pending mount and full waveform. The other five held scrolling loads had 14.87–35.41 ms of matched waits in that interval.

One stationary first load spent 4.95 ms waiting for render surfaces between pending mount and full waveform. Its first matched wait started 10.73 ms after main receipt. The stack appeared with zero prepared detail rasters. The trace identifies Core Animation commit and leaves the owning view open.

## Decision

Keep the scrolling renderer. Investigate the layout and graph work between selection and main receipt for immediate replies. Use the held replay to measure render-surface waits separately. Both paths still miss the early cue deadline. The reported freeze, physical A10X response and eight-hour set remain open.

Four focused Mac Release tests passed. The initial stationary run stopped at the scrolling-only cadence check. A build retry completed after the sandbox denied Xcode symbol generation. The repository check reports the same ten historical archive links as R1532. `TestBuilds/r1533` retains the failed attempt, test executable, settings, traces and scheduler summaries.

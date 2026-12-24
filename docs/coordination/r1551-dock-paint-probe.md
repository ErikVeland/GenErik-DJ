# R1551 · Isolate dock gradients during browser dismissal

The partly open browser produced more Core Animation work after layout than the expanded browser. [Browser profile](r1539-held-dismissal-layout-profile.md)

An earlier trial changed the button edge and kept the face gradient. [Dock edge trial](r1432-dock-edge-rendering.md)

This probe replaces both gradients on the eight ungrouped dock buttons with solid colours.

Both paint modes use the same Mac Release executable, built from `20878b64` with the trial patch. They retain the rounded shapes, button frames, labels, loading rings and hit targets. The Mac flag applies only to this probe.

## Mounted replay

The native browser walks 448 catalogue steps before the replay opens the same 208-entry playlist. The browser starts partly open at 346 points. The mounted Load gesture selects the private 64-minute R1235 mix once and repeats the load three times. The other deck plays a four-second loop.

Both paint modes run first once per reply condition. Music either replies immediately or holds its reply for 100 ms. The mounted headphone cue is due 4 ms after the Load gesture. The replay uses 512-frame audio blocks and the 16.67 ms cue limit. It records the first changed samples and the audible threshold separately.

Each cell shows the first load and the slowest repeat. Times are solid minus gradient in milliseconds.

| Reply and order | Selection to first layout | Layout return to cue handler | Buffer with first changed samples | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, gradient first | +1.42 / +4.97 | −2.18 / −1.66 | −7.74 / −1.26 | −10.64 / +7.25 |
| Held, solid first | −0.16 / −1.03 | −1.69 / −1.39 | −0.18 / −2.16 | −14.07 / −8.16 |
| Immediate, gradient first | +3.02 / −0.56 | −1.24 / −0.57 | −4.40 / −0.39 | +0.36 / −2.37 |
| Immediate, solid first | +0.68 / +1.24 | −1.57 / −2.78 | −10.70 / −1.60 | −4.00 / +6.76 |

The first cue handler ran 1.24–2.18 ms sooner after layout in all four comparisons. The slowest repeat shortened 0.57–2.78 ms. The first changed buffer also arrived sooner on the first load and slowest repeat in all four comparisons. The cue threshold took 3.79 ms longer on the slowest immediate repeat with the gradient first.

The 32 timed loads kept 8,519,680 peer stereo frames sample-exact. Every early cue exceeded 16.67 ms. The mounted replay renders the direct Music stream offline. The Music fallback has a separate check. [R1549](r1549-streamed-fallback-worker.md)

## Layer inventory and render checks

The layer inventory runs separately from the timing checks. It counts existing model layers marked for redraw on the first layout pass after the pending deck appears.

| Visible dock layers marked for redraw | Gradient, each of four loads | Solid, each of four loads |
| --- | ---: | ---: |
| Paint layers | 8 | 0 |
| Drawing layers | 7 | 7 |

All three paired dock captures kept their 192 × 880 pixel dimensions. The differences lay within the button areas. The idle and loading dock checks passed in both modes. The Reduce Motion and browser ownership checks passed. The iOS SDK parsed the changed Swift file.

All eight inventory loads matched another 2,138,112 peer stereo frames. They restored the full waveform and cues with zero stream faults.

## Time Profiler

The profiler captures held Music replies in both paint orders. The first layout return-to-handler interval falls from 4.35 to 3.51 ms in the first order. It falls from 5.84 to 2.65 ms in the reverse order. The slowest repeat shortens by 0.42 ms in one pair and grows by 0.57 ms in the other.

The table counts running main-thread samples across eight profiled loads per mode. A sample can match more than one stack group. The sample windows omit 0.5 ms at each edge.

| Phase and stack group | Gradient | Solid |
| --- | ---: | ---: |
| Selection to first layout, SwiftUI graph updates | 1,989 / 2,124 | 2,038 / 2,165 |
| Layout return to cue handler, Core Animation commit | 377 / 377 | 259 / 259 |
| Layout return to cue handler, gradient shading | 52 / 377 | 0 / 259 |
| Layout return to cue handler, display-list replay | 149 / 377 | 44 / 259 |
| Layout return to cue handler, font drawing | 44 / 377 | 48 / 259 |

The solid mode removes the sampled shading stacks in both run orders. The unprofiled first loads still take 27.98–31.89 ms from selection to the start of layout. SwiftUI graph updates account for about 94% of the profiled samples in that earlier window in both modes.

One solid-paint repeat reaches the audible threshold at 143.27 ms. The buffer with its first changed cue samples completes at 47.05 ms. The longest software render interval under profiling is 17.27 ms. The profiled runs report zero stream faults.

All 56 loads restore 388,443 waveform bins, 168 sections and eight cues. The playing deck matches 14,919,680 stereo frames. Every early cue misses the 16.67 ms limit.

## Decision

Archive the solid-paint diagnostic at `ec4972d7`. Dock gradients account for a measured part of the delay after layout. A production paint change needs to retain the gradient appearance and pass the repeat waveform checks. The earlier graph update, reported freeze, physical A10X acceptance and eight-hour set remain open.

`TestBuilds/r1551` contains the tested patch, binary digest, dock captures, layer inventory, logs and raw profiles. The repository check found the same ten historical broken links.

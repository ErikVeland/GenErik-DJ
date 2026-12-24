# R1587 · Trace the first workspace update after browser close

The [R1581 profiles](r1581-cue-before-source.md) locate the early cue wait between browser close and the headphone handler. This check separates SwiftUI updates, host window layout and layer drawing within that interval. It uses the saved profiles from the authorised 64-minute R1235 mix with the four-second peer loop.

## Before the first host layout

The three saved profiles cover four loads from the partly open browser and eight from the expanded browser. The main-thread sample counts omit 0.5 ms at each phase boundary. Stack categories can overlap.

| Stack in the interval from close return to first layout | Partly open | Expanded |
| --- | ---: | ---: |
| SwiftUI graph update | 774 / 805 | 934 / 951 |
| Dynamic view update | 173 / 805 | 177 / 951 |
| Layout engine | 106 / 805 | 169 / 951 |
| Animation | 15 / 805 | 17 / 951 |
| Observation mutation applying a dirty graph value | 55 / 805 | 47 / 951 |
| Identifiable workspace, browser or deck view | 86 / 805 | 78 / 951 |

The most frequent caller of graph invalidation was `ObservationGraphMutation.apply()`. Sampling does not identify the property that caused the mutation. The archived stacks show little animation work before the first layout. They leave most of the SwiftUI work without a named app view.

## After the first host layout returns

All 781 samples in this interval were inside Core Animation commit. The commit also includes the display cycle's host window layout. The first hosting view layout return marks the end of that call only.

| Stack before the cue handler | Partly open | Expanded |
| --- | ---: | ---: |
| Host window layout inside commit | 126 / 307 | 336 / 474 |
| SwiftUI graph update inside commit | 81 / 307 | 236 / 474 |
| Layer drawing inside commit | 144 / 307 | 78 / 474 |
| Gradient shading | 41 / 307 | 0 / 474 |

The partly open path used more samples per load for layer drawing. Both paths continued layout and graph work after the first hosting view layout returned. Reducing gradient cost can shorten part of a later phase. The earlier graph update still needs its own fix. [Dock paint probe](r1551-dock-paint-probe.md)

## Which views update on current main

A temporary Mac build on `11132ea2` logged view evaluations from Load release to the mounted cue handler. The same binary ran four loads at each height with a 100 ms Music reply hold. The logging adds work to the measured interval. Use the traces for evaluation counts and the saved profiles for phase timing.

| Before the first host layout, per load | Partly open | Expanded |
| --- | ---: | ---: |
| Playing deck wrapper, view, content and waveform | 4 | 0 |
| Incoming deck wrapper, view, content and waveform | 4 | 3 |
| Retained browser pane evaluations | 4 | 4 |
| Retained browser panes with a pending waveform observation change | 3 | 3 |

Both deck slots ended at 335 points. The partly open path resized them. The expanded path kept the slots at that height. The playing deck kept its track and playback generation in all eight loads.

SwiftUI reported the pending waveform's `Optional<Track>` observation in the search bar, deck badges and song detail pane on every load. The wrapper that mounts the browser recorded zero evaluations. The trace identifies these pane updates and their shared dependency. It leaves open which read attaches the dependency to each pane.

The next focused check is to locate those reads and remove the browser's dependency on waveform data where the pane only needs its current metadata. Check pane updates and the first cue independently. Keep the existing layout and waveform handoff as the control.

## Verification

Two focused Mac Release tests passed. The first build stopped during debug symbol generation. The retry finished with the same source patch. All eight mounted loads reopened 388,443 waveform bins, 168 sections and eight cues. The peer stayed sample-exact across 2,134,016 stereo frames with zero stream faults.

The temporary diagnostic code stays in `TestBuilds/r1587` with the exact patch, profile inputs, binary digests and replay results. This update changes the investigation record. The early cue limit, reported freeze, physical A10X response and eight-hour set remain open.

# R1479 · Profile browser dismissal and waveform handoff

The partly open Songs browser took longer to service the first headphone cue and the slowest repeat cue than the expanded playlist. The plain CPU profiler reproduced that result. Both browsers showed the complete saved waveform while Music held its reply.

## Replay

The Release test executable from `abaa1abb` matches the `Replica` source at `1aa69641`. Each offline run uses the private R1235 recording, 448 catalogue steps and the mounted load slider. It loads the mix once, then repeats the load three times. The peer plays a four-second loop. Music holds each reply for 100 ms. The headphone cue falls due 4 ms after selection. The buffer stays at 512 frames and the cue deadline at 16.67 ms.

Instruments used the SwiftUI template and Points of Interest. It attached once for each browser and launched the expanded replay once. The template captured CPU samples and replay signposts. The view updates, layout updates and causes exports had no rows in those runs. The individual invalidation causes remain unresolved. Time Profiler and Points of Interest then captured both browser states in the opposite order.

## Timing

Times are milliseconds. Each pair gives the first load and the slowest repeat. The first callback measures main-queue service after selection. The display gap overlaps selection through transport commit. The loaded drawing column gives the first full waveform on the loaded deck.

| Capture | First callback | Display gap | Headphone buffer | Loaded drawing |
| --- | ---: | ---: | ---: | ---: |
| Expanded playlist, attach | 54.71 / 47.26 | 36.33 / 40.23 | 42.39 / 42.54 | 158.59 / 142.42 |
| Partly open Songs, attach | 65.23 / 59.32 | 52.08 / 58.76 | 48.48 / 58.70 | 145.88 / 139.59 |
| Expanded playlist, launch | 46.59 / 43.58 | 31.70 / 36.98 | 37.47 / 44.85 | 153.13 / 142.91 |
| Partly open Songs, Time Profiler | 53.47 / 48.24 | 43.49 / 45.29 | 47.83 / 43.68 | 124.14 / 119.07 |
| Expanded playlist, Time Profiler | 30.37 / 37.07 | 28.00 / 31.38 | 30.01 / 35.46 | 134.11 / 131.34 |

The pending view had all 388,443 saved bins 18.84 to 89.07 ms before the source returned. All 20 loads kept peer audio exact across 5,433,856 stereo frames with zero streaming faults. Every early cue missed its deadline.

## Main-thread work

The replay signposts align selection, pending mount, cue handling and source return with the sampled stacks. The table counts running main-thread samples across all four loads of each Time Profiler run. Each phase excludes 0.5 ms at both ends. A stack can contain both SwiftUI graph work and a Core Animation commit.

| Phase and stack family | Expanded playlist | Partly open Songs |
| --- | ---: | ---: |
| Selection to pending mount, SwiftUI graph flush | 502 / 527 | 793 / 833 |
| Pending mount to cue handler, Core Animation commit | 278 / 314 | 398 / 498 |
| Source return to full loaded drawing, SwiftUI graph flush | 536 / 640 | 384 / 420 |

The partly open case took 11.17 to 18.21 ms between pending mount and the cue handler. The expanded case took 5.14 to 13.65 ms. Waveform rendering appeared in 7 expanded and 10 partly open stacks during that interval. The results point to dismissal and display work before cue handling. The loaded handoff triggered a separate graph update.

The SwiftUI template added key-path name lookups to the profiled process. In the expanded attach run, a SwiftUI trace event requested a lookup in 482 of 1,006 samples before pending mount. The same lookup appeared in 299 of 969 samples from source return to the loaded drawing. Both Time Profiler runs recorded zero samples with that lookup stack.

Browser height and catalogue surface both differ between the two workloads. Use the same catalogue surface at both heights to isolate the layout cost in the next comparison. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1479` holds the binary reference, scripts, traces, exports and replay logs.

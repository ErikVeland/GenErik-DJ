# R1529 · Measure the mounted headphone cue through waveform handoff

[R1528](r1528-shared-section-alignment.md) found late cues when the headphone button was due 4 ms after selection. This check also schedules cues later in the same mounted replay. The 100 ms Music reply hold separates pending layout from the loaded waveform handoff.

## Fixed offsets from selection

The R1526 Release executable matches the app and test source on `main` at `6fc83c86`. Each process walks 448 catalogue steps and opens the same 208-entry playlist. The Load slider selects the private 64-minute R1235 mix once and repeats the load three times. The browser starts at 346 points. The other deck plays a four-second loop. The Mac renderer uses 512-frame blocks and the 16.67 ms cue limit.

The table gives the scheduled offset, the first load and worst repeat, and the count of late cues. The cue clock starts when the cue falls due. Signal time ends with the first block that contains a changed headphone sample. The scheduler arms before the Load release. The recorded due time is therefore about 1 ms earlier relative to selection.

| Music reply | Scheduled offset | First signal and worst repeat | Late first signals | Late audible thresholds |
| --- | ---: | ---: | ---: | ---: |
| Held | 4 ms | 41.80 / 47.31 ms | 4/4 | 4/4 |
| Immediate | 4 ms | 48.88 / 47.27 ms | 4/4 | 4/4 |
| Held | 24 ms | 18.19 / 23.97 ms | 4/4 | 4/4 |
| Immediate | 24 ms | 27.55 / 27.07 ms | 3/4 | 3/4 |
| Held | 48 ms | 6.27 / 9.89 ms | 0/4 | 1/4 |
| Immediate | 48 ms | 23.52 / 17.03 ms | 2/4 | 3/4 |
| Held | 72 ms | 6.38 / 13.01 ms | 0/4 | 0/4 |

The 24 ms held cues missed before Music replied. At 48 ms, the held reply let the main thread start the cue handler within 3.29 ms. With an immediate reply, all four 48 ms cues fell due after the transport request.

On the first immediate-reply load at 48 ms, the asset worker finished at 47.48 ms from selection. The main thread received it at 63.45 ms and ran the cue handler at 63.49 ms. The waveform mounted at 57.43 ms. The full drawing mounted at 73.05 ms. This locates a second cue delay during the loaded handoff.

The 28 passing loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched 7,429,120 stereo frames with zero streaming faults. An additional immediate-reply run at 72 ms crossed transport commit on two loads. The fixed-offset replay requires its cue before commit, so that run failed. Its peer audio still matched 1,067,520 stereo frames.

## Cues tied to load request and transport commit

The replay now accepts a mounted headphone button when it schedules a cue from a recorded stage. The first pair schedules the cue 4 ms after the deck load request. The second pair schedules it 4 ms after transport commit. The replay checks the recorded anchor, the main-thread button handler and the native command. The pre-commit and post-commit modes keep their respective stage checks.

| Music reply and anchor | First signal and worst repeat | Late first signals | Late audible thresholds |
| --- | ---: | ---: | ---: |
| Held, load request | 26.12 / 25.39 ms | 3/4 | 3/4 |
| Immediate, load request | 17.14 / 27.50 ms | 2/4 | 2/4 |
| Held, transport commit | 17.51 / 16.83 ms | 2/4 | 3/4 |
| Immediate, transport commit | 14.50 / 22.21 ms | 1/4 | 1/4 |

Five of eight signals arrived late after the deck requested the load. Three of eight arrived late after transport commit. Both post-commit runs had one audible threshold that took more than 60 ms. In those repeats the output and independent reference reached the threshold at the same frame, 964,616. Their first changed blocks arrived at 9.44 and 22.21 ms.

All six focused Mac Release tests passed. All 16 stage-anchored loads restored the saved preparation. The playing deck matched 4,253,696 stereo frames with zero streaming faults.

## Main-thread profile at the 48 ms cue offset

Time Profiler captured one more four-load run per Music reply mode on the original executable. The trace aligns the cue and transport stages on the main thread. The table counts running samples. It excludes 0.5 ms at each boundary. Categories can overlap.

| Phase and sampled stack | Held reply | Immediate reply |
| --- | ---: | ---: |
| Cue deadline to handler, Core Animation commit | 24/24 | 108/108 |
| Asset worker finished to main receipt, SwiftUI graph update | 222/390 | 269/457 |
| Asset worker finished to main receipt, Core Animation commit | 191/390 | 201/457 |
| Source worker ready to main receipt, Core Animation commit | 0/0 | 91/141 |

The asset result waited up to 15.38 ms with held replies. It waited up to 21.28 ms with immediate replies. The held asset waits occurred after the 48 ms cue. The running samples put graph updates and layer commits inside both asset return intervals. The profile alone cannot assign every millisecond to those stacks.

One first signal per reply mode missed the cue limit in the profiled runs. All eight loads restored the saved preparation. They matched another 2,121,728 peer stereo frames with zero streaming faults.

Keep the mounted stage anchors. Compare changes to loaded waveform publication against both the selection cue and the load-request cue. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1529` holds the executable digests, source patch, offline settings, failed run, replay logs and profiles.

# R1255 · Profile the first transport handoff

The mounted ring reduced repeat gaps in the Mac replay. The longest first load still had a 25.68 ms gap after the opening returned. See the [mounted ring comparison](r1254-loading-ring-layer.md).

The Mac replay used the private mix and the four-second peer loop. It compared immediate and 100 ms source replies with scheduled layout. Each recording made one first load and three repeats. Both browser states ran in both orders.

Temporary markers timed the yield for queued controls, the waveform setup and the header update. The header update clears the pending selection. The playback task still owns the handoff from the pending waveform. The markers line up with the queue timer and the captured main-thread stacks.

## First request to transport

On first loads, the synchronous update from load request to header change took 0.45 to 0.64 ms. Queuing the waveform work took 0.02 to 0.03 ms within that interval. The wait from the header update to the transport request took longer on every first load.

| Source reply | First wait | Repeat wait | First stacks with graph or layer work |
| --- | ---: | ---: | ---: |
| Immediate | 16.46 to 17.88 ms | 7.20 to 10.02 ms | 64 of 65 |
| Held | 16.65 to 19.05 ms | 8.81 to 11.59 ms | 63 of 66 |

During the first waits, 85 stacks contained a SwiftUI graph flush. Core Animation commits appeared in 42 stacks. These counts can overlap. The analysis excludes 0.5 ms at each endpoint. Of the named app view bodies, the hotcue row appeared most often, in four stacks.

The first-load yield for queued controls took 5.89 to 6.82 ms with immediate replies. It took 3.14 to 4.25 ms with held replies. Graph or layer work appeared in all 31 samples within those windows. Keep the cue handoff while checking the work after the header update. See the [cue handoff comparison](r1200-cue-handoff.md).

## Longest first-load gaps

The largest gap was 26.53 ms with the browser closed and a held reply. It began at 112.28 ms. The audio returned at 114.69 ms and the header changed at 119.69 ms. The transport request arrived at 138.74 ms. Graph or layer work appeared in 22 of 23 sampled stacks in the gap.

Six of eight first loads had their largest gap after transport committed. Those six gaps had graph or layer work in 93 of 96 sampled stacks. These later gaps form a separate timing window from the wait for the transport request.

Three focused Mac tests and 32 profiled loads passed. Every load kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The Mac profile used simulated input and an offscreen window. The 13-second freeze and physical A10X acceptance remain open.

The timing markers stayed in the trial patch. `TestBuilds/r1255` holds the patch, binary digests, traces and `summary.txt`.

# R1324 Skip waveform indexes after the last caller leaves

A waveform view requests a full index when it needs more than the opening bins. SwiftUI can cancel that request as the pending waveform becomes the loaded deck, or when the DJ selects another recording. The old queue still built the complete index after its caller left. It could also put the abandoned index in the cache.

The trial checks for a caller before it builds an index. It uses the same demand check as the cover-art worker. Several views can share one build. If the last caller leaves before the worker starts, it skips the build. A view that asks for the same recording again can start a fresh request. The worker can finish an index it has already started.

The trial keeps the existing index ranges, the 16 MiB cache limit and the opening preview while the full index prepares.

## Verification

Six focused Mac Release tests passed. They checked the cache trim, waveform continuity, raster pixels and cover art. The two cancellation cases also passed with all 388,443 bins from the verified R1235 waveform. Each abandoned request skipped a 6,991,992-byte index build. Each renewed request built the index once and matched 999 exact range queries.

The private replay opened the retained 64-minute R1235 mix with a four-second loop playing on the other deck. Every timed process walked 448 catalogue steps, then made one first load and three repeats. A simulated cue fell due 18 ms after transport committed. The immediate and held sources each ran in both orders. The held source waited 100 ms.

An initial trial also changed the scheduling of the task that submits each index build. One held first-load queue gap fell from 27.60 to 24.14 ms. One immediate gap rose from 21.93 to 27.34 ms. The final comparison uses the original task scheduling and changes only admission to the worker.

| Worst first-load measure | Immediate control | Immediate trial | Held control | Held trial |
| --- | ---: | ---: | ---: | ---: |
| Selection to first main callback | 25.05 ms | 27.73 ms | 26.37 ms | 24.15 ms |
| Main queue interval | 25.01 ms | 27.67 ms | 27.60 ms | 27.83 ms |
| Cue deadline to SwiftUI observation | 19.81 ms | 21.04 ms | 19.02 ms | 19.26 ms |
| First cue responses over 16.67 ms | 2/2 | 2/2 | 1/2 | 2/2 |

All 32 loads kept the peer loop, verified opening, 388,443 visible bins, 168 sections and eight cues. The offline replay recorded zero read misses, missing frames and I/O errors. All 24 repeat cues met 16.67 ms. The trial also matched 1,270,784 stereo frames across two deliberate 13.23-second main actor pauses.

## Decision

Reject this trial. It avoided abandoned allocations but added a missed first cue in the held-source comparison. The timed replay did not count how often a loaded waveform asked again for an index that its pending view cancelled. That count can distinguish the load handoff from genuine abandonment across recordings.

`TestBuilds/r1324` holds both trial patches, verified inputs, binary digests and matched timings.

The iPad hold remains active. The original screen freeze and the physical eight-hour set remain open.

# R1569 · Verify direct Music streaming in the mounted replay

The mounted Music replay runs with software audio output. The Music provider gives the app a local recording. `NativePlaybackOpening.asset` gives each deck a stream from that decoder. The `offline` flag selects software output. The direct Music stream and [the verified fallback stream](r1549-streamed-fallback-worker.md) use separate load paths.

The replay now requires a streamed asset for the playing deck, the independent peer reference and every incoming load. Earlier notes described this replay as a cache playback test. The source and saved PCM pool counters show that it already streamed both decks.

## Matched runs

All runs used one Mac Release executable with application source from `e6d024f5` and the new replay checks. Each process walked 448 catalogue steps and opened the 208-entry playlist. It started with the browser partly open at 346 points. The mounted Load slider loaded the authorised R1235 mix once and repeated the load three times. The peer played its four-second loop.

The 256- and 512-frame software buffers ran in both orders for immediate replies and 100 ms holds. The cue deadline fell 4 ms after Load release. The response limit stayed at 16.67 ms. The Mac file cache could stay warm between processes.

The test times the main-thread handler, native acceptance and first changed headphone buffer. Earlier reports measured buffer cadence and same-build variation. [R1359](r1359-repeat-cue-buffer-phase.md) · [R1536](r1536-replay-repeatability.md)

## Cue and display timing

Times are in milliseconds. The first and repeat columns give the slowest values across both run orders. Cue time starts at the deadline.

| Music reply | Frames | Cue handler, first / repeat | Changed buffer, first / repeat | Longest native acceptance to changed buffer |
| --- | ---: | ---: | ---: | ---: |
| Held | 256 | 32.11 / 42.29 | 39.60 / 49.28 | 4.44 |
| Held | 512 | 35.95 / 36.35 | 43.05 / 44.15 | 9.98 |
| Immediate | 256 | 40.83 / 38.78 | 46.43 / 47.04 | 5.07 |
| Immediate | 512 | 33.07 / 45.39 | 43.93 / 50.72 | 9.15 |

The synchronous browser close took 0.039 to 0.158 ms. After it returned, the first host layout took 12.18 to 26.87 ms to start. The cue handler started 6.05 to 12.95 ms after that layout returned. Across the 32 loads, the cue handler started 22.21 to 45.39 ms after the deadline. All 16 held loads changed the headphone signal at least 51.39 ms before Music resolved the source.

The shorter buffer reduced the longest wait after native acceptance. Every cue exceeded the limit before the handler could submit it. The longest display interval from selection through transport commit was 52.51 ms. Keep the investigation on the main-thread work between dismissal and cue entry. The earlier [layout profile](r1539-held-dismissal-layout-profile.md) found SwiftUI graph work before layout and Core Animation commits after it.

## Verification

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,575,744 stereo frames with zero stream faults. Three focused Mac Release tests passed for browser ownership, keyboard release and equal capture duration at both buffer sizes.

`TestBuilds/r1569` retains the executable digest, source patch, settings, logs and timing summary. The first replay launch stopped when the outer sandbox rejected the network-denied profile. The retry applied that profile and completed all eight processes. Physical A10X touch response, the reported freeze and the eight-hour set remain open.

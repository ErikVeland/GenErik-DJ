# R1286 · Allocate the native playback buffer during deck publication

The transport trace showed a wait between the deck load request and the start of the audio buffer worker. The trial started that worker during deck publication when a local Music opening was ready, the peer was playing and no load was in progress. The serial transport task still reserved, prepared and submitted the load. The worker allocated the existing buffer without reading further audio.

## Private Mac comparison

The R1235 assets supplied the retained 64-minute mix and four-second peer loop. Each process made one first load and seven repeats. The test alternated executable order and used both browser states. The source replied immediately in half the runs and after a 100 ms delay in the other half. The Mac ran an offscreen app window, simulated cue input and offline audio.

| Worst time | Current path | Trial |
| --- | ---: | ---: |
| Held source, first selection to transport commit | 144.14 ms | 136.89 ms |
| Held source, repeat selection to transport commit | 139.12 ms | 137.05 ms |
| Immediate source, first selection to transport commit | 49.01 ms | 46.08 ms |
| Immediate source, repeat selection to transport commit | 44.45 ms | 35.65 ms |
| Held source, first main queue gap through saved writes | 22.01 ms | 26.16 ms |
| Held source, repeat main queue gap through saved writes | 19.02 ms | 19.96 ms |
| Immediate source, first main queue gap through saved writes | 21.73 ms | 22.64 ms |
| Immediate source, repeat main queue gap through saved writes | 17.16 ms | 17.82 ms |

All 64 trial allocations finished before the transport request. On held first loads, the worst time from request to asset readiness fell from 7.84 to 0.05 ms. The first queue gap through saved writes grew in all four held pairs. The longest first gap began after transport commit in three of four held trial runs and one of four held control runs. One held trial cue took 17.28 ms and exceeded the 16.67 ms limit. All control cues and all immediate trial cues met the limit.

All 128 loads kept the peer loop, full saved waveform, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. The peak sampled PCM reservation was 64 MiB in every run. All runs released the stream buffers.

Nine focused checks passed. The temporary-source cleanup check observed a second preparation and a temporary file still present. The isolated control and trial runs reproduced the same failure.

The app keeps the R1285 load path because the trial increased the longest queue gaps. The original screen freeze, physical touch response and the eight-hour A10X set remain open. `TestBuilds/r1286` holds the trial patch, both binaries, fixture digests, timings and cleanup test results.

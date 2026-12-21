# R1243 · Test a file URL hint during cue save

The [first-load profile](r1242-first-gap-profile.md) caught a file metadata lookup on the main thread while the deck saved section cues. The trial told Foundation that `performance.json` is a file when it built the destination URL. The background writer used the same path in both versions.

Two Mac File Activity captures each ran four loads with the browser closed. The other deck played a four-second loop. The counts include only `getattrlist` calls for `performance.json` with the cue saver on the stack.

| Thread | Original | Revised |
| --- | ---: | ---: |
| Main | 4 | 0 |
| Worker | 4 | 4 |

Three focused tests passed. The cue write test read back the latest cue after 500 queued updates. The other tests preserved manual cues and the existing grid. They also recovered saved cues while the library file queue was busy.

## Retained mix comparison

Eight matched pairs ran without Instruments. Each process made one first load and three repeats. Both versions ran first twice with the browser closed and twice with it expanded.

| Measure | Original | Trial |
| --- | ---: | ---: |
| Worst first gap after commit | 21.81 ms | 22.90 ms |
| Worst repeat gap through writes | 17.56 ms | 17.92 ms |
| Repeats with a gap over 16.67 ms | 1 of 24 | 4 of 24 |
| Slowest scheduled cue response | 17.11 ms | 15.28 ms |

The first gap grew in six of eight pairs, including all four with the browser closed. The paired median increase was 1.79 ms. The app keeps the existing cue saver. The comparison identifies the lookup but leaves the cause of the timing change open.

All 64 unprofiled loads and eight file activity loads kept the 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The A10X gap and physical touch checks remain open.

See `TestBuilds/r1243` for the source patch, binary digests, focused tests, captures, `file-counts.txt` and `comparison.txt`.

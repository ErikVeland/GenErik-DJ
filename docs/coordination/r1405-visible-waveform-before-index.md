# R1405 Draw the visible waveform before the full index is ready

When the complete waveform bins reach the deck, the renderer can still be waiting for its full index. [R1325](r1325-waveform-index-handoff.md) removed the fallback when the matching index is already cached. During a cache miss, the first 128 bins can draw the start of the track. A detail view farther into the recording can stay blank even when its bins are in memory.

The detail renderer now takes the bins in view, including a neighbouring bin at each edge for interpolation. It keeps their original frame positions and examines at most 512 bins. A view that needs more bins keeps its existing preview while the complete index builds. The pending dark area still marks audio for which the deck has no waveform bins.

## Offline waveform checks

The pixel check renders six positions in the private R1235 mix at three zoom levels. It supplies the same 388,443 bins and 168 saved sections to each rendering path. The full index supplies the reference pixels. The opening fallback matches five of 18 images. The view-specific fallback matches all 18 and reads at most 378 bins in this check.

All 12 focused cases passed. They include fractional frames at the bin edges, a growing waveform, a replacement recording, the pending opening and the saved waveform read. The changed sources passed the iOS SDK syntax check.

## Private mix playback

Each Mac process walks 448 catalogue steps, then loads the 64-minute mix once and repeats the load three times. The other deck plays its four-second loop. Music replies without a test delay. The peer headphone cue falls due 5 ms after the deck load request. The replay uses 512-frame software buffers and the existing 16.67 ms cue limit.

The first comparison recorded one more late buffer with the fix in each browser position. The recheck recorded five late buffers across eight baseline loads and three across eight fixed loads. The combined sample had 11 late buffers on each build.

| Browser and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, baseline | 74.90 ms | 63.57 ms | 24.83 ms | 13.70 ms | 3/12 |
| Partly open, fix | 80.04 ms | 63.71 ms | 27.18 ms | 18.61 ms | 4/12 |
| Closed, baseline | 71.94 ms | 51.64 ms | 31.03 ms | 23.10 ms | 8/12 |
| Closed, fix | 74.02 ms | 52.19 ms | 32.99 ms | 23.37 ms | 7/12 |

All 48 loads kept the exact audio opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 11,493,376 stereo frames with zero read misses, missing frames or I/O errors. Each cue took effect in the first render callback after native acceptance.

Keep the bounded fallback for waveform continuity. The slowest first full waveform with the browser partly open took 5.14 ms longer in this comparison. The cue deadline, reported freeze and physical A10X response remain open. `TestBuilds/r1405` holds the fixture checks, source patches, executables, pixel comparison and all playback runs.

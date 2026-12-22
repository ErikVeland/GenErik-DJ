# R1385 Draw ready colour bands without waiting for the peak index

The detailed iPad waveform can draw from colour bands that the app has already prepared. Its raster task still waited for a peak index before it drew those bands. The Canvas also requested an index for the same banded drawing.

The raster uses the ready bands directly. The Canvas requests a peak index when it draws the ordinary waveform. The overview still uses peaks across the whole track. A detail view with no matching bands uses the same peak fallback.

## Private recording check

The Mac check uses the verified local recording from [R1369](r1369-colour-waveform-source.md). It decodes 9,695,232 frames and prepares 151,488 colour bins. The saved waveform has 21,985 peak bins.

The check holds the peak worker for 100 ms. It compares four viewports at 1× and 2×, for both colour and peak rendering. The worker hold tests the dependency. Display latency still needs an A10X test.

| Colour preparation with peak worker held | Eager control | Revised |
| --- | ---: | ---: |
| Wait for raster source | 105.55 ms | 0.09 ms |
| Cached peak index bytes | 395,784 | 0 |

All 16 raster outputs matched byte for byte. The revised fallback still built the 395,784-byte index when it needed peaks.

The focused control confirmed both eager requests. Nine focused Mac tests passed across ten cases. They cover the colour source, the overview, peak fallback, crop boundaries, raster motion, source replacements and the cache trim. The iOS SDK parsed all three changed application files.

## 64-minute mix replay

The Release replay compares `fb898247` with the revised source. It walks 448 catalogue steps before the first load and three repeats. The browser starts closed or partly open. The peer deck plays the four-second loop.

The replay checks the peak fallback while the peer plays. It schedules a headphone cue 4 ms after selection or 5 ms after the deck load request. Both schedules use 512-frame buffers and the existing 16.67 ms limit.

The first comparison covers 32 loads. Each cell lists the control followed by the revised load. Times run from the cue deadline to the end of the first changed software headphone buffer.

| Browser and cue schedule | First cue | Worst repeat cue | Late cues |
| --- | ---: | ---: | ---: |
| Closed, 4 ms after selection | 30.19 → 30.76 ms | 26.34 → 33.83 ms | 4/4 → 4/4 |
| Partly open, 4 ms after selection | 43.94 → 45.19 ms | 52.40 → 43.49 ms | 4/4 → 4/4 |
| Closed, 5 ms after deck request | 27.20 → 33.24 ms | 21.62 → 16.22 ms | 4/4 → 1/4 |
| Partly open, 5 ms after deck request | 18.77 → 19.36 ms | 16.67 → 16.82 ms | 1/4 → 2/4 |

The recheck reverses the run order for the cue due after the deck request.

| Browser | First cue | Worst repeat cue | Late cues |
| --- | ---: | ---: | ---: |
| Closed | 24.54 → 31.36 ms | 21.82 → 17.55 ms | 4/4 → 2/4 |
| Partly open | 23.61 → 20.70 ms | 16.07 → 18.13 ms | 1/4 → 2/4 |

The first headphone buffer took longer in both closed deck-request pairs. The first native command took longer in one pair and less time in the other. Both partly open deck-request pairs added one late repeat.

All 48 loads kept the exact source opening, 388,443 visible waveform bins, 168 sections and eight cues. The peer loop matched 11,500,032 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

Keep the direct colour path for the verified dependency removal. Cue timing still varies on the peak fallback. The reported freeze and physical A10X response remain open.

`TestBuilds/r1385` holds the source patches, executable digests, raster hashes and timing logs. It also holds the first focused compile failure.

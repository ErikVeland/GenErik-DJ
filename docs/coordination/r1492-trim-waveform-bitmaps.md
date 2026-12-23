# R1492 · Mount waveform bitmaps with transparent rows removed

[R1490](r1490-peer-raster-resize.md) found a repeat cue gain with smaller waveform bitmaps but changed vertical resolution. [R1491](r1491-single-section-raster.md#transparent-row-probe) measured how much of the exact-size bitmap was transparent. This trial keeps the same sample positions and point-to-pixel scale. It allocates the bitmap without the transparent rows above and below the silhouette, leaving a two-row margin for filtering.

Each prepared strip carries its vertical inset. Its layer keeps the same centre and horizontal crop. The cache uses the actual bitmap row count for the existing 8 MiB previous-height limit. A waveform with a shaded undecoded interval still uses the full height.

## Pixel and bitmap checks

The offline probe compared the actual trial worker with the archived renderer across 1,056 strips. The inputs include the verified private mix and a synthetic three-band signal. The archived rows outside the shorter bitmap were transparent in every comparison. At the 259-point closed height, the real mix used a median of 380 rows in place of 518. The largest channel change was two levels in 8-bit output.

A separate mounted Mac fixture held a playing deck at the same playhead and used a grid and two colour sections. It captured six browser states in portrait and landscape and read the pixel data from each visible raster layer. The layer kept the same vertical centre in every capture. At most two pixels per full-view capture changed by one channel level. At most four pixels changed in a raster capture, also by one level after premultiplication.

The short fixture used 81 to 84 per cent fewer bitmap bytes across the ten measured views. Several strips contain mostly empty time outside the source. At the closed landscape height, five mounted bitmaps used 1,639,680 bytes in the trial and 10,111,360 bytes in the control. These are image bytes in this fixture. They do not measure process memory or iPad texture allocations.

Nine focused Mac Release tests passed for raster geometry, the cache byte limit, browser ownership and waveform handoff. The first run failed a comparison between the layer width and the layout width. The standalone fixture confirmed an exact match. The recheck compared the exact `CGSize` of the layer, including its reduced height. The iOS SDK parsed the changed source.

## Mounted replay

The control matches build 429. Each process walks 448 catalogue steps and loads the private 64-minute mix from the mounted slider in the same 208-entry playlist. It makes one first load and three repeats. The browser starts at 346 points and closes on selection. The peer deck plays its four-second loop.

The headphone cue falls due 4 ms after selection. Both versions use 512-frame audio blocks and the 16.67 ms cue limit. Two pairs hold the Music reply for 100 ms and two use an immediate reply. Each reply mode runs in both orders.

Times are milliseconds. Each cell gives the first load and the slowest repeat. The display gap covers selection through transport commit. Full waveform time starts at selection.

| Run | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held A, control | 30.23 / 42.71 | 25.82 / 48.36 | 117.59 / 114.37 |
| Held A, trial | 48.07 / 48.08 | 41.79 / 43.76 | 118.69 / 114.21 |
| Held B, trial | 41.37 / 48.08 | 44.20 / 48.24 | 120.20 / 117.31 |
| Held B, control | 39.57 / 46.73 | 39.12 / 48.92 | 129.36 / 115.57 |
| Immediate A, trial | 41.29 / 44.83 | 40.33 / 47.46 | 84.41 / 62.27 |
| Immediate A, control | 52.08 / 56.35 | 46.88 / 53.28 | 81.89 / 65.74 |
| Immediate B, control | 50.07 / 51.35 | 48.86 / 47.41 | 90.92 / 59.94 |
| Immediate B, trial | 54.55 / 50.91 | 45.95 / 47.73 | 87.73 / 59.69 |

With the Music reply held, the slowest repeat cue took 1.35 to 5.37 ms longer. With an immediate reply, it arrived 0.44 to 11.52 ms earlier. The first cue in the held A comparison took 17.84 ms longer. All 32 loads reopened the exact mix with 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,466,944 stereo frames with zero streaming faults. All 32 early cues exceeded 16.67 ms.

## Fixed layer bounds

An offscreen probe displayed the shorter bitmaps in full-height layers. It extended the vertical sampling rectangle outside the bitmap so Core Animation sampled the transparent edge rows. All ten raster captures matched the shorter-layer captures pixel for pixel. This probe checks placement and filtering in the Mac capture path. The timing table covers the shorter layers only.

## Decision

Keep the build 429 renderer. The fixed layer bounds probe gives a way to test smaller bitmap allocations with the original layer geometry. The reported freeze, cue deadline and physical A10X acceptance remain open.

`TestBuilds/r1492` contains the trial patch, first geometry failure, exact size recheck, captures, binary digests, pixel reports and raw mounted replay logs.

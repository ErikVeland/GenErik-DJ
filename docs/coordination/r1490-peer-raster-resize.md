# R1490 · Isolate bitmap preparation when the playing deck resizes

[R1487](r1487-isolate-deck-resize.md) measured the combined cost of changing both deck heights. [R1489](r1489-retained-waveform-surface.md) kept the playing deck's native surface through the transition. Its slowest repeat cues took longer. This comparison isolates the bitmap work that a change in height triggers.

## Mac replay

One Release executable runs all three conditions. The normal renderer prepares strips at the current view height. The other conditions use fixed 48-point or 203-point bitmaps on the playing Deck B. The layers still resize with the deck. The fixed conditions keep normal track, tile and width changes. They skip the raster preparation and preview transition that a height change alone can trigger. Deck A and the controls use their normal layout and rendering paths.

The diagnostic scales the fixed images to the available height. It can change the apparent detail of the waveform. [R1442](r1442-raster-height-transition.md) previously scaled the old strips while still preparing the new height. This comparison holds the bitmap height throughout the replay to isolate the preparation work.

Each offline process walks 448 catalogue steps and selects the 64-minute R1235 mix with the mounted slider in the same 208-entry playlist. It starts from the partly open browser and runs one first load and three repeats. Deck B plays a four-second loop. The cue falls due 4 ms after selection. The software audio block is 512 frames and the cue limit is 16.67 ms.

All three conditions run in forward and reverse order for both a 100 ms Music reply and an immediate reply. The mounted view reports the bitmap and layer heights before the browser opens, before the first selection and after the last load. This confirms that the diagnostic changes what gets rendered while the layout still changes.

## Compact and tall bitmaps

In every run, Deck B's waveform layer moved from 259 points with the browser closed to 86 points before selection. It returned to 259 points on dismissal. At 2× display scale, the normal bitmap changed from 518 to 172 pixels and back to 518. The fixed bitmaps stayed at 96 and 406 pixels. Deck A finished with its normal 203-point layer and 406-pixel bitmap.

Times are milliseconds. Each cell gives the first load and the slowest repeat. Cue time starts when the cue falls due. The display gap covers selection through transport commit.

| Music reply and order | Bitmap | Time to first host layout | Headphone cue | Display gap |
| --- | --- | ---: | ---: | ---: |
| Held A | Normal | 26.25 / 29.99 | 42.87 / 49.04 | 43.52 / 44.08 |
| Held A | 48 points | 27.18 / 25.98 | 38.42 / 45.79 | 42.84 / 45.94 |
| Held A | 203 points | 18.57 / 25.19 | 30.12 / 43.15 | 31.92 / 42.21 |
| Held B | Normal | 30.11 / 29.89 | 44.81 / 48.40 | 44.30 / 51.34 |
| Held B | 48 points | 24.26 / 26.51 | 40.47 / 44.34 | 36.78 / 44.39 |
| Held B | 203 points | 26.32 / 26.68 | 46.54 / 47.45 | 41.77 / 43.16 |
| Immediate A | Normal | 24.91 / 30.34 | 35.28 / 56.18 | 39.45 / 54.79 |
| Immediate A | 48 points | 28.13 / 27.51 | 44.64 / 46.09 | 40.09 / 49.71 |
| Immediate A | 203 points | 26.72 / 30.43 | 44.09 / 47.13 | 41.28 / 49.80 |
| Immediate B | Normal | 29.07 / 28.73 | 45.62 / 54.50 | 48.41 / 48.34 |
| Immediate B | 48 points | 25.74 / 32.46 | 42.82 / 46.94 | 38.82 / 54.24 |
| Immediate B | 203 points | 21.43 / 33.41 | 35.29 / 48.93 | 34.61 / 56.33 |

Both fixed heights shortened the slowest repeat headphone cue in all four matched comparisons. The reduction ranged from 0.95 to 10.09 ms. The slowest repeat native cue arrived sooner in three of four comparisons at each fixed height. In the reverse immediate comparison, both fixed heights served that native cue later while the headphone signal changed sooner.

The first headphone cue took longer in three of eight fixed-height comparisons. The slowest repeat display gap grew in three of eight. All 48 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 12,716,544 stereo frames with zero streaming faults. All 48 cues exceeded 16.67 ms.

## Recheck at the exact closed height

Two additional immediate-reply pairs use the same executable and run in opposite orders. The fixed bitmap stays at 259 points, which matches Deck B's normal closed height. It uses 518 pixels at both browser stops. The layer height and Deck A's bitmap still match the normal replay.

| Order | Bitmap | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Immediate C | Normal | 41.70 / 45.64 | 37.33 / 44.91 | 70.65 / 62.38 |
| Immediate C | 259 points | 43.75 / 47.93 | 35.42 / 49.45 | 75.01 / 58.51 |
| Immediate D | 259 points | 44.08 / 53.53 | 43.58 / 49.43 | 76.01 / 59.31 |
| Immediate D | Normal | 45.07 / 50.75 | 36.95 / 43.92 | 81.23 / 58.49 |

The full-size fixed bitmap delayed the slowest repeat headphone cue by 2.29 to 2.78 ms. The slowest repeat display gap grew by 4.54 to 5.51 ms. All 16 loads restored the mix and its preparation. The peer matched another 4,231,680 stereo frames with zero streaming faults. Every cue exceeded 16.67 ms.

## Decision

Keep the build 429 renderer. Separate bitmap drawing and layer costs from preparation in future timing checks. The reported freeze, cue deadline and physical A10X acceptance remain open.

Six focused Mac Release tests passed for browser ownership, waveform handoff and raster reuse. The iOS SDK parsed the diagnostic source. `TestBuilds/r1490` contains the patch, executable digest, settings, bitmap checks and raw logs for all 64 loads.

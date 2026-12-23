# R1493 · Keep the original layer bounds with shorter waveforms

[R1492](r1492-trim-waveform-bitmaps.md) reduced the bitmap rows but gave each mounted strip a shorter layer. Both held Music comparisons delayed the slowest repeat cue. Its offscreen check showed that full-height layers can display the same shorter bitmaps.

This trial keeps the same bitmap preparation, cache and horizontal position as R1492. It extends the vertical sampling rectangle over the transparent edge rows so a full-height layer displays the image at its original scale. The strip still follows the deck when the deck resizes. Moving between bitmaps with different vertical margins no longer changes the layer frame.

## Mounted pixels

The Mac fixture captured six browser states in portrait and landscape. All ten raster captures matched the shorter-layer images pixel for pixel. The fixed-bounds version kept the original layer height at every measured browser stop. Its five closed landscape bitmaps used 1,639,680 bytes, compared with 10,111,360 bytes for the full-height bitmaps in this short fixture. This is bitmap storage in the fixture.

## Mounted replay

The Mac compares three Release executables. The control uses the build 429 renderer. The R1492 executable uses shorter bitmaps and shorter layers. The trial uses those shorter bitmaps with full-height layers.

Each offline process walks 448 catalogue steps and selects the private 64-minute mix with the mounted slider from the same 208-entry playlist. It makes one first load and three repeats. The browser starts partly open at 346 points and closes on selection. The peer plays a four-second loop.

The headphone cue falls due 4 ms after selection. The software audio block is 512 frames and the cue limit is 16.67 ms. The three versions run in forward and reverse order with a 100 ms Music reply and with an immediate reply.

Times are milliseconds. Each cell gives the first load and the slowest repeat. The display gap covers selection through transport commit.

| Reply and order | Renderer | Headphone cue | Display gap |
| --- | --- | ---: | ---: |
| Held A | Control | 43.82 / 42.01 | 43.81 / 45.09 |
| Held A | Shorter layers | 37.95 / 49.14 | 35.56 / 44.68 |
| Held A | Fixed bounds | 35.55 / 49.34 | 38.49 / 42.96 |
| Held B | Control | 46.72 / 46.49 | 42.31 / 48.75 |
| Held B | Shorter layers | 26.33 / 53.70 | 30.34 / 48.00 |
| Held B | Fixed bounds | 42.91 / 55.77 | 45.72 / 48.20 |
| Immediate A | Control | 42.81 / 45.91 | 43.39 / 47.94 |
| Immediate A | Shorter layers | 30.53 / 56.71 | 31.91 / 52.39 |
| Immediate A | Fixed bounds | 47.90 / 52.80 | 50.20 / 49.97 |
| Immediate B | Control | 43.22 / 51.70 | 40.27 / 44.46 |
| Immediate B | Shorter layers | 40.71 / 52.46 | 45.43 / 51.58 |
| Immediate B | Fixed bounds | 40.55 / 53.91 | 40.45 / 48.83 |

Both shorter-bitmap versions delayed the slowest repeat headphone cue in all four comparisons with the control. Fixed bounds added 2.21 to 9.28 ms. The first fixed-bounds cue arrived sooner in three comparisons and took 5.09 ms longer in one.

On the slowest fixed-bounds repeats, the native cue handler started 35.85 to 41.96 ms after the cue fell due. In the two A comparisons, native acceptance occurred sooner with fixed bounds, but the first changed headphone block arrived later. The interval between native acceptance and the first signal grew by 7.97 to 9.16 ms in those comparisons.

All 48 loads reopened the exact mix and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 12,713,472 stereo frames with zero streaming faults. Every early cue exceeded 16.67 ms.

## Decision

Keep the build 429 renderer. The reported freeze, cue deadline and physical A10X acceptance remain open.

Nine focused Mac Release tests passed. The iOS SDK parsed the trial source. `TestBuilds/r1493` contains the patch, executable digests, captures and replay logs.

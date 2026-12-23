# R1476 · Compare waveform index reuse during browser resize

The playing deck can restore exact-height bitmaps when the browser closes. If it still needs a strip, the renderer asks for the source waveform index. A shared-cache eviction can make that request rebuild the full index during the resize.

The trial keeps one exact index up to 8 MiB for the playing detail. The raster worker and the temporary Canvas can both use that index. A different source or waveform coverage requires a matching index. The trial releases its copy at stop, on band data arrival and on an iOS memory warning. If the cache already has every strip, the renderer skips source preparation.

Keep the current renderer. Index reuse removed the rebuild in the forced-eviction probe. The slowest repeat headphone cue took longer in every mounted comparison.

## Forced eviction on the private mix

The offline Mac probe verified the saved R1235 recording and read all 388,443 waveform bins. It cleared the shared cache before each preparation and alternated the order of both paths. All 36 strips matched byte for byte across 12 positions and two heights. The control rebuilt the index 12 times. The retained path rebuilt it zero times.

Index preparation took 0.628 to 1.438 ms with a rebuild and 0.001 to 0.005 ms with reuse. The retained index uses 6,991,980 bytes, including bins that share storage with the track. The probe also verified that the retained opening gives way to the complete index when the bin count changes.

In the mounted tablet workspace, the mix played on Deck B with its loop enabled. The partly open browser reduced the strips to 172 pixels. After shared index eviction, closing the browser restored four original 518-pixel bitmaps without rebuilding the index. Deck B kept its generation, playhead and loop.

Seven focused Mac tests passed across ten cases. They cover exact bitmap reuse, source replacement, the bitmap memory limit and the browser handoff. The iOS SDK parsed all three changed application files.

## Mounted browser comparison

The control uses application source `55dd5e4e`. Each process walked 448 catalogue steps and loaded the mix four times from the mounted Load slider. The other deck played a four-second loop. The cue fell due 4 ms after selection. The buffer stayed at 512 frames and the deadline stayed at 16.67 ms.

Each cell shows the control followed by the trial in milliseconds. Display gaps overlap the interval from selection to transport commit.

| Browser and run order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open Songs, control first | 42.32 → 40.91 | 40.12 → 46.96 | 87.24 → 95.00 | 40.72 → 47.91 | 43.78 → 54.52 |
| Partly open Songs, trial first | 38.83 → 37.11 | 40.66 → 45.27 | 92.12 → 91.45 | 41.16 → 40.89 | 44.44 → 47.33 |
| Expanded native playlist, control first | 35.64 → 46.31 | 48.12 → 45.54 | 89.71 → 87.79 | 43.76 → 43.14 | 49.16 → 51.41 |
| Expanded native playlist, trial first | 38.94 → 44.21 | 47.78 → 49.80 | 86.23 → 86.49 | 41.03 → 48.15 | 47.13 → 51.84 |

The worst repeat headphone buffer took 2.25 to 10.74 ms longer across the four pairs. The worst repeat display gap grew in both partly open pairs. All 32 cues missed the 16.67 ms deadline. All 32 loads restored the verified mix and its preparation. The peer matched 8,434,688 stereo frames with zero streaming faults.

On each slowest trial repeat, the cue worker waited 33.46 to 39.85 ms for the main-thread handler. Native acceptance followed that handler in 3.66 to 4.37 ms. A separate four-load replay kept the outgoing playhead in place through detail and overview contacts. The peer matched another 1,052,672 stereo frames.

The Mac results support exact index reuse under forced eviction. The mounted timing comparison leaves the reported freeze, cue deadline and physical A10X response open. `TestBuilds/r1476` holds the source patches, executable digests and replay logs. It also holds the initial build failure, which a missing `await` in the test caused.

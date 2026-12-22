# R1396 Compare horizontal section header inputs

The partly open browser leaves less height for the decks. Selecting a track closes it and gives that space back. The section header received the full waveform rectangle during the resize, although its drawing uses only the horizontal position and width.

The trial passes the header those two horizontal values. The header still gets its own height from the Canvas. It retains the same section timing, horizontal offset for Freeze controls and width after the effects drawer opens.

## Checks

The focused render puts a section boundary at the waveform centre. It checks both section colours at the same horizontal positions before and after a height-only resize. The normal, FX and Freeze cases passed. All 16 focused cases passed. The iOS SDK parsed both changed files.

The older colour capture stopped during the baseline on this Mac. Its text recognition returned an error and later cases ran out of disk space. The logs retain those failures. The focused render checks the section colours directly.

## Private mix replay

Each Mac process walks 448 catalogue steps, loads the private R1235 mix once and repeats the load three times. The other deck plays its four-second loop. The browser starts closed or partly open. Each build runs first once in each comparison.

The cue falls due 4 ms after selection or 5 ms after the deck request. The replay retains 512-frame software buffers and the 16.67 ms cue limit.

Each time is the worst across both run orders. The baseline comes first.

| Browser and cue schedule | First callback | First full waveform | First headphone cue | Repeat headphone cue | Late cues |
| --- | ---: | ---: | ---: | ---: | ---: |
| Closed, 4 ms after selection | 28.91 → 27.08 ms | 76.86 → 69.53 ms | 36.30 → 27.02 ms | 33.05 → 29.87 ms | 7/8 → 8/8 |
| Partly open, 4 ms after selection | 40.34 → 41.62 ms | 77.45 → 79.00 ms | 45.30 → 41.75 ms | 47.41 → 47.44 ms | 8/8 → 8/8 |
| Closed, 5 ms after deck request | 26.18 → 28.81 ms | 71.80 → 70.06 ms | 31.20 → 29.02 ms | 20.41 → 21.25 ms | 4/8 → 7/8 |
| Partly open, 5 ms after deck request | 35.51 → 40.51 ms | 69.44 → 81.23 ms | 24.63 → 23.45 ms | 17.41 → 19.60 ms | 2/8 → 5/8 |

The selection-cue first headphone buffer arrived sooner in each pair. In all four deck-request pairs, the trial recorded more late cues. Across those 16 loads per build, seven cues became late and one met the limit after missing it on the baseline. Five of the seven reached the native queue sooner. Their extra wait occurred after native submission.

All 64 loads kept the exact source, 388,443 waveform bins, 168 sections and eight cues. The playing loop matched 15,306,240 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Decision

Keep the existing header. The trial preserved the section positions and added late headphone cues during the deck handoff. All 13 existing focused cases passed on the restored code. The reported freeze and physical A10X response remain open.

`TestBuilds/r1396` holds the patch, pixel check, executable and fixture digests, and replay logs. The recovery log records the 704 MiB of regenerable debug compiler cache cleared during testing.

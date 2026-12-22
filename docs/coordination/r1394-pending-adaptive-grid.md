# R1394 Test the adaptive grid during the waveform handoff

A Music load can show a saved waveform before transport accepts the deck. The pending drawing used the fixed beat grid, including for tracks with an accepted adaptive map. The full drawing used the adaptive grid when it arrived. This changed visible beat and bar positions during the handoff.

Both candidates draw the saved track’s accepted adaptive map when available. Fixed mode and an invalid adaptive map use the fixed grid. The pending playhead stays at the file start.

## Checks

The Mac render check puts beat one at 0.40 seconds on the adaptive map and 0.50 seconds on the fixed grid. It checks the pending waveform pixels at both positions, then selects fixed mode and checks the same positions again.

The baseline drew the 0.50-second bar in both modes. Its two adaptive pixel checks failed. Both fixed-mode checks passed.

Both candidates passed all four pixel checks and all 15 focused cases. The other cases cover the opening waveform, replacement recording, hotcue height, scrolling alignment and file-start position. The iOS SDK parsed both candidates.

## Private mix replay

Each Release Mac process walks 448 catalogue steps. It loads the private R1235 mix once, then repeats the load three times. The other deck plays its four-second loop. Both versions run first once in each browser position.

The cue falls due 4 ms after selection or 5 ms after the deck request. Both runs use 512-frame software buffers and the 16.67 ms response limit. The private mix has a fixed grid. This replay checks fixed-grid handoff timing and peer audio. The render check covers the adaptive branch.

### Read the timing while the pending view updates

The first candidate reads the timing as the deck builds the pending waveform. With the browser partly open and the cue due after the deck request, both run orders delayed the first full waveform. Those delays were 13.00 ms and 9.34 ms. Late cues rose from zero to four of eight in that condition. The peer loop matched 15,303,680 stereo frames across all 64 loads.

### Read the timing when the waveform draws its beats

The second candidate gets the saved adaptive map when the waveform draws its beat lines. The deck builds the pending view with its existing inputs. The waveform still uses a supplied map where the caller provides one.

The table gives the baseline and the second candidate. Each time is the worst across both run orders.

| Browser and cue schedule | First main-queue callback | First full waveform | First headphone cue | Worst repeat headphone cue | Late cues |
| --- | ---: | ---: | ---: | ---: | ---: |
| Closed, 4 ms after selection | 28.56 → 27.01 ms | 71.28 → 74.28 ms | 30.82 → 25.09 ms | 30.68 → 30.94 ms | 8/8 → 8/8 |
| Partly open, 4 ms after selection | 29.89 → 38.78 ms | 64.49 → 79.15 ms | 36.17 → 35.42 ms | 41.64 → 46.02 ms | 8/8 → 8/8 |
| Closed, 5 ms after deck request | 25.86 → 26.77 ms | 71.78 → 73.61 ms | 25.77 → 34.29 ms | 20.56 → 19.96 ms | 6/8 → 6/8 |
| Partly open, 5 ms after deck request | 39.24 → 40.85 ms | 76.39 → 76.67 ms | 22.53 → 23.67 ms | 14.99 → 16.60 ms | 2/8 → 2/8 |

With the browser partly open and the cue due after selection, both run orders delayed the first callback and full waveform. The worst repeat headphone cue increased by 3.83 ms and 10.14 ms in those pairs.

Across both candidates, all 128 loads kept the exact recording, 388,443 waveform bins, 168 sections and eight cues. The playing loop matched 30,606,848 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Decision

Keep the existing drawing. Each candidate delayed the partly open handoff in both run orders under one cue schedule.

All 14 existing focused cases passed on the restored code. The pending adaptive grid, reported freeze and physical A10X response remain open. `TestBuilds/r1394` holds both patches, the pixel regression, executable and fixture digests, and replay logs.

# R1408 Keep accepted beat positions through the pending Music waveform

The pending Music waveform drew the fixed grid while a track loaded. An accepted adaptive map could put the same bar at a different position after transport took over. The new path reads the pending track's accepted timing once. It uses the same timing for the beat lines and section colours. Fixed mode and an invalid adaptive map use the existing fixed grid.

## Grid rendering

The pixel check places beat one at 0.40 seconds on the accepted adaptive map and at 0.50 seconds on the fixed grid. It draws the same preview with the pending header visible and again after the header clears. The baseline drew the fixed bar in both adaptive cases. The fixed-mode checks passed.

The update drew the adaptive and fixed bars at the expected positions in both header states. All 14 focused cases passed. They cover preview continuity, source replacement, hotcue height and scrolling beat positions. The changed Swift files passed the iOS SDK syntax check.

## Private mix replay

Each Release process walks 448 catalogue steps, then loads the private R1235 mix once and repeats the load three times. The other deck plays its four-second loop. The Mac uses immediate source replies, 512-frame software buffers and the existing 16.67 ms cue limit. The cue falls due 4 ms after selection or 5 ms after the deck load request.

The private mix uses the fixed grid. The pixel check exercises the adaptive mode. Each comparison ran in both orders. Two additional pairs repeated the partly open selection cue after the first sample showed slower repeat callbacks.

| Browser, cue and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, deck request, baseline | 75.34 ms | 57.80 ms | 21.26 ms | 16.94 ms | 3/8 |
| Partly open, deck request, update | 73.46 ms | 59.68 ms | 28.14 ms | 16.56 ms | 2/8 |
| Partly open, selection, baseline | 77.07 ms | 61.92 ms | 38.34 ms | 49.07 ms | 16/16 |
| Partly open, selection, update | 80.59 ms | 62.69 ms | 42.61 ms | 48.02 ms | 16/16 |
| Closed, deck request, baseline | 71.95 ms | 54.11 ms | 33.26 ms | 22.35 ms | 7/8 |
| Closed, deck request, update | 74.41 ms | 52.66 ms | 27.39 ms | 20.33 ms | 4/8 |

The slowest repeat callback for the partly open selection cue rose from 38.21 to 43.51 ms in the first sample. In the recheck it moved from 44.04 to 44.52 ms. The first callbacks arrived sooner in both original pairs and later in both recheck pairs. The worst first full waveform took 3.52 ms longer across both samples.

All 64 loads matched the source opening, 388,443 full waveform bins, 168 sections and eight cues. The peer loop matched 15,336,448 stereo frames with zero read misses, missing frames or I/O errors. Late buffers fell from 26 to 22 across these Mac comparisons.

Keep the accepted timing in the pending waveform. `TestBuilds/r1408` holds the baseline pixel failures, source patch, executable and fixture digests, and paired logs. The repository check reported the same ten historical broken links. The reported freeze, early cue deadline and physical A10X response remain open.

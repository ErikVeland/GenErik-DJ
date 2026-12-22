# R1411 Keep the selected waveform colours during Music loading

The detailed waveform took the section colours from the pending Music track even when the **Section colours** setting was off. The deck changed colour when the load finished.

The pending and loaded detail waveform now use the same setting. When section colours are off, the pending detail uses the frequency palette and skips its section lookup. Beat lines still follow the accepted grid. The overview and the section header still show their arrangement information.

## Render check

The Mac renders sample the detailed waveform while the pending header is visible and again after it clears. With section colours off, the baseline showed 2,960 chorus-coloured sample pixels in each state.

The fix showed zero chorus-coloured sample pixels in both states with section colours off. With the setting on, both renders showed the chorus colour. All 11 focused cases passed. These cover the pending palette, loaded palette and header, adaptive grid, overview and hotcue height. The changed Swift source passed the iOS SDK syntax check.

The additional Normal, FX and Freeze render check could not finish on either build. Both runs reported a nil error on the first capture and disk-space errors on later cases.

## Private mix replay

Each Release process walks 448 catalogue steps, then loads the private R1235 mix once and repeats the load three times. The browser starts partly open. The other deck plays its four-second loop. The Mac uses immediate source replies, 512-frame software buffers and the existing 16.67 ms cue limit.

The frequency palette replay schedules the cue 5 ms after the deck request. The section palette replay schedules it 4 ms after selection. The baseline and fix ran in both orders for each cue schedule.

| Cue and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Deck request, baseline | 75.90 ms | 60.64 ms | 20.34 ms | 19.29 ms | 5/8 |
| Deck request, fix | 74.97 ms | 61.02 ms | 21.70 ms | 15.60 ms | 2/8 |
| Selection, baseline | 76.40 ms | 63.95 ms | 42.96 ms | 46.97 ms | 8/8 |
| Selection, fix | 75.64 ms | 57.43 ms | 42.91 ms | 44.68 ms | 8/8 |

All 32 loads matched the source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,689,728 stereo frames with zero read misses, missing frames or I/O errors.

The deck-request cue missed fewer deadlines across the eight fix loads. Its slowest first buffer took 1.37 ms longer. Every selection cue still missed the deadline. The reported freeze and A10X touch response remain open.

`TestBuilds/r1411` holds the source and test patches, executable and fixture digests, render results and replay logs. The repository check found the same ten historical broken links.

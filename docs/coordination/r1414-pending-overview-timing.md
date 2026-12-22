# R1414 Keep the Music overview on the pending waveform grid

The Music load keeps the pending waveform while the deck changes its header. At that point the overview could start using the editable deck grid, while the detail waveform used the pending track's accepted grid. The section colours could move on the overview while the same waveform was still visible.

Both pending drawings now use the section ranges for the pending track's accepted timing. After the pending preview leaves, the overview follows the live deck grid.

## Render checks

The Mac fixture renders the same waveform before and after the loading header clears. It gives the deck an offset grid so it can detect any shift in the overview. The fixed and adaptive cases sample the chorus colour next to the selected downbeat.

The original fixed-grid case moved its section colours after the header cleared. The original adaptive case passed.

Both cases passed with the fix. All 13 focused Mac cases passed, including the detail waveform, preview colours and hotcue height. The changed Swift files passed the iOS SDK syntax check.

The private replay holds transport after the header clears and renders the saved R1235 mix with all 388,443 waveform bins and 168 sections. It sets a temporary grid on the deck in the disposable workspace, then renders again. It compares 8,208 samples in the overview between the two clocks. The peer deck plays its four-second loop.

The temporary grid changed 2,700 sampled pixels in each original run and zero in each fixed run. Both run orders gave the same result. All eight loads reached headphones and matched 209,408 stereo frames on the peer deck. The held capture checks the image and audio samples.

## Ordinary load replay

Each Mac process walks 448 catalogue steps, then loads the same mix once and repeats the load three times. The browser starts partly open and Music replies immediately. The cue falls due 4 ms after selection or 5 ms after the deck request. The replay uses 512-frame software buffers and the 16.67 ms limit. Each version runs first once per cue schedule.

The first selection cue took longer in both original pairs. The two additional pairs ran in both orders and gave the reverse result.

| Cue and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Deck request, baseline | 75.86 ms | 62.69 ms | 25.06 ms | 18.85 ms | 4/8 |
| Deck request, fix | 77.08 ms | 62.08 ms | 20.80 ms | 19.28 ms | 3/8 |
| Selection, baseline | 80.08 ms | 62.70 ms | 44.34 ms | 50.59 ms | 16/16 |
| Selection, fix | 78.16 ms | 61.64 ms | 43.85 ms | 46.95 ms | 16/16 |

All 48 ordinary loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 11,540,480 stereo frames with zero read misses, missing frames or I/O errors. One baseline process recorded a 19.02 ms gap between software render callbacks.

Keep the pending overview on its own grid. The early selection cue, reported freeze and physical A10X response remain open. `TestBuilds/r1414` holds the source patches, fixture and executable digests, render results and timing logs. The first link failed for lack of space. Clearing 470 MiB of regenerable compiler modules let the build finish. The repository check found the same ten historical broken links.

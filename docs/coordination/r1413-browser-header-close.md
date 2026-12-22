# R1413 Close the browser in one update after a header pull

A downward header pull used two geometry updates when it closed the Music browser. The first cancelled the drag and restored the open height. The second moved the panel to its closed stop.

On release, the header now closes the panel in one update. The panel saves the original open height before closing. A cancelled pull restores that height. Each release still belongs to the control that started the drag.

## Verification

The focused tests record each browser panel update. They cover closing and cancelling from a partly lowered panel, both before and at the closed limit. They also exercise a stale header release after the handle takes ownership of a new drag.

All ten focused cases passed. The changed Swift source passed the iOS SDK syntax check.

The private replay starts with the browser partly open and a header pull in progress. It selects the saved 64-minute R1235 mix and queues Play while the peer deck plays a four-second loop. The replay releases the header after two 512-frame buffers while Music holds its source reply for 100 ms. The comparison uses the same Mac executable for the old sequence and the one-update release.

In each of four original loads, the release published 346 points after the pull had lowered the browser to 250 points. It then published zero. In each of four fixed loads, the release went from 250 points directly to zero. All eight releases finished 59.27 to 65.56 ms before Music returned the source.

The mix reached the headphone bus 202.80 to 203.77 ms after Play. The peer loop matched 212,992 stereo frames. This check counts panel publications and reads offline audio buffers.

## Ordinary load replay

Each Mac process walks 448 catalogue steps and loads the mix once, then repeats the load three times. The browser starts partly open. Music replies immediately. The cue falls due 4 ms after selection or 5 ms after the deck request. The replay uses 512-frame software buffers and the existing 16.67 ms deadline.

The first deck-request comparison showed a longer first headphone buffer. Two more pairs repeated that schedule, with each version running first once. Each pair used the same audio and browser inputs.

| Cue and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Deck request, baseline | 76.13 ms | 62.90 ms | 25.31 ms | 18.82 ms | 7/16 |
| Deck request, fix | 74.00 ms | 60.78 ms | 27.54 ms | 14.79 ms | 4/16 |
| Selection, baseline | 74.79 ms | 59.99 ms | 44.46 ms | 51.00 ms | 8/8 |
| Selection, fix | 74.33 ms | 59.22 ms | 40.38 ms | 46.89 ms | 8/8 |

The first deck-request cue reached the native queue sooner in all four fix runs. The first headphone buffer took longer in three pairs and arrived sooner in one. The worst first buffer took 2.23 ms longer. Every early selection cue still missed the deadline.

All 48 ordinary loads kept the source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 11,529,216 stereo frames with zero read misses, missing frames or I/O errors. The longest gap between software callbacks was 16.85 ms in a fix run.

Keep the single geometry update on header release. The reported freeze and physical A10X response remain open. `TestBuilds/r1413` holds the source and replay patches, fixture and executable digests, and the Mac results. The repository check found the same ten historical broken links.

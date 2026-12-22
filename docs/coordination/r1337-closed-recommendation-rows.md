# R1337 Compare retained recommendation rows during browser dismissal

The tablet keeps the browser mounted when it closes. The recommendation list still checks the catalogue revision at the clipped stop. A refresh can clear the displayed recommendations at that point.

The trial kept the last ranked rows while the retained browser was fully closed. On reopen, the list required a result for the current catalogue. The trial used the existing rank and the existing browser input gate.

## Mac comparison

The Release replay used the private R1235 mix and the four-second peer loop. Each process scrolled the saved catalogue in 448 steps. It then loaded the mix once and repeated the load three times. Both version orders ran with ordinary dismissal and with an injected catalogue refresh. Each condition used immediate Music replies and replies held for 100 ms.

The cue was due 4 ms after selection. The clocked renderer measured the first changed headphone buffer. The replay kept the 16.67 ms response limit. A first load means the first mix selection in a fresh process. The system file cache can stay warm across processes.

| Dismissal and Music reply | Worst first, control | Worst first, trial | Worst repeat, control | Worst repeat, trial |
| --- | ---: | ---: | ---: | ---: |
| Ordinary, immediate | 25.35 ms | 24.48 ms | 24.27 ms | 24.76 ms |
| Ordinary, held | 23.76 ms | 20.30 ms | 25.41 ms | 25.82 ms |
| Catalogue refresh, immediate | 25.39 ms | 32.13 ms | 22.82 ms | 24.89 ms |
| Catalogue refresh, held | 30.67 ms | 24.22 ms | 23.27 ms | 25.43 ms |

Both ordinary first cues with immediate replies arrived sooner. One met 16.67 ms. The first buffer arrived sooner in one pair and later in the other pair for each remaining condition.

Late buffers fell from 28 to 23 per 32 loads. The worst repeat grew in all four conditions. During the second immediate refresh pair, the trial submitted the cue after 19.07 ms. Its first changed buffer took 32.13 ms. The control took 22.57 ms in that pair. All 32 held-source signals changed before the source reply.

## Decision and evidence

Set aside the trial. Its worst first signal and worst repeat signals grew. This result leaves the selection-time layout and catalogue refresh costs open.

Each version passed the same five focused Release checks. The first control build missed a shared test helper. The recorded comparisons used the corrected test target for both versions.

All 64 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 16,594,944 frames from the independent peer loop. The longest scheduled render interval was 13.34 ms. The stream counters recorded zero read misses, missing frames and I/O errors.

`TestBuilds/r1337` holds the trial patch, failed build log, binary and fixture digests, and paired timings. The replay measured software buffers on the Mac. The reported freeze, physical touch response and eight-hour A10X acceptance remain open.

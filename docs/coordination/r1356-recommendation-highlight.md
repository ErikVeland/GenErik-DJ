# R1356 Keep the recommendation ranking when the source track stays the same

The iPad browser uses the loaded deck as the recommendation source during a mix. A song highlight still restarts ranking, even when it leaves the recommendation source unchanged.

The trial uses the selected song in the ranking request if it supplies the recommendation source. It keeps the separate observation for the highlight and song details. The ranking request still reacts to a new source deck, tempo, catalogue or performance history. Closing the browser still cancels the active request.

## Verification

One Release executable compares both paths on the private R1235 64-minute mix and four-second peer loop. Each process walks the catalogue in 448 steps, then makes one first load and three repeats.

The replay highlights the mix after the browser opens. It waits 25 or 350 ms before the load, in addition to host layout and scheduling time. The headphone cue falls due 4 ms after selection. Music replies immediately or waits 100 ms.

## Results

The current path started one new ranking job per highlight. The trial started zero in all 24 highlights. Both paths still ranked when the browser opened. The table gives the result from the current path followed by the trial.

| Highlight wait and first source reply | First queue callback (ms) | First changed headphone buffer (ms) | Late buffers per four loads |
| --- | ---: | ---: | ---: |
| 25 ms, immediate, first pair | 11.85 → 19.99 | 11.84 → 25.39 | 0 → 4 |
| 25 ms, held, first pair | 11.28 → 17.24 | 11.38 → 22.21 | 0 → 4 |
| 350 ms, immediate | 15.84 → 17.51 | 13.19 → 14.41 | 1 → 2 |
| 350 ms, held | 19.66 → 19.20 | 18.03 → 15.71 | 4 → 2 |
| 25 ms, immediate, reversed pair | 14.06 → 19.17 | 14.39 → 18.59 | 0 → 4 |
| 25 ms, held, reversed pair | 11.64 → 17.30 | 11.37 → 21.81 | 0 → 4 |

The queue callback uses the selection clock. Each headphone buffer uses the cue deadline. All 16 rapid loads on the current path met 16.67 ms. All 16 rapid loads on the trial exceeded it. With the longer wait, late buffers fell from five to four per eight loads.

In the rapid pairs, the trial delayed the first callback by 5.11 to 8.14 ms. The pending deck mounted 3.88 to 6.12 ms later. The full waveform reached the loaded view 3.64 to 15.74 ms later. Most of the first callback increase occurred before the pending view mounted. Keep the current ranking request.

All 48 loads kept the exact audio opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 11,832,832 peer frames. The stream reported zero read misses, missing frames and I/O errors. The longest interval between software renders was 20.61 ms.

Four focused trial tests passed after the recommendation source check moved out of the unmounted view. The first check compared a SwiftUI projection token that changed outside the mounted view. The mounted replay counted real starts. The iOS SDK parsed the trial source.

## Retained replay

`TDJ_MIX_REPLAY_HIGHLIGHT_TO_LOAD_MS` selects the wait after the highlight in the expanded-browser Mac replay. The default preserves the existing replay schedule. The test still checks the selected row before load and verifies that dismissal clears the selection.

Four focused tests passed on the final source. The eight additional rapid loads kept the saved preparation and matched 1,990,656 peer frames with zero stream read errors. Two of four immediate-reply headphone buffers exceeded 16.67 ms. All four held-reply buffers met the deadline. The worst buffer took 20.35 ms.

`TestBuilds/r1356` holds the patches, executable and fixture digests, and replay logs. The repository check reported the same ten historical broken links. The reported freeze, physical touch response and eight-hour A10X test remain open.

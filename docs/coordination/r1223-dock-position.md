# R1223 · Move the dock with the decks

The [hotcue test](r1222-first-callback.md) found 24 layers that needed display on the right dock after each selection. When the library fully expanded during playback, the app moved both decks above the visible area. The dock stayed in place with zero opacity.

The trial moved the dock by the same distance and clipped it to its original area. It kept the existing dock height and the existing controls for touch and accessibility. The offset applies when the app retains the deck layout behind the expanded library.

## Inspect the first display update

Two Mac probes each ran 16 loads with the tablet panel policy. The original dock had 24 layers marked for redraw on every load. The revised dock had one. On repeat loads the whole window went from 30 or 31 layers to seven or eight.

The Mac captured the workspace before expansion, during expansion and after dismissal. The dock, the toolbar above it and the region containing both decks matched the original pixels in all three states. The playing deck kept its generation and position. The offline engine received no new blocks during these captures.

The first layer report expected one test. The corrected report checks both the workspace capture and the mix replay.

## Check the controls

The workspace test checks both FX buttons before expansion, during expansion and after dismissal. Both buttons disappeared during expansion and returned with the decks. All 14 focused tests passed. These included a change of track while the other deck looped and a check for touches on the old overview.

Seven more tests passed with simulated crossfader contacts and controller events. These tests did not exercise a physical drag across expansion.

## Replay the same mix

The Mac loaded the 64-minute mix on A while B played a four-second loop. The library contained 6,036 tracks and 7,208 Music entries. Each comparison used four runs of 48 loads per version. Each version ran first twice. The timed tests omitted the layer probes and the forced display update.

The tests matched the command, selection, previous cue state and cue delay in each pair. They scheduled a cue at 4 ms on 120 loads. Each of the other delays of 12, 20 and 28 ms had 24 loads. The cue interval runs from the scheduled time to the SwiftUI callback.

The main queue timer ran every 8 ms. The test tracked gaps through the last write. A gap or cue over 16.67 ms missed the target. The timer cannot measure display frames or physical touch. Mounting the pending view does not establish when the screen showed it.

### Change the dock alone

Both versions grouped the hotcue labels. Each column covers 192 loads.

| Mac measure in ms | Fixed median | Moving median | Fixed worst | Moving worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 12.65 | 12.49 | 16.48 | 19.79 |
| CPU time from first audio block to timer | 2.34 | 1.80 | 2.97 | 2.72 |
| Cue response | 12.47 | 11.59 | 17.90 | 20.19 |
| Longest queue gap per load | 15.66 | 14.98 | 28.76 | 50.06 |
| Pending view mounted | 7 | 7 | 12 | 14 |
| Transport commit | 44.11 | 43.56 | 62.01 | 61.26 |

The interval after the first audio block used less CPU time in 187 pairs. Loads with a long gap fell from 43 to 34. The longest gap started at selection in 40 and 29 of these loads. Long gaps that ended after transport commit rose from zero to one.

Late cues rose from two to five. At 4 ms the count rose from one to four. At 20 ms each version missed one. All cues at 12 and 28 ms met the target.

The slowest revised cue came on load 20 in `runMovingCycle1early17.log`. The first layout took 20.15 ms. The 50.06 ms queue gap began 136.05 ms after selection on load 36 in `runMovingCycle3early17.log`. Transport had committed at 42 ms. The main thread used 5.41 ms of CPU time. The trace cannot explain the remaining 44.65 ms.

### Change both the hotcue row and the dock

The Mac compared the starting code from R1221 with both changes together. A second set reversed the order of the runs and the order of the two versions in each run. Each column covers 384 loads.

| Mac measure in ms | Start median | Both median | Start worst | Both worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 12.00 | 11.14 | 22.30 | 22.06 |
| CPU time from first audio block to timer | 3.12 | 1.90 | 3.96 | 3.39 |
| Elapsed time from first audio block to timer | 3.29 | 1.98 | 14.23 | 44.87 |
| Cue response | 12.36 | 10.20 | 21.77 | 59.18 |
| Longest queue gap per load | 15.86 | 14.18 | 32.32 | 61.99 |
| Pending view mounted | 7 | 6 | 17 | 17 |
| Source returned to the main thread | 15 | 13 | 32 | 61 |
| Transport commit | 44.92 | 40.64 | 78.00 | 147.43 |

The interval after the first audio block used less CPU time in 380 pairs. The first set had 78 loads with long gaps on the original version and 36 with both changes. The reverse set had 38 and nine. Across both sets the count fell from 116 to 45. Gaps over 25 ms rose from five to nine.

The longest gap began at selection on 96 of the original slow loads and 29 of the revised loads. In 70 and 22 of those cases, main thread CPU time alone exceeded 16.67 ms. Long gaps that ended after transport commit rose from five to nine. These counts can overlap.

Each version missed eight cue deadlines in the first set and one in the reverse set. At 4 ms the total rose from six to eight. At 20 ms the total fell from two to zero. Both versions missed one at 12 ms and none at 28 ms. Four revised cues exceeded 25 ms. None did on the original version.

Two loads in the first set show different stalls.

- On load 29 in `runBothCycle2early17.log`, the worker finished the first read at 5 ms. It had a preview at 9 ms. The main thread handled the result at 61 ms. The gap from selection lasted 61.70 ms. The main thread used 17.95 ms of CPU time in that interval. The simulated cue took 59.18 ms.

- On load 25 in `runBothCycle0early17.log`, the queue gap began 35.81 ms after selection. It lasted 61.99 ms and used 19.44 ms of main thread CPU time. The app requested transport at 97.64 ms and committed at 147.43 ms.

Neither delay repeated at that scale in the reverse set. The longest revised gap in that set was 21.39 ms. The timings cannot distinguish a blocked thread from a thread that was ready but did not run.

Four of 24 runs showed a 50-bin preview at the first check. The rest and all repeat loads showed 388,443 bins. Every run ended with the full waveform.

## Scope

The tests reused an existing registration. They checked the opening of each audio file. They did not measure a cold device cache. The offline renderer reported zero read misses, missing frames and I/O errors. All loads kept the same peer, eight cues and 168 sections. Source resolution, decoding and preview preparation ran on workers.

Keep the change local. Inspect the first layout and the long waits before the next callback. After the hold, repeat the cold and warm loads on the A10X with both displays and a held loop. Measure physical touch response, the first visible pending frame, first playable audio and audible continuity. Include a held crossfader drag during expansion. The Mac cannot establish the cause of the 13-second freeze or readiness for eight hours.

## Evidence

The private files in `TestBuilds/r1223` include each source revision and patch. Each timed run checked the test binary against its saved checksum. The starting build used 57ef3825c. The fixed dock used db7a9ae51. The moving dock used db7a9ae51 and `moving.patch`.

See `fixed.log`, `shift.log`, `layer-check.txt`, `screens.txt`, `moving.log` and `faders.log` for the control checks. See `dock.txt`, `combined.txt`, `reverse.txt`, `together.txt`, `all-counts.txt` and `intervals.txt` for timings. The reports rejected two interim reads of unfinished logs. The final checks used completed logs only.

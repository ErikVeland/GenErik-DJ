# R1226 · Prepare the hotcue pads before the first load

The [previous Mac replay](r1225-selection-components.md) found a gap between registration and transport on every first load. This test starts with an empty deck A and an active loop on deck B. It uses the same 64-minute recording and tablet layout policy throughout.

## Locate the work

Four temporary libraries started with pads open and four with pads closed. The registration worker took a median of 15 ms in both groups. With pads open, the median wait from load request to transport request rose from 10.34 to 15.77 ms. The median longest gap rose from 12.47 to 19.70 ms.

Two temporary traces caught SwiftUI building the pad row on the main thread during that wait. In the first trace, the app requested the load at 30.55 ms. SwiftUI built the row at 35.30 ms. The app requested transport at 48.96 ms. The repeat used the existing row.

The first trial kept the row when the deck was empty and the pads were on. Both traces showed SwiftUI building the row before selection. The row took no height until selection. The input gate kept the hidden row inactive.

## Check the first trial

The next tests removed the trace. Each pair used two processes, one per version. Each process registered the recording in a new library copy and then reused that registration four times. The operating system could still have the file in memory.

Deck B played for 700 ms before the test and 350 ms before each selection. The test alternated version order for each cue delay. The cue was due 4 or 28 ms after selection. The later cue tests the period around registration.

The trial cut the wait before transport in all 12 first loads. The median fell from 17.59 to 12.06 ms. First loads with a gap over 16.67 ms fell from 12 to eight. Repeats with a long gap rose from five to ten in 48. The median response for the first 4 ms cue rose from 11.26 to 14.34 ms.

The empty buttons still observed the pending selection. The next trial disabled them until a track existed. The row reads the track ID once and each pad uses it to find its cue. Existing buttons still check the pending selection. The input gate still cancels held pads.

## Repeat with the buttons disabled on an empty deck

All 20 focused Mac tests passed. The images showed the same waveform area on both empty decks with pads off and on. The tests also checked the pending preview height, contact cancellation, Play during registration and the loop on the other deck.

The next comparison repeated the same 12 pairs against the original code. Times start at selection. Wait and response times measure elapsed intervals. The cue test reads the value that the headphone button uses.

| First registration in ms | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| First audio read complete | 4.00 | 4.00 | 9.00 | 5.00 |
| Pending view mounted | 7.00 | 7.00 | 14.00 | 10.00 |
| Initial layout CPU time | 9.63 | 9.90 | 15.08 | 13.81 |
| Registration adopted | 26.00 | 26.50 | 38.00 | 36.00 |
| Wait from load to transport request | 17.12 | 11.29 | 18.50 | 12.11 |
| Transport commit | 59.01 | 53.79 | 67.05 | 60.89 |
| Longest main queue gap through writes | 21.60 | 16.01 | 23.21 | 17.77 |
| Cue handler delay | 6.75 | 7.93 | 19.18 | 12.28 |
| Cue response | 10.48 | 11.03 | 22.91 | 16.49 |

The request wait and the longest gap fell in all 12 pairs. Four revised first loads exceeded 16.67 ms. All four had a cue due at 4 ms. The original missed three cue deadlines. The revision met all 12, although its median cue response took 0.55 ms longer.

The decoder, first read and new registration ran on workers. The main thread mounted the pending view, adopted the registration and requested transport.

### Repeats in the same process

In 48 repeats, the median gap fell from 13.63 to 13.46 ms. Long gaps rose from one to three. The worst gap rose from 17.15 to 32.43 ms. Late cues rose from zero to one. The worst cue response rose from 15.73 to 30.97 ms.

The late cue occurred on the first repeat in `gate_gated_1_1.log`. The audio read ended at 5 ms. Initial layout took 25.00 ms, including 19.05 ms of main thread CPU time. The full 32.43 ms gap used 24.39 ms of main thread CPU time.

The handler ran 27.86 ms late. The change appeared in the observer 3.11 ms later. The app committed transport at 72.14 ms.

Another repeat had a gap of 28.29 ms with 13.45 ms on the main thread. The timer cannot tell why the thread stopped running. Both gaps count against the limit.

## Reject the button change

The saved library had 6,036 tracks, 7,208 Music items and 69 playlists. The test switched between the saved entry and the detail pane. It used each command with and without a highlighted selection. Each pair matched the command, prior cue state and delay. Delays were 4, 12, 20 or 28 ms.

The first 192 pairs had 15 long gaps on the original version and 22 on the trial. The trial missed no cue deadlines. The original missed three. A 77.91 ms gap on the trial began at 175.03 ms, after transport committed at 41.32 ms. The main thread used 7.15 ms of CPU time during the gap. The simulated cue response took 8.68 ms on that load.

The second comparison reversed the version order for each group. The same command on the trial had a 12.91 ms gap. The second set had 18 long gaps on the original version and 37 on the trial. The trial missed 11 cues and the original missed four.

| All 384 pairs, in ms | Original median | Trial median | Original worst | Trial worst |
| --- | ---: | ---: | ---: | ---: |
| Initial layout CPU time | 11.75 | 12.17 | 17.56 | 19.58 |
| Longest queue gap | 14.40 | 14.77 | 42.51 | 77.91 |
| Cue response | 10.83 | 11.78 | 20.94 | 32.78 |
| Transport commit | 42.83 | 44.57 | 78.62 | 142.45 |

All loads retained the saved deep analysis, grid, corrected key, 168 sections and eight cues. One trial load showed a 50-bin preview. The next load showed all 388,443 bins. Of the 383 pairs with full waveforms on both sides, the original had 32 long gaps. The trial had 59.

The increase in long gaps and late cues rules out this version. The results include time when the main thread did not run. They cannot attribute the increase to one button or prove the cause of the longest gap.

## Check the row alone on saved tracks

The next test restored the original button code and used the first trial again. The first trial also passed all 20 focused tests. The tests in each timing pair were identical.

In 192 saved pairs, long gaps fell from 25 to 14. Late cues fell from two to zero. Median cue response rose from 10.70 to 11.07 ms. The worst response fell from 16.90 to 16.36 ms. One trial first load showed a 50-bin preview. In the 191 pairs with two full waveforms, long gaps fell from 24 to 14.

### Reverse the order under load

The Mac became busy during the reverse comparison. Its one-minute load average rose from 9.48 to 155.08. The last two processes took 67.71 and 47.39 seconds. Earlier processes took about 28 seconds. The two versions ran at different times. Keep these results separate.

| Reverse comparison | Original | Row alone |
| --- | ---: | ---: |
| Long gaps in 192 loads | 185 | 96 |
| Late cues in 192 loads | 130 | 42 |
| Worst queue gap in ms | 338.92 | 129.53 |
| Worst cue response in ms | 365.65 | 52.92 |
| Worst transport commit in ms | 766.59 | 152.64 |

The final trial failed two checks on the first load. The deck showed a 50-bin preview without sections or cues. The arrangement version check also failed.

Transport committed at 70.89 ms. The subsequent wait for writes took 4.33 seconds. The longest queue gap on that load was 23.77 ms. The write wait measures elapsed time across asynchronous work.

The next load had 168 sections and eight cues. The fifth load showed all 388,443 waveform bins. All eight processes reported zero missing frames, read misses or I/O errors. Both versions kept the other deck playing in its loop in the offline renderer.

The view starts arrangement preparation after the deck clears its preparation flag. The app reads the saved file on the native music background queue. The test checks the cues after `flushWrites()`. That function does not wait for the separate view task. The failed run lacks the timestamps to distinguish a delayed read, a cancelled task and late publication.

## Decision

Keep the new Mac cue timing and empty deck image test. Retain the original pad code. Neither trial established reliable cue access and smooth repeat loads. The 28 ms cue setting targets the first registration interval. It uses the same fixed delay on later loads.

Next, isolate the saved arrangement read with a controlled delay. Record when the app requests the file, reads the sections, publishes the cues and displays the full waveform. Keep the first check in place. Adding a wait would conceal the delay.

A separate probe held deck A still. Its section header redrew on all 20 clock changes on deck B. It also redrew on all 20 waveform movements on deck B. Moving the waveform on deck A also caused 20 redraws. With no changes it drew zero times.

The probe used an empty section list. Check this with saved sections before changing the header.

## Analysis coverage

The private 6,036-track library had 4,495 deep results. Each matched the generation 14 profile, audio identity and frame count. The other 1,541 tracks had none. No older profile explained those gaps. The count uses saved tracks.

The [device audit](r1112-analysis-readback.md) counted Music entries. Multiple entries can share one track.

In a separate crate copy, 58 recordings had that profile. The other 80 had local replies with the same audio identity. The two other sets had 152 and 48 such replies. See the [saved pool replay](r1224-pool-retry.md) for the adoption checks and the 19 remaining flags. These files cannot establish current service availability or iPad adoption.

## Evidence and limits

The private files in `TestBuilds/r1226` use 7c58c7f48 and the patch beside each log. The four tests in `prior.log` passed. The two trials use `early.log` and `gated.log`. Both passed 20 focused tests. The earlier probe in `afterProbe.log` failed to compile after the panel calculation lost its height flag. The corrected probe in `earlyProbe.log` kept the flag.

See `mount*`, `priorLoad*`, `earlyLoad*`, `paired-fresh.txt`, `gate-fresh.txt`, `all-saved.txt` and `old-row.txt`. The final run failed in `runRowAgainCycle3early17.log`. The separate report in `stress.txt` includes all 384 loads from that comparison. The profile counts are in `profile-check.txt`.

These Mac measurements cover queue callbacks, the pending view, simulated cue feedback and transport. They cannot establish frame presentation, physical touch response, first audible output or eight-hour stability on A10X. The 13-second device freeze remains unexplained. Leave the iPad untouched until Erik returns.

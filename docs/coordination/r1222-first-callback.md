# R1222 · Keep hidden pad labels out of the first screen update

The [previous replay](r1220-queue-samples.md) found a delay between the first offline audio block and the first timer callback. A temporary Mac probe followed the main run loop through 16 loads. The first layout took a median of 13.67 ms. Another 2.96 ms elapsed between two observers just before the run loop waited.

## Locate the redraw

A separate test forced Core Animation to commit the update after the first audio block. The median CPU time in the commit was 2.91 ms. The earlier interval between the observers used 2.80 ms of CPU time. With the forced commit, the median between the observers fell below 0.001 ms.

Of 113 stack samples during the forced commit, 86 included layer display and 27 included text drawing. Sampling slowed the test. These counts cannot establish how much time any label used.

The Mac then checked which layers needed display. On the first load there were no previous pads. On all 15 repeats, the hidden pad row had 16 labels marked for redraw. The right dock had 24 layers that needed display. Only two or three layers were outside the window.

## Group the row

The trial applied opacity to the whole pad row as a group. The row stayed mounted. The change kept the existing checks for contacts, button availability and accessibility. None of the 16 hidden labels needed a redraw on any repeat. The dock still had 24 layers to check.

One trial load already had an offscreen overview layer waiting for display before selection. The first report expected none. The revised report records that layer separately. Both tests ended each commit with zero layers waiting for display.

All 20 focused tests passed. They covered held contacts, hotcue release, loading with a playing loop and control placement. Of 30 Mac images, 23 matched exactly. Seven hosted images differed by at most two colour steps in 255.

## Compare the same mix

The timed tests excluded the probes and forced commit. The two versions ran in each order with 384 selections per version. Deck B kept the same four-second loop while A loaded the 64-minute mix. The saved library had 6,036 tracks and 7,208 Music entries. The checks matched the command, selection, cue state and cue delay for each pair.

| Mac measure in ms | Original median | Group median | Original worst | Group worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 12.11 | 12.12 | 21.87 | 25.62 |
| CPU time from first audio block to timer | 3.21 | 2.50 | 7.82 | 4.36 |
| Elapsed time from first audio block to timer | 3.40 | 2.64 | 18.82 | 12.72 |
| Cue due to SwiftUI callback | 12.97 | 12.03 | 50.34 | 38.81 |
| Longest queue gap per load | 16.13 | 15.37 | 117.02 | 44.30 |
| Pending view mounted | 7 | 7 | 27 | 24 |
| Transport commit | 45.91 | 43.06 | 166.28 | 95.43 |

The interval after the audio block used less CPU on 367 of 384 paired loads. Loads with a queue gap over 16.67 ms fell from 139 to 84. The longest gap began at selection in 118 and 66 of these loads. Intervals over 16.67 ms that ended after transport commit rose from nine to twelve. The counts overlap.

The first 192 pairs had four late cues on the original version and eight on the revision. The second 192 reversed the run order and had 14 and six. Across both runs, late cues at 4 ms fell from 16 to 11 per 240 loads. At 20 ms the count rose from two to three per 48 loads. All cues at 12 and 28 ms met the deadline.

All reads ran on workers. The offline renderer reported zero missing frames, read misses and I/O errors. All loads kept 168 sections and eight cues. Four first loads on the original and five on the revision showed a 50-bin preview at the first check. All repeats showed 388,443 bins. Every run ended with the full waveform.

## Remaining stalls

The original 117.02 ms gap started at 16.16 ms on load 37 in `runBaseCycle0early17.log`. The main thread used 25.28 ms of CPU time. The test cannot identify the cause of the remaining 91.73 ms.

The longest revised gap began at 112.68 ms, after transport commit. It used 28.32 ms of main thread CPU time in 44.30 ms. See load zero in `runGroupCycle2early17.log`. The slowest revised cue waited 36.54 ms for its handler. The first layout took 33.69 ms on that load. See load eight in `runSecondGroupCycle0early17.log`.

Keep the grouped pads locally. Isolate the 24 dock layers and the later stalls. Check both displays, physical input, all pad states and audible output on the A10X after the hold. The Mac results cannot establish the cause of the 13-second freeze or readiness for eight hours.

## Evidence

Private logs in `TestBuilds/r1222` use 57ef3825c and the patches beside the logs. The control uses the clean build from R1221. Each timed run checked its binary against the saved checksum. See `phases.txt`, `stacks.txt`, `layer-summary.txt`, `pads.log`, `pixels.txt`, `verify.txt`, `combined.txt` and `processes.txt`. The thread report initially expected 96 loads per group. The corrected report checks 192.

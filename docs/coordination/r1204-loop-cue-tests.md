# R1204 · Check the saved cue position inside and outside a loop

The [height test](r1203-hotcue-height.md) exposed two old interface expectations. They required the playing deck to jump to Loop In and keep the loop active. The [R1048 change](tdj1-performance-2.0.md#live-hot-cue-after-the-two-deck-transition) changed that TDJ1 behaviour. It takes a playing deck to the saved cue and exits an ordinary loop if the cue falls outside it.

The two interface tests failed 11 assertions with the original app and again with the height change. The core test passed all four Sync and Flux combinations on both versions. The failed press reached frame 8,087.25, the exact saved cue. The first frame of the loop was 12,000.

## Check both destinations

The revised test checks the cue at frame 8,087.25 on press and after release. It checks that playback continues, the old bounds remain available and the loop is off. It then starts the loop again. The cue at 16,087.25 must keep the loop from 12,000 to 20,000 active.

The saved loop pad test checks the exact start during playback. It covers all four combinations of Freeze and Flux. An explicit loop recall must still install the saved bounds. The tests leave playback code unchanged.

All ten interface tests and two transport tests passed. These include eight cases where a pad must preserve a queued waveform slice. The A10X still needs a physical check of each pad during playback.

## Check cue response during loading

The Mac repeated the same 64-minute mix and four-second loop in three groups. These checks measured scheduled headphone cues on the playing deck. The test above covers the saved hotcue destinations separately.

| Input during the load | Loads | Cue callbacks above 16.67 ms | Worst cue in ms | Long queue gaps |
| --- | ---: | ---: | ---: | ---: |
| Pads closed, 4 ms | 48 | 3 | 19.72 | 13 |
| Pads open, 4 to 28 ms | 48 | 2 | 17.38 | 13 |
| Pads open, first playback update | 48 | 0 | 10.32 | 24 |

Both slow cues in the second group were due at 20 ms. The view read each change within 16.67 ms. The callback came later. The largest queue gap across the three groups was 23.38 ms. The pending view took up to 13 ms, audio opening 23 ms and transport commit 54.88 ms.

The offline renderer reported no missing frames, read misses or I/O errors. Each load kept the playing loop, 168 sections and eight cue suggestions. The tests released the buffers. These timings cannot establish visible response or audible continuity on the iPad.

## Evidence

The original app ran on `c7ced151e` with the test changes in `TestBuilds/r1203/control.patch`. See `control.log` in the same directory. The private files in `TestBuilds/r1204` use `a5a72bbb2` and the patches beside the logs. See `before.log` for the repeated failures and `checked.log` for the passing tests. See the three replay logs and `Check-times.txt` for the timing checks.

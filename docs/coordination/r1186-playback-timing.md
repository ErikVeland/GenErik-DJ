# R1186 · Locate the delay after the first load

The [first selection test](r1185-waveform-updates.md) found long main queue intervals after transport commit. The Mac replay now measures each playback update and the time until the next main queue callback. A separate diagnostic also requests immediate AppKit layout after the update.

## Move the playback update

The test used the same 64-minute mix, saved library, tablet layout and four-second loop. It loaded the mix twice per run. It used the highlighted row and the saved ID in separate runs. All times below are in milliseconds.

The first update task slept for 9, 17 or 33 ms after it started. Later updates waited 33 ms after the preceding update. These delays exclude the earlier selection work. The first cue fell due 4 ms after selection and the second after 12 ms.

The earlier test advanced the loop once before the window settled. In the new test, the Mac also advanced playback during the 700 ms and 350 ms waits. It used 512-frame blocks at the output sample rate. During loading, the existing stress test rendered 36 blocks with a 3 ms wait after each block.

The test located the longest interval ending after commit. With the loop moving during setup, this interval included the second update on all 12 first loads. It included that update on nine of 12 first loads with the earlier setup.

## Measure main thread CPU time

The next test used the moving loop throughout setup. The Mac ran both routes at all three delays. It then reversed the order. Each column covers 12 loads. The first and repeat columns describe the same runs.

| Measure at the second update | First | Repeat |
| --- | ---: | ---: |
| Median time inside the playback update | 0.45 | 0.29 |
| Median CPU time from return to next callback | 13.38 | 3.34 |
| Longest interval ending after commit included this update | 12 | 0 |
| Worst gap ending after commit | 20.22 | 15.99 |
| Worst gap anywhere in the load | 20.22 | 23.28 |
| Worst cue to SwiftUI | 17.60 | 16.87 |

The first task delays were 9, 17 and 33 ms. The corresponding median start times for the second update were 62.30, 66.12 and 83.21 ms. The longest repeat gap started 14.81 ms after selection. It ended before the first playback update. This is a separate delay.

The immediate layout diagnostic changed the schedule. It measured 10.39 ms of median layout CPU time at the second update on first loads. The repeat took 2.49 ms. Layout time forms part of the time to the next callback.

## Keep both cues at 4 ms

The Mac repeated the comparison with both cues due at 4 ms. The median layout cost remained higher at 10.34 ms on first loads and 2.43 ms on repeats.

The final test reserved the measurement buffers before starting the timer. It used six pairs per mode with the same 4 ms delay. The normal run measured 13.24 and 3.50 ms of median main thread CPU time after the second update. The diagnostic measured 10.86 and 2.72 ms for layout.

| Worst time with normal layout | First | Repeat |
| --- | ---: | ---: |
| Pending mount | 8 | 6 |
| Opening return | 14 | 13 |
| Cue to handler | 10.55 | 9.73 |
| Cue to SwiftUI | 18.49 | 15.10 |
| Main queue gap | 20.79 | 15.47 |
| Transport commit | 43.34 | 41.65 |

All 24 final windowed loads kept the loop, 168 sections and eight cues. All scheduled cues reached SwiftUI before commit. The offline renderer reported zero missing frames, read misses and I/O errors. Each run released its buffers.

The next comparison should isolate which deck views need layout after the second update. This Mac test cannot establish the cause of the older 13-second freeze. It cannot measure physical touch, displayed frames or audible output. The app code stays unchanged.

## Evidence

The files in `TestBuilds/r1186` use `2bc377862` and the patches beside each log. The first delay tests used `ticks.patch`. The setup comparison used `preroll.patch` and `cost-setup.txt`. See `layout.patch`, `cost.txt` and `cost-fixed.txt` for the layout comparison. The final runs used `reserved.patch`, `cost-ready.txt` and `ready.txt`. Eight focused checks and two windowless loads also passed.

The Mac replay accepts `TDJ_MIX_REPLAY_FIRST_REFRESH_MS` from 1 to 33. The default is 33. With the window and playback updates active, `TDJ_MIX_REPLAY_PREROLL=1` advances the loop during setup. The separate `TDJ_MIX_REPLAY_REFRESH_LAYOUT=1` option requests immediate layout.

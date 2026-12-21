# R1320 Measure recovery after a blocked main actor

The first-output replay now has a Mac-only mode for a deliberate main-actor pause. The test uses the private R1235 64-minute mix and the four-second peer loop. The existing [R1282 replay](r1282-long-registration-replay.md) holds a library worker while the main actor stays responsive. This replay holds the main actor immediately after the load and Play requests.

Set `TDJ_MIX_REPLAY_MAIN_PAUSE_MS` to `0` for the measured control or `13230` for the hold. Use the first-output replay with a saved registration and zero source delay. Each process tests the first load and one repeat with the same browser setting.

A separate worker schedules 512-frame offline renders. It compares the stereo master output with an independent transport that plays only the peer loop. When the main actor returns, the test checks the unchanged loop and verifies that the first supplied display callback reads the current native playhead. The normal replay then checks the incoming mix on headphones and the source read counters.

## Release replay results

The Mac ran four process pairs. Two pairs started with the browser expanded and two with it closed. Each browser state ran both comparison orders. The file cache could stay warm between processes.

| Worst measured time | Control first | Held first | Control repeat | Held repeat |
| --- | ---: | ---: | ---: | ---: |
| Selection to worker preview | 3.70 ms | 2.37 ms | 1.89 ms | 1.86 ms |
| Display interval | 20.65 ms | 13,231.16 ms | 21.75 ms | 13,231.34 ms |
| Release to pending view mount | 14.14 ms | 13.51 ms | 12.26 ms | 11.64 ms |
| Release to transport commit | 50.57 ms | 56.42 ms | 40.66 ms | 47.87 ms |
| Release to incoming headphone buffer | 128.79 ms | 129.46 ms | 118.49 ms | 129.16 ms |

The control measures from the point where the held run would pause. In every held load, the worker finished the preview during the pause. The main actor mounted the pending view and committed transport after release. The first supplied callback read the current peer playhead in all eight held loads.

Across the eight pauses, 5,083,136 stereo frames matched the reference. The longest interval between scheduled worker renders was 13.28 ms against a nominal 10.67 ms block period. The source counters reported zero read misses, missing output frames and I/O errors. All 16 selections reached the headphone bus. The existing unpaused replay and one focused mix-hint test also passed.

This is a deliberately injected pause. The Mac display callbacks are supplied by the test. The results cover offline render output, native load stages and waveform position recovery. The physical cause of the original stall, the output-device timing and actual screen and touch response still require A10X evidence.

`TestBuilds/r1320` holds the private fixture digests, matched run logs, stage traces and build results. The iPad hold remains active.

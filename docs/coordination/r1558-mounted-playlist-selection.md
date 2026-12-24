# R1558 · Select songs through the mounted playlist browser

Build 433 opens the playlist detail pane from the song row. The earlier replay wrote the selected ID into the model. That skipped the action that opens the pane and left its Load slider out of the test. [R1557 check](r1557-offline-deck-arrangement-recovery.md#recheck-with-the-build-433-browser-source)

The Mac replay opens the playlist through the rail and group list. For each load, it scrolls the matching song row into view and clicks its artwork. It checks the selected recording before it presses and releases the mounted Load slider. It uses the native table's row count and row bounds when available.

The replay uses the authorised R1235 mix and four-second peer loop. Each process scrolls 448 catalogue steps before opening the same 208-entry playlist. Each load starts with the browser expanded so the replay can select the song. The replay then sets the browser to the height under test.

The first comparison uses each process's first load. The repeat comparison uses the slowest of its next three loads. The Mac file cache can stay warm between processes. The playback path keeps the 512-frame buffer, the cue at 4 ms and the 16.67 ms cue limit.

## Release results

Three runs passed with the first row locator. The fourth stopped on its second load because the locator found no list with the expected document height. The retry uses the table's row count and geometry. All eight runs then passed, including both browser-height orders for each Music reply condition. Five focused Mac Release tests passed.

All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,569,344 stereo frames with zero stream faults.

Each cell shows partly open followed by expanded, in milliseconds. The held reply waits 100 ms.

| Music reply and order | First changed headphone buffer | Slowest repeat headphone buffer | Longest display interval through commit | First full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, partly open first | 42.61 → 37.63 | 47.99 → 41.65 | 46.81 → 37.74 | 78.14 → 69.81 |
| Immediate, expanded first | 43.79 → 40.47 | 52.13 → 44.52 | 49.55 → 39.31 | 77.94 → 72.49 |
| Held, partly open first | 51.17 → 27.94 | 53.30 → 44.58 | 45.91 → 38.06 | 118.89 → 122.69 |
| Held, expanded first | 54.00 → 33.64 | 43.08 → 40.69 | 53.64 → 33.60 | 118.37 → 130.59 |

All early cues exceeded 16.67 ms. In the held runs, all 16 headphone changes occurred before Music delivered the source to the main thread. The expanded browser reduced the first and slowest repeat cue waits in each pair. Its first full waveform took longer in both held comparisons. The partly open dismissal remains the higher-cost path for cue delivery on the Mac in this test.

`TestBuilds/r1558` holds the original failure and logs. The retry uses base `bcd4b9d7` and its saved test patch. The final source keeps the explicit nonoptional ID check on the separate model selection path. A single-file Mac SDK type check passed after that edit. The app source is identical across these runs.

The reported A10X freeze, physical touch response and eight-hour set remain open.

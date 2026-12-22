# R1372 Separate deck layout reads from waveform publication

[R1371](r1371-native-asset-worker.md) found a cue delay before the transport task could use the prepared asset. The current closed-browser profiles include `DeckView.content` and host layout in the interval from deck request to transport request. These samples include several kinds of work.

The deck layout and header used the same track read as the waveform. That read observes publication of hydrated waveform bins. The trial gives the layout, artwork and header a track read that follows the same selection and preparation. It leaves the waveform cache read to the views that need the bins.

The focused observation check republishes the full waveform after a saved preview handoff. It checks that only the waveform reader receives the change. It also checks that both readers agree on the deck title and grid. The hosted checks cover pending deck text, waveform space and hotcue row height. Seven focused Mac tests passed across 14 cases. The iOS SDK parsed the two changed Swift files.

The paired Mac replay uses the saved 64-minute mix, the four-second peer loop and 512-frame software buffers. It walks 448 catalogue steps before the test. Each process loads the mix once and repeats the load three times. The browser either closes at selection or has already settled closed. The test measures the first callback, full waveform, transport handoff and headphone signal against the original 16.67 ms cue limit.

The first attempt stopped before timed selection because the control bundle lacked its test resources. The matched runs use the same resources. The failed launch remains in `TestBuilds/r1372/missing-bundle`.

## Results

Each pair used the same cue offset, browser state and immediate Music reply. The second run order reversed the versions within each condition. Times for the first headphone buffer start at the cue deadline. Full waveform times start at selection.

| Condition | First headphone buffer, control | First headphone buffer, trial | First full waveform, control | First full waveform, trial |
| --- | ---: | ---: | ---: | ---: |
| Closed, 4 ms, pair 1 | 9.55 ms | 23.93 ms | 50.50 ms | 61.13 ms |
| Closed, 4 ms, pair 2 | 21.61 ms | 30.50 ms | 53.78 ms | 73.34 ms |
| Dismissal, 4 ms, pair 1 | 31.47 ms | 22.54 ms | 62.37 ms | 64.31 ms |
| Dismissal, 4 ms, pair 2 | 14.22 ms | 29.89 ms | 49.84 ms | 67.13 ms |
| Closed, 36 ms, pair 1 | 24.24 ms | 23.32 ms | 63.28 ms | 64.28 ms |
| Closed, 36 ms, pair 2 | 28.82 ms | 30.57 ms | 73.90 ms | 68.09 ms |
| Dismissal, 36 ms, pair 1 | 18.94 ms | 14.64 ms | 61.37 ms | 45.46 ms |
| Dismissal, 36 ms, pair 2 | 27.96 ms | 24.21 ms | 66.87 ms | 66.14 ms |

At 4 ms with the browser already closed, the first native cue waited 8.48 and 14.35 ms on the control. The trial waited 21.13 and 24.35 ms. All four commands arrived before the deck load request. The pending view mounted 9.38 and 7.57 ms later with the trial. Each first callback window contained one AppKit host layout pass, which used 1.33 to 2.13 ms more CPU in the trial. The measured host passes explain only part of the increase.

Across both offsets and browser states, first cues over 16.67 ms rose from six to seven of eight. Both versions had 12 late cues across 24 repeats. The worst repeat with the browser closed and a 4 ms deadline rose from 24.62 to 31.32 ms. The 36 ms dismissal pairs reached the first full waveform sooner and both first headphone buffers improved.

All 64 loads retained the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,227,904 stereo frames. Peak sampled PCM was 96 MiB on both versions. The stream reported zero read misses, missing frames and I/O errors.

## Decision

Keep the current track read. The trial isolated the waveform notification in the focused test. It delayed the first 4 ms cue and full waveform in both closed-browser run orders. The timed replay places most of the extra wait before the pending view mounts. It cannot identify which graph work accounts for that difference.

After restoring the current source, three focused Mac tests passed across five cases. The repository check reported the same ten historical absolute links as R1371.

`TestBuilds/r1372` holds the application patch, binaries, settings, raw logs and comparison checks. The reported freeze, physical touch and headphone response, and eight-hour acceptance remain open.

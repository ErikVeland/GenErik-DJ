# R1331 Separate cue command timing from headphone signal timing

[R1330](r1330-song-row-options.md) recorded five repeat cues where the headphone threshold lagged the new renderer target by 12.45 to 31.93 ms. Each was the third load in a fresh process and turned the cue on. Three crossed the threshold at the same output frame, 979,093, despite taking different times to reach that buffer.

The Mac replay now records the first headphone sample that differs from the previous cue state. It compares cue-on with silence and cue-off with the independent peer signal. It also records when the peer reference first meets the signal threshold. Each time marks the end of the buffer that contains the sample. The sample offset identifies its position in that buffer.

The existing signal threshold and full-block audio checks still run. The replay verifies the previous cue state before native acceptance. It checks that the first signal change and the first reference threshold both precede or coincide with the original output threshold. A final timestamp marks the first complete block that matches the requested output after that threshold.

The comparison uses the private R1235 mix, the four-second peer loop and 448 catalogue scroll steps. The cue is due 4 ms after selection. It compares ordinary dismissal with a saved catalogue refresh during dismissal. Both use immediate source replies and replies held for 100 ms. The worker renders 512-frame blocks at 48 kHz.

## Reproduced threshold delay

The third load in the second immediate-source refresh run reproduced the 979,093 threshold crossing. The command reached the native queue at 15.27 ms. The renderer reported the target and changed the first headphone sample at frame 977,408. That buffer completed at 19.55 ms. SwiftUI reported the cue at 26.54 ms.

The reference first crossed 0.0001 at frame 977,568, 160 samples into the target buffer. The trial's cue gain sweep occupied that buffer. The trial measured its first qualifying sample at frame 979,093, in a buffer that completed at 50.93 ms. That buffer matched the peer reference. The 31.38 ms threshold delay followed a change in the first sample of the target buffer.

The third load in the second held-source refresh run reached the same output threshold at 41.03 ms. The reference also first crossed the threshold at frame 979,093. The headphone signal had already changed in the target buffer at 20.11 ms.

The previous ordinary-dismissal trial had two extra late repeat cues with immediate source replies. Those deadline misses were already present in the buffer where the renderer first reported the new target.

## Control deadline

Each condition used two fresh processes. Each process made a first load and three repeat loads. The paired conditions reversed the order of ordinary dismissal and the refresh.

| Worst first-load time from the cue deadline | Immediate, ordinary | Held, ordinary | Immediate, refresh | Held, refresh |
| --- | ---: | ---: | ---: | ---: |
| Native command accepted | 12.53 ms | 13.84 ms | 20.44 ms | 22.23 ms |
| First buffer with a changed sample | 20.47 ms | 21.08 ms | 28.17 ms | 30.00 ms |
| SwiftUI reported the cue | 41.36 ms | 24.82 ms | 46.84 ms | 38.76 ms |

All 32 cues changed the first sample in the buffer with the new target. The time from native acceptance to the end of that buffer ranged from 0.10 to 10.11 ms. Five native submissions exceeded 16.67 ms, all with the catalogue refresh. The first changed buffer and the threshold each exceeded 16.67 ms in 24 of 32 loads, including all eight first loads.

All 16 held-source cues changed before the source reply. The latest changed buffer ended 33.95 ms after selection. The earliest held reply came at 100.33 ms. This places the observed delay in the selection and render window before source opening.

## Verification scope

Four focused Release tests passed. All 32 private mix loads preserved the opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 8,301,568 frames against the independent peer loop. The longest scheduled render interval was 13.32 ms. The stream counters recorded zero read misses, missing frames and I/O errors.

`TestBuilds/r1331` holds the test source patch, binary and fixture digests, and timed run logs. The measurements come from software buffers on the Mac. Physical output, the original freeze and the eight-hour A10X set remain open.

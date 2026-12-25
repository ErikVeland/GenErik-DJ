# R1647 · Check repeated mounted playlist loads and memory

The earlier [512-load Mac replay](r1440-sustained-clocked-replay.md) used the earlier selection route. This check uses the mounted native playlist and the current waveform retention rules from `2521fa8a`.

One Mac Release process loads the authorised 64-minute R1235 mix 192 times. It first scrolls the catalogue 448 steps. It selects the saved playlist occurrence, sets the browser to 346 points and uses the mounted Load slider. Music replies immediately from the local file. The peer deck keeps its four-second emergency loop.

The network-denied replay schedules Cue with a 4 ms delay before slider release. It checks the first changed headphone buffer against 16.67 ms with 512-frame audio blocks. It records native source opening, main-thread layout, waveform mount and transport commit. A separate process samples physical footprint and resident memory every two seconds.

The first load begins in a new process. The Mac file cache can still contain the recording. Each later load reuses the same mounted session.

## Audio and waveform

All 192 loads reopened 388,443 waveform bins, 168 sections and eight cues. The saved rhythm, grid and corrected key matched on every load. The peer matched 11,798,016 stereo frames with zero stream faults. All 4,251 headphone buffers checked after the fade matched.

The longest software render interval was 13.50 ms. The highest render CPU time was 0.305 ms. Stream allocations peaked at 96 MiB and fell to zero at shutdown. Both the playback controller and model released.

## Worst times through the replay

Cue time starts at its scheduled time. Full waveform and transport times start at selection. The display interval covers selection through transport commit. All times are in milliseconds.

| Loads | First changed Cue buffer | Display interval | Full waveform mount | Transport commit |
| --- | ---: | ---: | ---: | ---: |
| 1 | 27.82 | 23.89 | 60.38 | 66.55 |
| 2–48 | 58.15 | 55.20 | 72.34 | 91.85 |
| 49–96 | 57.49 | 56.94 | 69.41 | 91.30 |
| 97–144 | 55.60 | 53.42 | 66.81 | 95.31 |
| 145–192 | 58.12 | 55.56 | 69.86 | 91.04 |

All 192 Cue handlers and first changed buffers missed the limit. On 159 loads, the Cue budget had expired before the first host layout. Two host layouts finished before Cue on every load. Subtracting their measured durations still leaves all 192 buffers above the limit when other intervals stay fixed.

On the slowest Cue, the browser close returned 3.15 ms after selection. The pending deck mounted at 29.73 ms, after 29.35 ms of main-thread CPU. The opening worker resumed at 5.40 ms, and the main actor received its result at 56.78 ms. The Cue worker woke 0.54 ms after its scheduled time and waited another 48.07 ms for the main-thread handler.

The same main-thread interval can delay both Cue and delivery of an already prepared source. Use the browser close and pending deck mount to bound the next trace. The earlier [isolated close](r1639-isolated-browser-dismissal.md) also reproduced late Cue before the incoming load started.

## Process memory

The sampler recorded 124 values over 246.40 seconds. The kernel reported a peak physical footprint of 559.74 MiB during startup. The table starts after the first 25 seconds.

| Elapsed seconds | Median physical footprint | Peak sampled footprint | Median resident memory |
| --- | ---: | ---: | ---: |
| 25.00–80.35 | 469.26 MiB | 479.64 MiB | 425.90 MiB |
| 80.35–135.70 | 461.05 MiB | 475.08 MiB | 426.50 MiB |
| 135.70–191.05 | 456.81 MiB | 466.97 MiB | 426.80 MiB |
| 191.05–246.40 | 455.85 MiB | 467.10 MiB | 426.90 MiB |

Median physical footprint fell in every window. Median resident memory rose by 1.00 MiB from the first window to the last. These samples cover the Mac test process and its offscreen window.

`TestBuilds/r1647` holds the fixture and executable checks, phase timings, process samples and replay log. The reported freeze, physical A10X response and eight-hour set remain open.

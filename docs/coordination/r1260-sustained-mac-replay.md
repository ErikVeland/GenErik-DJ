# R1260 · Sustained Mac replay

The Mac ran 512 loads in one process over 7 minutes 36 seconds. Each load used the private 64-minute mix while the other deck played a four-second loop. The replay opened the saved library with 6,036 recordings, 7,208 entries and 69 playlists. It used an expanded offscreen window, scheduled layout and a 100 ms hold on the source reply. The simulated cue fell 106, 109, 112 or 115 ms after selection, depending on the repeat.

All 512 loads opened the matching audio, kept the peer loop and showed the full waveform, 168 saved sections and eight saved cues. The renderer recorded zero read misses, missing frames and I/O errors across 52,290 offline blocks, including pre-roll. Shutdown released the stream buffers, playback controller and model.

## Process memory

A separate process took 228 samples at two-second intervals. The kernel recorded a peak physical footprint of 661.97 MiB. Sampled resident memory peaked at 548.20 MiB. Both peaks occurred at startup.

| Elapsed seconds | Median physical footprint | Maximum sampled footprint | Median resident memory |
| --- | ---: | ---: | ---: |
| 12–123 | 472.66 MiB | 639.95 MiB | 409.95 MiB |
| 123–233 | 458.53 MiB | 487.49 MiB | 410.89 MiB |
| 233–344 | 459.72 MiB | 493.08 MiB | 412.22 MiB |
| 344–455 | 456.59 MiB | 488.88 MiB | 413.30 MiB |

The median physical footprint stayed between 456.59 and 459.72 MiB in the last three windows. Median resident memory rose 3.35 MiB from the first window to the last. The measurements cover the Mac test runner and the offscreen interface.

## Queue and cue timing

| Loads | Worst queue gap through saved writes | Gaps over 16.67 ms | Worst cue response | Cues over 16.67 ms | Worst selection to transport commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 22.38 ms | 1 of 1 | 5.67 ms | 0 of 1 | 151.59 ms |
| 2–128 | 19.25 ms | 70 of 127 | 16.11 ms | 0 of 127 | 146.85 ms |
| 129–256 | 19.22 ms | 55 of 128 | 18.01 ms | 3 of 128 | 146.37 ms |
| 257–384 | 20.69 ms | 54 of 128 | 19.45 ms | 3 of 128 | 151.77 ms |
| 385–512 | 19.88 ms | 28 of 128 | 18.86 ms | 1 of 128 | 144.49 ms |

All seven late cue handlers ran after the load request. Five ran after the transport request. On load 315, the load request came at 111.26 ms after selection and the cue fell due at 111.98 ms. The transport request came at 124.80 ms and the cue handler ran at 125.01 ms. The observer saw the update at 131.42 ms. The main queue gap from 104.30 to 124.99 ms included both requests.

On load 162, the cue fell due at 108.98 ms and its handler ran at 121.16 ms. The longest measured queue gap for that load began at selection and ended before the cue fell due. The replay now also reports the timer interval that contains the cue deadline. The log identifies intervals that start at selection or end when saved writes finish. Each interval measures callback timing with the 8 ms timer and the test's boundaries.

## Scope and evidence

The 512-load run used `8b9ac7ba` and the same replay binary as the final R1259 control. Four focused tests passed after the cue diagnostic change. A second run checked 16 real mix loads. Each reported interval contained its cue deadline. Seven cue handlers ran in their deadline interval and nine ran after it. The change affects the replay test only.

The Mac used one mix and one peer loop with simulated input. The 13-second freeze and the eight-hour A10X set remain unverified. The iPad hold continues.

`TestBuilds/r1260` holds the binary digests, replay logs, memory samples, chart and scripts.

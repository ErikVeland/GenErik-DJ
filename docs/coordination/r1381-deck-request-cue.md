# R1381 Measure cue response from the deck request

[R1380](r1380-section-editor-observation.md) found a late first headphone cue after the first main-queue callback. This check separates the wait before the deck request from the wait before transport starts.

## Fixed cue deadline

The Mac Time Profiler captures use the R1379 Release executable, the private 64-minute mix and a four-second peer loop. Each process walks 448 catalogue steps, then makes one first load and three repeats. Both run orders compare the closed and partly open browser. The cue falls due 48 ms after selection. The response limit stays at 16.67 ms with 512 frames per buffer.

| Browser at selection | First callback range | First deck request to transport | Repeat deck request to transport | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Closed | 25.90 to 27.45 ms | 28.69 to 29.95 ms | 16.29 to 19.55 ms | 1/8 |
| Partly open | 39.92 to 43.27 ms | 21.00 to 21.61 ms | 11.23 to 14.49 ms | 4/8 |

With the partly open browser, the first callback took longer and the later deck-to-transport interval was shorter in both orders. All eight partly open cues fell due between the deck and transport requests. Only two closed-browser cues fell in that interval. Three fell between the transport request and waveform mount, and three fell after mount.

SwiftUI graph work or Core Animation commits appeared in 265 of 268 main-thread samples between the deck and transport requests. These samples exclude 0.5 ms at each interval boundary. They locate the wait in the view update and layer commit. The contributing view still needs isolation.

All 16 profiled loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The software master matched 3,830,272 peer frames. The stream recorded zero read misses, missing frames and I/O errors.

## Cue relative to the deck request

The Mac replay can now schedule the cue from the recorded deck request for the active load owner. It uses the same dispatch and audio verification as the selection-based cue. The replay checks the due time against the stored stage and reports the time to arm the cue. The existing selection and commit schedules remain available.

Both run orders use `TDJ_MIX_REPLAY_CUE_AFTER_DECK_REQUEST_MS=5`. The cue fell due between the deck and transport requests on all 16 loads. The test armed every cue within 0.03 ms of the deck request. Every native cue reached the playback queue within 0.12 ms after the transport request.

| Browser at selection | First deck request to transport | Worst first headphone response | Worst repeat headphone response | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Closed | 29.07 to 29.44 ms | 30.50 ms | 22.42 ms | 6/8 |
| Partly open | 21.58 to 21.69 ms | 25.62 ms | 16.06 ms | 2/8 |

The fixed 48 ms cue missed more often from the partly open browser. With the cue in the same deck phase, the closed browser missed more often. Keep both schedules in performance comparisons. The selection-based cue measures response from the user action. The deck-based cue isolates the later update.

## Verification

Five focused Mac tests passed across six cases. They cover both stage anchors, duplicate stage events, an unknown owner and existing cue schedules. The iOS SDK parsed the changed source. The earlier selection and commit modes passed their audio and waveform checks across another eight loads. They recorded three and one late cues, respectively.

All 40 loads kept the exact source opening and showed 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 9,563,648 stereo frames with zero stream read misses, missing frames and I/O errors. The reported freeze and physical A10X response remain open.

`TestBuilds/r1381` holds the source patch, executable and fixture digests, run settings, traces and detailed replay output.

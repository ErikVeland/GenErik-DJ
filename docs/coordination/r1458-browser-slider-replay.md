# R1458 · Replay a load through the mounted browser slider

The direct Music replay starts at the model command. The Mac replay can now drag and release the mounted Load slider in the partly open tablet browser. The slider selects Deck A before the model dismisses the browser.

The test orders an offscreen, non-key window so AppKit can route events to it. The first offscreen probe left the window unordered and received no load action. The replay sends mouse events to its own window.

Use `TDJ_MIX_REPLAY_SLIDER_ROUTE=gesture` for the slider route or `command` for the direct detail command. Both routes use the same window, highlighted Music row and wait before the load.

The first slider replay loaded the private 64-minute mix. It closed the browser and restored 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 207,872 stereo frames. Both focused replay helper tests passed.

## Paired replay on `9e597063`

Both routes walked 448 catalogue steps, then ran one first load and three repeats. The peer deck played its four-second loop. The cue fell due 4 ms after the input. The 512-frame software buffer and 16.67 ms cue limit stayed in force.

Slider release reached model selection in 0.40 to 0.95 ms. The direct command took 0.03 to 0.08 ms. Display gaps below measure the interval from input dispatch to transport commit. Each cell gives the command followed by the slider. All times are in milliseconds.

| Run order | First display gap | Longest repeat display gap | First headphone buffer | Longest repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Command first | 30.34 to 38.69 | 39.40 to 44.69 | 22.52 to 42.31 | 44.79 to 51.65 |
| Slider first | 33.53 to 32.86 | 36.29 to 42.62 | 32.13 to 29.17 | 39.42 to 41.41 |

All 16 loads reopened the exact source, full waveform, 168 sections and eight cues. The peer matched 4,135,424 stereo frames with zero streaming faults. All 16 early headphone buffers missed the limit.

The longest repeat display gaps grew by 5.29 and 6.33 ms. They still grew by 4.41 and 5.78 ms when measured from model selection. First-load timing changed direction between run orders.

A separate slider replay sent detail and overview contacts before transport accepted the incoming load. Both checks preserved the outgoing playhead. The peer matched another 262,144 stereo frames across two loads.

## Combined replay on build 421 source

The replay ran again after the waveform throw and catalogue changes in `665e7f24`. Five focused tests passed, including handoff ownership and throw physics in both directions.

| Run order | First display gap | Longest repeat display gap | First headphone buffer | Longest repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Command first | 33.86 to 31.20 | 46.79 to 43.89 | 37.02 to 37.57 | 47.55 to 45.39 |
| Slider first | 30.54 to 39.09 | 44.40 to 41.44 | 34.55 to 35.65 | 46.68 to 55.45 |

Slider release reached model selection within 0.82 ms. The longest repeat display gaps shortened by 2.90 and 2.96 ms. Repeat results changed direction between the two tested source revisions. All 16 early headphone buffers still missed the limit.

All 18 loads kept the exact source, full waveform, 168 sections and eight cues. The peer matched 4,388,352 stereo frames. The detail and overview contact checks again kept the outgoing playhead fixed. The reported freeze, early cue deadline and physical A10X response remain open.

The local evidence in `TestBuilds/r1458` includes the source and executable digests, settings, both paired comparisons and contact checks.

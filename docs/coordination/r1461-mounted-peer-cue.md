# R1461 · Replay the headphone button during browser dismissal

The mounted Load slider replay invokes the headphone cue on the model. This skips hit testing and the button action. In R1460, the direct cue waited up to 43.34 ms between the worker wake and the main-thread handler. Native submission then took at most 0.007 ms. [R1460](r1460-exact-height-waveform-reuse.md)

The new replay opens the utility strip on the playing deck. It sends a press and release to the headphone button. Both routes use the same enabled button and the same cue schedule. The replay sends mouse events to a fixed 1112 × 774 AppKit window. The cue uses the closed layout after the mounted Load slider releases.

The clocked comparison verifies the first native command and its effect on the headphone signal. It also compares the master against a separate render of the four-second peer loop.

## Clocked Mac results

Each process walks 448 catalogue steps. It loads the R1235 mix once, then makes three repeat loads. The headphone cue is due 4 ms after selection. The replay measures the first changed 512-frame headphone buffer against the 16.67 ms limit.

The comparison ran both orders for each browser position on R1460 source (`4ea2d6b8`). Times are milliseconds. The first buffer column gives the two first-load results. The worst repeat column covers the other six loads in that row.

| Browser | Cue route | Worker wake to handler | Handler to native | First headphone buffer | Worst repeat buffer | Late buffers |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Partly open | Direct command | 26.68–40.82 | 0.003–0.006 | 38.58, 48.31 | 47.26 | 8/8 |
| Partly open | Mounted button | 21.20–40.21 | 3.07–3.81 | 39.52, 37.56 | 52.49 | 8/8 |
| Expanded | Direct command | 11.73–21.47 | 0.003–0.007 | 12.71, 27.81 | 38.52 | 6/8 |
| Expanded | Mounted button | 17.28–21.75 | 3.57–4.33 | 28.15, 32.55 | 38.45 | 8/8 |

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer master matched 8,364,032 stereo frames with zero streaming faults. The mounted route added 3.07 to 4.33 ms between its callback and native acceptance. Most of the delay still came before the input handler. Keep the mounted route for comparisons of browser dismissal.

## Build 422 source check

Four focused timing checks passed on both source revisions. The recheck used build 422 source (`6546ee2d`) with the replay change. All eight mounted-button loads passed the source and preparation checks. The peer master matched 2,122,752 stereo frames with zero streaming faults. All eight headphone buffers missed 16.67 ms. The worst repeat took 51.57 ms with the browser partly open and 34.93 ms with it expanded.

Run the comparison with `TDJ_MIX_REPLAY_CUE_ROUTE=button` or `TDJ_MIX_REPLAY_CUE_ROUTE=command`. Both cases require the mounted Load slider, tablet layout and the clocked selection cue on the main queue. The early cue deadline, reported freeze and physical A10X response remain open.

Local evidence in `TestBuilds/r1461` includes both source revisions, executable digests, the offscreen button check, replay logs and phase summaries.

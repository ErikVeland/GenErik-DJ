# R1412 Compare cue delivery during browser dismissal

[R1397](r1397-cue-render-boundary.md) found that the renderer applied each headphone cue in the first callback after the native queue accepted it. This replay checks whether the path to the main-thread handler affects the wait when a track loads.

The same Mac test executable delivers the cue through three routes. The first schedules directly on the main dispatch queue. The second wakes a worker which then sends the cue to the main dispatch queue. The third uses the same worker to send the cue to the main run loop in its common modes. Each route uses the existing headphone control. The replay records the worker, main thread and native queue timestamps.

## Private mix replay

Each process walks the same 448 catalogue steps and loads the 64-minute R1235 mix once, then repeats the load three times. The other deck keeps its four-second loop. Music replies immediately. The cue is due 4 ms after selection. The replay uses the existing 16.67 ms limit and 512-frame software buffers.

Each route ran twice with the browser partly open and twice with it closed. The second run reversed the route order. A first load means the first selection in a fresh process. The system file cache can stay warm across processes.

| Browser and cue route | First / repeat selection callback | First / repeat native cue | First / repeat headphone buffer | Late native / headphone |
| --- | ---: | ---: | ---: | ---: |
| Partly open, main dispatch | 37.74 / 41.54 ms | 33.58 / 37.36 ms | 42.20 / 45.76 ms | 8/8 / 8/8 |
| Partly open, worker to dispatch | 41.78 / 44.42 ms | 37.68 / 40.24 ms | 48.37 / 42.53 ms | 8/8 / 8/8 |
| Partly open, worker to run loop | 40.53 / 44.02 ms | 36.28 / 39.74 ms | 40.68 / 46.94 ms | 8/8 / 8/8 |
| Closed, main dispatch | 26.11 / 25.94 ms | 21.95 / 21.74 ms | 23.47 / 29.94 ms | 4/8 / 7/8 |
| Closed, worker to dispatch | 27.81 / 28.75 ms | 23.60 / 24.53 ms | 28.06 / 31.68 ms | 8/8 / 8/8 |
| Closed, worker to run loop | 26.24 / 25.63 ms | 21.90 / 21.27 ms | 31.55 / 30.35 ms | 4/8 / 6/8 |

The times are the maxima for each load group. Selection callback times start at selection. Native cue and headphone buffer times start at the cue deadline.

With the browser partly open, the scheduled selection callback arrived after 31.15 to 44.42 ms. With it closed, it arrived after 10.19 to 28.75 ms. The main thread spent at least 96% of the partly open callback interval on CPU work. The longest worker wake delay across all loads was 1.05 ms. Once the main-thread handler started, native acceptance took less than 0.01 ms on every load.

All 24 partly open cues were late at native acceptance, across all three routes. The first callback after acceptance took every command in all 48 loads. The evidence places the partly open delay before the handler, during selection and layout.

All 48 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 11,479,040 stereo frames with zero read misses, missing frames or I/O errors. One partly open worker run recorded an 18.90 ms software render gap.

## Verification scope

Six focused timing cases passed. This change adds a Mac replay route. The reported freeze, physical touch response and eight-hour A10X acceptance remain open. `TestBuilds/r1412` holds the executable and fixture digests, timing logs and source patch. It also holds the first compile failure and the check for the corrected Core Foundation mode argument. The repository check found the same ten historical broken links.

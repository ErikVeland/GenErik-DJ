# R1436 · Retain the closed deck utility strip during Music loads

The [handoff layer trace](r1430-handoff-layer-activity.md) sampled utility strip construction between the deck and transport requests. This trial keeps the closed strip mounted when a deck is empty or waiting for the incoming track. It hides the strip, turns off touch and accessibility actions, and removes its front-screen swipe protection while the track is unavailable.

## Replay and render checks

The Mac walks 448 catalogue steps before loading the 64-minute R1235 mix. Each process makes one first load and three repeats while deck B plays a four-second loop. The Music provider replies immediately. A headphone cue falls due 4 ms after selection or 5 ms after the deck request. The test retains the 512-frame buffer and 16.67 ms cue limit. Each browser position and cue schedule runs in both build orders.

The separate layer inventory uses the closed browser and the cue tied to the deck request. It samples one host layout pass during each handoff. The first load adds 56 workspace layers on the current code and 51 on the trial. The repeats add 19 and 14 respectively. The two new paint and gradient layers at the utility handle bounds become one retained paint layer marked for display. The first hotcue row still adds nine backing layers in each run.

Thirteen focused cases passed for queued Play, replacement, browser resize and waveform geometry. Seven render cases passed on both builds. Of the 30 image pairs, 22 matched byte for byte. Eight hosted captures differed by at most two 8-bit channel steps. The empty deck and pending header captures matched.

## Timing

The table gives the slowest result in each group, with the current code followed by the trial. Waveform times start at selection. Headphone buffer times start at the cue deadline.

| Browser and cue | First full waveform | First headphone buffer | Repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: |
| Closed, deck request | 74.44 → 71.73 ms | 25.83 → 32.10 ms | 22.74 → 17.90 ms | 7/8 → 4/8 |
| Partly open, deck request | 76.54 → 73.72 ms | 19.71 → 20.10 ms | 17.99 → 15.43 ms | 5/8 → 2/8 |
| Closed, selection | 74.03 → 74.61 ms | 24.79 → 34.08 ms | 32.87 → 30.51 ms | 16/16 → 14/16 |
| Partly open, selection | 80.46 → 78.87 ms | 45.64 → 41.56 ms | 48.76 → 44.71 ms | 8/8 → 8/8 |

All four deck-request pairs reached the first full waveform sooner. Across those pairs, late buffers fell from 12 to six. With the browser closed and the cue due at selection, the first buffer finished later in three of four pairs. The slowest first callback in that group rose from 27.01 to 30.19 ms.

## Decision

Keep the current strip. The shorter handoff was repeatable. The first cue regressions with the browser closed rule out mounting the hidden strip for an empty deck. The archived stack showed the compact control builder during strip construction. Measure whether separating that builder from the closed handle reduces handoff work.

All 80 timed loads and eight layer-inventory loads kept the exact file opening, 388,443 waveform bins, 168 sections and eight cues. They matched 21,043,200 peer stereo frames. Streaming recorded zero read misses, missing frames and I/O errors. In the timing runs, the longest software render gap was 17.82 ms on the current code and 13.32 ms on the trial.

The iOS SDK parsed the trial Swift file. `TestBuilds/r1436` holds the patch against `b3f1de15`, executable and fixture digests, settings, render captures, layer inventory and timing logs. The reported freeze and physical A10X response remain open.

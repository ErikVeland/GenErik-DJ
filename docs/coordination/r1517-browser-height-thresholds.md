# R1517 · Compare browser and deck layout thresholds

The [R1516 replays](r1516-dismissal-layer-activity.md) found a slower dismissal when the same playlist started partly open. This comparison checks nearby layout thresholds on the same 1,112 × 774-point Mac replay window.

The capture gives the dock 692 points with the browser closed. At a 252-point browser height, the dock has exactly its 440-point minimum. At 254 points, both deck interiors reach 200 points. The deck expansion factor reaches its limit at that height. The browser search bar takes 56 points. At a 262-point browser height, the detail pane has the 206 points the tall Load slider needs.

The replay accepts a partial browser height through `TDJ_MIX_REPLAY_PARTIAL_HEIGHT`. It checks the settled height before sending the mounted Load gesture. It can now use the compact slider. The app uses the same layout and load paths in every run.

| Pair | Browser heights | Dock at start | Mounted Load slider |
| --- | --- | --- | --- |
| Initial dock comparison | 248 and 256 points | Fits at 248, scrolls at 256 | Compact at both heights |
| Slider | 258 and 266 points | Scrolls at both heights | Compact at 258, tall at 266 |
| Dock recheck | 250 and 253 points | Fits at 250, scrolls at 253 | Compact at both heights |
| Deck expansion recheck | 253 and 256 points | Scrolls at both heights | Compact at both heights |

Each process takes 448 catalogue steps and opens the same 208-entry playlist. It loads the private R1235 mix once and repeats three times beside the same four-second loop. Music replies immediately. The cue is due 4 ms after the replay sends the Load gesture. The software buffer has 512 frames and the cue limit is 16.67 ms.

Each height runs first and second within its pair. Separate inventory runs sample the model layers after layout. The inventory adds work, so the ordinary runs supply the timing comparison.

Seven focused Mac Release tests passed. They cover browser close and ownership, the hidden deck layout and the cue timing origin. The replay checks each custom height and records which slider it used.

## Timed loads

Each cell gives the first load and the worst repeat for that measure. Values are higher height minus lower height in milliseconds. The display gap covers selection through transport commit.

| Heights and order | Selection to first layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| 248 to 256, lower first | −0.66 / +6.82 | −0.50 / +2.75 | −3.95 / +4.14 | 0.00 / +2.10 |
| 248 to 256, higher first | −2.52 / +1.49 | −2.26 / +0.45 | −8.42 / +4.59 | −1.30 / +8.62 |
| 258 to 266, higher first | +2.07 / +0.02 | −4.15 / +1.11 | +0.71 / +2.98 | +6.12 / −1.33 |
| 258 to 266, lower first | −0.15 / −0.38 | +2.34 / +7.39 | +0.03 / +6.13 | −3.38 / −0.39 |

At 256 points, the slowest repeat cue handler waited 3.70 to 7.23 ms longer than at 248. The first cue arrived sooner in both orders. This pair crosses both the dock and deck thresholds. At the slider threshold, the worst repeat wait for first layout changed by less than 0.4 ms. The worst repeat headphone buffer still finished later in both orders.

All 32 threshold cues exceeded 16.67 ms. The peer audio matched all 8,500,224 stereo frames. The replays kept the exact recording, 388,443 waveform bins, 168 sections and eight cues, with zero stream faults. The original 346-point and 692-point presets also completed through the same executable.

## Layer inventory

The first layout marked eight dock paint layers, six dock drawing layers and six lower workspace drawing layers for display. The counts matched at all four initial heights, including across the slider threshold. No hidden pad labels appeared in those samples. The partly open 346-point case in R1516 marked 16 hidden labels on repeats.

## Tighter dock and deck recheck

For the recheck, the run order was 250, 253 and 256 points, then 256, 253 and 250. The deck interiors start at 202, 200.5 and 199 points respectively. All three heights use the compact slider. The 250-to-253 comparison crosses the dock threshold. The 253-to-256 comparison crosses the deck expansion limit with dock scrolling enabled at both heights.

| Heights and order | Selection to first layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| 250 to 253, lower first | +9.97 / −0.88 | +6.96 / −1.26 | +13.10 / −3.68 | +12.67 / +3.78 |
| 250 to 253, higher first | +0.96 / −0.41 | +10.90 / +5.19 | −5.15 / −3.44 | −1.70 / +0.99 |
| 253 to 256, lower first | −1.19 / +0.05 | −0.25 / +2.33 | −4.14 / −1.40 | −2.64 / −9.44 |
| 253 to 256, higher first | −3.98 / +3.79 | −8.98 / +4.65 | −4.75 / +4.30 | −3.44 / +4.42 |

The tighter dock comparison lengthened the first cue in both orders. The worst repeat display gap shortened by 3.44 to 3.68 ms. This reverses the repeat display result from 248 to 256 points. Across the deck expansion limit, the worst repeat cue took longer in both orders. The display gap and waveform timings varied.

The 24 recheck loads matched all 6,383,104 peer stereo frames. The 16 separate inventory loads matched another 4,238,336 frames. Both checks preserved the verified waveform, sections and cues. Streaming recorded zero faults.

## Dock trace

Time Profiler sampled another four loads at each height. SwiftUI graph work appeared in 674 of 724 running samples before first layout at 250 points. It appeared in 711 of 759 at 253 points. Both traces included 11 scroll-view samples in that interval. Every running sample from layout return to cue entry included a Core Animation commit. That was 138 samples at 250 points and 142 samples at 253 points.

The profiled first cue arrived 2.64 ms sooner at 253 points. The slowest repeat cue took 9.36 ms longer. These profiled timings differ from the ordinary pairs. The profiles show similar work on both sides of the boundary.

## Decision

Keep custom start heights and both mounted slider sizes in the replay. The measurements separate the dock, deck expansion and slider thresholds. They support measuring the full resize interval before choosing a control to optimise.

All 88 mounted loads matched 23,353,856 peer stereo frames. All 88 cues exceeded the 16.67 ms limit. The reported freeze and physical A10X response remain open. `TestBuilds/r1517` holds the exact patch, binary digest, settings, logs, inventories and traces.

# R1516 · Locate layer activity at two browser heights

The [R1515 traces](r1515-measured-deck-height.md) found SwiftUI graph work before the first host layout. Every running sample from layout return to the cue handler included a Core Animation commit. The [older layer inventory](r1430-handoff-layer-activity.md) found redraws on the dock before the callback when the browser started partly open.

This check uses the app and test source on current main at `174fe938`. The archived executable from `1cf1937d` has the same source under `Replica`. The comparison uses the same 208-entry playlist and private R1235 mix at both heights. Each process walks 448 catalogue steps and loads the mix once, then repeats the load three times. The other deck plays a four-second loop.

The partly open browser starts at 346 points. The expanded browser starts at 692 points, with the deck pair held in its hidden layout. The replay starts the headphone cue schedule when it sends the Load gesture. The cue falls due 4 ms later. The software buffer has 512 frames and the cue limit is 16.67 ms.

The ordinary replays measure timing. Separate replays enable the existing layer inventory and sample model layers after each host layout. The inventory measures layers marked for display and records new layer identities. It cannot measure the time each layer takes to draw or when the iPad presents a frame.

## Current main at both heights

Each cell gives the first load and the worst repeat in milliseconds. The selection clock starts when the app accepts the load. The cue clock starts at the scheduled cue time.

| Height and order | Selection to first host layout | Headphone cue | Full waveform |
| --- | ---: | ---: | ---: |
| Partly open, first | 31.23 / 28.94 | 52.45 / 47.55 | 84.65 / 63.88 |
| Expanded, second | 18.35 / 19.82 | 25.11 / 40.69 | 66.09 / 51.41 |
| Expanded, first | 21.93 / 19.69 | 33.04 / 37.27 | 72.62 / 52.90 |
| Partly open, second | 22.34 / 27.98 | 38.34 / 43.40 | 72.27 / 60.45 |

The expanded browser shortened the worst repeat layout wait by 8.29 to 9.12 ms. It brought the slowest repeat cue forward by 6.13 to 6.86 ms. The first cue also arrived sooner in both orders. All 16 cues exceeded 16.67 ms.

The expanded browser cut 1.58 to 3.26 ms from layout return to cue entry across all eight load pairs. The provider returned on its worker within about 2 ms of selection at both heights.

Each inventory load recorded one layout sample before the cue handler. The table counts existing model layers marked for display in that sample.

| Layer location and type | Partly open, per load | Expanded, per load |
| --- | ---: | ---: |
| Dock paint layers | 8 | 0 |
| Dock drawing layers | 6 | 0 |
| Lower workspace drawing layers | 6 | 0 |
| Hidden pad labels on first load | 0 | 0 |
| Hidden pad labels on repeats | 16 | 0 |

The hidden drawing layers match the number and name bounds of the eight saved pads. The first load has no outgoing pad labels. The dock paint and drawing layers account for part of the visible resize work. The layer samples show a separate set of updates even when the incoming pad row has zero opacity.

The 32 ordinary and inventory loads matched all 8,475,136 peer stereo frames. They restored 388,443 waveform bins, 168 sections and eight cues with zero stream faults.

## Immediate-reply trace

Time Profiler sampled four further loads at each height. The table counts running main-thread samples. Categories can overlap.

| Interval and stack | Partly open | Expanded |
| --- | ---: | ---: |
| Selection to first layout, SwiftUI graph updates | 839 / 894 | 607 / 643 |
| Selection to first layout, waveform raster resize | 22 / 894 | 0 / 643 |
| Layout return to cue handler, Core Animation commit | 182 / 182 | 68 / 68 |

The expanded path reduced the number of running samples in both intervals. SwiftUI graph updates still occupied about 94% of the samples before first layout at both heights. The layers marked for display locate work during the resize. The trace does not assign the extra commit time to individual layers.

The eight profiled loads matched another 2,123,264 peer stereo frames. All eight cues exceeded the limit. The first profiler attempt omitted its recording options file. Its replay passed. The retry supplied the file and captured both traces.

## Hidden pad height trial

The trial keeps the last visible height for the row inside the hidden compositing group. The outer row still takes the height allocated by the deck. The same input gate hides the controls and cancels contacts during Music selection. The iOS SDK parsed both changed views.

Five focused Mac Release tests passed. They cover the empty and pending waveform geometry, held-pad cancellation, the dismissal owner and exact-height waveform reuse.

The trial still marked 16 hidden pad labels for display in all six repeats. Their sampled bounds matched the control. The dock and lower drawing layer counts also matched. The eight trial loads matched another 2,119,680 peer stereo frames with zero stream faults.

Archive the trial. The retained row height did not remove the redraw marks seen when the deck pair resizes. The sampled bounds locate the marks. They do not establish that Core Animation paints those hidden labels. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1516` holds the trial patch, binary digest, settings, replay logs, layer inventories and profiles.

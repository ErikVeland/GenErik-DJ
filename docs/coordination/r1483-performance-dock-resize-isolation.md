# R1483 · Isolate the performance dock during browser dismissal

[R1482](r1482-deck-resize-phases.md) found SwiftUI scroll sizing in the partly open resize. The Mac replay isolates the rail while it exercises the same deck and browser geometry with the same native playlist.

The temporary Mac build uses source `6b003e4e` with three rail conditions. Normal uses the current rail geometry. Fixed clips the full-height rail to the current deck area. Omitted leaves the same space clear of controls. The replay disables rail input in all three conditions. The mounted slider and peer headphone button operate outside the rail.

Each process walks 448 catalogue steps and uses the mounted slider to load the private R1235 mix from the same 208-entry playlist. The browser starts at 346 points. Each process tests one first load and three repeats. The cue falls due 4 ms after the input and Music holds the reply for 100 ms. The peer plays a four-second loop. The renderer uses 512-frame blocks and the existing 16.67 ms cue deadline.

Two passes test the three conditions in reverse order. Time Profiler captures one additional replay per condition.

In the first attempt, the fixed rail intercepted the Load slider outside its visible clip. The replay kept the failed run and repeated the comparison with rail input disabled.

## Viewport check

The separate layout fixture verified each rail condition in landscape and portrait. In the 1,112-point landscape window, the normal rail had a 346-point viewport and 440 points of content when partly open. The fixed rail kept its 692-point viewport and content height behind the 346-point clip. The omitted condition had no rail scroll view.

After dismissal, the normal and fixed workspace captures matched pixel for pixel in both orientations. The real mix supplies the timed runs below.

## Timed playlist loads

All times are milliseconds. The positioning step moves the expanded browser to the partly open height before the slider touch. It includes a host layout call. The cue timings measure the first change in the headphone signal.

| Order and rail | Worst positioning step | First host layout starts | First cue | Worst repeat cue | First full loaded waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Forward, normal | 44.15 | 23.80 | 40.80 | 58.11 | 117.60 |
| Forward, fixed | 46.84 | 29.30 | 37.29 | 50.31 | 118.38 |
| Forward, omitted | 41.72 | 27.79 | 39.48 | 44.18 | 123.19 |
| Reverse, omitted | 37.52 | 33.94 | 43.90 | 49.72 | 120.83 |
| Reverse, fixed | 42.46 | 35.58 | 48.80 | 49.38 | 122.17 |
| Reverse, normal | 44.09 | 42.65 | 59.84 | 48.71 | 118.52 |

Without the rail, the worst positioning step still took 37.52 to 41.72 ms. The first cue arrived 1.32 and 15.94 ms sooner. With the fixed rail it arrived 3.51 and 11.04 ms sooner. Both variants delayed the slowest repeat cue in the reverse order. The first full loaded waveform mounted later in both orders for both variants.

All 24 timed loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer matched 6,386,176 stereo frames with zero streaming faults.

## CPU samples

Time Profiler recorded one four-load process per rail condition. The replay signposts align the trace clock with the browser positioning and load phases. The counts use running main-thread samples and omit 0.5 ms at each boundary. One stack can count in more than one group.

| Interval and stack family | Normal rail | Fixed rail | Omitted rail |
| --- | ---: | ---: | ---: |
| Positioning before selection, SwiftUI graph flush | 1,150 / 1,410 | 992 / 1,219 | 1,025 / 1,250 |
| Positioning before selection, scroll view work | 346 / 1,410 | 303 / 1,219 | 309 / 1,250 |
| Selection to first host layout, scroll view work | 106 / 1,181 | 85 / 1,083 | 82 / 1,049 |
| Host layout return to cue handler, Core Animation commit | 202 / 202 | 138 / 138 | 135 / 135 |

Scroll view work occupied about a quarter of the positioning samples in all three conditions. The rail accounts for part of the delay. Most of the resize and a similar share of scroll work remain when the rail is absent. During selection, one surviving stack included the peer utility strip’s `DeckActionPane` and its `ViewThatFits` scroll fallback. Other stacks still used SwiftUI scroll sizing without identifying the view.

The 12 profiled loads matched another 3,195,904 peer stereo frames. All 36 cues missed the 16.67 ms deadline.

Keep the production rail. A fixed rail changes the compact presentation, and both diagnostic variants delayed the first full waveform in the ordinary replay. The source of the remaining scroll sizing, reported freeze and physical A10X acceptance remain open. `TestBuilds/r1483` holds the temporary patches, executable digests, fixture settings, logs, viewport captures and traces.

# R1625 · Check content reuse when the native playlist reopens

The [R1624 trace](r1624-browser-layout-owners.md) found that a native row attachment could ask for another layout during dismissal. A narrower trace follows the table, playlist row index and hosting view. It separates row requests when the playlist reopens from requests during dismissal.

The Mac Release control uses the authorised 64-minute mix, the mounted playlist and Load gestures, a 100 ms Music reply hold and a four-second loop on the peer deck. The expanded browser returned 11 hosts to the same playlist rows on each of three reopens. The partly open browser returned one, two and nine. Both browsers went from selection to the second layout with zero row content requests in all eight captured loads. AppKit can attach an existing row again during that interval.

A separate breakpoint on the row content closure counted 11 row builds on each expanded reopen. The first open built 32 row contents. The debugger can change Cue order. Use these runs for work counts and use the uninterrupted replays for timing.

The candidate uses the existing retained song row in the native list. The row compares its projection, entry identity and options before it builds the content. The [R1299 check](r1299-retained-song-rows.md) previously verified this comparison in the SwiftUI list. The native table still manages cell reuse and scrolling through its existing coordinator.

The expanded replay recorded 11 table row requests on each reopen in both builds. The candidate reduced the corresponding row content builds from 11 to zero on all three reopens. Both builds made 32 content builds on the first open. Both reached the second layout without any further row content builds.

Five focused Mac Release checks passed. They covered native row reuse and scroll restoration, the queued artwork gate, dismissal ownership, the keyboard close order and Load gesture ownership. The iOS SDK parsed the changed view.

## Uninterrupted replay

Each run walked 448 catalogue steps, loaded through the same 208-entry playlist and used a 512-frame audio block. Each browser position ran in both build orders. Music held its reply for 100 ms. Values show the candidate minus the control in milliseconds. Each cell gives the first load and the slowest repeat.

| Browser and order | First changed Cue buffer | Longest display gap | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: |
| Expanded, control first | −1.58 / −1.18 | −0.60 / +3.30 | −2.54 / +1.39 | −0.60 / −2.76 |
| Expanded, candidate first | +11.91 / +5.40 | +7.88 / −2.32 | −1.20 / −9.49 | +1.90 / −12.57 |
| Partly open, candidate first | −6.32 / +2.09 | −10.16 / +3.39 | +0.34 / +10.35 | +0.03 / +9.76 |
| Partly open, control first | +11.88 / +6.64 | −4.04 / +13.48 | +0.39 / −5.77 | −5.86 / −13.49 |

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,513,024 stereo frames with zero stream faults. All 778 checked headphone buffers matched after the Cue fade. Every load reached two host layouts before Cue, and every early Cue missed the 16.67 ms limit.

Archive the row reuse patch after the held-reply comparison. The partly open browser delayed the slowest repeat Cue and increased the longest repeat display gap in both orders. The content savings occurred on reopen. Focus the dismissal investigation on the layout invalidations identified in R1624.

`TestBuilds/r1625` holds the source patch, executable digests, row traces and replay logs. The original iPad freeze, physical A10X response and eight-hour set remain open.

# R1664 · Locate the extra text sizing during Load

[R1663](r1663-playlist-chooser-projection.md) found more stack and text sizing in the second host layout after the groups-only chooser. This check measures the AppKit text sizing method that appeared in the profile.

One Mac Release executable ran the full-projection control and the groups-only chooser at the expanded browser height. Each run selected the same 208-entry playlist and loaded the authorised R1235 mix four times. Music held each reply for 100 ms. The paired releases differed by at most 21.33 ms around the peer loop.

## Second host layout

The probe timed `NSAttributedString.boundingRect(with:options:context:)` on the main thread. Both layouts ended before Cue in all eight loads. The method recorded zero calls in either control layout and in the first candidate layout.

| Load | Control layout CPU (ms) | Candidate layout CPU (ms) | Candidate text calls | Time inside method (ms) |
| --- | ---: | ---: | ---: | ---: |
| First | 1.483 | 7.416 | 124 | 1.309 |
| Repeat 1 | 1.151 | 8.986 | 126 | 1.754 |
| Repeat 2 | 1.453 | 6.958 | 126 | 1.385 |
| Repeat 3 | 1.423 | 7.298 | 126 | 1.520 |

Each candidate load measured 20 distinct strings. It recorded 46 calls that shared a string, font and size proposal with an earlier call in the pass. Those fields do not establish that the full attributed layout inputs were equal.

In each pass, 44–46 calls at 17 points matched song titles in the selected playlist. The 20 calls at 15 points matched artists in the same playlist. The other 60 used 12-point text, the size that song rows use for compact key and tempo labels. These matches point to row sizing. They do not identify the invalidation that triggered it.

The timed calls accounted for 1.31–1.75 ms of the 5.50–7.83 ms added to the second layout. Stack sizing and other text paths remain outside the probe. The probe changed the executable, so use the timings to attribute work within this diagnostic run.

## Decision

Keep the groups-only chooser archived. Keep the clipped playlist dismissal and exact waveform reuse on the [verified load path](r1600-verified-load-work.md). A row-sizing change needs evidence that the production path repeats the work during the slow Load phase.

Both replays passed. All eight loads restored 388,443 bins, 168 sections and eight cues. The peer matched 3,496,448 stereo frames with zero stream faults. `TestBuilds/r1664` holds the diagnostic patch, executable digest and local logs. The source on main has no probe. The reported freeze and A10X acceptance remain open.

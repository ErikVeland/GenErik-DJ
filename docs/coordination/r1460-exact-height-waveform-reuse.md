# R1460 · Reuse the playing waveform after browser dismissal

A partly open browser makes the decks shorter. The baseline renderer clears the prepared strips for the playing deck when the height changes. Dismissal needs the taller strips again. An expanded browser keeps the decks at their closed height and clips them. [R1459](r1459-slider-layout-profile.md)

The trial retains up to 8 MiB of strips per deck for one previous height. It retains the visible strips first. Reuse requires an exact match for height, width, display scale, source and waveform settings. The cache clears the retained strips after an iOS memory warning or when playback stops.

An offscreen Mac workspace used the R1235 peer recording with playback active on Deck B. Opening the browser changed the strip height from 518 to 172 pixels. Releasing the mounted Load slider brought back four of the five original closed-height bitmap objects. Deck B stayed in the same playback generation. This probe holds the playhead steady so it can compare strip identities. The clocked mix replay measures moving playback separately.

Six focused Mac tests passed. They cover exact bitmap reuse, the memory cap, invalidation after a width change and waveform ownership through incoming coverage. Both source files also passed an iOS SDK parse.

## Private mix replay

Each process scrolled through 448 catalogue steps. It then loaded the R1235 64-minute mix four times from the partly open browser. The mounted slider triggered each load while the peer played the four-second loop. The headphone cue fell due 4 ms after selection. The deadline for the first audible buffer was 16.67 ms after the cue fell due.

Times are in milliseconds. The display column measures the longest gap from selection to transport commit across the three repeat loads.

| Run order | Worst repeat display gap, baseline → trial | First headphone buffer, baseline → trial |
| --- | ---: | ---: |
| Baseline first | 55.40 → 40.64 | 28.22 → 26.26 |
| Trial first | 53.07 → 50.64 | 23.51 → 34.59 |
| Recheck, trial first | 37.21 → 42.03 | 30.17 → 29.36 |
| Recheck, baseline first | 44.62 → 42.22 | 34.54 → 33.80 |

The worst repeat display gap fell by 2.40 to 14.76 ms in three pairs. It grew by 4.82 ms in one recheck. The slowest repeat headphone buffer arrived 0.52 to 5.24 ms sooner in all four pairs. The first headphone buffer took 11.08 ms longer in the first trial-first pair. It arrived 0.74 to 1.96 ms sooner in the other three pairs. The first full waveform arrived sooner in three pairs.

All 32 loads reopened the exact source and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,236,544 stereo frames. The replay found zero streaming faults. All 32 early headphone buffers missed the deadline.

Keep exact-height reuse for the partly open handoff. The reported freeze, cue deadline and physical A10X response remain open. Local evidence in `TestBuilds/r1460` includes the trial patch, executable digest, bitmap probe, logs and phase summaries.

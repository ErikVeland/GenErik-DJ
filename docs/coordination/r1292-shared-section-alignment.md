# R1292 · Share saved section alignment on the deck

Cue restore and waveform drawing align the same saved arrangement separately. The trial shares the deck's section cache when the recording, arrangement, beat timing and file bounds match. A draft or another deck's distinct grid keeps its own alignment. The existing allocator decides which cue slots to keep, fill or relabel.

The private R1235 replay uses the original 64-minute mix and the four-second peer loop. Its Traktor reference has no hotcues. The eight cues in the replay come from the 168 saved sections, so the mix exercises section cue allocation. An earlier trial skipped alignment for a full bank of imported cues. The fixture inspection ruled out that path for this mix.

## Paired Mac replay

Eight pairs used immediate and 100 ms source replies, with the browser closed or expanded. Each process loaded the mix once and repeated it seven times. Both binaries ran first in each browser state. The Mac file cache could stay warm between processes.

| Worst time | Current code | Trial |
| --- | ---: | ---: |
| Held source, first cue response | 23.59 ms | 24.37 ms |
| Held source, repeat cue response | 11.24 ms | 12.06 ms |
| Held source, first queue gap through saved writes | 25.84 ms | 25.27 ms |
| Held source, repeat queue gap through saved writes | 19.59 ms | 21.22 ms |
| Immediate source, first cue response | 22.60 ms | 19.43 ms |
| Immediate source, repeat cue response | 6.02 ms | 3.74 ms |
| Immediate source, first queue gap through saved writes | 21.79 ms | 22.90 ms |
| Immediate source, repeat queue gap through saved writes | 17.44 ms | 16.47 ms |

With a held source, late first cues decreased from two of four to one of four. Held repeat queue gaps over 16.67 ms increased from ten to 15 of 28. Two of four immediate first cues exceeded 16.67 ms on each version. All repeat cues met 16.67 ms.

Five XCTest cases and seven Swift Testing cases passed. The arrangement integration check verified that cue restore populated the cache for the deck on the saved grid. The other deck used its own grid, while both cue displays kept the same saved bank.

## Closed-browser repeat

Two more held-source pairs ran in alternating order. Both trial first cues met 16.67 ms. One control first cue exceeded the limit. The worst first cue decreased from 23.65 to 7.09 ms. The longest first queue gap increased in both pairs, from 17.01 to 25.52 ms and from 17.04 to 21.62 ms. All repeat cues met 16.67 ms.

All 160 paired loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps matched 386,048 stereo master frames against the peer loop control.

## Decision

Keep the current alignment path. The trial improved some cue responses and lengthened both first queue gaps in the closed-browser repeat. The restored build passed the focused checks. The repository check reported the same ten broken links in the historical Traktor analysis notes.

The reported freeze, physical touch response and eight-hour A10X set remain open. The Mac replay uses an offscreen window, simulated input and offline audio.

`TestBuilds/r1292` holds the trial patches, fixture and binary digests, focused tests and paired timings.

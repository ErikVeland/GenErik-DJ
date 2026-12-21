# R1301 · Test one-pass waveform contours

Both late R1300 cue traces sampled the fallback waveform renderer during the handler wait. One trace also sampled SwiftUI opacity allocation. [Post-commit cue profile](r1300-post-commit-profile.md)

The contour trial fills both edges of each waveform layer in one pass. It calculates the horizontal position once per column. The upper edge still runs forwards and the lower edge runs backwards. The clip and baseline points use the original bounds.

Six focused Mac cases passed. The new path check compared the exact point sequence at five display scales, with full, partial and empty clipping ranges.

## Isolated CPU checks

| Median thread CPU per path | Original | One pass |
| --- | ---: | ---: |
| Debug, 2,224 columns | 564.81 µs | 48.96 µs |
| Debug, 1,112 columns | 282.04 µs | 24.74 µs |
| Optimised, 2,224 columns | 23.90 µs | 24.11 µs |
| Optimised, 1,112 columns | 11.85 µs | 11.46 µs |

The isolated check alternated the original and revised functions across ten batches. The optimised path times were close. The signed iPad loop also uses optimised builds.

The private mix has 168 saved sections and six distinct section colours. A separate check built the fills for all 168 sections. Fill reuse reduced median optimised CPU from 31.41 to 10.66 µs. At 2×, the revised fallback render differed in 1,944 channels by one value each. A second render matched exactly. The two original renders matched each other. The replay keeps the original fills.

## Private Mac replay

Each pair uses the retained 64-minute mix, the four-second peer loop and 448 scroll steps. The replay waits 16 ms between scroll steps. Each process injects the catalogue refresh after selection, then makes one first load and three repeats.

The first cue is due at 64 ms with an immediate source reply and at 166 ms with a 100 ms wait. Each version runs first in one pair per source condition. The operating system can reuse the file cache.

A fixture checksum overlapped one immediate-source pair. The timing comparison uses a fresh pair with the same run order. The first pair remains in the evidence.

| Worst time | Original contour | One pass |
| --- | ---: | ---: |
| Held source, first cue response | 25.10 ms | 20.72 ms |
| Held source, repeat cue response | 13.00 ms | 13.09 ms |
| Held source, first queue gap | 26.78 ms | 24.40 ms |
| Held source, repeat queue gap | 19.61 ms | 21.06 ms |
| Immediate source, first cue response | 9.09 ms | 2.67 ms |
| Immediate source, repeat cue response | 6.16 ms | 5.45 ms |
| Immediate source, first queue gap | 25.16 ms | 23.13 ms |
| Immediate source, repeat queue gap | 17.34 ms | 16.97 ms |

Both trial first cues with a held source exceeded 16.67 ms. One took 1.35 ms longer than its control. All repeat cues met the limit. The cue fell due at different times after transport commit. With an immediate source, it fell due 3.80 to 6.11 ms after commit on the control and 10.12 to 10.18 ms on the trial.

Keep the current contour. The debug replay shortened the worst first cues, but the longest held repeat queue gap grew. The optimised contour check showed no clear gain. The post-commit SwiftUI graph, layer and host layout work remains under investigation.

## Verification scope

All 24 deck renders match pixel for pixel. The existing clip test reported the same five 1× mismatches on both versions. The repository check found the same ten broken links in the historical Traktor notes.

All 40 paired loads kept the file opening, the peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps matched 385,536 stereo master frames against the peer loop control.

The Mac replay uses simulated input, an offscreen AppKit window and offline audio. The reported iPad freeze, physical touch response and eight-hour A10X acceptance remain open.

`TestBuilds/r1301` holds the fixture and executable digests, patches, isolated CPU checks, renders and replay logs.

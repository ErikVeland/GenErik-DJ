# R1345 Profile layer work after the waveform handoff

[R1344](r1344-tablet-playback-policy.md#paired-results) removed one workspace geometry evaluation after the first transport commit. Its longest later queue interval still reached 38.31 ms. This check profiles that part of the load with the R1344 Release executable.

## Time Profiler captures

Each Mac process walks 448 catalogue steps and loads the private 64-minute R1235 mix once, then three more times. The other deck plays the four-second peer loop. The simulated headphone cue falls due 18 ms after each transport commit. Highlighted-song loads dismiss the browser. The other route starts with the browser closed.

| First load | Full bins before commit | Late queue gap | Native cue wait | First changed buffer | Graph, layout or layer samples at cue |
| --- | ---: | ---: | ---: | ---: | ---: |
| Highlighted song, held reply | 13.80 ms | 22.76 ms | 14.67 ms | 24.28 ms | 12 of 12 |
| Already closed, held reply | 10.31 ms | 22.96 ms | 17.17 ms | 20.56 ms | 13 of 13 |
| Highlighted song, immediate reply | 12.33 ms | 18.56 ms | 15.15 ms | 23.82 ms | 13 of 13 |

The longest gaps began 9.88 to 14.85 ms after transport committed. All 52 running samples in those three gaps contained SwiftUI graph, AppKit layout or Core Animation work. Core Animation appeared in 31 samples and host layout in 16. The sample counts overlap. One sample in each gap contained the waveform Canvas. Two captures also sampled the overview cue flag Canvas.

The main threads were 6119810, 6122723 and 6125908 in table order. The analysis matched queue windows to the recorded cue signposts. It excluded 0.5 ms at each sample window boundary. All three first changed headphone buffers exceeded 16.67 ms. All nine repeat buffers met it.

All 12 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 3,106,816 peer frames. The stream reported zero read misses, missing frames and I/O errors.

## Overview section strip trial

The trial draws the overview section strip in the waveform Canvas during normal performance. It uses the same three-point strip, section boundaries, colours and opacity. Grid editing uses its own overlay. The cue flags and touch surface keep their own layers. The raster check compares 168 sections at three overview sizes and three display scales.

All nine raster comparisons matched exactly. Four focused Release tests passed. They covered the section strip, pending overview, section colours on both decks and waveform ownership. The iOS SDK syntax check passed.

## Paired replay

One Release executable ran six pairs. The highlighted-song route ran in both orders with immediate and held replies. The closed-browser route ran one pair per reply mode. Each process made one first load and three repeats.

| Measure | Separate Canvas | Combined Canvas |
| --- | ---: | ---: |
| Worst first callback from selection | 15.03 ms | 18.42 ms |
| Worst first queue gap before commit | 23.88 ms | 96.79 ms |
| Worst first queue gap ending after commit | 23.02 ms | 100.73 ms |
| Worst first changed headphone buffer | 24.20 ms | 23.25 ms |
| Worst repeat changed headphone buffer | 11.75 ms | 12.64 ms |
| First changed headphone buffers over 16.67 ms | 5 of 6 | 5 of 6 |
| Repeat changed headphone buffers over 16.67 ms | 0 of 18 | 0 of 18 |

Three first headphone buffers arrived sooner with the trial and three took longer. The immediate closed-browser cue rose from 8.07 to 19.04 ms. The longest first queue gap after commit grew in four pairs.

All 48 loads kept the peer loop, exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 12,433,408 peer frames. The stream reported zero read misses, missing frames and I/O errors.

One first highlighted-song load with an immediate reply recorded two long queue intervals with the trial. The read-ahead worker reported ready at 47.36 ms from selection. The main thread received the result at 144.06 ms. A 96.79 ms queue interval covered that wait.

A second interval lasted 100.73 ms and began 30.20 ms after transport commit. The main thread ran for 29.01 ms during that second interval. The recorded peer render intervals in that process reached 14.23 ms. The cause of the main queue gaps remains open.

Set aside the combined Canvas. The immediate closed-browser route added one late cue. Four first queue gaps grew. The longer gaps in the immediate highlighted-song trial need a trace that includes thread wait states.

## Restored drawing path

The exact R1344 Release binary passed eight more private mix loads without Instruments. The stereo master matched 2,213,888 peer frames. The stream reported zero read misses, missing frames and I/O errors. The held-reply first headphone buffer changed at 4.57 ms. The immediate-reply first buffer changed at 21.60 ms. All six repeats met 16.67 ms.

In the held-reply first load, the independent signal first reached the reference threshold in the 79.86 ms buffer. The headphone output reached that threshold in the same buffer. The first sample change and the threshold have separate timestamps. [Cue signal timing](r1331-cue-signal-timing.md)

Physical touch response, the reported 13-second freeze and the eight-hour A10X set remain open.

The source and binary digests, raw profiles, trial patches and verification logs are in `TestBuilds/r1345`. They include the archived-binary launches that lacked the framework or resource bundle. The repository check found the same ten historical broken links.

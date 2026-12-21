# R1273 · Check the first read-ahead pass before polling

[R1272](r1272-transport-load-trace.md) measured up to 12.19 ms from a read-ahead request to observed readiness on the private mix. The native opening could already be ready when the load task woke from its first 5 ms poll wait.

The trial signals the load task when the read-ahead worker finishes its first pass. It applies to the first source request for a native opening. The load task checks the existing ticket before it submits transport. If the first pass leaves the ticket pending, the existing polling interval applies. A cancelled task releases its ticket even if the worker still has a read in progress.

## Mac replay

Both binaries used the same saved mix, four-second peer loop, waveform, arrangement and cues. Each process made one first load and seven repeats. The comparison used both browser states, both source reply timings and both version orders.

| Read-ahead wait | Control median | Revised median | Control worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Immediate first | 5.39 ms | 1.93 ms | 5.49 ms | 2.09 ms |
| Immediate repeat | 8.17 ms | 7.43 ms | 10.00 ms | 8.59 ms |
| Held first | 5.43 ms | 2.09 ms | 11.49 ms | 4.49 ms |
| Held repeat | 5.40 ms | 2.20 ms | 9.54 ms | 5.25 ms |

All eight revised first loads reached read-ahead readiness sooner. Across first loads and repeats, 56 of 64 did so. Transport task to observed commit also took less time in 56 pairs. The worst revised first load still waited 17.73 ms before the transport task started.

## Cue and audio checks

| Measure | Immediate control | Immediate revised | Held control | Held revised |
| --- | ---: | ---: | ---: | ---: |
| Worst first queue gap through writes | 23.72 ms | 22.63 ms | 24.04 ms | 22.66 ms |
| Worst repeat queue gap through writes | 17.35 ms | 16.96 ms | 19.25 ms | 18.77 ms |
| Repeat gaps over 16.67 ms through writes | 4/28 | 1/28 | 8/28 | 15/28 |
| Worst simulated cue response | 14.74 ms | 15.27 ms | 16.19 ms | 15.78 ms |

The extra long gaps in held repeats all appeared before the source replied. Gaps over 16.67 ms rose from six to 13 in that window. In each version, two repeats had their longest gap after the reply and over the limit.

A separate 32-load run repeated the expanded browser with held replies in both orders. Early gaps over 16.67 ms rose from 6/14 to 8/14. Across the load and saved writes, repeat gaps over the limit rose from 6/14 to 9/14. All simulated cues met the limit. Median read-ahead wait fell from 5.39 to 2.17 ms.

All 128 timed loads kept the peer loop, full waveform, 168 sections and eight cues. All simulated cues met 16.67 ms. The offline renderer reported zero read misses, missing frames and I/O errors.

Both versions passed six cold jumps and matched all 386,048 checked stereo master frames with their peer loop control. The paired Play checks tracked the first headphone signal in 512-frame blocks. The closed repeat reached the headphones 10.50 ms sooner. The other three pairs differed by less than 1 ms.

All six focused checks passed. The cancellation test held the first worker read until the load task returned a cancellation. The replacement then reached the ready state.

## Compare the previous load in one binary

The Mac ran 64 more loads with the expanded browser and held replies. One binary alternated the two wait methods. Four sequences balanced the previous and current wait methods against the cue deadlines.

Early gaps over 16.67 ms followed 20/30 polling loads and 18/30 signalled loads. Through saved writes, both groups had 20/30 gaps over the limit.

Current signalled repeats reached read-ahead readiness in a median of 2.07 ms and at most 2.39 ms. Polling repeats took a median of 5.39 ms and at most 11.32 ms. One simulated cue took 16.97 ms. SwiftUI reported that cue before the transport task requested read-ahead. All 64 loads kept the peer loop and reported zero read misses, missing frames and I/O errors.

Keep the first-pass signal for the measured reduction in read-ahead wait. The early queue gaps and the reported 13-second freeze remain open. The Mac replay uses an offscreen window and offline audio. Physical response and the eight-hour A10X set remain open. The iPad hold continues.

`TestBuilds/r1273` keeps the source patches, fixture and binary digests, paired logs and same-binary trace. The wait-method switch lives in the trial patch.

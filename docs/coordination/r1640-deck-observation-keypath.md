# R1640 · Reuse the deck observation key path

The [R1639 replay](r1639-isolated-browser-dismissal.md) reproduced late Cue output before deck A started loading. This check profiles the same isolated close at both browser heights. The Mac Release application source matches `87de4b7e` under `Replica`.

## Work before the first host layout

Time Profiler captured four closes at each height. The sample check trims 0.3 ms at both ends of each interval. It aligns the close log to the signpost from the later load, then checks alignment against the first host layout stack.

| Browser | Close return to first layout | Running main-thread samples | SwiftUI graph samples | Deck slot getter with key-path construction |
| --- | ---: | ---: | ---: | ---: |
| Partly open | 7.12–24.39 ms | 681 | 671 | 30 |
| Expanded | 3.26–8.48 ms | 222 | 220 | 0 |

The partly open stacks trace the generic key-path construction to reads of the selected track, deck handles, overview and waveform. It appears in 30 of the 36 sampled deck slot getters. The visibility setter also flushes graph work before close returns. It accounts for 64 of 83 samples through close at the partly open height and 71 of 93 at the expanded height.

## Reuse the observation key

The candidate keeps one typed key path in each observation slot. The getter and setter use it with the same observation registrar interface. Each deck retains its own slot. The existing equality check still suppresses equal writes.

The Release lookup probe ran six paired repetitions of 600,000 reads with Observation tracking active. Median elapsed time fell from 943.36 ms to 139.31 ms. The reduction ranged from 84.56% to 86.00%. Changing only the slot lookup to use an array saved 0.49–4.01% in its separate probe. The candidate retains the dictionary.

A separate candidate trace captured four partly open closes. The 725 running samples before layout contained zero deck slot key-path constructions.

## Mounted comparisons

Both builds use the R1639 replay and the same private mix. The partly open native playlist runs in both build orders. A separate expanded pair runs the full Load gesture with the control first. Each process repeats the gesture three times after its first selection. The combined Load replay holds Music for 100 ms. The isolated close waits for Cue before it starts the incoming load.

Times are candidate minus control in milliseconds. The layout and Cue columns give the first result and the slowest repeat.

| Action and order | First host layout | First changed headphone buffer | Slowest repeat full waveform | Slowest repeat transport commit |
| --- | ---: | ---: | ---: | ---: |
| Partly open close, control first | −2.22 / +1.20 | −3.64 / −0.19 | | |
| Partly open close, candidate first | −4.54 / −0.74 | −6.05 / −0.07 | | |
| Partly open Load, candidate first | +2.75 / +1.54 | −2.89 / +0.73 | +9.09 | +10.93 |
| Partly open Load, control first | +5.61 / +6.12 | +9.51 / +6.41 | +7.02 | +2.16 |
| Expanded Load, control first | +6.60 / −3.35 | +11.61 / +0.93 | −2.14 | −3.45 |

Archive the candidate. The first isolated close reached layout sooner in both orders. The first and slowest repeat layouts took longer in both partly open Load comparisons. The slowest repeat full waveform and transport commit also took longer in both comparisons.

For the slowest partly open repeat waveform in each run, main-actor receipt took 8.36–10.44 ms after worker resume on the candidate. The same interval took 0.22–3.41 ms in the controls. The full replay catches work at source handoff that the isolated close cannot exercise.

## Verification

Six focused Mac Release tests passed across 15 cases. They cover all four deck observation slots, pending handoff, dismissal and peer playback. The iOS SDK parsed the changed file.

All 40 timed loads restored 388,443 visible waveform bins, 168 sections and eight cues. The peer matched 10,662,400 stereo frames with zero stream faults. All 739 checked headphone buffers matched after the fade. Every first changed Cue buffer exceeded 16.67 ms. The 12 profiled loads kept another 3,200,000 peer frames exact.

`TestBuilds/r1640` holds the candidate patch, binary digests, clock-aligned profiles and replay logs. Physical A10X response, the reported freeze and the eight-hour set remain open.

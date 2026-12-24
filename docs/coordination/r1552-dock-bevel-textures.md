# R1552 · Reuse dock bevel paint during browser dismissal

The solid-paint probe removed the eight dock paint layers marked for redraw. It shortened the interval from layout return to the first cue handler. That probe changed the button colours. [R1551](r1551-dock-paint-probe.md)

This trial draws the existing face and edge gradients into four narrow textures. The textures cover the raised and pressed states. Each button stretches the textures to its current height and uses the existing rounded face and one-point border. The grouped dock keeps its solid panels.

## Paint checks

The isolated Mac probe compared the vector and texture paint at 44, 69.5 and 88.25 points high. It used 1× and 2× scales and both button states. The maximum difference across the 12 comparisons was three 8-bit channel steps.

The three mounted dock captures also differ by at most three channel steps. All pixel differences are inside the eight button areas. The four source textures use 32 KiB of Mac pixel storage.

Four focused Mac Release tests passed across nine cases. They cover the paint, loading rings, Reduce Motion and browser dismissal ownership. The changed Swift files parsed against the iOS SDK. The paint code also type-checked against that SDK with a stand-in for the unrelated waveform palette type.

## Mounted replay

Both paint modes use one Mac Release executable from `1aa9647e` with the trial patch. The native browser walks 448 catalogue steps and opens the same 208-entry playlist. The partly open browser starts at 346 points. The mounted Load gesture selects the private 64-minute R1235 mix once and repeats the load three times. The other deck plays a four-second loop.

Each mode runs first once per Music reply condition. Music either replies immediately or holds its reply for 100 ms. The mounted headphone cue falls due 4 ms after the gesture. The replay uses 512-frame audio blocks and the 16.67 ms cue limit. It records the first changed samples and the audible threshold separately.

Each cell shows the first load and the slowest repeat. Times are texture minus vector in milliseconds.

| Reply and order | Selection to first layout | Layout return to cue handler | Buffer with first changed samples | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, vector first | +1.67 / +2.30 | −1.26 / −1.05 | +4.50 / +0.65 | −4.93 / +0.98 |
| Held, texture first | +1.54 / −0.73 | −1.40 / −2.10 | −2.85 / −6.38 | +1.23 / −1.60 |
| Immediate, vector first | +0.05 / +1.19 | −1.90 / +1.79 | −6.43 / +0.45 | +1.15 / +4.81 |
| Immediate, texture first | −0.23 / −0.22 | −1.67 / −1.95 | −2.39 / −1.75 | +1.92 / +2.28 |

The first cue handler runs 1.26–1.90 ms sooner after layout in all four pairs. The first changed buffer arrives sooner in three pairs. Its slowest repeat arrives sooner in two pairs. The slowest full waveform takes longer in both immediate-reply pairs.

One vector repeat reaches the audible threshold at 80.39 ms, when the reference also reaches that threshold. The buffer with the first change finishes at 46.85 ms.

The 32 ordinary loads match 8,510,976 peer stereo frames. All 32 early cues exceed 16.67 ms. The mounted replay renders the direct Music stream offline. [Music fallback check](r1549-streamed-fallback-worker.md)

## Layer inventory

The layer inventory runs separately from the timing checks. It counts visible model layers marked for redraw after the pending deck appears.

| Dock layers marked for redraw | Vector, each of four loads | Texture, each of four loads |
| --- | ---: | ---: |
| Paint layers | 8 | 0 |
| Drawing layers | 7 | 7 |

All eight loads in the layer check restore the full waveform and cues. They match 2,132,480 peer stereo frames with zero stream faults.

## Time Profiler

Held replies run in both paint orders. There are eight profiled loads per mode. Each stack count uses running main-thread samples and omits 0.5 ms at each window edge. A sample can match more than one group.

| Phase and stack group | Vector | Texture |
| --- | ---: | ---: |
| Selection to first layout, SwiftUI graph updates | 1,762 / 1,873 | 2,084 / 2,220 |
| Layout return to cue handler, Core Animation commit | 377 / 377 | 256 / 256 |
| Layout return to cue handler, gradient shading | 59 / 377 | 0 / 256 |
| Layout return to cue handler, display-list replay | 146 / 377 | 46 / 256 |

The first post-layout wait shortens by 1.35 and 1.66 ms. The slowest repeat shortens by 0.91 and 3.00 ms. The texture runs have more graph samples before layout. The first vector load in the reverse order reaches layout at 14.42 ms. The other first loads reach it at 29.07–30.37 ms.

All 16 profiled loads match 4,283,904 peer stereo frames with zero stream faults. The longest software render intervals in the two texture runs are 14.55 and 13.30 ms. In the vector runs they are 17.40 and 18.72 ms. All 16 cues exceed the 16.67 ms limit.

## Immediate-reply recheck

The texture run sits between two fresh vector controls. The first cue buffer changes at 42.23 ms. The controls take 46.46 and 42.60 ms. The slowest repeat change takes 49.56 ms, between the control times of 47.65 and 52.44 ms.

The slowest repeat waveform takes 65.96 ms with textures. The controls take 62.44 and 63.77 ms. The opener returns at 47.59 ms in that texture load. Its subsequent waveform wait is 18.37 ms. The corresponding waits on the controls are 16.59 and 14.04 ms.

The wait after the opening result also grows on the slowest repeat in both original immediate-reply pairs. In the reverse pair, the texture opening result returns 8.52 ms sooner. The corresponding full waveform mounts 2.28 ms later.

## Decision

Archive the tested texture path at `6b94cd8a`. It retains the bevel appearance and reduces dock paint work. The slowest repeat waveform still takes longer in all three immediate-reply comparisons. The added wait after the opening result is the next handoff interval to isolate.

All 68 private loads restore 388,443 waveform bins, 168 sections and eight cues. The looping deck matches 18,102,784 stereo frames with zero stream faults. Every early cue exceeds 16.67 ms. The reported freeze, physical A10X acceptance and eight-hour set remain open.

`TestBuilds/r1552` contains the tested patch, binary digests, paint comparisons, replay logs and raw profiles. The repository check found the same ten historical broken links.

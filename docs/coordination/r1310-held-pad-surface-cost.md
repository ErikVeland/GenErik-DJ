# R1310 · Measure the cost of held-pad touch surfaces

The [R1309 layout trial](r1309-stable-hotcue-pad-layout.md) kept each pad label in place. It still mounted one touch surface per saved cue near transport commit. The [R1307 spacer check](r1307-hotcue-row-cost.md) found an effect from the full row. This check isolates the held touch surfaces from the rest of that row.

## Matched Mac diagnostic

The diagnostic keeps the pad toggle on, all eight saved pad drawings, both sets of waveform cue markers and the same row height. One Release binary mounts eight, one or zero held-pad touch surfaces. With one surface, only the first slot has its normal held-input view. The waveforms, saved cue bank and existing controls elsewhere follow the same path.

The replay loads the private R1235 64-minute mix on A while B plays a four-second loop. Each process walks 448 catalogue steps, refreshes the catalogue during each load and makes one first load and three repeats. The cue on B is due 18 ms after every transport commit. The order reverses for the immediate source and the source held for 100 ms. Each fresh process has a cold view graph. Earlier processes can warm the filesystem cache.

| Worst first-load time | Eight surfaces | One surface | Zero surfaces |
| --- | ---: | ---: | ---: |
| Immediate cue response | 23.65 ms | 18.13 ms | 19.83 ms |
| Immediate pre-commit queue gap | 26.03 ms | 27.65 ms | 26.44 ms |
| Immediate queue gap ending after commit | 21.35 ms | 20.17 ms | 20.97 ms |
| Held cue response | 18.27 ms | 17.95 ms | 18.48 ms |
| Held pre-commit queue gap | 29.68 ms | 26.18 ms | 27.14 ms |
| Held queue gap ending after commit | 18.79 ms | 20.36 ms | 20.79 ms |

The one-surface first cue arrived sooner in all four comparisons with eight surfaces. One of the two held first cues met 16.67 ms in each of those modes. Both immediate first cues exceeded it in every mode. All four zero-surface first cues were late. All 36 repeat cues met the deadline.

The one-surface run stayed in the middle of each three-run sequence. The comparison with eight and zero surfaces reversed their positions. Host layout still occupied 3.78 to 4.22 ms of the first handler wait with zero surfaces. The provider request reached its worker 0.25 to 0.45 ms after selection. The pending view mounted on the main thread 14.73 to 17.64 ms after selection.

## Main-thread profiles

Two separate held-source Time Profiler runs used eight and zero surfaces. The main thread IDs were 5469530 and 5471675. The first handler waited 11.46 ms with eight surfaces and 11.09 ms with zero. Cue responses took 19.27 and 18.81 ms.

The eight-surface run had nine running samples during the handler wait. The zero-surface run had ten. Every sample included a Core Animation commit. Four samples included host layout in each run. Each had five layer display samples and two glyph or text samples. The counts exclude 0.5 ms at each end of the wait. Sample categories can overlap.

Keep the original pad input. The Mac first-load delay persisted with all eight surfaces absent. The result supports investigating the remaining row layout and layer commits before changing touch ownership. The Mac uses a mouse wrapper. The cost of the native iPad touch views remains open.

## Verification scope

Both decks registered exactly eight, one or zero surfaces as configured. The four hosted ready and pending views matched across all three modes. The full input mode passed the existing held-contact cancellation check. Four Release replay timing and load stage tests passed.

All 48 timed loads and eight profiled loads kept the exact source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used simulated input and an offscreen window. The reported freeze and eight-hour physical A10X acceptance remain open. `TestBuilds/r1310` holds the diagnostic patch, image comparisons, fixture and binary digests, replay logs and Time Profiler captures.

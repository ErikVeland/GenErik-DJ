# R1276 · Hold song details while the tablet browser closes

[R1275](r1275-row-highlight-observation.md) removed row background updates in a trial. Long queue gaps persisted. An [earlier comparison](r1162-library-detail.md) found less layout work when the hidden header kept the previous song.

The trial keeps the song text and artwork when a live tablet load closes the browser at its clipped stop. The model records the dismissed selection ID before it clears the selection. The load slider and prep button still use the current selection. Reopening the browser clears the dismissed ID.

## Mac replay

The Mac used the private 64-minute mix, saved library and four-second loop on the other deck. A test hook opened the detail drawer and checked the mounted header before each load. It checked the song information and cleared load selection again after dismissal. Both modes used the same test binary and detail load command. The test scheduled a cue about 4 ms after selection.

The held source waited 100 ms. Each mode ran four first loads and 60 repeats. The runs alternated which mode went first. The Mac file cache could stay warm between processes.

| Held-source measure | Control | Trial |
| --- | ---: | ---: |
| Worst first gap before source reply | 20.81 ms | 19.96 ms |
| Worst repeat gap before source reply | 24.34 ms | 23.06 ms |
| Repeat gaps over 16.67 ms before source reply | 56/60 | 55/60 |
| Simulated cue responses over 16.67 ms | 52/64 | 43/64 |

Median repeat CPU to the first main callback fell from 21.52 to 20.00 ms across the four pairs. Median CPU in the host layout calls before that callback stayed near 4.5 ms. The longest repeat queue gap through writes fell from 24.34 to 23.06 ms. The worst first gap through writes rose from 22.09 to 22.37 ms. The 22.37 ms gap began after transport committed.

The slowest held first transport commit took 144.66 ms on the trial and 140.36 ms on the control. The slowest held repeat commit fell from 133.49 to 132.85 ms.

With immediate replies, both modes ran two first loads and 14 repeats. Each mode went first once. The worst first callback fell from 18.13 to 14.11 ms. The worst repeat gap through writes fell from 19.95 to 19.15 ms. All 16 trial cues met 16.67 ms. Three of the 16 control cues missed it.

All 160 timed loads kept the peer loop, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors.

## Decision

Keep the song information in the clipped tablet browser. Seven focused tests passed on the final source without the test hooks. Six cold overview jumps matched 387,072 stereo master frames against the peer loop control. Four jumped on the queued bar. Two kept their target after late preparation.

The replay used an offscreen window and simulated input. Most held repeats still had a queue gap over 16.67 ms. The reported 13-second freeze and the eight-hour A10X set remain open. The iPad hold continues.

`TestBuilds/r1276` holds the implementation and test probe patches, fixture digests, binary digests, and paired logs.

# R1293 · Test asynchronous overview drawing

First-load profiles found SwiftUI graph work and Core Animation commits near transport commit. The trial lets only the overview canvas present asynchronously. It uses the same waveform, section colours and bounds. The cue markers and touch controls stay outside that canvas. The detail waveform keeps its current drawing mode. [First transport handoff profile](r1255-cold-handoff-profile.md), [Apple Canvas API](https://developer.apple.com/documentation/swiftui/canvas/rendersasynchronously)

Thirteen focused Mac cases passed. A hosted test checked the first capture before and after switching recordings. Both drawing modes showed the correct waveform colour in each capture. Other cases checked section colours in both decks and verified that touches on the outgoing overview could not seek the replacement track.

The paired replay uses the private R1235 64-minute mix and a four-second loop on the peer deck. The browser starts closed or expanded. The source replies immediately or waits 100 ms. Each process makes one first load and seven repeats. Both binaries run first in each browser state. The Mac file cache can stay warm between processes.

## Paired Mac replay

| Worst time | Current canvas | Asynchronous overview |
| --- | ---: | ---: |
| Held source, first cue response | 13.16 ms | 23.46 ms |
| Held source, repeat cue response | 12.08 ms | 12.48 ms |
| Held source, first queue gap through saved writes | 25.27 ms | 24.12 ms |
| Held source, repeat queue gap through saved writes | 19.36 ms | 20.45 ms |
| Immediate source, first cue response | 22.77 ms | 20.78 ms |
| Immediate source, repeat cue response | 6.10 ms | 6.04 ms |
| Immediate source, first queue gap through saved writes | 21.72 ms | 21.86 ms |
| Immediate source, repeat queue gap through saved writes | 16.55 ms | 17.17 ms |

All four held first cues met 16.67 ms on the current canvas. All four exceeded it with the asynchronous overview. Each of those trial cues fell due after transport commit. The main queue took 11.89 to 15.41 ms to run the handler. SwiftUI reported the changed cue 37.18 to 37.80 ms after commit, compared with 10.62 to 20.10 ms on the current canvas.

All four immediate first cues arrived sooner with the asynchronous overview. Late cues fell from four to one. All repeat cues met 16.67 ms. The replay measures the cue callback and the queue. The canvas drawing thread remains unverified.

## Confirmation and decision

Two more closed-browser pairs used a held source and alternating binary order. One first cue on each version exceeded 16.67 ms. The worst first cue rose from 20.76 to 23.82 ms. The longest first queue gap through saved writes rose from 24.13 to 25.11 ms. All repeat cues met 16.67 ms.

All 160 paired loads kept the four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps matched 386,560 stereo master frames against the peer control. All 24 deck renders matched pixel for pixel.

Keep synchronous overview drawing. The held-source cue delays exceeded the limit in every first-load trial in the main comparison. Five focused cases passed again after restoring the original canvas. The repository check reported the same ten broken links in the historical Traktor notes.

The Mac uses simulated input, an offscreen window and offline audio. The reported freeze, physical touch response and eight-hour A10X set remain open.

`TestBuilds/r1293` holds the patch, fixture and binary digests, cue phases, renders and replay logs.

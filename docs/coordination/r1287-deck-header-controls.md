# R1287 · Isolate live controls from the deck header

The deck header read the load state and the transport phase while it built the track title and artist. The trial moves those reads to the Sync and grid buttons. It also moves the keylock read to the key readout. The header still reads the same track and pending selection. The controls keep their actions, settings, labels and placement.

The private R1235 replay loads the retained 64-minute mix against the four-second peer loop. The Mac uses an offscreen tablet layout with hotcues visible. It starts with the browser closed or loads from the highlighted row in the expanded browser. Each process makes one first load and seven repeats. The order of the binaries alternates. The source replies immediately or after 100 ms. The timer schedules the first simulated cue at 64 or 156 ms, according to the source delay. Repeat deadlines cycle through four positions around transport commit.

## Paired Mac results

| Measure | Current path | Trial |
| --- | ---: | ---: |
| Held source, worst first cue | 23.46 ms | 24.96 ms |
| Held source, worst repeat cue | 10.69 ms | 10.89 ms |
| Held source, worst first queue gap through saved writes | 26.31 ms | 25.86 ms |
| Held source, worst repeat queue gap through saved writes | 21.51 ms | 19.91 ms |
| Held source, repeat gaps over 16.67 ms | 15/28 | 8/28 |
| Immediate source, worst first cue | 19.11 ms | 18.39 ms |
| Immediate source, worst repeat cue | 15.01 ms | 4.19 ms |
| Immediate source, worst first queue gap through saved writes | 23.50 ms | 21.59 ms |
| Immediate source, worst repeat queue gap through saved writes | 22.76 ms | 17.45 ms |

Three of four first held cues exceeded 16.67 ms on each revision. Late first cues with immediate replies fell from two of four to one of four. Every first cue was due after transport commit. The slowest trial cue was due at 155.97 ms with the browser closed. Transport had committed at 141.44 ms. The handler waited 16.71 ms. SwiftUI reported the change after 24.96 ms.

All 128 paired loads retained 388,443 waveform bins, 168 sections and eight saved cues. The peer loop stayed active and the offline renderer reported zero missing frames, read misses and I/O errors. All runs released their stream buffers.

Nine focused Mac tests passed. The render comparison matched 23 of 30 images pixel for pixel. The other seven hosted captures differed by at most two levels per 255 in a colour channel. All six pending title renders matched.

## Closed-browser repeat

Two further pairs ran with a held reply and the browser closed. Each binary ran first once. The first cue took 6.30 and 5.28 ms on the current path. The trial took 25.29 and 3.21 ms. The late cue fell within the longest trial interval, which began at 155.25 ms, after commit at 143.45 ms. The trial's longest interval took 18.66 ms. The paired control's longest interval took 24.03 ms and ended before the cue deadline. All 28 repeat cues met 16.67 ms. All 32 loads preserved the same preparation and audio checks.

The app keeps the current header. The trial improved some queue measures and reproduced a late first cue after commit. The Mac comparison uses simulated input and offline audio. The reported freeze, physical touch and the eight-hour A10X set remain open. `TestBuilds/r1287` holds the patch, binary and fixture digests, renders and timings.

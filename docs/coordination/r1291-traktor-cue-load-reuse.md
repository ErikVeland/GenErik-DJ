# R1291 · Reuse a validated Traktor cue bank on reload

The loader checked the same Traktor reference and merged the same cue bank on every reload. It now retains one validated cue state per deck. It reuses that state only when the reference, audio identity, preparation, cue bank, import history and grid cue flag all match. A changed input runs the existing validation and merge. A failed validation cannot establish a state for reuse.

When the import changes saved cues, the load still saves the complete preparation. It warms only decks that already hold the affected recording. The incoming deck still warms its cues when transport accepts the load.

The private R1235 replay uses the unmodified 64-minute mix with its saved Traktor reference, waveform, arrangement and eight cues. The peer stays in the four-second loop. The Mac runs both browser states, immediate and 100 ms source replies, and alternating binary order. It records the first load and seven repeats in each process. The operating system file cache can stay warm between processes. A native load trace marks each reuse.

## Paired Mac results

The first load and first repeat in each revised run used the full validation path. The other six repeats reused the validated bank. The trace recorded 48 reuses across 56 revised repeats, with 24 in each source condition.

| Worst time | Control | Revised |
| --- | ---: | ---: |
| Held source, first queue gap through saved writes | 28.40 ms | 26.15 ms |
| Held source, repeat queue gap through saved writes | 20.31 ms | 20.08 ms |
| Held source, repeat load request to transport request | 13.63 ms | 12.04 ms |
| Held source, first cue response | 23.50 ms | 26.35 ms |
| Held source, repeat cue response | 12.93 ms | 10.61 ms |
| Immediate source, first queue gap through saved writes | 21.88 ms | 21.40 ms |
| Immediate source, repeat queue gap through saved writes | 17.62 ms | 16.42 ms |
| Immediate source, first cue response | 21.72 ms | 20.97 ms |
| Immediate source, repeat cue response | 3.84 ms | 4.25 ms |

All repeat cues met 16.67 ms. Three first cues exceeded the limit on each version with an immediate reply. With the source held, late first cues increased from two to three. Held repeat queue gaps above 16.67 ms decreased from 15 to nine of 28. Immediate repeat gaps above the limit decreased from one to zero of 28.

Six focused Mac tests passed. They checked reloads, a changed invalid reference, a key edit, a deleted cue and read-ahead on the playing peer. The import did not issue another warm request on the peer.

Two additional closed-browser pairs used a held source. The worst first cue decreased from 21.69 to 9.76 ms. One control first cue exceeded 16.67 ms. Both revised first cues met that limit. The longest first queue gap increased from 18.92 to 26.73 ms. The two revised processes again reused the bank for their final six repeats.

All 160 paired loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The six cold overview jumps matched 386,560 stereo master frames against the peer loop control.

The app keeps reuse for the verified cue state and limits read-ahead to decks with the changed recording. First-cue timing varied between matching runs. The Mac replay uses simulated input and offline audio. The reported screen freeze, physical touch response and eight-hour A10X set remain open. `TestBuilds/r1291` holds the patch, binary and fixture digests, focused tests and replay timings.

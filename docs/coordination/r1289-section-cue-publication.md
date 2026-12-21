# R1289 · Publish saved section cues once

The first saved-arrangement restore wrote the cue map and then updated its prepared flag. Each write notified observers of the shared performance state. The change sets both fields before publishing that state. The file write still saves the complete preparation.

The same restore now asks the playback worker to warm cue positions only on decks that hold the changed recording. Both decks get the cue update when they hold the same recording. Other performance saves use the existing warming path.

The change keeps the existing arrangement restore timing. The private R1235 replay uses the 64-minute mix, its saved preparation and the four-second peer loop. Each process makes one first load and seven repeats. The pairs alternate binary order with both browser states and source reply timings. The Mac uses an offscreen tablet view, simulated cue input and offline audio.

## Paired Mac results

| Worst measure | Current code | Revised |
| --- | ---: | ---: |
| Held source, first queue gap through saved writes | 26.24 ms | 21.17 ms |
| Held source, repeat queue gap through saved writes | 22.40 ms | 19.78 ms |
| Held source, first cue response | 27.81 ms | 26.25 ms |
| Held source, repeat cue response | 11.20 ms | 12.46 ms |
| Immediate source, first queue gap through saved writes | 21.48 ms | 21.83 ms |
| Immediate source, repeat queue gap through saved writes | 16.60 ms | 17.21 ms |
| Immediate source, first cue response | 21.53 ms | 19.47 ms |
| Immediate source, repeat cue response | 3.64 ms | 5.02 ms |

Late first cues with the source held rose from two to three of four. With immediate replies they decreased from three to two of four. All repeat cues met 16.67 ms. Three revised immediate repeats had a queue gap over 16.67 ms. All control repeats with immediate replies met that limit. One revised immediate repeat used 56.21 ms of host layout CPU across 2,113 layout calls after commit. Its longest queue gap took 13.82 ms.

Two additional closed-browser pairs checked the first cue with the source held. The worst first cue took 21.94 ms on the control and 5.68 ms on the revision. One control cue exceeded 16.67 ms. The longest first queue gap increased from 22.50 to 24.63 ms in those pairs.

All 160 paired loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The six cold overview jumps matched 386,560 stereo master frames against the peer loop control.

## Focused checks

Nine Mac tests passed. The saved-grid test recorded one preparation update on the first restore and zero on an unchanged repeat. Both decks displayed the same restored cues. The manual cue and deliberately empty slot stayed in place. A streamed playback test recorded one new read-ahead request on the incoming deck and zero on the playing peer with a saved cue. The arrangement edit tests kept the saved grid and manual cues.

Keep the single preparation update and the narrower read-ahead request. The Mac cue timings still include late first responses. The reported screen freeze, physical touch and the eight-hour A10X set remain open. `TestBuilds/r1289` holds the source patches, fixture and binary digests, timing logs and focused results.

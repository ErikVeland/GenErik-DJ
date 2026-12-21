# R1290 · Publish grid cues only when preparation changes

The deck checks the grid cue at load commit and after a grid edit. The check previously mutated the observable preparation even when it found the same marker. It now checks a local copy and publishes the result only when the cue bank or its prepared flag changes. A save warms cues only on decks that hold that recording.

The existing cue rules still control allocation, movement and deletion. The first check can add a marker to a free slot. Later checks move an existing marker with the saved grid and respect a deliberately empty slot. A missing track or a marker outside the track still produces no change.

## Test inputs

The catalogue check uses the unmodified private library. The retained 64-minute mix in that library uses its Traktor cue bank and skips the native check. The timing replay uses a disposable copy with just that recording's Traktor reference removed. Both binaries use the same audio, saved grid, waveform, sections and catalogue. The revised replay checks for exactly one grid marker at frame 529,074 on each load. The first setup attempt expected a grid inside the Traktor reference. The grid was already in the saved preparation and the arrangement context.

## Catalogue check

Each binary made 4,320 unchanged checks across 720 Music tracks in the saved 6,036-track library. The cue banks matched throughout. The revised check published zero preparation updates, including checks for an absent track and an anchor at the end of a file.

| Main thread CPU per check | Current code | Revised |
| --- | ---: | ---: |
| Median | 1.709 µs | 1.625 µs |
| 95th percentile | 2.208 µs | 2.083 µs |
| Worst | 27.417 µs | 34.542 µs |

The catalogue timing has no mounted deck views. Seven focused tests passed. They cover an unchanged grid, marker read-ahead, cue deletion, full banks, legacy preparation, the saved bar grid and load rollback. Restoring the marker sent one new read-ahead request on the deck with that recording and zero on the playing peer.

## Private mix replay

The Mac ran eight pairs. Each process made one first load and seven repeats, with the browser closed or expanded. The file provider replied immediately or after a 100 ms wait. The Mac used an offscreen tablet view, simulated cue input and offline audio.

| Worst measure | Current code | Revised |
| --- | ---: | ---: |
| Held source, first queue gap through saved writes | 25.12 ms | 18.88 ms |
| Held source, repeat queue gap through saved writes | 19.82 ms | 19.87 ms |
| Held source, first cue response | 10.17 ms | 9.28 ms |
| Held source, repeat cue response | 10.78 ms | 11.87 ms |
| Immediate source, first queue gap through saved writes | 21.25 ms | 20.89 ms |
| Immediate source, repeat queue gap through saved writes | 16.97 ms | 17.80 ms |
| Immediate source, first cue response | 19.20 ms | 21.09 ms |
| Immediate source, repeat cue response | 3.17 ms | 5.23 ms |

All held cues and all repeat cues met 16.67 ms. With an immediate reply, late first cues decreased from three of four to two of four. The worst immediate first cue increased by 1.89 ms. The 128 native-grid loads kept 388,443 waveform bins, 168 sections and seven section cues. All 64 revised loads had the same single grid marker.

Another 32 loads used the original Traktor reference. They kept the full waveform, 168 sections and eight cues. Every timed load kept the peer loop active. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps in the native-grid fixture matched 386,560 stereo master frames against the peer loop control.

The app keeps the single publication of changed grid cues. Immediate first-load delays, the reported screen freeze and the eight-hour A10X set remain open. `TestBuilds/r1290` holds the source patch, fixture digests, both binaries, focused checks and replay timings.

# R1244 · Observe cue changes by deck

The [first-load profile](r1242-first-gap-profile.md) found view graph updates during the first queue gap. Sections already publish by recording. Cue overlays and hotcue pads read the shared performance preparation. An update for one recording could invalidate cue views on the other deck.

The trial gave each deck its own cue display. It reads the current performance preparation when a recording or its cues change. Each view checks the recording ID before it shows the cues. When both decks hold the same recording, both displays update.

Five focused Mac tests passed. The new check covered different recordings, the same recording on both decks, unloading a deck and replacing the full preparation. It also checked that a quantisation change leaves the cue display alone. The existing checks covered cue recovery, persistence and deletion across a reload.

The original version failed four assertions in the new test. It invalidated the peer display on an incoming cue edit and both displays on a quantisation change. Two stale reads still returned the cue for the previous recording.

## Retained mix comparison

Each process loaded the same 64-minute mix while deck B played a four-second loop. Both versions ran first for each browser state. The first comparison opened the pad row on the loading deck. Each process made one first load and seven repeats.

| Measure with deck A pads open | Original | Trial |
| --- | ---: | ---: |
| Worst first gap after commit | 21.13 ms | 23.16 ms |
| Worst repeat gap through writes | 17.40 ms | 18.66 ms |
| Repeat gaps over 16.67 ms | 3 of 28 | 5 of 28 |
| Worst scheduled cue response | 20.29 ms | 16.04 ms |

The first gap grew in three of four pairs. The cue test scheduled a headphone cue on deck B shortly after selection. The cue result covers that stage of the load.

The second comparison used freshly built binaries with both pad rows open. Each process made one first load and three repeats. The first gap after commit fell in three of four pairs. The largest increase was 2.78 ms.

| Measure with both pad rows open | Original | Trial |
| --- | ---: | ---: |
| Worst first gap after commit | 23.05 ms | 23.68 ms |
| Worst repeat gap through writes | 19.73 ms | 18.39 ms |
| Repeat gaps over 16.67 ms | 5 of 12 | 4 of 12 |
| Worst scheduled cue response | 16.84 ms | 18.49 ms |

The final comparison used the same fresh binaries with only deck A pads open. Each process made one first load and three repeats. The gap after commit grew in both closed-browser pairs and fell in both expanded-browser pairs.

| Measure with deck A pads open, fresh builds | Original | Trial |
| --- | ---: | ---: |
| Worst first gap after commit | 22.53 ms | 22.59 ms |
| Worst repeat gap through writes | 16.75 ms | 17.35 ms |
| Repeat gaps over 16.67 ms | 1 of 12 | 1 of 12 |
| Worst scheduled cue response | 16.13 ms | 15.13 ms |

Keep the per-deck cue display. The observation test confirms that it removes updates for other recordings and rejects stale cue reads. The timings show mixed results across layouts. Both single-pad closed-browser pairs on the fresh builds had a longer first gap. The slowest cue with both rows open also took longer. Keep both cases in the physical check.

All 128 loads retained 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames or I/O errors. The reported 13-second freeze and the A10X touch and display checks remain open.

Use `TDJ_MIX_REPLAY_PEER_HOTCUES=1` to open the pads on deck B during the Mac replay. See `TestBuilds/r1244` for source patches, binary digests, settings, logs and timing tables.

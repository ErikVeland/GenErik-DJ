# R1248 · Publish Traktor cue changes on load

The [scheduled load profile](r1247-scheduled-load-profile.md) found view updates and layer commits between the load and transport requests. The loader ran the mutating Traktor importer on the shared performance state. Even an unchanged import advanced the cue input generation.

The test reproduced the extra publication on a reload with a Traktor reference and on a reload without one. Both cases advanced the cue input generation from three to four. The saved cues stayed the same.

The loader now plans the import before it mutates performance state. Validation and cue merging use the same plan. An import with cue or history changes still applies the plan and queues the save.

Five focused Mac cases passed. Both reload cases kept the same cue generation. The other cases covered the per-deck cue display, edited keys and deleted cues across a load or restart.

## Retained mix replay

The Mac compared both browser states and both run orders with scheduled layout. Each process made one first load and seven repeats. The private mix has a saved Traktor reference. All 64 loads kept the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

| Measure | Original | Revised |
| --- | ---: | ---: |
| Worst first queue gap | 23.37 ms | 24.50 ms |
| Worst repeat queue gap | 17.87 ms | 22.48 ms |
| Repeat gaps over 16.67 ms | 6 of 28 | 6 of 28 |
| Worst headphone cue response | 15.11 ms | 19.90 ms |

The slowest revised response arrived at 23.86 ms. The load request followed at 24.95 ms. The cue response came before the changed import call. The median paired repeat interval from load to transport request fell by 1 ms in three comparisons. It stayed level in the fourth. Those stage times use whole milliseconds.

The app keeps the change because the reload check verifies that it removes the extra publication. End-to-end timing was mixed. The 13-second freeze and physical A10X acceptance remain open.

`TestBuilds/r1248` holds the patches, binary digests, control and revised test logs, paired replay logs and `comparison.txt`.

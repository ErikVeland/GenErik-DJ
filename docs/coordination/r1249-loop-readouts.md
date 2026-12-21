# R1249 · Keep loop readouts local to each deck

The loop stepper and performance menu read the shared preparation to get the number of beats. The Mac observation test showed that a cue-only edit notified that read. This can mark the loop readouts for an update while the load publishes its cues.

In the trial, both readouts used the effective size from their deck display. The display restored saved sizes at startup and published a change when the effective size changed. The button and menu actions continued to use the same model methods.

Four focused Mac checks passed. A cue-only edit left both loop readouts unchanged. A button press changed one deck. A new fallback size updated decks that used it and preserved the override.

## Retained mix replay

The Mac replayed the private 64-minute mix with the four-second loop on deck B. Both browser states ran in both orders with scheduled layout. Each process made one first load and seven repeats. All 64 loads retained the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

| Measure | Current code | Trial |
| --- | ---: | ---: |
| Worst first-load queue gap | 21.82 ms | 23.92 ms |
| Worst repeat queue gap | 18.80 ms | 19.57 ms |
| Repeat gaps over 16.67 ms | 5 of 28 | 9 of 28 |
| Worst simulated headphone cue response | 17.92 ms | 18.90 ms |

The trial increased the worst repeat gap in all four pairs. Cue responses over 16.67 ms rose from one to two per 32 loads. The slowest response finished about 23 ms after selection, before the load request at 26.71 ms. The cause of the longer waits remains open.

Keep the current readouts. `TestBuilds/r1249` holds the trial patch, both binary digests, test logs, replay settings and `comparison.txt`. The reported 13-second freeze and the A10X acceptance checks remain open.

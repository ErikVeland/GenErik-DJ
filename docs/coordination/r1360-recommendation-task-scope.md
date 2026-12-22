# R1360 Scope the browser recommendation task

The song detail view reads the recommendation task key when it lays out the artwork, metadata and load controls. The key observes catalogue and playback state. The trial lets a view modifier observe the key so those inputs can refresh the task separately from the detail layout.

Both paths use the same key, refresh operation and cancellation conditions. The detail pane still reads the selected and retained song information through the existing paths.

## Verification

The hosted check closes the browser, changes the catalogue while it is closed and opens it again. The old task cancels, the new task reads the latest revision and the host body keeps its original evaluation count.

One Release executable compares both paths with the private 64-minute mix and the four-second peer loop. Each process walks 448 catalogue steps before one first load and three repeats. Each load waits 25 ms between highlight and selection.

For each source reply, the replay runs both path orders. The held reply waits 100 ms. The headphone cue falls due 4 ms after selection. The software audio renderer uses 512 frames and compares every master frame with an independent peer render.

The replay counts detail evaluations before selection, from selection to transport commit and from commit through saved writes. It also records the first callback, the native cue, the first changed headphone buffer and the pending and full waveform mounts.

## Paired results

| Music reply and pair | First callback (ms) | First native cue (ms) | First changed headphone buffer (ms) | First full waveform (ms) |
| --- | ---: | ---: | ---: | ---: |
| Immediate, first pair | 12.08 → 14.19 | 7.92 → 10.09 | 15.55 → 16.62 | 48.33 → 56.99 |
| Held, first pair | 11.57 → 14.16 | 7.45 → 10.05 | 8.64 → 13.60 | 121.04 → 121.94 |
| Immediate, reversed pair | 11.76 → 12.29 | 7.67 → 8.19 | 16.86 → 20.01 | 47.05 → 48.35 |
| Held, reversed pair | 10.93 → 10.98 | 6.82 → 6.87 | 10.99 → 13.43 | 122.61 → 122.15 |

Each cell lists the existing scope first and the trial second. The first callback and full waveform timings start at selection. The cue timings start at the cue deadline.

Both paths evaluated the detail view 56 times before selection and once during each of the 16 loads. Both recorded zero evaluations from commit through saved writes. The first native cue took longer in all four pairs. The full waveform arrived 1.30 and 8.66 ms later in the two immediate pairs.

Both paths had five headphone signal changes over 16.67 ms. The worst first signal change took 16.86 ms in the existing path and 20.01 ms in the trial. The worst repeat took 20.82 and 19.84 ms.

## Decision

Restore the existing task scope and retain the trial evidence.

Five focused Release tests passed. All 32 real mix loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The master matched 7,830,528 peer frames. The stream reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1360` holds the trial patches, executable, fixture digests and both run orders. The result covers the Mac replay. The reported freeze, physical A10X response and eight-hour acceptance remain open.

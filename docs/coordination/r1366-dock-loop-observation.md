# R1366 Scope track and loop observation to the dock button

The dock read each deck’s loop state and its loaded track while it built both columns. The loaded track read also observed waveform updates. The trial puts these reads in each Loop button. The dock retains the same controls, colours, position and accessibility labels. The Loop button still uses the existing synced exit action.

## Replay

The Mac uses the same direct Music command and private 64-minute mix as [R1364](r1364-selection-cue-deadlines.md). Each process makes a first load and three repeats after a 448-step catalogue walk. The other deck stays in the four-second loop. The test compares the software master with an independent peer loop at 512 frames per buffer.

The immediate reply uses cues due at 4 and 28 ms. The held reply waits 100 ms and uses a cue due at 112 ms. The same command runs with dismissal at selection and with the browser already closed. The early recheck reverses the order of the versions.

## Immediate source reply

Each cell lists the control first and the trial second. Native and buffer times start at the cue deadline.

| Browser and cue deadline | First callback (ms) | First native cue (ms) | First headphone buffer (ms) | Worst repeat headphone buffer (ms) |
| --- | ---: | ---: | ---: | ---: |
| Dismissal, 4 ms | 17.47 → 15.03 | 13.38 → 10.94 | 23.86 → 13.48 | 24.45 → 23.43 |
| Already closed, 4 ms | 13.13 → 13.23 | 9.04 → 9.13 | 12.79 → 15.68 | 20.70 → 17.83 |
| Dismissal, 28 ms | 15.67 → 14.55 | 9.08 → 7.82 | 14.62 → 12.07 | 7.43 → 11.81 |
| Already closed, 28 ms | 15.38 → 21.21 | 11.31 → 18.59 | 17.99 → 20.94 | 14.12 → 15.12 |

The trial removed one late first cue and one late repeat at dismissal with the 4 ms deadline. With the browser already closed, the first 28 ms cue took longer and both versions exceeded 16.67 ms.

## Recheck and held source reply

| Browser and cue deadline | First callback (ms) | First native cue (ms) | First headphone buffer (ms) | Worst repeat headphone buffer (ms) |
| --- | ---: | ---: | ---: | ---: |
| Dismissal, 4 ms, reversed | 16.63 → 19.51 | 12.52 → 15.37 | 16.72 → 19.46 | 21.60 → 26.44 |
| Already closed, 4 ms, reversed | 19.21 → 20.90 | 15.10 → 16.77 | 18.38 → 23.47 | 22.04 → 30.48 |
| Dismissal, 112 ms, held | 16.79 → 17.34 | 11.48 → 11.75 | 17.58 → 19.39 | 14.56 → 16.13 |
| Already closed, 112 ms, held | 21.02 → 18.87 | 13.50 → 16.85 | 14.37 → 19.90 | 13.81 → 18.24 |

Both reversed early pairs had a slower first cue. With a held reply and the browser already closed, the first deck-to-transport interval rose from 23.03 to 26.53 ms. That pair added one late first cue and one late repeat.

Across the 32 loads per version, late cues fell from 15 to 14. The worst headphone buffer rose from 24.45 to 30.48 ms. In the matched repeat that took 30.48 ms, native submission rose by 0.29 ms. The first buffer after the deadline fell 7.88 ms later. Both commands arrived after two buffers had already rendered. Set aside the trial because the held closed-browser run added two late cues and the reversed early runs took longer.

## Verification scope

Five focused Release tests passed. The observation check refreshed a loaded waveform. The track observer fired once and the dock layout observer stayed quiet. The other checks covered loading feedback, Reduce Motion and browser dismissal. The iOS SDK parsed the changed source.

All four dock images matched byte for byte across both decks and widths. Seventeen of 24 decoded workspace images matched. The seven differing views also varied across two runs of the same control executable.

All 64 real-mix loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The software master matched 15,174,656 peer frames. The stream reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1366` holds the patches, input digests, executables and raw replay logs. The reported freeze, physical A10X response and eight-hour acceptance remain open.

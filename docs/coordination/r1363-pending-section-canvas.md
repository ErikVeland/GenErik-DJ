# R1363 Skip the empty section layer during Music loading

The deck mounts the section-colour Canvas behind its header. During a pending Music selection, the Canvas returns before it draws anything. The trial leaves that background out while the selection is pending. The loaded deck still draws its section tint and bar boundaries in the same area.

The whole-header bitmap check varied on deck A. The targeted check captures the three-point section band on each deck. It verifies that the pending band matches with and without saved sections on the outgoing track. The band returns pixel for pixel when the track is ready.

## Replay

The Mac walks 448 catalogue steps and selects the private 64-minute mix while the other deck plays its four-second loop. Each process makes a first load and three repeats. Both layouts run first once with an immediate Music reply and once with a 100 ms hold.

The cue falls due 4 ms after selection. The software renderer uses 512-frame buffers and compares the master with an independent peer render. The replay measures the pending waveform, layout CPU through the first callback, native cue submission and the full waveform handoff.

## Browser closes at selection

| Music reply and pair | First callback (ms) | Layout CPU before the first callback (ms) | First native cue (ms) | First full waveform (ms) |
| --- | ---: | ---: | ---: | ---: |
| Immediate, first pair | 13.66 → 12.18 | 2.77 → 2.46 | 9.56 → 8.08 | 52.10 → 48.06 |
| Immediate, reversed pair | 12.91 → 12.29 | 2.58 → 2.46 | 8.81 → 8.19 | 46.60 → 48.83 |
| Held, first pair | 13.21 → 12.55 | 2.97 → 2.80 | 9.08 → 8.43 | 123.79 → 122.50 |
| Held, reversed pair | 12.66 → 11.99 | 2.62 → 2.36 | 8.55 → 7.87 | 127.00 → 123.37 |

The table gives the existing Canvas first and the trial second. Callback and waveform times start at selection. Cue times start at the cue deadline.

The first native command arrived 0.62 to 1.47 ms sooner in the four pairs. All first headphone signals met 16.67 ms. The worst repeat callback rose from 14.55 to 15.96 ms. Late headphone signals rose from two to three of 12 repeats.

## Browser already closed

| Music reply | First callback (ms) | Layout CPU before the first callback (ms) | First native cue (ms) | First changed headphone buffer (ms) | First full waveform (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Immediate | 17.73 → 18.46 | 3.15 → 2.51 | 13.57 → 14.37 | 15.50 → 20.69 | 56.22 → 54.96 |
| Held | 17.04 → 20.01 | 2.03 → 2.83 | 12.81 → 15.85 | 15.59 → 23.03 | 132.40 → 129.00 |

Both first headphone buffers exceeded 16.67 ms in the trial. Late headphone signals rose from five to six of six repeats. Set aside the trial because it adds late cues in both browser states.

## Verification scope

Four focused Release tests passed across nine cases. The iOS SDK parsed the changed source. All 48 real-mix loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The software master matched 11,373,056 peer frames with zero read misses, missing frames and I/O errors.

`TestBuilds/r1363` holds the render captures, test executables, source patches, input digests and raw replay logs. The reported freeze, physical A10X response and eight-hour acceptance remain open.

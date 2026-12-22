# R1421 Hide the fully closed tablet browser during playback

[R1395](r1395-host-layout-boundaries.md) found Core Animation commits between host layout and the first queued callback. This trial tests whether browser opacity affects that interval. It makes the two-deck tablet browser transparent at its closed stop while a deck is active. The browser stays mounted with its scroll state, geometry and input ownership.

## Checks

The Mac uses one Release executable with a replay setting to select the trial. A short fixture drives deck B while the render check captures both browser modes in landscape and portrait. The capture waits 400 ms for each drawer transition to settle.

All 18 workspace capture pairs matched pixel for pixel. Four tests passed for the browser header pull, drag limits, resize during a Music load and drawer input. The iOS SDK syntax check passed.

The timing replay walks 448 catalogue steps before it loads the private R1235 mix. It runs one first load and three repeats while the other deck loops. The browser starts partly open. With an immediate Music reply, the cue falls due 4 ms after selection or 5 ms after the deck request. The 59 ms selection cue uses a 100 ms Music reply delay. Each mode runs first once per schedule.

The 512-frame software buffers keep the existing 16.67 ms cue deadline.

## Results

The table gives the slowest first-load and repeat times across both run orders. The callback and full waveform times start at selection. The headphone buffer time starts at the cue deadline.

| Cue schedule | Browser at closed stop | First callback | Repeat callback | First full waveform | First headphone buffer | Late buffers |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 4 ms after selection | Clipped | 40.23 ms | 46.97 ms | 76.39 ms | 40.71 ms | 8/8 |
| 4 ms after selection | Transparent | 33.73 ms | 39.63 ms | 68.17 ms | 37.05 ms | 8/8 |
| 5 ms after deck request | Clipped | 40.49 ms | 42.60 ms | 75.77 ms | 22.56 ms | 2/8 |
| 5 ms after deck request | Transparent | 42.40 ms | 44.34 ms | 80.78 ms | 25.53 ms | 3/8 |
| 59 ms after selection, held reply | Clipped | 39.08 ms | 42.60 ms | 132.76 ms | 12.15 ms | 0/8 |
| 59 ms after selection, held reply | Transparent | 37.15 ms | 40.73 ms | 127.59 ms | 11.07 ms | 0/8 |

With the cue due at 4 ms, the trial shortened the first callback by 6.50 to 9.27 ms. The interval from pending mount to callback decreased by 3.26 to 5.07 ms. All 16 cues in this schedule still missed the deadline.

With the cue due after the deck request, the trial delayed both first callbacks and added one late repeat. One trial process recorded a 20.20 ms gap between software render callbacks.

With the Music reply held, the trial shortened the first callback by 1.92 to 5.17 ms. All four first callbacks occurred before the audio reply and the fixed cue deadline. All 16 cues in this schedule met the deadline.

All 48 paired loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 11,537,920 stereo frames with zero read misses, missing frames or I/O errors.

## Decision

Keep the current browser presentation. With the cue tied to the deck request, both first headphone buffers took longer and one more repeat missed the deadline. The reported freeze and physical A10X response remain open.

`TestBuilds/r1421` holds the trial patch against `28c01903`, executable and fixture digests, captures and replay logs. The first attempt at the 59 ms schedule grouped four labels into one argument. A corrected attempt found one repeat that committed before the cue handler. The paired replay held the Music reply in both modes and kept the original pre-commit check and deadline.

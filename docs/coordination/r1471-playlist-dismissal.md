# R1471 · Compare playlist layout during dismissal

The playlist browser widens its two remaining columns when it clears the loaded song. The tablet workspace clips the browser below the decks during dismissal. The trial keeps the detail column at its selected width through this change. The browser still clears the selection and disables input on the closed panel.

## Private playlist replay

The Mac walks 448 Songs pages, opens the 208-entry Music playlist and highlights the exact mix entry. It releases the Load slider while the other deck keeps its four-second loop. Each process loads the mix once and then repeats the load three times. The cue falls due 4 ms after selection. The replay keeps the 512-frame buffer and the 16.67 ms limit. [Long source hold](r1470-long-music-source-wait.md)

The optional `TDJ_MIX_REPLAY_PLAYLIST=1` route uses the saved playlist occurrence ID for the highlight. It uses mouse events to open the playlist and to operate the Load slider and headphone button.

Each pair shows the control followed by the trial in milliseconds. The display columns use software intervals that overlap selection through transport commit.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Expanded, control first | 30.20 → 42.75 | 46.09 → 40.07 | 81.13 → 88.87 | 33.30 → 44.58 | 44.72 → 43.61 |
| Expanded, trial first | 48.17 → 24.47 | 49.24 → 32.62 | 91.92 → 77.44 | 41.56 → 26.78 | 49.38 → 32.84 |
| Partly open, control first | 42.47 → 50.23 | 60.58 → 48.88 | 83.08 → 90.86 | 35.53 → 42.82 | 64.81 → 54.38 |
| Partly open, trial first | 69.43 → 55.01 | 56.03 → 45.97 | 110.21 → 107.92 | 66.46 → 52.96 | 52.68 → 71.14 |

The worst repeat display gap shortened in all four pairs. The first cue and waveform took longer at both heights in the first run order. All 32 cues missed the deadline. The slowest cue changed the signal by 50.06 ms and reached the audible threshold at 71.14 ms. All cue commands reached the first available native render block.

Music returned the source 1.11 to 3.57 ms after selection. The first pending view mounted 11.25 to 42.87 ms after selection. Once the cue fell due, the wait for its handler took 17.90 to 58.22 ms. The replay puts the largest early delay before the cue handler.

All 32 loads restored the exact audio, 388,443 bins, 168 sections and eight cues. The peer loop matched 8,468,480 stereo frames with zero streaming faults.

## Decision

Keep the current playlist layout and the mounted playlist replay. First-load timing changed with run order. The trial also delayed the worst repeat headphone response in one partly open pair. The early cue deadline, reported freeze and physical A10X response remain open.

Five focused tests passed across nine cases on the final source. They cover cue timing, stale browser dismissal, slider cancellation and peer deck continuity. Eight final playlist loads passed the audio and waveform checks at both heights. The peer loop matched another 2,125,312 stereo frames. All eight early cues still missed the deadline.

The control uses application source `3ac18141`. The local evidence in `TestBuilds/r1471` includes the trial patch, executable digests and all replay logs. The first build reached symbol export, which the workspace sandbox blocked. The first replay launch could not apply its network-denied profile inside that sandbox. The retries completed with the network-denied profile applied to every timed replay.

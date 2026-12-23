# R1477 · Compare retaining the selection drawn by the clipped browser

A live tablet load clears the browser selection as it closes. The browser keeps its clipped views mounted. Clearing the selection can still change the row highlight, the detail controls and the playlist columns while the deck view expands.

The initial trial cleared the load target immediately and kept the drawn selection until the browser opened. The row, detail pane and playlist columns continued to use that drawn selection. Load and prep actions still checked the current target. A slider release also checked the selection revision that owned the contact. Reopening and selecting the same song could no longer make an old contact current again.

The final change retains the drawn selection only when the live tablet browser starts fully expanded. The partly open results with a held Music reply led to that limit. The selection revision check applies at both heights.

## Mounted input check

The browser starts at 346 points in the tablet workspace. Deck B plays the real R1235 peer recording in a four-second loop. Dismissal clears the load target and leaves the row and detail selection in the clipped view. Reopening restores the browser height and clears the drawn selection.

The Mac probe started a Load slider drag, dismissed the browser and reopened it before mouse-up. It then selected the same recording. Releasing the old drag left Deck A and the prep list empty. A new drag loaded the verified 64-minute mix and its 388,443 saved bins. Deck B kept its generation, playhead and loop.

Six focused Release Mac tests passed across 14 cases on the wider trial. They cover active and idle selection, browser ownership, resize during source opening and waveform handoff. The iOS SDK parsed all four changed application files.

## Mounted replay with immediate Music replies

The control executable uses source `55dd5e4e`. The next commit, `5f64e124`, changes only the test record. Each process walks 448 catalogue steps and loads the 64-minute mix four times with the mounted slider. The other deck plays its four-second loop. The headphone cue falls due 4 ms after selection. The 512-frame buffer and 16.67 ms deadline stay in force.

Each cell gives the control followed by the trial in milliseconds. Display gaps overlap selection through transport commit.

| Browser and run order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open Songs, control first | 34.54 → 36.93 | 45.33 → 48.66 | 88.19 → 90.98 | 40.52 → 40.42 | 52.11 → 48.30 |
| Partly open Songs, trial first | 38.11 → 44.47 | 55.46 → 38.14 | 89.73 → 102.65 | 40.87 → 53.62 | 48.84 → 39.92 |
| Expanded native playlist, control first | 40.85 → 33.90 | 41.76 → 37.31 | 98.83 → 90.26 | 44.50 → 39.61 | 44.20 → 38.94 |
| Expanded native playlist, trial first | 47.75 → 37.42 | 49.49 → 40.91 | 96.53 → 86.56 | 50.60 → 42.39 | 47.83 → 35.07 |

The slowest repeat headphone buffer arrived 3.81 to 12.76 ms sooner across the four pairs. Both expanded playlist pairs reached the first host layout sooner. Its CPU time fell from 7.60 to 5.21 ms and from 8.06 to 4.01 ms. The first partly open cue took 12.74 ms longer in the trial-first pair. Its wait for the main-thread handler grew from 33.46 to 39.92 ms.

All 32 early cues missed 16.67 ms. All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,440,832 stereo frames with zero streaming faults. A separate four-load replay applied detail and overview contacts before acceptance. The outgoing playhead stayed in place and the peer matched another 1,056,256 stereo frames.

## Partly open Songs with the Music reply held

The second comparison held the Music reply for 100 ms. It kept the same catalogue walk, mounted slider, peer loop and cue deadline.

| Run order | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: |
| Control first | 48.73 → 40.98 ms | 29.49 → 49.13 ms |
| Trial first | 35.82 → 42.81 ms | 52.57 → 49.08 ms |

The first cue improved in one pair and took longer in the other. The worst repeat took 19.64 ms longer with the control first and improved by 3.48 ms in the reverse order. All 16 loads kept the peer audio exact across 4,198,400 stereo frames. Each cue missed the deadline.

## Expanded native playlist with the Music reply held

The expanded playlist comparison used the same 100 ms wait. The headphone cue arrived while the reply was still pending in every load.

| Run order | First host layout CPU | First headphone buffer | Worst repeat headphone buffer | First full waveform |
| --- | ---: | ---: | ---: | ---: |
| Control first | 8.35 → 3.38 ms | 50.91 → 29.23 ms | 52.31 → 38.96 ms | 124.15 → 136.35 ms |
| Trial first | 8.03 → 4.95 ms | 43.59 → 39.93 ms | 45.65 → 34.54 ms | 123.56 → 132.37 ms |

Both expanded playlist pairs reached the first headphone buffer sooner. The full waveform arrived later in both first loads. All 16 loads kept peer audio exact across 4,217,856 stereo frames. Each cue missed the deadline.

## Verification of the expanded-only change

The mounted contact check passed at both 692 and 346 points. The expanded browser kept its clipped selection. The partly open browser cleared it. At both heights, the old release left Deck A empty after reopen and reselection. A new drag loaded the exact saved mix.

Six focused Release Mac tests passed across 16 final cases. The iOS SDK parsed the four changed application files. The final expanded playlist runs delivered the first cue in 30.04 ms with an immediate reply and 42.46 ms with a held reply. Their slowest repeats were 35.76 and 36.31 ms.

Each cell shows control followed by the final change for the expanded Songs browser.

| Run order | First headphone buffer | Worst repeat headphone buffer | First full waveform |
| --- | ---: | ---: | ---: |
| Control first | 34.00 → 35.16 ms | 40.51 → 34.47 ms | 81.05 → 91.51 ms |
| Change first | 33.18 → 29.86 ms | 37.65 → 35.30 ms | 88.49 → 91.74 ms |

All 32 verification loads kept the peer audio exact across 8,414,720 stereo frames. These runs include the partly open browser and the detail and overview contact check. The outgoing playhead stayed in place. All early cues missed 16.67 ms.

The reported freeze, physical A10X response and eight-hour set remain open. `TestBuilds/r1477` holds the source patches, executable digests and raw replay logs. The initial mounted probe started before the browser registered its viewport. The corrected probe waited for the workspace to mount before it set the browser height.

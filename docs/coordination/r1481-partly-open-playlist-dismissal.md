# R1481 · Retain a clipped playlist selection after a live load

[R1480](r1480-matched-browser-dismissal.md) found that clearing the drawn playlist selection delayed the first cue at the same browser height. It also found a longer wait from partly open playlists. This trial tests the same selection policy while the two decks resize.

The trial keeps the drawn selection when the retained tablet browser closes around a selected playlist occurrence during playback. It clears the load target immediately and advances the contact revision. Reopening the browser clears the clipped selection. The existing expanded policy also applies during playback.

## Private playlist replay

The control uses Release source `551b92a8`. Both builds use the same private R1235 recording and the same row in the 208-entry Music playlist. Each process walks 448 catalogue steps. It then uses the mounted Load slider to make one first load and three repeats. The other deck plays a four-second loop. The cue falls due 4 ms after input. Keep the 512-frame buffer and 16.67 ms cue deadline.

The browser starts at 346 points. Both builds run first once with an immediate Music reply and once with a 100 ms hold. Every recorded display gap overlaps selection through transport commit.

Each cell gives the control followed by the trial in milliseconds. The cue columns measure the first change in the headphone signal. The loaded waveform column measures the first mount with full coverage on the loaded deck.

| Music reply and order | First display gap | Worst repeat display gap | First cue signal | Worst repeat cue signal | First full loaded waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held, control first | 58.46 → 53.00 | 55.18 → 49.65 | 53.71 → 52.24 | 54.53 → 47.15 | 117.99 → 117.72 |
| Held, trial first | 70.81 → 53.28 | 54.05 → 54.02 | 67.30 → 56.59 | 56.27 → 53.84 | 119.76 → 120.98 |
| Immediate, trial first | 60.47 → 48.45 | 51.38 → 43.02 | 64.76 → 49.97 | 51.60 → 47.31 | 105.46 → 95.01 |
| Immediate, control first | 36.64 → 57.53 | 49.92 → 43.26 | 43.91 → 55.59 | 53.13 → 49.94 | 85.25 → 102.82 |
| Immediate recheck, control first | 58.98 → 48.88 | 58.72 → 45.09 | 56.04 → 51.20 | 58.75 → 51.57 | 103.35 → 98.84 |
| Immediate recheck, trial first | 68.84 → 51.78 | 61.78 → 44.42 | 67.42 → 54.76 | 57.44 → 47.32 | 112.61 → 94.61 |

The worst repeat signal changed 2.43 to 10.12 ms sooner in every pair. The worst repeat display gap also shortened in every pair. The first signal changed sooner in five of six pairs. It took 11.68 ms longer in the initial immediate pair with the control first. That pair also took 17.57 ms longer to mount the first full loaded waveform. The first cue and full waveform arrived sooner in both immediate rechecks.

The cue probe also measures the audible threshold. In two trial repeats the signal changed by 44.07 and 47.78 ms. The threshold arrived at 119.35 and 133.58 ms. A control repeat reached it at 98.37 ms. The real signal and the independent reference reached the threshold at the same output frame, 964,616, in all three repeats.

All 48 timed loads kept the peer loop exact across 12,792,320 stereo frames with zero streaming faults. All 48 early cues missed the 16.67 ms deadline.

## Interaction checks

Four focused Release tests passed across 14 cases. They cover the two browser heights, idle and playing decks, playlist occurrences and Songs rows. They also cover dismissal ownership, keyboard focus and the pending waveform under a held transport. The iOS SDK parsed the two changed application files.

The separate Mac probe opened the real playlist at 346 points. An old slider release after dismissal and reopen left the incoming deck and prep list empty. A fresh drag loaded the exact recording and its 388,443 saved bins. The peer kept its loop, playhead and generation.

A separate mounted replay applied detail and overview contacts before transport accepted the new track. The outgoing playhead stayed in place. The four loads matched another 1,057,792 peer stereo frames with zero streaming faults.

## Check after the build 427 source update

The combined source at `b4e370f9` includes build 427's native loader and keyboard changes. Eight focused Release tests passed across 21 cases. They include native contact coordinates, stale selection, keyboard resize and loading onto an ended deck.

The same executable ran at 346 points with each selection policy. Each cell gives the cleared value followed by the retained value in milliseconds.

| Music reply and order | First display gap | Worst repeat display gap | First cue signal | Worst repeat cue signal | First full loaded waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Immediate, cleared first | 63.67 → 44.82 | 54.73 → 43.21 | 65.64 → 47.31 | 56.43 → 51.74 | 111.02 → 100.05 |
| Immediate, retained first | 62.73 → 49.50 | 57.04 → 47.87 | 64.74 → 53.24 | 58.07 → 51.19 | 104.58 → 97.26 |
| Held, cleared first | 59.32 → 55.40 | 60.80 → 50.15 | 61.62 → 61.20 | 58.62 → 51.62 | 120.39 → 120.59 |

Both immediate pairs reduced the first display gap, cue wait and time to the full waveform. The held pair reduced the slowest repeat cue signal by 7.00 ms. All 24 timed loads kept the peer loop exact across 6,384,640 stereo frames. All 24 early cues missed the 16.67 ms deadline.

The mounted slider probe passed again on the combined source. The detail and overview touches also preserved the outgoing playhead before acceptance. Those four handoff loads matched another 1,054,720 peer stereo frames.

Keep the clipped playlist selection during partly open live dismissal. The next check on A10X needs first-load timing and repeat touch response under the same two-deck workload. The reported freeze, cue deadline and physical acceptance remain open. `TestBuilds/r1481` holds the source patch, executable digests, replay settings and logs.

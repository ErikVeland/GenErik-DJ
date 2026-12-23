# R1497 · Stop pulsing the clipped Load slider

The tablet keeps the browser detail pane mounted after a load. The playing deck letter on the clipped Load slider still observed the changing playhead. Each playback snapshot could update the hidden letter.

The letter now samples the playhead only when the retained browser has left its closed stop. Reopening the browser resumes the pulse at the current playhead. The load gesture still checks the live transport when it releases a contact.

## Verification

The focused observation test changes the playback snapshot while the tablet browser is closed. The update does not notify the pulse observer. Reopening notifies the observer, and the next observation reads the same pulse as the ordinary open slider.

Seven focused Release tests passed. They cover observation, dismissal ownership, keyboard resize, waveform handoff and headphone cue readback. In the mounted fixture, all 22 workspace and waveform captures matched the control pixel for pixel across both orientations. The iOS SDK parsed both source files.

## Private mix replay

The Mac replay uses the private 64-minute mix and the four-second peer loop. Each process walks 448 catalogue steps and opens the same 208-entry playlist before one first load and three repeats. The browser starts partly open at 346 points. The mounted headphone cue falls due 4 ms after selection.

Two pairs use a 100 ms Music reply and two use an immediate reply. Each reply runs in both orders. The control matches build 429. The software audio block stays at 512 frames and the headphone cue limit at 16.67 ms.

Each cell gives the first load and slowest repeat in milliseconds. Cue time starts when the cue falls due and ends at the first changed headphone buffer. The display gap covers selection through transport commit. Full waveform time starts at selection.

| Reply and order | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held A | Control | 51.39 / 56.40 | 48.31 / 50.40 | 122.95 / 122.50 |
| Held A | Trial | 46.77 / 49.79 | 39.54 / 46.23 | 117.56 / 113.72 |
| Held B | Trial | 47.98 / 47.39 | 42.44 / 51.87 | 116.99 / 114.00 |
| Held B | Control | 39.30 / 50.71 | 39.34 / 43.16 | 119.16 / 117.14 |
| Immediate A | Trial | 47.07 / 46.10 | 40.54 / 39.99 | 81.47 / 54.12 |
| Immediate A | Control | 32.14 / 46.36 | 34.31 / 47.42 | 67.06 / 60.18 |
| Immediate B | Control | 36.91 / 47.09 | 30.40 / 48.90 | 70.67 / 60.91 |
| Immediate B | Trial | 32.22 / 46.54 | 29.32 / 42.37 | 62.52 / 59.53 |

The slowest repeat cue improved by 0.26 to 6.61 ms in all four pairs. The slowest repeat full waveform improved by 1.39 to 8.77 ms. The slowest repeat display gap improved in three pairs and grew by 8.72 ms in Held B. First cues arrived sooner in two pairs and took longer in two.

All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,499,712 stereo frames with zero streaming faults. All 32 cues exceeded 16.67 ms.

## First-load recheck

Both slower first cues occurred when the trial ran first. The recheck keeps that order and repeats both reply modes.

| Reply | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held | Trial | 35.73 / 51.16 | 41.67 / 44.52 | 119.59 / 116.94 |
| Held | Control | 36.83 / 53.90 | 43.10 / 54.74 | 118.23 / 119.31 |
| Immediate | Trial | 39.40 / 48.83 | 42.50 / 49.08 | 83.09 / 63.83 |
| Immediate | Control | 37.71 / 51.28 | 39.46 / 50.59 | 74.64 / 61.39 |

The held first cue arrived 1.10 ms sooner in the recheck. The immediate first cue took 1.69 ms longer, and its full waveform took 8.45 ms longer. Both rechecks shortened the slowest repeat cue. All 16 recheck loads matched another 4,236,288 stereo frames with zero streaming faults. All 16 cues exceeded the limit.

## Decision

Keep the visibility check. It removes playhead observation from the clipped slider and shortens the slowest repeat cue in all six comparisons. The first full waveform took longer in both immediate pairs where the trial ran first. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1497` contains the tested patch, executable digests, captures, settings and raw replay logs.

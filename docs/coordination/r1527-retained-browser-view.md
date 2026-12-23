# R1527 · Compare reusing the retained browser view during deck resize

[R1526](r1526-pending-mount-cpu.md) located the early delay in main-thread graph and layer work. That trace sampled the browser detail and Load slider before the first host layout. The tablet already retains its clipped browser through dismissal.

The trial makes the browser wrapper equatable on the model, library and browser layout inputs. The import bindings keep the same owner within each workspace. SwiftUI can reuse the wrapper when those inputs match. The browser still observes its own selection, panel and catalogue changes.

Six focused Mac Release tests passed. They cover the closed stop, browser drag, load ownership, search dismissal, pulse observation and waveform handoff. All 22 workspace and waveform captures matched pixel for pixel in portrait and landscape. The iOS SDK parsed the changed source.

## Mounted replay

The Mac comparison uses R1526 as the control. Each run walks 448 catalogue steps and opens the same 208-entry playlist. The mounted slider makes one first load and three repeats of the private R1235 mix. The browser starts partly open at 346 points. The other deck plays a four-second loop.

The replay keeps the 512-frame software buffer and 16.67 ms cue limit. The mounted headphone cue falls due 4 ms after selection. The comparison measures main CPU before the pending deck mounts, display gaps, the first cue and the full waveform.

Each cell gives the first load and worst repeat. Values are trial minus control in milliseconds. The cue column measures the first changed headphone signal.

| Music reply and order | CPU to pending mount | Cue signal | Full waveform | Display gap |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −6.83 / −3.18 | −13.99 / −3.08 | −2.11 / −3.41 | −6.99 / −7.99 |
| Held, trial first | +7.98 / +0.83 | +13.85 / −0.59 | +9.72 / −23.24 | +16.81 / +6.56 |
| Immediate, trial first | +1.78 / +4.71 | +7.28 / +3.24 | +14.67 / +4.31 | +1.93 / +7.62 |
| Immediate, control first | +3.07 / −1.02 | −0.78 / +0.26 | +5.05 / +4.61 | −1.13 / −5.66 |

The first pending mount used more CPU in three of four comparisons. With immediate replies, the first and slowest repeat full waveform arrived later in both orders. All 32 loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched 8,480,768 stereo frames with zero streaming faults. All 32 early cues exceeded 16.67 ms at both the first-signal and audible thresholds.

## Cue signal and audible threshold

One immediate-reply repeat reached the audible threshold at 70.82 ms. The native transport accepted the command at 33.26 ms. The first available block changed the signal at 38.78 ms. The trial and the independent reference reached the audible threshold at output frame 964,616. The same threshold frame appears in the [R1481 replay](r1481-partly-open-playlist-dismissal.md).

The audio in that part of the loop took 32.04 ms to reach the threshold after the signal changed. Keep both timings when comparing cue response. The audible measurement describes the sound. The first changed block helps locate delays before the signal reaches that level.

## Decision

Archive the trial. The first held-reply gain reversed with run order, and the immediate-reply waveform handoff took longer in both pairs. The original freeze and physical A10X acceptance remain open.

`TestBuilds/r1527` holds the exact patch, binary digests, captures, replay settings and logs. The repository check reports the same ten historical archive links as the control.

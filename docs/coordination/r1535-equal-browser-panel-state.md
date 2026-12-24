# R1535 · Skip identical browser panel writes

The tablet workspace observes `WorkspaceLibrary.panel` to place the decks and clip the retained browser. Updating the viewport or setting the presentation again could notify that workspace even when the complete panel state stayed equal.

The trial compares the complete panel state before publishing it. The comparison includes both orientations, the remembered open height and drag bookkeeping. Real geometry and drag changes still publish through the existing setter.

## Observation probe

The probe compiles the same workspace class and panel state from current `main` and the trial. It sets the presentation again, submits the same viewport and cancels an inactive drag. It then toggles the presentation and checks the restored height.

| Starting position | Unchanged writes notified by control | Unchanged writes notified by trial |
| --- | ---: | ---: |
| Open | 3 | 0 |
| Closed | 3 | 0 |

Both versions notified the observer once for the real presentation change. The retained content height matched before and after the unchanged writes.

Seven Mac Release tests passed across 19 cases. They cover equal writes, drag ownership, release at the closed stop, search-keyboard resize, retained Load selection and reopen.

## Mounted replay

The control executable matches `main` at `7d9f8d52` for app and replay source. The trial adds the equality check and an observation test. The iOS SDK parsed the changed app files.

Each Mac process scrolls the catalogue 448 steps and opens the same 208-entry playlist. The browser starts at 346 points. The mounted Load slider selects the 64-minute R1235 mix once and repeats it three times. The playing deck keeps its four-second loop.

Both builds use the scrolling detail renderer. The replay schedules the headphone cue with a 4 ms delay just before releasing the slider. It keeps the 512-frame audio buffer and 16.67 ms cue limit. It runs immediate and 100 ms held Music replies in both orders without Instruments.

Each cell gives the first load and the slowest repeat. Values are trial minus control in milliseconds. Negative values mean an earlier result or a shorter interval.

| Reply and run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, control first | −0.82 / +3.43 | +0.60 / +9.75 | −5.79 / +1.71 | −1.87 / +3.93 |
| Immediate, trial first | +8.24 / +10.06 | +8.83 / +14.49 | +15.61 / +11.32 | +9.01 / +18.06 |
| Held, trial first | +6.59 / −2.13 | +12.91 / −2.48 | +10.46 / −0.07 | +6.46 / −0.76 |
| Held, control first | −4.26 / +0.95 | −1.32 / +9.02 | −3.70 / +0.60 | −8.27 / −0.49 |

Both immediate pairs delayed the slowest repeat cue and the slowest repeat full waveform. The first-cue effect changed direction across held pairs. All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,479,232 stereo frames with zero stream faults. All 32 early cues exceeded the limit.

## Immediate-reply recheck

| Run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Trial first | +2.99 / −1.86 | +9.18 / +5.14 | +1.27 / +1.37 | −2.47 / −1.59 |
| Control first | −0.27 / −2.14 | −8.16 / −5.73 | +5.27 / +4.08 | +0.63 / −0.99 |

The slowest repeat cue changed direction across the rechecks. The worst repeat display interval grew in all four immediate comparisons. All 16 recheck loads restored the saved preparation. The playing deck matched another 4,264,960 stereo frames with zero stream faults. All early cues exceeded the limit.

## Decision

Archive the trial. The observation probe confirmed fewer notifications. The mounted replay still recorded longer repeat display gaps with immediate replies. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1535` retains the trial patch, executable digest, observation probe and replay results. The repository check reports the same ten historical archive links.

# R1528 · Share section alignment between saved cues and waveforms

The waveform overview, detail and section header already share a bar-aligned readout for each deck. Automatic cue setup independently aligned the same saved sections. On the private R1235 mix, the control prepared cues for 168 sections and left the readout empty. The first display lookup then aligned those sections again.

The trial uses the existing deck readout when the recording and saved timing match the visible deck. It fills the cache before the first draw. If the deck has a different grid, cue setup still aligns the cues to the saved timing. The cue allocator preserves manual cues and deliberate deletions.

Five focused Mac Release tests passed. They cover saved and edited grids, manual cues, protected deletions and replacement recordings. The iOS SDK parsed the changed source.

## Saved arrangement probe

The offline Mac probe uses the saved arrangement and grid for the R1235 mix. Each process measures 48 cold and 48 warm calls to prepare the cues and look up the waveform sections. Every call produced the reference section layout and preserved the cue values.

| Projection | Control median CPU | Trial median CPU | Control readout ready before lookup | Trial readout ready before lookup |
| --- | ---: | ---: | ---: | ---: |
| Cold | 0.058–0.059 ms | 0.060–0.061 ms | 0/96 | 96/96 |
| Warm | 0.043–0.045 ms | 0.045–0.046 ms | 96/96 | 96/96 |

The trial moved the section readout before the first lookup. Median CPU time did not improve. The largest cold sample was 0.203 ms in the control and 0.113 ms in the trial.

The probe uses the archived R1527 Release object as the control. Its browser wrapper differs from `main`. The probe uses the same cue and section code and does not mount the browser. The mounted comparison uses the R1526 binary, which matches the R1527 `main` application source.

## Mounted private mix replay

Each run walks 448 catalogue steps and opens the same 208-entry playlist. The Load slider loads the R1235 mix once and repeats the load three times. The browser starts at 346 points. The other deck plays a four-second loop. The headphone cue is due 4 ms after selection. The replay uses 512-frame blocks and a 16.67 ms cue limit.

Each cell gives trial minus control for the first load and worst repeat, in milliseconds. Cue time measures the first changed signal.

| Music reply and order | Pending mount | Cue time | Full waveform | Display gap |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −0.77 / +1.57 | −2.99 / −2.26 | −0.54 / −0.77 | −3.70 / −1.61 |
| Immediate, trial first | −10.82 / +1.91 | −14.86 / +6.14 | −21.25 / +8.74 | −23.93 / +10.16 |

All 16 loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched 4,245,504 stereo frames with zero streaming faults. All 16 cues exceeded the limit at the first-signal and audible thresholds.

## Decision

Archive the trial. Median CPU time did not improve. The held comparison moved the full waveform by less than 1 ms. The immediate comparison moved the first waveform earlier and the slowest repeat later. The original freeze and physical A10X acceptance remain open.

`TestBuilds/r1528` holds the exact trial patch, binary digests, settings and results. The first compile failed on closure capture. The recheck used a nonescaping closure and passed the focused tests.

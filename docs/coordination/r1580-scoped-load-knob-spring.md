# R1580 · Archive the scoped Load knob spring

[R1562](r1562-tablet-load-spring-profile.md) measured thousands of layout calls after cue entry while the Load knob returned. Earlier trials suppressed the return after dismissal or cleared the animation transaction for the clipped browser. [R1559](r1559-clipped-loader-return.md) · [R1563](r1563-clipped-browser-transaction.md)

This trial applies the existing spring to the knob face, scale and vertical offset. Contact ownership, the detent, the load request and the browser close use their existing sequence. The return still uses a 0.20-second response and 0.86 damping. Reduce Motion disables the spring.

## Mounted replay

The control matches `1fd60660`. Each Mac Release process walks 448 catalogue steps, opens the same 208-entry playlist and loads the 64-minute R1235 mix from a partly open browser. The other deck keeps its four-second loop. Both run orders cover immediate replies and 100 ms holds. The cue falls due 4 ms after Load release. The existing limit is 16.67 ms.

The table gives the change from the control in milliseconds. Each timing cell gives the first load and the slowest repeat. A negative value means an earlier event or a shorter gap. The display interval covers selection through transport commit.

| Music reply and order | Changed headphone buffer | Display gap | Full waveform | Layout calls after cue, control to trial |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −2.57 / +9.54 | +5.33 / +11.32 | −8.14 / −5.09 | 2,075 to 6,302 |
| Held, trial first | +5.29 / −1.09 | +7.51 / −3.89 | −10.65 / −0.70 | 1,579 to 5,723 |
| Immediate, control first | −16.09 / +2.63 | −16.61 / −6.31 | −21.27 / −0.61 | 2,268 to 6,009 |
| Immediate, trial first | +14.26 / +0.11 | +10.74 / −4.38 | +18.00 / −8.88 | 1,379 to 6,215 |

Every load had two host layout calls before cue entry. The trial increased the later count in all four pairs. The slowest repeat used less host layout CPU in three pairs and more in one. Every cue missed 16.67 ms. All 16 held loads changed the headphone signal before Music replied.

All 32 loads restored 388,443 saved waveform bins, 168 sections and eight cues. The playing deck matched 8,586,240 stereo frames with zero stream faults. Eighteen focused Mac Release tests passed. The iOS SDK parsed the trial source.

## Decision

Archive the spring change. The spring work measured in R1562 falls after cue entry. Scoping the spring moved the slowest repeat waveform forward in all four pairs and delayed the cue in three. Further Load knob work needs evidence that it removes work before cue entry or addresses a separate measured defect.

Keep the layout changes that removed proven work. Retaining closed drawer height shortened the slowest repeat cue and display gap in six of seven pairs. Skipping equal waveform layer writes shortened both in all six pairs. [R1502](r1502-closed-drawer-height.md) · [R1510](r1510-waveform-layer-writes.md)

In the revised R1579 traces, the first load request came 3.65 to 3.75 seconds after export release. The asset worker then took 5.41 to 7.47 ms. Time the preparation stages in that earlier interval before changing the export path again. Measure the early cue separately, while Music holds its reply. [R1579](r1579-verified-music-export.md)

`TestBuilds/r1580` retains the exact trial patch, executable digest, replay settings, logs and timing summaries. The reported freeze, physical A10X response and eight-hour set remain open.

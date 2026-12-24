# R1632 · Separate pending waveform views from the first Cue delay

The [first Cue budget](r1631-first-cue-budget.md) places the largest wait before the first host layout. This diagnostic checks whether the incoming waveform views account for that wait. The earlier [empty overview trial](r1349-empty-pending-overview.md) kept populated previews and the detail waveform in place.

One Mac Release executable runs both paths. The diagnostic substitutes black views for the incoming pending detail and overview. It keeps their workspace frames and the pending mount marker. The loaded waveform appears through its usual path after the pending selection clears. The browser, every model publication, the playing deck and the mounted Cue control use their original paths.

The native playlist opens at both browser heights. Each process uses the mounted Load slider to load the authorised 64-minute R1235 mix once and repeat it three times. Music holds its reply for 100 ms. The peer plays the same four-second loop. The replay schedules Cue with a 4 ms delay just before Load release. It uses 512-frame audio blocks and the 16.67 ms budget.

## Results

Each cell gives the diagnostic minus the control in milliseconds for the first load and the slowest repeat for that measure.

| Browser and order | Main CPU to pending mount | Close to pending mount | First changed Cue buffer | Longest display gap | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | +0.36 / +0.99 | −0.11 / +1.39 | +2.32 / −2.26 | −0.28 / +2.01 | −5.34 / −8.66 | −8.85 / −4.94 |
| Partly open, diagnostic first | +5.79 / +0.96 | +4.73 / +0.83 | +6.61 / +2.39 | +12.40 / −2.87 | +1.23 / +4.82 | +9.52 / +10.04 |
| Expanded, diagnostic first | +0.27 / +3.81 | +0.23 / +2.69 | −6.27 / −2.94 | +4.94 / −0.08 | +1.18 / −1.97 | +7.68 / −5.59 |
| Expanded, control first | +1.17 / +3.30 | +1.08 / +3.23 | +9.60 / +2.37 | −1.21 / +11.54 | +2.77 / −7.10 | +14.40 / −1.50 |

The diagnostic used more main CPU before pending mount on the first load and slowest repeat in all four pairs. Every load recorded two layouts before Cue. All 32 early cues exceeded the budget. The Cue and full waveform timings varied across run orders.

Keep both pending waveform views. Use the work before their mount to trace the browser and deck update. The blank views preserve the measured outer layout. Replacing a SwiftUI subtree also changes which framework rules run, so the differences measure the whole diagnostic path.

## Verification

Six focused Mac tests passed. All 32 replays restored 388,443 bins, 168 sections and eight cues. The playing deck matched all 8,504,320 stereo frames with zero stream faults. All 797 checked headphone buffers matched after the Cue fade. The saved waveform also reached the pending model before the Music opening returned in all 32 loads.

`TestBuilds/r1632` holds the source patch, binary digest and matched replay evidence. Main keeps the original drawing path. Physical A10X response, the reported freeze and the eight-hour set remain open.

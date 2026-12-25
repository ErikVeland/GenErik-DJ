# R1661 · Locate drawing after the second layout

[R1660](r1660-cue-phase-budget.md) measured 3.46–10.29 ms between the second layout and the Cue handler in 192 ordinary Mac loads. This check uses the saved profiles to identify the work in that interval.

## Saved CPU samples

Two [full Load profiles](r1614-browser-profile-baseline.md) use the mounted playlist gesture with a 100 ms Music reply hold. One [isolated close profile](r1655-isolated-close-contact.md) leaves the incoming deck idle until Cue. The other deck plays the authorised four-second loop in all 12 loads.

The stack check trims the ends of each interval. The isolated close uses a conservative upper boundary before the first sampled Cue handler stack. The full Load profiles use the handler signpost. Sample groups can overlap.

| Browser and action | Native table between layouts | Running samples after second layout | Core Animation commit | Layer display | Core Graphics shading |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, full Load | 5 of 5 | 17 | 17 | 14 | 7 |
| Expanded, full Load | 6 of 6 | 8 | 8 | 4 | 0 |
| Partly open, isolated close | 45 of 45 | 187 | 187 | 168 | 50 |

The native table appears between the layouts at both heights. The later interval contains mostly layer drawing at the partly open height. Core Graphics shading also appears when the incoming deck is idle.

## Which layers draw

One temporary Mac Release test times the Core Animation layer display method in the test process. The test records calls of at least 0.10 ms. It uses the current app source, the same mounted Load gesture and the same held Music reply. Each height runs one first load and three repeats.

| Browser and load | Second layout return to Cue handler | Dock button faces drawn | Time drawing dock faces | Time outside those dock draws |
| --- | ---: | ---: | ---: | ---: |
| Partly open, first | 5.36 ms | 8 | 1.50 ms | 3.86 ms |
| Partly open, repeats | 5.88–7.31 ms | 8 per load | 1.25–1.73 ms | 4.36–6.06 ms |
| Expanded, first | 2.65 ms | 0 | 0 ms | 2.65 ms |
| Expanded, repeats | 2.61–3.63 ms | 0 | 0 ms | 2.61–3.63 ms |

The eight partly open calls occupy distinct 80-point-wide button faces. Each face draws once in the measured interval. The expanded browser begins with the decks at their closed height. Its trace includes two small drawing layers outside the visible host in all four loads. Together, those calls use 0.32–0.40 ms per load.

The timer measures display calls in the test host. The remaining interval includes other Core Animation work and any calls below the threshold. Use the ordinary replay for the response budget.

All eight timed loads restored the saved waveform, sections and cues. The peer matched 2,123,776 stereo frames with zero stream faults. All 198 buffers checked after the fade matched. The first changed Cue buffer missed 16.67 ms on all eight loads.

Keep the current dock paint. The [earlier texture trial](r1552-dock-bevel-textures.md) saved part of this time and delayed the slowest repeat waveform in all three immediate-reply comparisons. The measured dock draws account for up to 1.73 ms of the partly open wait. The expanded close has a separate wait inside the same commit.

`TestBuilds/r1661` holds the timed test patch, executable digest, settings, logs and clock-aligned sample counts. The app source matches `3ee1dcd8`. The reported freeze, physical A10X comparison and eight-hour set remain open.

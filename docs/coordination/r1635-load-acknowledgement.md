# R1635 · Measure the wait after transport acceptance

The R1634 logs showed up to 9 ms between the renderer accepting a load and the load task returning. The task polls at 10 ms intervals. If a playback refresh collects the acknowledgement during that sleep, the load task still waits for its next poll.

The candidate wakes the load task when any collector receives its acknowledgement. It keeps polling as a fallback. The acknowledgement still updates deck ownership if the original waiter has cancelled.

## Mounted R1235 comparison

The Mac Release comparison uses `9ccf8b05` as the control and runs both versions in both orders. Each run loads the authorised 64-minute mix four times while the peer plays its four-second loop. The partly open playlist uses an immediate Music reply. The expanded playlist holds its reply for 100 ms. Both use the mounted Load gesture and the existing Cue test.

The longest wait after acceptance fell from 10 ms to 2 ms across 16 loads per version. The median rose from 0 ms to 1 ms. The timing marks report whole milliseconds.

The table gives the candidate minus the control in milliseconds. Each cell shows the first load and the slowest repeat for that measure.

| Browser and order | First changed Cue buffer | Longest display gap | Full waveform | Load task return |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | −14.57 / +3.44 | −13.06 / −2.46 | −11.88 / −0.27 | −24 / −1 |
| Partly open, candidate first | +10.39 / +2.90 | +2.33 / −1.07 | +1.34 / −5.58 | +1 / −4 |
| Expanded, control first | +1.34 / −0.69 | +0.94 / −5.50 | +5.56 / +1.86 | +3 / +7 |
| Expanded, candidate first | −2.10 / +5.21 | +3.85 / +5.81 | +4.48 / −10.10 | +6 / −9 |

The first full waveform in the expanded browser took 4.48–5.56 ms longer in both orders. In the separate queued Play check with a held Music reply, first headphone output took 240.08 and 256.85 ms after Play. The control took 224.85 and 245.66 ms. Both runs reached the source audio and kept the master sample-exact. This check used one run per version.

Archive the candidate. The complete handoff showed no repeatable gain. Revisit this wait if an end-to-end trace shows it delaying Play. For early Cue, the [pre-layout budget](r1631-first-cue-budget.md) identifies the larger delay. Find the work responsible before changing the dismissal or waveform again. Use the [verified load path](r1600-verified-load-work.md) as the control.

## Verification

Nineteen focused Mac tests passed. They cover queued Play, source ownership, acknowledgement before the wait and acknowledgement after cancellation. The iOS SDK parsed the changed transport source.

All 32 mounted loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched all 8,501,248 stereo frames with zero stream faults. All 771 headphone buffers checked after the fade matched. Early Cue took 25.55–55.37 ms across both versions against the 16.67 ms limit.

`TestBuilds/r1635` holds the candidate patch, binary digest, matched settings and logs. Physical A10X response, the reported freeze and the eight-hour set remain open.

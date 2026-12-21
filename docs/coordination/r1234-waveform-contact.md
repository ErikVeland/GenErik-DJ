# R1234 · Keep a cancelled selection from moving the playhead

The scrolling waveform kept the track and load IDs from touch down. Music could start and cancel a selection before the next touch event. Both IDs stayed the same. The next move or release could seek the outgoing track.

The scrolling waveform now checks the same selection ID as the [overview](r1218-pending-overview.md). A new selection cancels the old contact on that deck. The timer that stops scratch motion checks the same ID. The waveform ignores new contacts while the pending selection or preview covers it.

## Check the stopped deck

The Mac loaded a 16-second track on A at frame zero. The test used a four-second span and a 44,100 Hz source. It started a contact at 75% of the waveform before or during a new selection. It cancelled the selection before the next event.

| Action after cancellation | Original source frame | Revised source frame |
| --- | ---: | ---: |
| Lift the finger that touched before selection | 44,100 | 0 |
| Drag that finger to the centre and lift | 44,100 | 0 |
| Lift the finger that touched during selection | 44,100 | 0 |
| Drag that finger to the centre and lift | 44,100 | 0 |

The original code also moved the viewport. A fresh tap on A during selection on B then landed at frame 88,200. The revised code kept the viewport in place. The fresh tap reached frame 44,100 on all four runs.

## Verification

The original failed all four cases. The revision passed nine focused tests with 26 cases. They covered the overview, scrolling waveform, audio opening, scratch audio, snapping, loop contacts, slicer cancellation and the next Play command.

The private Mac logs use `c7fe7da5` and the patches in `TestBuilds/r1234`. See `original.log`, `revised.log` and `verified.sha`. The tests used simulated touch events and offline audio. They do not measure screen latency.

After the hold, check the same cancellation with a finger on each waveform. Check a fresh cue while the other deck loads. Verify both displays and listen to the playing deck. The long display gaps remain open.

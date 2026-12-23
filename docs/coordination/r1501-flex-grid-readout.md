# R1501 · Flex Grid playback readout

Both Flex Grid buttons read the full playback snapshot. An advancing playhead could refresh a button while its state stayed the same. The trial gives each button a readout for its deck. The readout changes only when transport allows a switch or the alignment indication changes.

The trial keeps the existing checks for queued playback, loops, touch, pending jumps and a missing playback snapshot. The model also keeps the existing checks for preparation, grid locks and candidate review.

## Focused checks

Six Mac Release tests passed. The display test advanced both playheads through 119 snapshots without a Flex Grid notification. A loop on deck A notified only A. Removing the snapshot then notified B and made switching unavailable. The model test also confirmed that candidate review and live grid switching retain the original fixed grid.

The browser dismissal, pending waveform, headphone readout and waveform ownership checks passed. The iOS SDK parsed the changed Swift files.

## Private mix replay

The control uses R1500 at `8cd377ce`. Each Mac process loads the private R1235 mix from the same playlist with the tablet browser partly open. The other deck plays a four-second loop. Each process makes a first load and three repeat loads. Two pairs hold the source reply for 100 ms. Two pairs use an immediate reply. Each mode runs in both orders.

The mounted headphone cue falls due 4 ms after selection. The software renderer uses 512-frame blocks. The cue limit remains 16.67 ms. Cue time ends at the first changed headphone buffer. Display gaps cover selection through transport commit. Full waveform time starts at selection.

Each cell shows the change from the control in milliseconds for the first load and slowest repeat. Negative values mean the event came sooner or the gap shortened.

| Source and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | −11.03 / −0.71 | −7.42 / −6.48 | +24.28 / +0.79 |
| Held, trial first | +14.98 / −6.70 | +12.41 / −4.78 | −9.72 / −0.43 |
| Immediate, trial first | +0.38 / +0.53 | −10.18 / +5.30 | −0.16 / −0.27 |
| Immediate, control first | −7.54 / −3.82 | +3.26 / −3.25 | −3.52 / −2.81 |

All 32 loads opened the exact mix with 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,491,520 stereo frames with zero streaming faults. The first headphone signal change missed 16.67 ms on every load.

The slowest repeat cue and display gap improved in three pairs. The first held cue took 14.98 ms longer with the trial first. The first full waveform took 24.28 ms longer with the control first.

## Held reply recheck

| Run order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Control first | −8.76 / +1.49 | −3.98 / −1.29 | +8.93 / +0.49 |
| Trial first | +0.05 / +7.78 | +11.13 / +11.78 | +0.31 / +0.95 |

The first cue delay changed from 14.98 to 0.05 ms with the trial first. The first display gap still grew by 11.13 ms in that order. With the control first, the first full waveform again took longer. The slowest repeat cue took longer in both rechecks. All 16 loads matched another 4,229,632 stereo frames without a streaming fault. Every first headphone signal change missed the deadline again.

## Decision

Remove the trial. It reduces observation updates. The held replay showed repeatable costs for the first display gap and full waveform. The four initial comparisons also confirmed that all 32 cue commands reached native playback after the deadline. This places the remaining investigation before native cue acceptance.

The reported freeze, physical A10X response and eight-hour set remain open. `TestBuilds/r1501` holds the exact trial patch, binary digest, settings, replay checks and timing logs.

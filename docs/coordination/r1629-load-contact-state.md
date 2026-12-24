# R1629 · Keep Load contact bookkeeping out of the view update

The [R1628 trace](r1628-pre-dismissal-graph.md) found a synchronous SwiftUI update during Load release. It starts when the destination deck reports that it is preparing. The SwiftUI update also evaluates the Load slider. This comparison checks whether the slider's input bookkeeping adds to that work.

The trial keeps the held contact frame, detent and release guard in one private object per slider. These values only serve input handlers. The slider still publishes the contact and knob state that its view reads. The trial uses the existing spring, hit testing, cancellation and deck protection.

The matched Mac replays select the same row in the authorised 208-entry R1235 playlist and load the 64-minute mix beside the four-second peer loop. They use both browser heights, the 100 ms Music reply hold and 512-frame audio blocks. Each process makes one first load and three repeats.

## Results

Each cell gives the trial minus the control in milliseconds for the first load and the slowest repeat.

| Browser and order | Selection to dismissal | First changed Cue buffer | Longest display gap | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | −0.76 / +0.42 | −17.68 / −3.93 | −11.06 / −9.96 | −0.27 / −0.02 | −0.33 / −0.79 |
| Partly open, trial first | −1.08 / +0.89 | −19.79 / +4.04 | −19.86 / −1.67 | −0.18 / +7.97 | +2.99 / +0.38 |
| Expanded, trial first | +0.19 / +0.37 | +1.93 / +0.52 | +11.14 / −1.99 | +2.09 / +2.29 | +3.55 / +5.34 |
| Expanded, control first | −0.70 / +0.21 | −18.09 / −0.70 | −6.63 / −7.25 | +3.63 / +1.46 | +3.03 / +7.50 |

The partly open first Cue improved in both orders. The slowest repeat Cue changed direction. Expanded loads took longer to reach full waveform and transport commit in both orders. Most of the extra wait on the slowest expanded commits came after the Music reply. All 32 early Cues missed the 16.67 ms limit.

Keep the current loader and archive the patch after the held-reply comparison.

## Verification

All 19 focused gesture and browser checks passed on the Mac. The iOS SDK parsed the changed source. All 32 mounted loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 8,496,640 stereo frames with zero stream faults. All 774 checked headphone buffers matched after the fade.

`TestBuilds/r1629` holds the source patch, binary digests, settings, logs and timing summary. Physical A10X response, the reported freeze and the eight-hour set remain open.

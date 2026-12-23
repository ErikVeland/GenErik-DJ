# R1513 · Use the Music selection to show deck preparation

The [R1509 traces](r1509-catalogue-dismissal-cost.md) include 164 samples inside a deck-value setter before the first layout. Of those, 159 came from the preparation flag on Music selection. The flag can make the view graph dirty before the pending selection becomes visible.

The trial publishes the selection first. A deck with a visible Music selection gets its preparation readout from that selection. The separate preparation flag still covers local playback preparation and Music recall while it resolves the selection. Transport preparation also supplies the flag when the pending selection clears.

Eight focused Mac Release tests passed. They cover deck selection, recall, cancellation, browser ownership and transport commit. The observation test checks that a preparation update on one deck leaves the peer readout unchanged. The iOS SDK parsed both changed source files.

## Mounted replay

Each Mac process walks 448 catalogue steps and opens the same 208-entry playlist. The mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop. The partly open browser starts at 346 points.

The mounted headphone cue is due 4 ms after selection. The replay keeps the 512-frame buffer and the 16.67 ms cue limit. It compares immediate Music replies and 100 ms holds in both run orders.

Each cell gives the first load and the worst repeat for that measure. Values are trial minus control in milliseconds. The display gap covers selection through transport commit.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | −6.01 / −10.18 | −0.89 / +1.24 | −6.30 / +3.64 |
| Held, trial first | −5.57 / 0.00 | +1.65 / −7.45 | −10.83 / −12.40 |
| Immediate, trial first | +15.96 / −0.74 | −1.21 / −7.33 | +19.49 / +2.67 |
| Immediate, control first | −3.55 / +9.32 | +6.90 / +7.52 | +0.57 / +1.85 |

Both held pairs brought the first cue and full waveform forward. The trial-first immediate pair delayed both. The control-first immediate pair delayed the slowest repeat cue and display gap.

## Immediate-reply recheck

| Order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Trial first | −6.36 / +1.21 | −1.73 / +8.17 | −8.28 / +3.00 |
| Control first | −9.94 / +0.94 | −12.63 / −7.55 | −16.64 / −3.58 |

The first cue arrived sooner in both rechecks. The slowest repeat cue took longer in both. The slowest repeat full waveform also took longer in both trial-first comparisons. All 48 cues exceeded the 16.67 ms limit. All 48 loads kept the drawn playlist selection and restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 12,757,504 stereo frames with zero stream faults.

## Held-reply profile

Time Profiler sampled four loads on each build. Before the first host layout, 35 control samples reached the deck-value setter through the Music preparation update. No trial samples took that path. SwiftUI graph updates accounted for 666 of 713 running main-thread samples on the control. They accounted for 580 of 617 on the trial.

The profiled trial delayed the first cue by 7.78 ms. It brought the slowest repeat cue forward by 12.05 ms. All eight profiled cues exceeded the limit. The playing deck matched all 2,124,288 stereo frames with zero stream faults.

## Decision

Archive the trial. The repeated delays with an immediate Music reply outweigh the first-load gains. All 22 offscreen workspace and waveform captures matched the current app source. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1513` holds the patch, tested binary digest, captures, traces and replay logs.

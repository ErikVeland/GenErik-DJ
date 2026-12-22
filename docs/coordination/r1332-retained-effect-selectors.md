# R1332 Retain unchanged FX selectors during deck layout

The [selection profile](r1329-selection-clocked-cue.md) sampled SwiftUI evaluating an FX selector during the cue wait with ordinary dismissal. The closed FX drawer stays mounted to keep its controls ready to open. Each selector received action closures from that drawer, even when the slot and menu were unchanged.

The trial compares selectors by model, deck, slot, active state and visible menu row count. Each selector observes its own effect kind. The model still applies the effect choice and saves the slot. The drawer retains its geometry, touch cancellation and menu gesture paths.

The Mac comparison uses the private R1235 mix, the four-second peer loop and 448 catalogue scroll steps. The peer cue is due 4 ms after selection. It measures the first changed headphone buffer separately from the signal threshold, as in [R1331](r1331-cue-signal-timing.md). The ordinary dismissal pairs reverse version order for both immediate Music replies and replies held for 100 ms.

## Matched Release replay

Each fresh process made a first load and three repeats. Ordinary dismissal had two pairs per reply mode. The catalogue refresh had one pair per mode, with opposite version orders for immediate and held replies.

| Worst first-load interval | Ordinary, immediate | Ordinary, held | Refresh, immediate | Refresh, held |
| --- | ---: | ---: | ---: | ---: |
| Selection to first main-queue callback | 19.14 to 18.08 ms | 18.57 to 19.93 ms | 27.85 to 23.73 ms | 27.86 to 21.14 ms |
| Cue deadline to native submission | 14.97 to 13.98 ms | 14.40 to 15.72 ms | 23.70 to 19.64 ms | 23.67 to 17.01 ms |
| Cue deadline to first changed headphone buffer | 23.52 to 18.46 ms | 21.89 to 19.79 ms | 29.43 to 20.21 ms | 24.05 to 25.15 ms |

Both immediate-source first buffers arrived sooner during ordinary dismissal. The held-source first buffer arrived 8.32 ms later in the first pair and 5.21 ms sooner in the reversed pair. The trial's second held first buffer took 16.68 ms. Both versions had five of six first buffers over 16.67 ms across both dismissal modes.

Late repeat buffers fell from 14 to 13 of 18. The worst repeat grew from 25.18 to 26.62 ms. During the immediate-source refresh pair, late repeats rose from one to two of three. The worst native submission on those repeats increased from 8.98 to 15.24 ms. All first held-source signal changes preceded the reply.

All 48 loads preserved the exact mix opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 12,348,416 frames from the independent peer loop. The longest scheduled render interval was 14.06 ms. The stream counters reported zero read misses, missing frames and I/O errors.

## Profile and decision

Two separate profiles used ordinary dismissal and held the Music reply for 100 ms. Neither profile sampled an FX selector during any cue handler wait. For the first cue, the main thread ran in nine samples in the control and 13 in the trial. SwiftUI graph work, host layout or Core Animation appeared in eight and 13 respectively. Both had three host layout samples.

The first handler wait increased from 10.28 to 13.90 ms. All three repeat handler waits also increased in the profile pair. The eight profiled loads matched another 2,038,784 stereo master frames. Profiles sample execution and can miss short work.

The trial was set aside. The immediate-source first cues improved in the timed comparison. The repeat results varied and the held-source profiles showed a longer wait across all four loads.

## Verification scope

Eleven focused Release tests passed, including effect choice persistence, per-slot observation and gesture ownership. Four replay tests also passed with the same test target configuration as the control. `TestBuilds/r1332` holds the trial patch, test logs, traces and source, binary and fixture digests.

The replay measures software buffers and SwiftUI timing on the Mac. The original freeze, physical cue response and eight-hour A10X set remain open.

# R1480 · Compare dismissal from the same playlist at both heights

Loading from the partly open playlist delayed the first cue and the slowest repeat in both run orders. The complete saved waveform still reached the pending view before the held Music reply returned.

## Replay conditions

Use the private R1235 mix from the same 208-entry playlist at both browser heights. The mounted replay selects the same playlist row after 448 catalogue steps. The browser starts at 346 or 692 points. Each process loads the mix once and repeats it three times. The other deck plays its four-second loop throughout.

The cue falls due 4 ms after the load input. The software renderer uses 512-frame blocks and the existing 16.67 ms cue deadline. Two pairs use an immediate Music reply. Two pairs hold it for 100 ms. Each browser height runs first once per reply condition.

## Browser height

The frozen Release executable from `abaa1abb` matches the `Replica` source at `82e3e613`. The mounted browser uses its normal dismissal policy at both heights.

Each table cell gives the partly open value followed by the expanded value in milliseconds. Display gaps overlap selection through transport commit.

| Music reply and run order | First pending mount | First display gap | Worst repeat display gap | First headphone buffer | Worst repeat headphone buffer | First full loaded waveform |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Held, partly open first | 38.86 → 22.18 | 65.01 → 36.66 | 52.62 → 34.43 | 66.13 → 33.29 | 54.46 → 37.34 | 120.07 → 139.46 |
| Held, expanded first | 39.72 → 18.18 | 64.39 → 32.64 | 54.25 → 32.28 | 58.78 → 35.45 | 54.75 → 36.79 | 119.28 → 124.74 |
| Immediate, expanded first | 37.91 → 22.68 | 58.87 → 35.21 | 59.94 → 38.69 | 61.11 → 31.64 | 59.69 → 36.34 | 101.60 → 82.79 |
| Immediate, partly open first | 33.55 → 22.70 | 50.83 → 38.79 | 59.94 → 31.73 | 57.69 → 34.40 | 58.09 → 44.19 | 100.97 → 93.73 |

The worker requested the source within the first 3 ms in both browser states. The first pending mount took 10.85 to 21.54 ms longer from the partly open browser. Its first cue took 23.29 to 32.84 ms longer. Its worst repeat cue took 13.90 to 23.36 ms longer.

The cue handler ran 14.48 to 23.44 ms after the pending mount from the partly open browser. From the expanded browser, that interval took 6.20 to 14.55 ms.

The first loaded waveform mounted sooner from the expanded height in both immediate pairs. It mounted later in both held pairs. The pending view already had all 388,443 saved bins 14.37 to 85.07 ms before the source returned in the held runs.

All 32 loads opened the exact source, with the expected saved waveform, sections and cues. The peer matched 8,488,448 stereo frames with zero streaming faults. All early cues missed their deadline.

## Clipped selection policy

The normal expanded dismissal keeps the drawn selection in the clipped browser. The normal partly open dismissal clears that selection. The mounted replay can now vary this policy at the same expanded height. Both variants still clear the logical load target.

Set `TDJ_MIX_REPLAY_CLIPPED_SELECTION` to `retain` or `clear` for an expanded playlist load. The replay checks the resulting drawn selection after every load. The four-run comparison holds the provider reply for 100 ms. It uses one Release executable and runs each policy first once.

Each cell gives the retained value followed by the cleared value in milliseconds.

| Run order | First pending mount | First display gap | Worst repeat display gap | First headphone buffer | Worst repeat headphone buffer | First full loaded waveform |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Retained first | 14.42 → 26.65 | 22.15 → 46.45 | 37.63 → 47.02 | 34.40 → 51.96 | 40.54 → 43.64 | 128.19 → 123.23 |
| Cleared first | 18.14 → 28.44 | 33.57 → 52.33 | 30.62 → 50.10 | 33.09 → 47.44 | 31.51 → 53.03 | 122.99 → 123.45 |

Clearing the clipped selection delayed the first pending mount by 10.30 to 12.23 ms. It delayed the first cue by 14.35 to 17.56 ms. The slowest repeat cue took 3.10 to 21.52 ms longer. The first full loaded waveform changed direction between run orders.

All 16 loads kept peer audio exact across 4,220,416 stereo frames. One repeat with the clipped selection retained met the deadline at 15.91 ms. The other 15 cues missed it.

The focused Release check passed three tests across six cases. They cover stale dismissal ownership, search focus and pending view continuity while transport waits.

The comparison identifies the clipped selection as one part of the early delay on this playlist. The partly open deck resize cost and the reported freeze still need investigation. Physical A10X acceptance remains open. The local evidence in `TestBuilds/r1480` includes the source patch, executable digests, replay settings and logs.

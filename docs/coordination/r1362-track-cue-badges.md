# R1362 Scope headphone badges to their recording

The saved A10X profiles contain the watchdog's observation set-copy stack during the wait from the load request to the transport request. The original 13.23-second stall still lacks its own stack. [A10X observation audit](r1267-observation-stack-audit.md)

## Current Mac profile

The Mac replay used the private 64-minute mix and a four-second loop on the other deck. One route walked the catalogue in 448 scroll steps. The other stayed at the top for the same 448 scheduled steps. Both routes waited 32 ms per step and held the Music reply for 100 ms. Each fresh process made one first load and three repeats.

Both run orders used Time Profiler at a 1 ms sample interval. The load signposts and the precise host timings locate selection, pending mount and transport. The separate SwiftUI pilot reported zero view-update data from the test host. Its 100 µs CPU samples contained 140 observation cancellations and zero watchdog set copies.

| Measure | Stationary browser | Scrolled browser |
| --- | ---: | ---: |
| Catalogue walk duration | 14.337 s | 14.336 to 14.337 s |
| Worst queue gap during catalogue steps | 9.05 ms | 29.64 ms |
| First load request to transport request, first pair | 15.96 ms | 19.61 ms |
| First load request to transport request, reversed pair | 15.89 ms | 18.51 ms |
| Running samples in the load request to transport windows | 85 | 96 |
| Graph, layout or layer samples in those windows | 85 | 95 |
| Observation cancellation samples in those windows | 0 | 1 |

The matched Mac captures contained 44 observation cancellation samples and zero instances of the full watchdog set-copy stack. After scrolling, the process footprint was 147.44 MiB and 71.63 MiB higher than in the paired stationary runs. These are process snapshots at the end of the catalogue steps.

## Badge observation

A browser headphone badge previously read the whole loaded-deck dictionary to find its recording. A change to any deck could invalidate every badge for a mounted saved recording, including badges outside the active decks.

The badge reads a recording's deck assignments through a keyed observer. The reverse lookup stores entries only for loaded recordings. A load or unload updates the affected recording keys. The badge still reads cue state from the mixer display on the assigned decks. The same recording can appear on more than one deck.

The focused check registers 256 unrelated badges and 256 equivalent observers of the old lookup. A deck replacement notified all 256 old observers and zero unrelated badges. The badge followed Cue with the same recording on two decks and through unload.

## Paired real-mix replays

The Mac used the same 448-step catalogue walk before each first load and three repeats. Both versions ran first once with an immediate reply and once with a 100 ms hold. The immediate-source recheck repeated both orders. The Mac ran both Release test executables directly with 512-frame software audio.

| Music reply and pair | First load request to transport request (ms) | First changed headphone buffer (ms) | First full waveform (ms) |
| --- | ---: | ---: | ---: |
| Immediate, first pair | 19.39 → 20.30 | 8.63 → 11.15 | 46.64 → 51.86 |
| Immediate, reversed pair | 20.80 → 17.73 | 11.73 → 16.08 | 49.11 → 49.46 |
| Held, first pair | 21.11 → 18.29 | 13.72 → 15.02 | 128.62 → 122.39 |
| Held, reversed pair | 20.81 → 17.75 | 20.50 → 12.19 | 125.21 → 121.55 |
| Immediate, recheck | 19.09 → 16.77 | 12.42 → 15.15 | 46.90 → 45.65 |
| Immediate, reversed recheck | 17.43 → 16.76 | 16.06 → 15.15 | 45.67 → 45.26 |

The table lists the previous lookup first and the scoped lookup second. The headphone time starts at the cue deadline. The full waveform time starts at selection.

The first handoff was shorter in five of six pairs. The worst repeat handoff decreased from 13.52 to 12.47 ms. All six first cues met 16.67 ms with scoped badges, up from five. Both versions had five late repeat cues in 18 loads.

Both held first waveforms and both first waveforms in the immediate recheck arrived sooner. In the immediate-source pairs, the worst repeat waveform took 32.74 ms with the previous lookup and 33.57 ms with the scoped lookup. The longest software render interval was 18.67 ms in a scoped run.

## Verification scope

Four focused Release tests passed. The iOS SDK parsed the three changed source files. All 48 direct real mix loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The master matched 11,361,792 peer frames with zero read misses, missing frames and I/O errors.

Keep the per-recording lookup. It removes the demonstrated notification fan-out and preserves cue state across deck changes. The cause of the reported stall, physical A10X response and eight-hour acceptance remain open.

`TestBuilds/r1362` holds the archived and candidate test executables, input digests, source patches, Time Profiler captures and direct replay logs.

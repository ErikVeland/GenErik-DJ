# R1644 · Retain the parked waveform through the browser resize

The [R1643 handoff](r1643-retained-reload-waveform-strips.md) reuses exact strips across an expanded-browser reload. A partly open browser changes the deck height. A stopped deck discards its previous-height window during that change even when the peer deck continues to play.

The candidate uses the existing previous-height window while any deck is active. The per-deck limit stays at 8 MiB. The renderer still checks the exact source, preparation, geometry and tile positions before displaying a strip.

## Mounted comparison

One Mac Release executable compares the two retention rules. The replay loads the authorised 64-minute recording beside the four-second loop on the peer deck. Each run uses the mounted native playlist Load gesture once, then repeats it three times. The partly open browser uses an immediate Music reply. The expanded browser uses a 100 ms hold.

The test records the first mount with all visible exact strips. It counts strip requests before mounting and checks the previous-height cache charge for both decks. The mounted Cue still uses the 512-frame audio blocks and the 16.67 ms limit.

## Partly open results

The current rule requested 10, 10 and five strips across the three repeat loads in each comparison. The candidate requested zero on all nine repeats, including the recheck. It charged up to 234,240 bytes to the parked deck cache. The playing deck peaked at 2,908,480 bytes with either rule.

Times are candidate minus current in milliseconds. Each cell gives the first load and the slowest repeat.

| Run order | Exact raster mount | First changed Cue buffer | Display interval |
| --- | ---: | ---: | ---: |
| Current first | −3.96 / −23.00 | −6.25 / −16.59 | −0.15 / −8.96 |
| Candidate first | −0.62 / −20.84 | −0.81 / +11.02 | +5.07 / +4.05 |
| Recheck, candidate first | +0.24 / −28.40 | +2.14 / +5.10 | +4.25 / +1.40 |

Keep the parked-deck cache for exact raster reuse. The slowest repeat exact raster mounted 20.84–28.40 ms sooner. The worst repeat Cue across the three pairs rose from 49.76 to 54.05 ms. The worst repeat display interval rose from 45.61 to 45.89 ms.

## Expanded results

Both rules reused the expanded raster on all 18 repeats. Neither deck needed a previous-height window. An initial comparison delayed the first Cue by 25.05 ms. In that load Cue changed before the source reply and the incoming raster mount. The recheck measured a 7.69 ms first Cue increase and a 3.17 ms shorter slowest repeat Cue.

## Verification

All 48 loads reopened 388,443 waveform bins, 168 sections and eight cues. The peer matched 12,763,136 stereo frames with zero stream faults. All 1,157 headphone buffers checked after the fade matched. Every early Cue exceeded 16.67 ms.

Five focused Mac Release tests passed across seven cases. They cover exact-height reuse, the byte limit, waveform pixels and peer audio. The clean Mac Release target built. The iOS SDK parsed the changed file. `TestBuilds/r1644` holds the replay receipts, comparison patch and clean build log.

The reported freeze, A10X touch response and eight-hour set remain open.

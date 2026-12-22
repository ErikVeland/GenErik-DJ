# R1427 · Update the library lookup during first Music registration

Keep the current registration path. The trial reduced registration work. All four held-worker pairs had a longer main-queue gap after the worker resumed.

The trial appends the new track's positions to the current library lookup. The baseline rebuilds the lookup for all 6,036 saved recordings. The append gives the new snapshot a separate lookup handle. Earlier snapshots retain their positions.

The lookup check alternated both run orders for 48 pairs. The append took 2.71 ms of median thread CPU time, down from 5.89 ms. Its slowest result took 3.16 ms, down from 6.14 ms. The append used less CPU in all 48 pairs.

## Private playback replay

The Mac loaded the same 64-minute Music recording while an independent transport played the four-second peer loop. Each process registered a new Music ID and then repeated the load. The browser started closed or expanded. The operating system could retain the audio in its file cache.

The replay alternated the order of the two Release builds. It ran new registrations with the library worker free and with a deliberate 13.25-second hold. The test cancelled and queued Play halfway through each hold.

| Worker free, milliseconds | Baseline median | Trial median | Baseline worst | Trial worst |
| --- | ---: | ---: | ---: | ---: |
| Registration work | 13.72 | 6.39 | 14.93 | 7.32 |
| First selection to transport | 60.99 | 59.76 | 62.35 | 63.11 |
| Repeat selection to transport | 48.90 | 48.37 | 50.45 | 52.60 |
| First Play to headphone signal | 150.26 | 150.43 | 152.95 | 150.48 |

All four free-worker trial registrations finished sooner. The first transport commit was earlier in three of the four pairs. The first main-queue gap started at selection in all eight free-worker runs. Its maximum rose from 25.37 to 26.57 ms.

### Held worker

Median registration work after release fell from 23.37 to 8.88 ms. The queue wait still reached 13.24 seconds in both builds. The trial reached transport sooner in three of the four held pairs. The queued Play handler ran within 4.22 ms of its deadline in all eight held loads.

| Browser and run order | Longest first-load gap on baseline | Longest first-load gap on trial |
| --- | ---: | ---: |
| Closed, baseline first | 20.10 ms | 28.40 ms |
| Closed, trial first | 19.16 ms | 29.84 ms |
| Expanded, baseline first | 19.18 ms | 22.52 ms |
| Expanded, trial first | 20.47 ms | 23.59 ms |

The longest gaps on the trial started after release in all four cases. Both baseline gaps with the browser expanded started at selection. The closed-browser trial used 25.10 to 26.20 ms of main-thread CPU during its longest gaps. The replay cannot identify the work inside those gaps.

All 32 paired loads preserved the saved preparation and matched 5,843,968 stereo master frames against the peer loop. Both transports reported zero read misses, missing frames and I/O errors.

## Checks and evidence

Eleven focused Release tests passed on the trial. They cover lookup positions, earlier snapshots, journal recovery, failed writes and Play while registration waits. The iOS SDK syntax check passed.

The sandboxed replay stopped before decoding. The rerun used local AVFoundation access. The first Release build ran out of internal disk space. A separate build on the T5 also needed internal space for Xcode's temporary files.

The ignored Swift compiler cache now points to its verified copy on the T5. This freed space for the standard focused Release build. The source and evidence stay in the original checkout.

`TestBuilds/r1427` holds the trial source patch, fixture and binary digests, build results and audio comparisons. The hold reproduces a delay before a new track can load. The next Mac trace can time snapshot adoption and layout after registration returns. The reported A10X display freeze and eight-hour set still require device evidence.

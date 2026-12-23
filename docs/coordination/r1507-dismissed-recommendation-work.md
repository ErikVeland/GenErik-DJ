# R1507 · Stop recommendation ranking when the browser closes

The tablet keeps the library mounted when a load closes it. The recommendation task relies on a SwiftUI task update to cancel its worker. Ranking can continue between the model closing the browser and SwiftUI applying that update.

The trial uses the same opening permission as browser artwork. Dismissal revokes that permission in the model. The worker checks it before ranking, after each group of 32 entries and before returning a result. The main thread also checks it before accepting the result. A new browser opening starts with fresh permission and a new task key. This covers close and reopen in one layout pass.

The R1506 trace captured 540 ranking samples around four held-source loads. All 540 fell outside the selection-to-commit intervals. The change addresses a rank that is still active at dismissal.

## Offline worker probe

The Mac built the normal song projection from the private R1256 archive. It used all 7,208 rows and the production recommendation worker. In both runs the probe held the worker after 256 entries. It dismissed the browser, reopened it and released the worker. Neither worker received task cancellation during the probe.

The control finished the scan and returned 12 matches. The opening permission stopped the other worker at the held checkpoint. That worker returned zero matches, and its permission stayed revoked after reopening.

The new opening returned the same 12 matches in the same order in all 24 paired scans. Median worker CPU time was 7.979 ms for the unconditional scan and 8.033 ms for the permission check. The maximums were 8.449 and 8.359 ms. The offline probe used the saved catalogue with network access disabled.

Eight focused Release tests passed. They cover dismissal and reopening, artwork reads, recommendation order and saved waveform ownership. The iOS SDK parsed the changed Swift files.

## Private mix replay

The Mac loaded the private R1235 mix with the mounted slider beside a four-second loop. The browser started at 346 points. Each process scrolled the catalogue in 448 steps. It then made one first load and three repeats. The software cue fell due 4 ms after selection, with the existing 16.67 ms limit and 512-frame buffers.

The matched runs used immediate Music replies and replies held for 100 ms. Each reply mode ran in both orders. The table shows the trial minus the control in milliseconds. Each cell gives the first load and the slowest repeat. Negative values mean an earlier event or a shorter gap.

| Music reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | +2.93 / +1.36 | +6.52 / +5.24 | −1.18 / −8.12 |
| Held, trial first | +11.73 / +2.57 | +10.68 / +0.76 | −8.08 / +1.50 |
| Immediate, trial first | +0.93 / −3.78 | −4.21 / −9.79 | −0.80 / −1.80 |
| Immediate, control first | −2.30 / −6.12 | −6.72 / −11.99 | +3.17 / −4.70 |

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,483,328 stereo frames with zero streaming faults. All 32 cues exceeded the response limit.

## Held-source recheck

| Order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Trial first | −7.25 / +4.08 | −4.34 / +5.77 | +4.45 / +0.34 |
| Control first | +1.30 / +2.43 | +3.28 / +9.03 | −0.45 / +13.31 |

The worst repeat headphone cue took 1.36 to 4.08 ms longer in all four held-source comparisons. The worst repeat native cue also took longer in all four. Across the four immediate-source processes, the trial brought the worst repeat cue forward in both comparisons.

All 16 recheck loads kept the playing deck exact across another 4,239,360 stereo frames. All 16 cues exceeded the response limit.

## Decision

Remove the trial. The archive probe verifies the cancellation rule. The held-source replay shows a recurring repeat cue delay with this build. The reported freeze, A10X response and eight-hour set remain open.

`TestBuilds/r1507` holds the tested patch, archive probe, binary digests, fixture settings and replay logs.

# R1600 · Use the verified load path as the baseline

The Mac comparisons used the authorised 64-minute R1235 mix while the other deck played a four-second loop. The largest reliable gains came from removing repeated work. Timing changes that moved work to another stage often made the next touch or waveform slower.

## Changes that held up

| Area | Result in the private Mac replay |
| --- | --- |
| Browser dismissal | Keep the clipped playlist selection while clearing its load target. The first cue changed 11 to 18 ms sooner in both immediate comparisons on the combined build 427 source. Both also showed the full waveform sooner. [R1481](r1481-partly-open-playlist-dismissal.md) |
| Waveform drawing | Skip equal transform and bounds writes. The longest repeat display gap fell by 1.06 to 7.91 ms in all six comparisons. All 22 capture pairs matched pixel for pixel. The first cue timing varied. [R1510](r1510-waveform-layer-writes.md) |
| Warm waveform handoff | Publish the verified saved waveform through the existing deck path. In the warm Music export probe, the full saved waveform reached the loaded deck in 9.76 to 11.49 ms after export release. [R1599](r1599-same-clock-export-check.md) |
| Slow Music loads | Reuse the full file check on a same-clock replacement. Ready moved forward by 1.59 to 1.61 seconds, with the saved bins and peer audio exact. Moving the library relink to the journal saved 2.13 to 2.23 seconds in its own load case. These gains apply to their measured cases. [R1599](r1599-same-clock-export-check.md) · [R1592](r1592-journal-music-relinks.md) |

## Why the trials stayed archived

- Deferring deck expansion added a second layout pass. The slowest repeat full waveform took longer in all four pairs. [R1496](r1496-frame-aligned-deck-resize.md)
- SwiftUI printed the pending-waveform change label for retained browser panes that did not read the waveform. Scoping the search focus observer still delayed first layout in all four trial pairs. [R1588](r1588-browser-observation-reads.md) · [R1589](r1589-scoped-search-focus.md)
- Moving exact waveform publication earlier in deck presentation delayed transport in all four pairs. Moving it after acceptance delayed transport in three of four pairs. [R1586](r1586-export-waveform-handoff.md)
- Moving bitmap cleanup off the main thread removed 19 sampled finalisation stacks. The first cue still took 2.25 and 13.21 ms longer in the two unprofiled immediate pairs. [R1565](r1565-waveform-bitmap-retirement.md)
- The first immediate cue differed by up to 16.11 ms between runs of the same executable. The first full waveform differed by up to 19.14 ms. A timing change in one pair can reflect this variation. [R1536](r1536-replay-repeatability.md)

## Check of the saved traces

The saved R1581 traces cover four partly open loads and eight expanded loads. For each sample between close and first layout, the check took the closest named app frame. It omitted compiler-generated helper symbols and trimmed 0.5 ms from both ends of the interval.

| Closest app frame | Partly open | Expanded |
| --- | ---: | ---: |
| Deck load slot read | 22 / 805 | 18 / 951 |
| Waveform raster window release | 16 / 805 | 3 / 951 |

The slot read appeared in every load at both heights. Raster window release appeared in all four partly open loads and one expanded load. These counts support the earlier cleanup finding. They leave the cost of the additional SwiftUI work before layout unresolved. [R1581](r1581-cue-before-source.md) · [R1587](r1587-first-graph-attribution.md)

## Next check

1. Trace the extra playing-deck work before first layout on a partly open close. The playing deck evaluated four views on each partly open close and zero on each expanded close. Both paths end at the same deck height. Use the expanded path as the comparison because it starts at that height. Identify the specific resize operation that takes time before changing the layout. [R1587](r1587-first-graph-attribution.md)
2. When a trace identifies avoidable work, check that the change removes it. Compare both browser heights on the mounted R1235 replay. Use immediate and held Music replies, both run orders and the same audio buffer. Check the first load and slowest repeat for cue response, the longest display interval, full waveform and transport commit. Require repeatable gains, exact peer audio and preservation of the saved preparation. Keep the 16.67 ms limit.

At `dae51a0c`, all eight ordinary mounted loads restored the saved waveform, 168 sections and eight cues. The peer matched all captured frames. The early cue took 31.13 to 47.31 ms, over the limit in all eight loads. The reported 13-second freeze still lacks a matching trace. The physical A10X comparison with TDJ1 and the eight-hour set remain open. [R1599](r1599-same-clock-export-check.md) · [R1235](r1235-mix-handoff.md)

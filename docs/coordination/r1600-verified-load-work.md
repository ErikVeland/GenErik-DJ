# R1600 · Use the verified load path as the baseline

The Mac comparisons used the authorised 64-minute R1235 mix while the other deck played a four-second loop. The largest reliable gains came from removing repeated work. Timing changes that moved work to another stage often made the next touch or waveform slower.

## Changes that held up

| Area | Result in the private Mac replay |
| --- | --- |
| Browser dismissal | Keep the clipped playlist selection while clearing its load target. The first cue changed 11 to 18 ms sooner in both immediate comparisons on the combined build 427 source. Both also showed the full waveform sooner. [R1481](r1481-partly-open-playlist-dismissal.md) |
| Waveform drawing | Skip equal transform and bounds writes. The longest repeat display gap fell by 1.06 to 7.91 ms in all six comparisons. All 22 capture pairs matched pixel for pixel. The first cue timing varied. [R1510](r1510-waveform-layer-writes.md) |
| Waveform resize | Reuse exact strips for the loop tail and return. Both loop views fit within 8 MiB in four previously missed cases. All 60 viewport pairs matched pixel for pixel. [R1612](r1612-decoded-waveform-strips.md) |
| Repeat waveform handoff | Transfer the raster window when the pending preview replaces the loaded view. The six expanded-browser repeats requested zero strips. The slowest repeat exact raster mounted 8.77–11.21 ms sooner in the two orders. [R1643](r1643-retained-reload-waveform-strips.md) |
| Parked waveform resize | Keep the bounded previous-height cache while a peer deck plays. The nine partly open repeats requested zero strips. The slowest repeat exact raster mounted 20.84–28.40 ms sooner. The worst repeat Cue took 4.30 ms longer. [R1644](r1644-parked-waveform-height-reuse.md) |
| Browser height changes | Reuse the closed-height raster when successive loads leave the playlist at different heights. All 12 repeats reused every visible strip. The slowest repeat exact raster mounted 6.55–20.99 ms sooner. Cue results changed with run order. [R1645](r1645-waveform-reuse-across-browser-heights.md) |
| Warm waveform handoff | Publish the verified saved waveform through the existing deck path. In the warm Music export probe, the full saved waveform reached the loaded deck in 9.76 to 11.49 ms after export release. [R1599](r1599-same-clock-export-check.md) |
| Progressive handoff | Keep the newest waiting preview. When the main actor fell behind, eight previews produced one exact publication. Mounted Cue timings varied between run orders. [R1613](r1613-waveform-preview-delivery.md) |
| Slow Music loads | Reuse the full file check on a same-clock replacement. Ready moved forward by 1.59 to 1.61 seconds, with the saved bins and peer audio exact. Moving the library relink to the journal saved 2.13 to 2.23 seconds in its own load case. These gains apply to their measured cases. [R1599](r1599-same-clock-export-check.md) · [R1592](r1592-journal-music-relinks.md) |

## Why the trials stayed archived

- A SwiftUI shape in place of the loop Canvas changed pixels in six of 28 render checks. The first display gap grew in three of four replay pairs. The later paint check isolated slow draws in the loop Canvas. Keep the loop's fill, border and clip edges when testing a different renderer. [R1450](r1450-scrolling-loop-overlay.md) · [R1652](r1652-peer-waveform-paint.md)
- Core Graphics matched the loop Canvas in all 80 static draw cases. The retained native layer differed in 46 of 64 app comparisons and also changed pixels during motion. Check moving pixels before timing another loop renderer. [R1653](r1653-retained-loop-pixels.md)
- Both SwiftUI groups matched the moving loop pixels. Each still recorded 66 slow draws in the playing deck's detail area, inside the range of 51–93 from the originals. The fixed loop interior matched the pixels with its edges offscreen. [R1656](r1656-loop-canvas-groups.md)
- The fixed loop interior removed all 78 slow draws in the estimated interior and shortened the worst repeat waveform in all four comparisons. The worst repeat expanded Cue took 1.58–2.82 ms longer. A remaining moving-edge draw delayed a first partly open handoff. [R1657](r1657-fixed-loop-interior.md)
- The constant-width loop interior also removed slow interior draws. The first expanded display gap grew by 6.13–7.51 ms in both orders. The pre-roll data places each first Load in the moving-edge phase. The added wait appeared before first layout. [R1658](r1658-fixed-loop-tile-width.md)
- Deferring deck expansion added a second layout pass. The slowest repeat full waveform took longer in all four pairs. [R1496](r1496-frame-aligned-deck-resize.md)
- Retaining the Songs highlight as if it were a playlist delayed the first Cue by 9.52 to 12.94 ms in both held-reply pairs. Keep the existing Songs dismissal. [R1604](r1604-clipped-songs-selection.md)
- SwiftUI printed the pending-waveform change label for retained browser panes that did not read the waveform. Scoping the search focus observer still delayed first layout in all four trial pairs. [R1588](r1588-browser-observation-reads.md) · [R1589](r1589-scoped-search-focus.md)
- Moving exact waveform publication earlier in deck presentation delayed transport in all four pairs. Moving it after acceptance delayed transport in three of four pairs. [R1586](r1586-export-waveform-handoff.md)
- Moving bitmap cleanup off the main thread removed 19 sampled finalisation stacks. The first cue still took 2.25 and 13.21 ms longer in the two unprofiled immediate pairs. [R1565](r1565-waveform-bitmap-retirement.md)
- Skipping waveform index preparation on a complete cache hit widened the longest expanded-browser repeat display gap by 7.18 to 7.72 ms. Keep the exact-strip cache and its existing preparation path. [R1615](r1615-ready-raster-window.md)
- Reusing native row content removed 11 builds on each expanded playlist reopen. The slowest repeat Cue and longest repeat display gap still grew with the partly open browser in both run orders. [R1625](r1625-native-song-row-reuse.md)
- Moving Load contact bookkeeping outside SwiftUI state improved the first partly open Cue in both orders. The slowest repeat Cue changed direction, and both expanded pairs reached full waveform and transport commit later. [R1629](r1629-load-contact-state.md)
- Reusing formatted overview cue labels shortened the slowest repeat asset wait by 0.48–0.70 ms in each pair. The first expanded Cue and slowest partly open full waveform took longer in both orders. [R1630](r1630-overview-cue-labels.md)
- Combining the preparing flag and Music selection advanced the first partly open Cue in both orders. The worst repeat display gap increased by 5.59–8.55 ms at that height, and every pair reached its slowest repeat transport commit later. [R1637](r1637-native-load-presentation.md)
- Reusing the Songs order saved over two seconds when opening the large playlist picker. The slowest repeat Cue grew in both partly open orders. The slowest repeat waveform and transport took longer in both expanded orders. Trace the two waits around prepared-source delivery before changing picker readiness again. [R1650](r1650-playlist-picker-rows.md)
- Matching the peer loop positions to within 21.33 ms kept the picker gain. Repeat full waveforms arrived sooner with the expanded browser. Both partly open pairs still delayed the slowest repeat Cue and widened the first display gap. The row reuse candidate stays archived. [R1662](r1662-phase-matched-playlist-picker.md)
- Preparing groups alone opened the picker in 74–92 ms. All four Load pairs widened the worst repeat display gap. Most of the measured difference in host layout came from the second pass. The expanded profile recorded extra stack sizing and text measurements in that pass. [R1663](r1663-playlist-chooser-projection.md)
- The groups-only chooser added 124–126 AppKit text measurements in the second layout. Titles and artists matched rows in the selected playlist. The measured method used 1.31–1.75 ms of the 5.50–7.83 ms increase. Keep the chooser archived until a trace identifies what triggers the extra row sizing. [R1664](r1664-text-measurement-attribution.md)
- Preparing the text sort keys saved 290–702 ms when opening Playlists. The longest repeat partly open display interval grew by 6.50–9.12 ms. The additional wait after selection occurred before Music replied. The selected playlist used its unsorted path in both builds. [R1654](r1654-catalogue-text-sort.md)
- The first immediate cue differed by up to 16.11 ms between runs of the same executable. The first full waveform differed by up to 19.14 ms. A timing change in one pair can reflect this variation. [R1536](r1536-replay-repeatability.md)

Use the browser and waveform paths above as the control. Measure a specific operation on the control's critical path before changing presentation. Identify how the change removes its cost. Stop a trial when it reproduces a regression in the full Load. Reopen an archived approach only when new evidence identifies the cause of its regression or shows a different workload. Keep a change when the full replay confirms the gain and protects peer audio, worst-case Cue, display cadence and waveform handoff.

## Check of the saved traces

The saved R1581 traces cover four partly open loads and eight expanded loads. For each sample between close and first layout, the check took the closest named app frame. It omitted compiler-generated helper symbols and trimmed 0.5 ms from both ends of the interval.

| Closest app frame | Partly open | Expanded |
| --- | ---: | ---: |
| Deck load slot read | 22 / 805 | 18 / 951 |
| Waveform raster window release | 16 / 805 | 3 / 951 |

The slot read appeared in every load at both heights. Raster window release appeared in all four partly open loads and one expanded load. These counts support the earlier cleanup finding. They leave the cost of the additional SwiftUI work before layout unresolved. [R1581](r1581-cue-before-source.md) · [R1587](r1587-first-graph-attribution.md)

## Where Cue still waits

The R1614 Time Profiler signposts and host layout markers cover four loads at each browser height. Music held every reply for 100 ms. Each Cue was due before the first layout began. The table measures the wait to the Cue handler, before the headphone output check.

| Browser | Close return to first layout | First layout | End of first layout to Cue handler |
| --- | ---: | ---: | ---: |
| Partly open | 20.58–23.89 ms | 4.51–7.07 ms | 6.67–11.01 ms |
| Expanded | 14.97–16.78 ms | 3.73–6.24 ms | 7.55–9.56 ms |

Every load recorded a second host layout before Cue ran. It took 0.88 to 3.09 ms with the partly open browser and 2.84 to 5.07 ms with the expanded browser. The first scheduled replay playback refresh came after the Cue handler in all eight loads.

The sample check trims 0.3 ms from each end of the interval. After the first layout, all 62 running main-thread samples before the Cue handler included Core Animation. The second host layout appeared in 24 of those samples. The expanded path helps isolate this shared cost because the decks start at their final height. `TestBuilds/r1614/cue-layout-phases.json` records the counts and times for each load. [R1614](r1614-browser-profile-baseline.md) · [Earlier layer inventory](r1516-dismissal-layer-activity.md)

One separate expanded replay used the same executable with the layer inventory enabled. At the second layout, seven on-screen drawing layers on the first load and six on each repeat had the same redraw marks and bounds as at first layout. Five small layers matched across all four loads. The wide upper-deck drawing layer matched on the repeats. The inventory records marks at each sample. One mark can persist across both samples before Core Animation draws the layer.

The inventory test passed. It restored the saved waveform and preparation on all four loads and matched 1,054,720 peer stereo frames. `TestBuilds/r1623` retains the settings, layer bounds and test log. Use the separate Time Profiler runs for timing.

The [R1624 debugger trace](r1624-browser-layout-owners.md) captured native playlist row attachment and a SwiftUI root update asking for the second layout. The normal playlist replay reproduced both layouts before Cue. The expanded Songs runs had one layout with either list, so use the actual playlist row gesture to study the extra pass.

The [R1627 comparison](r1627-mounted-playlist-list-comparison.md) exercised the same mounted playlist row with both renderers and at both heights. The native list had two layouts before Cue on all eight loads. The SwiftUI list had one on all eight loads. With SwiftUI, every expanded load reached its first layout later, and the longest repeat display gap grew at both heights. Keep the native list.

The [R1628 trace](r1628-pre-dismissal-graph.md) resolves a separate synchronous graph update before dismissal to the destination deck's preparing flag. The same call site appears in both lists and with the Load spring disabled. More graph work follows browser close, mostly before the pending deck mounts.

In the 32 latest matched control loads, 20 had already missed the Cue budget when the first layout started. The second layout took 0.78–2.32 ms, while the signal missed its budget by 7.00–36.43 ms. Prioritise the graph work before the pending mount. [R1631](r1631-first-cue-budget.md)

Replacing both pending waveform views with same-size blank views increased main CPU to pending mount on the first load and slowest repeat in all four comparisons. Keep both waveform views and trace the browser and deck update around their mount. [R1632](r1632-pending-waveform-attribution.md)

The dismissal-only replay reproduced late headphone output before deck A began loading. The partly open browser still spent 13.04–23.50 ms from close return to first layout. Use the isolated close to check for a reduction in that work, then verify the whole Load gesture. [R1639](r1639-isolated-browser-dismissal.md)

The close call took 1.91–2.88 ms less with the slider idle. The wait before first layout grew in seven of eight matched cases. Both triggers still ran two layouts before Cue. The idle profile places 390 of 395 samples after close and before layout in the scheduled SwiftUI transaction. [R1655](r1655-isolated-close-contact.md)

Caching the deck observation key path sped up the first isolated close. The slowest repeat waveform and transport commit took longer in both partly open full-load pairs. Check the wait from worker resume to main-actor receipt as well as the time before first layout. The close-only traces also identify a graph flush inside the browser visibility setter. [R1640](r1640-deck-observation-keypath.md)

The current mounted gesture reached Ready with the library queue held at both browser heights. It also displayed the full saved preview before source opening returned. Cue missed its limit with the library queue free or held. Use the retained path for further browser checks. [R1642](r1642-mounted-library-contention.md)

Across 192 immediate-reply loads, Cue had already missed 16.67 ms before first layout in 159 cases. On the slowest Cue, the main actor received a prepared source 51.37 ms after the worker resumed. Focus on the main-thread interval after close and before the pending deck mounts. [R1647](r1647-sustained-mounted-playlist.md)

## R1659 · Check the scheduled graph update after close

R1659 reads the saved Mac profiles from browser close return to first host layout. All 12 sampled closes left deck A idle until after Cue. Deck B played its four-second loop. The checks trim 0.3 ms from each end of the interval. A stack can contain more than one listed call.

| Saved capture | Samples | SwiftUI transaction | Deck body or content | Deck load slot read | Waveform view or raster | Native table |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| R1655, partly open, slider idle | 395 | 390 | 25 | 16 | 10 | 0 |
| R1655, partly open, slider released | 374 | 370 | 24 | 18 | 8 | 0 |
| R1640, partly open, slider released | 681 | 672 | 44 | 47 | 15 | 0 |
| R1640, expanded, slider released | 222 | 220 | 0 | 0 | 0 | 0 |

The framework transaction spans nearly all running samples at both heights. Deck body, slot and waveform calls appear in short parts of the partly open transaction. The expanded trace has zero samples in those call groups. A sample count describes the recorded stacks. SwiftUI can continue processing a view after its body returns.

The older deck probe timed 1.50–2.07 ms of direct view work before layout on partly open loads. Removing outer deck evaluations in a later trial delayed the slowest repeat Cue and widened the display gap in both orders. Reusing an observation key path also delayed the slowest repeat waveform and transport. Keep the current deck, list and waveform paths. [R1435](r1435-deck-layout-profile.md) · [R1602](r1602-cache-hit-layout-profile.md) · [R1640](r1640-deck-observation-keypath.md)

`TestBuilds/r1659` holds the stack extractor, call counts and input digests. This check uses the earlier profiles. The current app source matches `352725f1`. The reported freeze, physical TDJ1 comparison and eight-hour set remain open.

The [R1660 body trace and Cue budget](r1660-cue-phase-budget.md) found 1.33–2.22 ms in app view bodies before first layout. Subtracting the whole pre-layout wait and both host layouts leaves 70 of 191 repeat Cue buffers over the limit.

The [R1661 layer timer](r1661-drawing-after-second-layout.md) measured eight dock face draws after the second layout in each partly open load. Together they took 1.25–1.73 ms. The expanded loads also waited after the second layout, with zero dock face draws. Keep both heights in the same performance check.

The [R1665 Load spring check](r1665-load-return-layout.md) found that 96.13% of host layout calls in the sustained replay followed transport commit. Turning the spring off shortened the worst repeat display gap after commit in all four comparisons. The slowest repeat commit took longer in all four. Measure the display gap after commit separately and preserve the verified handoff.

The [R1666 knob reset](r1666-clipped-load-return.md) ran within 0.14 ms of commit. The following 50 ms still used more layout CPU at both heights. Keep the verified Load path and the visible spring feedback.

The [R1667 layer return](r1667-load-knob-layer.md) cut post-commit repeat layout CPU from a median of 102.46 ms to 14.16 ms. Both immediate reply comparisons delayed the slowest repeat full waveform. Keep the current return. Use source delivery and the waveform mount markers to measure the earlier handoff.

The [R1668 handoff trace](r1668-waveform-handoff-timing.md) found the asset prepared before the full waveform marker in all 208 ordinary loads. Expanded thread activity showed a median of 5.97 ms of main-thread work between that marker and asset receipt. Immediate repeat loads had already waited a median of 39.09 ms for opening result delivery. Use that earlier interval for the next first Cue check.

The [R1669 immediate Load trace](r1669-immediate-dismissal-trace.md) found a median of 20.45 ms between opening worker resume and first layout across the sustained repeats. The main thread entered Cue before taking the opening result in 128 of 192 loads. The new profiles place the wait before layout in the scheduled SwiftUI update at both heights.

The [R1670 alternating replay](r1670-mixed-preparation-replay.md) checks saved preparation across different recordings through the same mounted playlist. Use it to check for stale waveforms or cue state during handoff. Both recordings exceeded the early Cue budget at both heights.

## Next check

1. Start from the verified playlist dismissal, drawing and waveform paths above. Read the matching archived result before changing that path. Look for repeated work before first layout and from second layout return to Cue. Reproduce the work and record its measured cost before changing the app. Name the step in Load that should improve. Use a further trace when it can isolate a specific operation. Changing the list renderer, moving resize to a later pass and reordering waveform publication moved the delay elsewhere. Revisit one only when new evidence explains how to prevent its regression. [R1639](r1639-isolated-browser-dismissal.md) · [R1640](r1640-deck-observation-keypath.md)
2. Use the full Load gesture to decide whether to keep a browser, layout or handoff change. Check the first load and slowest repeat at both browser heights. Use the same audio buffer and reverse the order. Check that the targeted timing improves consistently against repeated same-binary controls. A repeatable loss in Cue, the longest display gap, full waveform or transport commit keeps the candidate in the archive. Require exact peer audio and saved preparation. Keep the 16.67 ms Cue limit.
3. Track each measured Mac gain against its physical gate. Count browser dismissal, waveform handoff and touch response towards TDJ1 parity when the corresponding A10X comparison shows it. Use the same long mix and device setup for that comparison when device testing resumes.

At `dae51a0c`, all eight ordinary mounted loads restored the saved waveform, 168 sections and eight cues. The peer matched all captured frames. The early cue took 31.13 to 47.31 ms, over the limit in all eight loads. The reported 13-second freeze still lacks a matching trace. The physical A10X comparison with TDJ1 and the eight-hour set remain open. [R1599](r1599-same-clock-export-check.md) · [R1235](r1235-mix-handoff.md)

# Current work

**24 December, physical A10X feedback.** Erik reports the original 13-second freeze has not reproduced for many builds and A10X responsiveness is much better than Saturday. R1110 is closed until a recurrence is reported; keep the cue deadline and sustained live-set gates open. [Incident record](r1110-a10x-stalls.md)

**Handover to the other Mac.** Start with the consolidated source, verified gains, private transfer inventory and recommended order for the remaining A10X, pool and 2.0 gates. [R1674](r1674-other-mac-handover.md)

**A10X handover.** Use the paired 64-minute mix checklist with the original Z1 after the device hold. It covers both browser heights, Cue, waveform handoff and freeze capture. [R1673](r1673-a10x-load-handover.md)

**Arrangement read during waveform restart.** The candidate reduced two reads to one in the focused test. First expanded Cue took longer in both mounted comparisons. Keep the verified Load path and archive the patch. All 64 ordinary loads restored the selected preparation and kept the peer exact. [R1672](r1672-arrangement-read-restart.md)

**Pending waveform during Music opening.** All 16 held loads passed the exact pending-bin check. In the long hold the mix's sections and cues were missing at the first Ready check. They appeared by 31.79 ms after commit in the measured recheck. [R1671](r1671-alternating-pending-waveforms.md)

**Switching between prepared recordings.** All 16 mounted Mac loads restored the selected waveform, grid and arrangement when alternating between two recordings. The peer matched 2,617,856 stereo frames. Every early Cue exceeded 16.67 ms. [R1670](r1670-mixed-preparation-replay.md)

**Browser dismissal during immediate Load.** Both host layouts finished before Cue and opening result receipt in 192 ordinary loads and 24 profiled loads. The Mac profiles locate the earlier wait in the scheduled SwiftUI update. [R1669](r1669-immediate-dismissal-trace.md)

**Waveform handoff timing.** The transport asset was ready before the full waveform mount in all 208 checked Mac replays. In 207, the main thread received it after mount. Expanded traces show about 6 ms of main-thread work in that interval. Keep the verified Load path. [R1668](r1668-waveform-handoff-timing.md)

**Load knob on a separate layer.** The layer cut post-commit layouts from 12,308 to 859. Both immediate reply comparisons widened the display gap through commit. Archive the candidate and keep the verified Load path. [R1667](r1667-load-knob-layer.md)

**Clipped Load knob reset.** The reset ran within 0.14 ms of transport commit. The first 50 ms after commit still used more layout CPU at both heights. Archive the reset and keep the verified Load path. [R1666](r1666-clipped-load-return.md)

**Load spring after transport commit.** In the 192-load Mac replay, 96.13% of host layouts came after commit. Switching off the spring shortened the worst repeat display gap after commit in all four checks and delayed the slowest repeat commit. Keep the current release and target the later gap. [R1665](r1665-load-return-layout.md)

**Song row sizing during Load.** The groups-only chooser led to extra text measurements that match selected playlist rows. The timed calls explain 1.31–1.75 ms of the 5.50–7.83 ms added to second layout. Keep the verified load path. [R1664](r1664-text-measurement-attribution.md)

**Groups-only playlist chooser.** The chooser opened in 74–92 ms. All four matched Load comparisons widened the worst repeat display gap. The second host layout grew from 0.86–1.55 ms to 3.19–8.68 ms. The candidate stays archived. [R1663](r1663-playlist-chooser-projection.md)

**Playlist picker at matched loop positions.** Row reuse opened the large picker in 89–95 ms. The corresponding releases were within 21.33 ms in the peer loop. Both partly open pairs still delayed the slowest repeat Cue and widened the first display gap. The candidate stays archived. [R1662](r1662-phase-matched-playlist-picker.md)

**Drawing after the second layout.** The eight dock faces took 1.25–1.73 ms to draw in the partly open playlist loads. The expanded loads also waited for a Core Animation commit and recorded zero dock face draws. Keep the verified dock paint and waveform path. [R1661](r1661-drawing-after-second-layout.md)

**Cue work after layout.** App view bodies used 1.33–2.22 ms before first layout in the late recording. Subtracting the whole pre-layout wait still leaves 183 of 191 repeat Cues over budget in the ordinary replay. Measure the wait from second layout to Cue too. [R1660](r1660-cue-phase-budget.md)

**Browser close before first layout.** The scheduled SwiftUI transaction dominated 12 saved Mac closes. Deck and waveform calls appeared in a small share of the partly open samples. Keep the verified paths and measure an operation in the scheduled update before changing the UI. [R1659](r1600-verified-load-work.md#r1659--check-the-scheduled-graph-update-after-close)

**Fixed loop at tile width.** The candidate removed slow draws in the estimated loop interior and shortened the worst repeat handoff. Both expanded runs widened the first and worst repeat display gap. The candidate stays archived. [R1658](r1658-fixed-loop-tile-width.md)

**Fixed loop interior.** Slow draws fell in all four Load comparisons. The worst repeat full waveform arrived 1.70–7.33 ms sooner. Both expanded runs delayed the worst repeat Cue, so the candidate stays archived. [R1657](r1657-fixed-loop-interior.md)

**Loop Canvas movement.** Both SwiftUI groups matched the existing pixels and still drew slowly in the private mix. Holding the fill still with both vertical edges offscreen matched all 1,376 image comparisons and 72 AppKit captures. [R1656](r1656-loop-canvas-groups.md)

**Browser close with an idle slider.** The close call took 1.91–2.88 ms less without a release. All 16 closes still needed two layouts before Cue. The scheduled SwiftUI update dominated the wait before first layout. [R1655](r1655-isolated-close-contact.md)

**Catalogue text sort.** Preparing keys once preserved row order across 103,277 entries and opened Playlists 290–702 ms sooner. The worst repeat display gap grew in both partly open orders. The candidate stays archived. [R1654](r1654-catalogue-text-sort.md)

**Loop paint fidelity.** The Core Graphics draw matched the static Canvas in all 80 cases. The retained layer changed pixels in the focused app test and while scrolling. Keep the Canvas. [R1653](r1653-retained-loop-pixels.md)

**Playing deck loop paint.** Omitting the loop Canvas paint removed all measured draws in the slow layer family. Omitting beat-grid paint left 63 draws in that family. The longest overlap with prepared-source delivery was 10.49 ms. All 48 diagnostic loads kept the peer exact. [R1652](r1652-peer-waveform-paint.md)

**Render waits during Load.** Render-surface waits occupied 9.88 ms of a 10.36 ms handoff in the current expanded replay. The layer probe found 33 slow draws in the playing deck's detail waveform area. All 36 loads kept the peer exact. [R1651](r1651-render-surface-handoff.md)

**Playlist picker reuse.** With 103,277 Songs rows, the candidate cut the picker wait from 2.45–2.66 s to 87–96 ms. The slowest partly open repeat Cue and expanded waveform and transport took longer in both orders. The candidate stays archived. [R1650](r1650-playlist-picker-rows.md)

**Large browser catalogue.** At 103,277 Songs rows, the playlist picker took 2.36–2.53 s to mount, up from 127–202 ms. The slowest repeat Cue took 7.27–7.87 ms longer. All 32 paired loads kept peer audio exact. [R1649](r1649-large-catalogue-dismissal.md)

**25 December, transfer audio aliases.** All 142 files completed both reads. The audit found no exact substitute for the 904 absent originals and no match for either unresolved recording. It records the required source paths and identities. [R1648](r1648-transfer-audio-alias-audit.md)

**25 December, sustained mounted playlist.** All 192 R1235 loads kept peer audio exact. The median physical footprint fell from 469.26 to 455.85 MiB across the warm windows. Cue missed the limit on every load. In 159 cases the Cue budget had expired before first layout. [R1647](r1647-sustained-mounted-playlist.md)

**25 December, mixed catalogue recovery.** A retained rhythm write failed while two ready recordings still needed a lookup. The Mac fix recovered all three independent arrangements, up from one. Offline restart recovered the dependent arrangement after storage recovered. [R1646](r1646-mixed-preparation-page.md)

**25 December, waveform reuse across browser heights.** The parked deck reused every visible strip on all 12 repeat loads. The slowest repeat exact raster mounted 6.55–20.99 ms sooner. All 32 loads kept peer audio exact. Cue results changed with run order and all exceeded the limit. [R1645](r1645-waveform-reuse-across-browser-heights.md)

**25 December, partly open waveform handoff.** The parked deck reused exact strips on all nine repeat loads. The slowest repeat raster mounted 20.84–28.40 ms sooner. The worst repeat Cue rose from 49.76 to 54.05 ms. All 48 loads kept peer audio exact. [R1644](r1644-parked-waveform-height-reuse.md)

**25 December, repeat waveform handoff.** The expanded-browser repeats reused all prepared strips. The slowest repeat exact raster mounted 8.77–11.21 ms sooner. First raster mounts took up to 4.98 ms longer. All 40 loads kept the peer sample-exact. [R1643](r1643-retained-reload-waveform-strips.md)

**25 December, retained load with a busy library.** All four held-queue Mac loads committed in 135–138 ms before the queue released. They displayed the full saved preview before source opening returned. Cue still exceeded 16.67 ms with the queue free or held. [R1642](r1642-mounted-library-contention.md)

**25 December, Music reader buffer.** Reusing the reader buffer saved 0.53–0.54 seconds of decoder CPU across the private 64-minute mix and matched every PCM bit. The first Cue buffer took 2.34–24.44 ms longer in all four mounted pairs. The candidate stays archived. [R1641](r1641-music-reader-buffer.md) · [Verified load path](r1600-verified-load-work.md)

**25 December, deck observation.** A cached generic key path shortened the first isolated partly open close in both orders. The slowest repeat waveform took 7.02–9.09 ms longer through the full Load gesture. Keep the current observation path. [R1640](r1640-deck-observation-keypath.md)

**25 December, browser dismissal in isolation.** The first headphone buffer missed 16.67 ms on all 16 native-list closes before deck A started loading. The partly open close took 13.04–23.50 ms to reach the first host layout after close returned. The peer loop stayed sample-exact. [R1639](r1639-isolated-browser-dismissal.md)

**25 December, first Music export waveform.** The stereo decode took 240–438 ms less on the private 64-minute mix. Ready arrived 12–419 ms sooner. All 388,437 saved bins matched and the peer stayed sample-exact. [R1638](r1638-stereo-waveform-power-check.md)

**25 December, native load publication.** A single preparing and selection update brought the first partly open Cue forward by 5.69–15.63 ms. The worst repeat display gap grew in both partly open pairs, and the slowest repeat reached transport later in all four pairs. The candidate stays archived. [R1637](r1637-native-load-presentation.md)

**25 December, repeated Cue baseline.** The exact peer loop survived 96 mounted Mac loads with zero stream faults. Cue changed before Music replied on every load. The deadline had already passed at handler entry in 86 loads. The saved profiles place most pre-mount work inside the scheduled SwiftUI transaction after close. [R1636](r1636-repeated-load-baseline.md)

**25 December, transport acknowledgement.** Waking the load task on acknowledgement cut the worst wait after acceptance from 10 ms to 2 ms. The first expanded waveform took longer in both orders. The candidate stays archived. All 32 mounted loads kept the peer loop exact. [R1635](r1635-load-acknowledgement.md)

**25 December, audio import.** Music registration took 27–31 ms during a managed audio import, down from 2.49–2.59 seconds. All four private Mac runs reopened the same waveform, audio and history. The peer loop matched across eight wraps. [R1634](r1634-audio-import-persistence.md)

**25 December, approved key import.** Music registration took 21.54–21.94 ms during the import, down from 2.18–2.25 seconds. The copied library reopened with the approved key, existing grid, Music link and history. The peer loop stayed exact. [R1633](r1633-key-import-persistence.md)

**25 December, pending waveform views.** Blanking both pending waveforms increased main CPU to pending mount on the first load and slowest repeat in all four comparisons. Keep the waveform path. All 32 loads kept peer audio exact. [R1632](r1632-pending-waveform-attribution.md)

**25 December, first Cue budget.** In 20 of 32 control loads, Cue was already late before the first host layout. The second layout took 0.78–2.32 ms of a 7.00–36.43 ms shortfall. Focus on the graph work before the pending deck mounts. [R1631](r1631-first-cue-budget.md)

**25 December, overview cue flags.** Reusing labels shortened the slowest repeat asset wait by 0.48–0.70 ms in each pair. The first expanded Cue took longer in both orders. The patch stays archived. All 32 loads kept peer audio exact. [R1630](r1630-overview-cue-labels.md)

**25 December, Load contact state.** The first partly open Cue improved by 17.68–19.79 ms. The slowest repeat Cue changed direction and expanded transport commit took longer in both orders. The trial stays archived. All 32 loads kept peer audio exact. [R1629](r1629-load-contact-state.md)

**25 December, graph update before dismissal.** Setting the destination deck's preparing flag makes SwiftUI flush queued updates before browser close. The same call site appears with both list renderers and with the Load spring disabled. All 12 profiled loads kept peer audio exact. [R1628](r1628-pre-dismissal-graph.md)

**25 December, mounted playlist comparison.** Native rows recorded two layouts before Cue and SwiftUI rows recorded one at both browser heights. SwiftUI delayed the expanded Cue and increased the longest repeat display gap at both heights. All 16 loads kept peer audio exact. [R1627](r1627-mounted-playlist-list-comparison.md)

**25 December, reviewed preparation save.** Music registration fell from 2.47–2.53 seconds to 19–21 ms while the copied 6,037-track workspace saved an approved grid edit. The edit, Music source and load event survived reopening. [R1626](r1626-reviewed-preparation-save.md)

**Browser performance.** Reusing native row content removed 11 builds on each expanded playlist reopen. The slowest partly open repeat Cue and longest repeat display gap still grew in both orders. Keep the verified playlist dismissal and exact waveform paths. Trace the remaining layout invalidations. [R1625](r1625-native-song-row-reuse.md) · [R1624](r1624-browser-layout-owners.md)

**25 December, shared rhythm and section recovery.** The private offline replay saved three ready arrangements when the rhythm write failed. It kept the dependent reply and recovered all four arrangements after the workspace became writable. [R1622](r1622-independent-rhythm-and-section-saves.md)

**25 December, Music catalogue cleanup.** Registration fell from 2.47–2.50 seconds to about 17 ms while the private Mac replay archived 63 unavailable tracks. A warm check fell from 47–54 ms to 17–19 ms. The new recording and the pinned track survived both revised runs. [R1621](r1621-catalogue-reconciliation.md)

**25 December, full library save.** The worker writes the staging file before the library queue checks and replaces the workspace. In the private Mac comparison, registration at the final commit finished 9.80–15.12 ms sooner. The four-second peer loop stayed sample-exact during a full save. [R1620](r1620-stage-library-replacement.md)

**25 December, Traktor refresh during Music selection.** The private Mac replay cut registration from 2.42–2.49 seconds to 18–19 ms while the refresh restored 32 references. A separate full-save check registered in 15.51 ms and reopened all 250 eligible references. [R1619](r1619-traktor-reference-registration.md)

**25 December, Music registration during a mix hint save.** The second deck registered 17.12 to 19.72 ms sooner at the median in paired private Mac runs. All 48 revised registrations finished before the hint save. The saved grids and Music links reopened correctly. [R1618](r1618-mix-hint-history.md)

**25 December, saved sections after a grid edit.** The deck recovered 17 sections aligned to the edited grid when the correction finished before a saved reply came back. The manual cue, waveform and peer loop matched. [R1617](r1617-saved-sections-after-grid-edit.md)

**25 December, shared arrangement writes.** When one file write failed, the other three verified arrangements on the page still saved with automatic cues. The failed reply reopened after an offline restart. [R1616](r1616-independent-arrangement-saves.md)

**25 December, ready waveform strips.** The probe found 131 complete window hits in 808 resize requests. Skipping index preparation lengthened the longest expanded-browser repeat display gap by 7.18–7.72 ms in both comparisons. Archive the guard. [R1615](r1615-ready-raster-window.md)

**25 December, progressive waveform delivery.** With the Mac main actor held, eight previews from the private mix now produce one publication with the newest bins exact. Physical Cue response remains open. [R1613](r1613-waveform-preview-delivery.md)

**25 December, progressive waveform cache.** Fully decoded preview strips now use the existing row compaction. In four private cases that previously missed the cache, both loop views fit within 8 MiB. All 60 original viewport comparisons matched pixel for pixel. [R1612](r1612-decoded-waveform-strips.md)

**25 December, offline arrangement recovery.** The catalogue restored four verified arrangements with automatic cues before the remaining lookup started. The control had restored zero at that point. The partial-reply replay reopened usable sections and cues for all 152 recordings. [R1611](r1611-retained-arrangement-handoff.md)

**25 December, native load completion.** Removing the second playback refresh brought the first immediate Cue forward. It delayed the slowest immediate repeat Cue in both orders and widened the first post-commit display gap in all four pairs. Archive the trial. [R1610](r1610-native-load-refresh.md)

**25 December, waveform handoff timing.** The iPad uses the existing Mac check for the first loaded waveform mount and the mount with complete bins. The next authorised device report can measure both stages. [R1609](r1609-ipad-waveform-handoff-timing.md)

**25 December, loop return cache priority.** The previous-height cache kept both exact views in 179 of 396 private cases, up from 129 within the same 8 MiB limit. All 12 viewport captures matched. All 64 mounted loads kept the peer sample-exact. Cue timings stayed mixed. [R1607](r1607-visible-loop-cache-priority.md)

**25 December, library rhythm recovery.** The normal battery preparation pass reopened the private recording with complete retained rhythm, all 20,096 waveform bins and automatic cues. The Music provider received zero preparation requests. The catalogue retry time stayed in place. [R1606](r1606-idle-library-retained-rhythm.md)

**25 December, offline rhythm recovery.** The private restart reopened all four retained rhythm results before the remaining lookup started. The control had saved zero at that point. The replay kept exact waveforms, protected preparation and usable arrangements. [R1605](r1605-retained-rhythm-before-lookup.md)

**25 December, Songs dismissal.** The playlist highlight policy delayed the first Songs Cue by 9.52 to 12.94 ms in both held-reply pairs. It widened the first display gap by 13.31 to 13.95 ms. Keep the existing Songs policy. [R1604](r1604-clipped-songs-selection.md)

**25 December, loop return waveform.** The compact strips keep the loop tail and return within the existing 8 MiB cache. The authorised peer replay restores all three return strips for both preview and completed waveforms. Twelve Mac compositor comparisons matched pixel for pixel. All 64 timing loads kept the playing deck exact. Cue timings stayed mixed. [R1603](r1603-loop-return-waveform-strips.md)

**25 December, same-clock Music replacements.** The stream worker now passes its full source check to replacement analysis. Same-clock replacements reached Ready 1.59 to 1.61 seconds sooner in paired Mac replays. Warm loads still published the full waveform in about 10 to 12 ms. [R1599](r1599-same-clock-export-check.md)

**25 December, new Music recording saves.** A replacement export with no registration reached Ready 1.82 to 2.23 seconds sooner in paired Mac replays. The app journalled the old and new Music links together and kept both waveforms and the old recording's edits. [R1598](r1598-journal-new-export-owner.md)

**25 December, shared rhythm saves.** Four exact replies saved in 30 to 32 ms through the library journal. The baseline took 2.42 to 2.44 seconds to rewrite the library. An interrupted save recovered all four replies after an offline restart. [R1597](r1597-shared-rhythm-journal.md)

**25 December, arrangement saves.** The app releases each arrangement writer when its queue drains. The private Mac replay retained zero writers after 100 edits across 99 recordings. The baseline retained 99. Both runs reopened identical edits and kept the looping deck sample-exact. [R1596](r1596-arrangement-writer-lifetime.md)

**25 December, cue fade readback.** All 1,435 captured headphone buffers after the one-callback fade matched their target across both software buffer sizes. One late threshold crossed 5.34 ms after exact headphone output, at the same time as the independent peer reference. [R1595](r1595-cue-fade-readback.md)

**25 December, cue recovery after dismissal.** All 4 ms cues had passed their response deadline before the first measured host layout. At 44 and 64 ms after release, every cue changed the next headphone signal within 16.67 ms. Four output threshold checks still ran late. [R1594](r1594-dismissal-cue-recovery.md)

**25 December, Music export clock check.** A temporary export with a different frame count goes straight to full verification. The relink reached Ready 1.72 to 1.74 seconds sooner on the private mix. A warm load still checked the complete export, and both paths kept the saved waveform and playing deck exact. [R1593](r1593-export-clock-preflight.md)

**24 December, journalled Music relinks.** The app saves both recording links together without rewriting the library when the journal has room. The private mix reached Ready 2.13 to 2.23 seconds sooner across both run orders. The waveform, saved edits and playing deck stayed exact. [R1592](r1592-journal-music-relinks.md)

**24 December, exact export relinking.** A Music entry with an old registration now loads the verified recording that already matches its export. The private replay reopened all 388,437 bins with no waveform decode. Both recordings kept their edits, and the playing deck stayed sample-exact. [R1591](r1591-exact-export-source-owner.md)

**24 December, exact export waveform repair.** A Music alias load now saves the waveform it already decoded when an exact match has a missing or damaged file. Both private cases reopened all 388,437 bins. The damaged-cache replay mounted the full waveform and kept the playing deck sample-exact. [R1590](r1590-exact-export-waveform-repair.md)

**24 December, scoped search focus trial archived.** Both Mac builds released the actual search field on close. The trial delayed the first and slowest repeat cue in three of four pairs with Music held. The first layout started later in all four pairs. [R1589](r1589-scoped-search-focus.md)

**24 December, browser observation labels.** The real-mix trace found no pending waveform reads in the retained browser pane bodies. SwiftUI can print the last write's label for separate views in the same update. A small Mac check kept the focus-release effect while skipping the search body update. [R1588](r1588-browser-observation-reads.md)

**24 December, first workspace update.** In the Mac trace, closing the partly open browser rebuilt the playing deck on all four loads. The expanded path skipped those updates on all four. Four retained browser views updated at both heights. [R1587](r1587-first-graph-attribution.md)

**24 December, waveform handoff trials archived.** Passing exact saved bins into the deck at presentation delayed transport in all four Mac pairs. Passing them after acceptance gave mixed total waveform times and delayed transport in three of four pairs. R1585 remains the baseline. [R1586](r1586-export-waveform-handoff.md)

**24 December, exact Music export aliases.** A new Music entry for the prepared 64-minute mix reached Ready 1.62 to 1.84 seconds sooner in the Mac replay. The app checked the complete PCM export and kept the saved grid, key, cue loop and waveform. [R1585](r1585-exact-export-waveform-reuse.md)

**24 December, stereo waveform bins.** The revised first Music export reached Ready 169 to 208 ms sooner than the two controls in the Mac recheck. All seven exports kept the saved waveform exact and the peer audio sample-exact. [R1584](r1584-stereo-waveform-bins.md)

**24 December, stereo waveform scan.** The first Music export of the 64-minute mix reached Ready 222 to 266 ms sooner in paired Mac replays. The saved waveform matched the control and the peer stayed sample-exact. [R1583](r1583-stereo-waveform-scan.md)

**24 December, first export preparation.** The waveform pass took 2.11 to 2.16 seconds before a first Music load in the private Mac replay. The source check took 1.68 to 1.72 seconds, and the save took under 36 ms. [R1582](r1582-first-export-preparation.md)

**24 December, cue wait after browser close.** The close took at most 0.126 ms. The saved Mac profiles place most of the next interval in SwiftUI graph updates before the first layout. The peer stayed sample-exact in all 16 loads. [R1581](r1581-cue-before-source.md)

**24 December, Load knob spring trial archived.** Scoping the spring increased layout calls after cue entry in all four Mac pairs. All 32 early cues missed 16.67 ms. The replay points to work before cue entry for the next touch investigation. [R1580](r1580-scoped-load-knob-spring.md)

**24 December, verified Music export reuse.** The 64-minute mix reached Ready 1.56 to 1.67 seconds sooner in paired Mac replays. The deck reused verification of the same read-only export. A warm reload verified a fresh export, and the peer loop stayed sample-exact. [R1579](r1579-verified-music-export.md)

**24 December, fallback stream timing.** Complete source verification took 1.55 to 1.77 seconds on the Mac worker. Finishing the asset took about 7 ms after verification. The full waveform was already available in the deck model. [R1578](r1578-fallback-stream-timing.md)

**24 December, first Music export.** The 64-minute mix reached Ready in 5.12 to 5.22 seconds after export release, down from 5.85 to 5.96 seconds in paired Mac replays. The load saved the exact waveform and kept the playing deck sample-exact. [R1577](r1577-first-music-fallback-save.md)

**24 December, matching saves.** A Music registration during background matching took 24 to 28 ms in the private Mac replay. The baseline took 2.08 seconds. With a full journal, the registration took 24 ms after matching was cancelled. The idle retry kept the verified preparation. [R1576](r1576-background-matching-saves.md)

**24 December, section cache retention.** The 12-load private replay kept only the current and previous sections for the changing deck. All three immediate returns stayed warm. Six older returns reopened their saved sections in at most 2.41 ms on the Mac. The peer loop stayed sample-exact. [R1575](r1575-bound-deck-section-cache.md)

**24 December, saved sections over older preparation.** All 99 private crate recordings now show their verified saved sections while the peer loops. The baseline recovered 33 when older sections occupied the other 66 cases. The reader kept the manual cue and landmarks. [R1574](r1574-saved-sections-over-older-cache.md)

**24 December, beatgrid saves.** A Music registration during a manual beatgrid save took 24 to 26 ms on the Mac. The baseline took 2.13 to 2.19 seconds. The registration also proceeded during a full-journal save. Eight mounted loads kept the peer audio sample-exact. [R1573](r1573-preparation-track-journal.md)

**24 December, Music grid editing.** Manual loads use saved grid events and defer missing events until the editor opens. The private 64-minute mix reached Ready with one playback source request and all 388,443 saved waveform bins. The focused test prepared events on editor open and reused them on the next load. [R1572](r1572-native-grid-editor-preparation.md)

**24 December, local deep-analysis saves.** A Music registration during a local rhythm save took 19 to 22 ms on the Mac. The baseline took 2.07 to 2.18 seconds. The normal deep pass now uses the track journal and playback work gate. The broader reopen test reported the same two failures on both builds. [R1571](r1571-local-deep-analysis-save.md)

**24 December, recovered waveform saves.** A Music registration during waveform recovery took 15 to 20 ms on the Mac, down from 2.22 to 2.31 seconds. The repair uses the existing background save worker. The mounted mix kept all saved preparation and sample-exact peer audio. [R1570](r1570-recovered-waveform-save.md)

**24 December, cue timing with verified Music streams.** Both software buffer sizes missed the cue deadline before the handler ran in all 32 mounted loads. The synchronous close took at most 0.158 ms. All 16 held cues changed the headphone signal before Music replied. The replay now checks that both decks stream. [R1569](r1569-mounted-streaming-replay.md)

**24 December, exact Music section recovery.** Idle preparation reopened 17 sections and eight automatic cues from the verified export of an authorised MP3. It kept the saved cue loop and preparation. A crossed file produced no arrangement. Waveform, playback and shared-rhythm checks passed. [R1568](r1568-native-structure-export.md)

**24 December, exact Music waveform recovery.** Idle matching restored all 21,985 saved waveform bins from the Music export of an authorised MP3. It kept the grid, key, deep rhythm and cues. A crossed recording left the cache untouched. The R1235 playback and shared rhythm checks also passed. [R1567](r1567-waveform-export-recovery.md)

**24 December, clipped native catalogue.** Hiding the mounted list brought forward the slowest repeat cue in all six timed Mac pairs. The first held-reply cue took longer in all four pairs, so the trial is archived. All 56 private mix loads kept the peer audio exact. [R1566](r1566-clipped-native-catalogue.md)

**24 December, waveform bitmap release.** The background release trial brought the slowest repeat waveform forward in all four Mac pairs. Both immediate-reply first cues took longer, so the trial is archived. All 40 private mix loads kept the peer audio exact. [R1565](r1565-waveform-bitmap-retirement.md)

**24 December, Music load dismissal timing.** Native load reports now time the browser close and search focus release. In 20 Mac loads, dismissal took at most 0.105 ms. The cue handler waited up to 44.51 ms after dismissal returned. All 40 paired loads kept the peer audio exact. [R1564](r1564-browser-dismissal-timing.md)

**24 December, clipped browser animation.** Clearing the clipped browser’s transaction increased the layout count in three of four pairs. Both held-reply first cues took longer. The trial is archived. All 24 captures matched and all 32 real mix loads kept the peer audio exact. [R1563](r1563-clipped-browser-transaction.md)

**24 December, tablet Load spring in the Mac replay.** The replay now includes the tablet spring by default. The 96 consecutive-load comparison kept the peer audio exact. The spring added about 25,500 host layout calls after cue entry. Every early cue still exceeded 16.67 ms. [R1562](r1562-tablet-load-spring-profile.md)

**24 December, saved waveform repair on a stopped deck.** A verified Music recording can restore its missing or damaged native waveform after both decks stop. The private probe restored all 39,484 bins and kept the preparation and complete colour cache. The peer matched every tested audio frame while it played. [R1561](r1561-parked-waveform-repair.md)

**24 December, saved waveform revision at handoff.** The deck checks the saved waveform identity before it inherits a preview read. The private R1235 probe now restores all 388,443 bins while an earlier read is still held. All eight ordinary mounted loads kept the playing deck exact. [R1560](r1560-waveform-read-revision.md)

**24 December, tablet Load knob return.** The Mac replay can now exercise the tablet spring. Skipping it after the live browser closed brought forward the slowest full waveform in all four comparisons. Cue results changed direction, so we archived the trial. All 32 timed loads kept peer audio sample-exact. [R1559](r1559-clipped-loader-return.md)

**24 December, mounted playlist replay.** The replay selects each song through the browser before it releases the Load slider. All 32 private mix loads kept the peer loop sample-exact. The expanded browser shortened the longest display interval by 7.85 to 20.04 ms across four Mac comparisons. All early cues still exceeded 16.67 ms. [R1558](r1558-mounted-playlist-selection.md)

**24 December, saved sections on a loaded deck.** The deck now reopens an exact saved section reply when an interrupted save leaves no matching arrangement cache. Existing deck edits take priority. All 99 private priority-crate recordings reopened their sections and actionable cues while the peer loop stayed sample-exact. [R1557](r1557-offline-deck-arrangement-recovery.md)

**24 December, older native load stalls.** The final build 409 export retained seven display gaps whose load stages had expired. The recorder now keeps up to 16 older load traces ranked by display gap. The export test retained a simulated 13.23-second stall through rollover. All 40 private loads kept the looping deck sample-exact. [R1556](r1556-retain-stalled-native-loads.md)

**24 December, tablet browser placement.** Moving the browser out of the deck stack preserved all 22 workspace and waveform captures. The first early cue took longer in both immediate pairs. The slowest repeat early cue took longer in both held pairs. The trial is archived. All 48 private loads kept the looping deck sample-exact. [R1555](r1555-browser-workspace-placement.md)

**24 December, pending deck layout reads.** The slowest repeat wait for the transport task fell by 1–2 ms in all seven pairs. The first early cue took longer in both immediate comparisons. The slowest repeat early cue took longer in both held comparisons. The trial is archived. All 56 private loads kept the looping deck sample-exact. [R1554](r1554-pending-deck-layout-observation.md)

**24 December, ready waveform handoff.** Removing a yield reduced the opening-to-request wait on ready repeats. Both immediate early-cue pairs delayed the slowest repeat cue, and all four early-cue pairs widened the slowest repeat display gap. The trial is archived. All 56 private loads kept the looping deck sample-exact. [R1553](r1553-ready-waveform-handoff.md)

**24 December, dock bevel textures.** The mounted paint differs by at most three 8-bit colour steps. Textures shortened the first post-layout cue wait in all four timed comparisons. The slowest repeat waveform took longer in all three immediate-reply comparisons, so the trial is archived. All 68 private loads kept the looping deck sample-exact. [R1552](r1552-dock-bevel-textures.md)

**24 December, dock paint during browser dismissal.** Solid paint shortened the wait from layout return to the first cue handler by 1.24–2.18 ms in all four unprofiled comparisons. It removed the 52 sampled gradient-shading stacks after layout. The earlier SwiftUI graph work remained. All 56 private loads kept the looping deck sample-exact. [R1551](r1551-dock-paint-probe.md)

**24 December, native catalogue scroll reports.** A mounted scroll burst reported the same final row 224 times. The trial reported it once. The slowest repeat cue took longer in all three immediate-reply comparisons, so the trial is archived. All 56 private loads kept the looping deck sample-exact. [R1550](r1550-native-catalogue-scroll.md)

**24 December, streamed Music fallback.** The private Mac replay reached Ready in 168–181 ms with the PCM writer still held. The baseline took about 1.67 seconds. With an actual cache write, Ready took 178–180 ms, down from 314–370 ms. All eight comparisons kept the looping deck sample-exact. [R1549](r1549-streamed-fallback-worker.md)

**24 December, fallback Music file access.** A fallback load issued its request within 0.44 ms while the 7,208-entry catalogue write ran. The baseline waited 97 to 105 ms. Both patched loads also reached Ready with the general file worker held. All eight comparison loads kept the looping deck sample-exact. [R1548](r1548-fallback-music-file-access.md)

**24 December, Music export cleanup.** The private replay reproduced a failed deck load when queued cleanup removed its new export. After the fix, all three runs cleared the interrupted files, loaded the new export and kept the looping deck sample-exact. [R1547](r1547-protect-active-music-exports.md)

**24 December, Music load during provider contention.** The corrected regression starts analysis before Play. It verifies that the off-air deck reaches Ready while the cancelled provider still waits. The private mix replay also kept the peer sample-exact through a loop wrap. [R1546](r1546-contended-music-load-test.md)

**24 December, cancel native Music queue preparation.** In the private Play probe, queue preparation returned in 1.75 ms, down from 416 ms. Both runs kept the looping deck sample-exact. All 7,093 jobs kept the same order in normal runs. [R1545](r1545-cancel-native-analysis-preparation.md)

**24 December, pending detail waveform.** Asynchronous Canvas drawing matched all eight mounted captures. With immediate Music replies, the slowest repeat cue took 2.40 and 13.96 ms longer. We archived the trial. All 32 private loads kept the playing deck sample-exact. [R1544](r1544-pending-detail-canvas.md)

**24 December, analysis coverage scan.** The same catalogue scan took 108 to 124 ms on the Mac background worker, down from 2.53 to 2.67 seconds. All 6,036 saved upgrade decisions and both coverage summaries agreed. [R1543](r1543-analysis-upgrade-eligibility.md)

**24 December, fallback Music lookup isolation.** A lookup queued behind the real analysis coverage scan waited 2.35 to 2.68 seconds on Mac. On the separate worker it started within 0.085 ms in all 16 pairs. The private fallback reached Ready with analysis held and kept the looping deck sample-exact. All eight direct replays also kept the peer exact. [R1542](r1542-isolate-native-load-lookup.md)

**24 December, manual analysis Resume (R1539-resume).** Build 431 reported no visible response while deck preparation ran. Its Resume handler returned requested even when the startup guard rejected it. Add visible wait reasons and a single cancellable retry, preserving the playback, power and thermal guards. Hide the idle iPad analysis row when the known download catalogue is fully deep analysed; restore it when new work appears. Build 432 installed and launched; all four focused ARM64 Release host regressions passed. Physical iPad acceptance remains open.

**24 December, three-mix waveform index.** The compact index kept three long mixes within 16 MiB and reused 57 of 60 requests in each rotation. All checked columns matched exactly. The worst repeat display gap grew in all four immediate-reply comparisons, so we archived the trial. All 64 private loads kept the playing deck sample-exact. [R1541](r1541-three-mix-waveform-index.md)

**24 December, cover-origin load choice (R1538-cover).** Erik reproduced a rejected load on build 429 after opening the browser from that deck’s cover. Remove the separate cover-destination restriction. Preserve the tapped reference, suggestion target, and real playing/queued-deck protection. Seven focused offline cases passed (all four cover and stopped target combinations, both playing deck orders and queued-start protection). Physical acceptance is pending.

**24 December, closed FX drawer input.** Seven drawer captures matched pixel for pixel. The first waveform appeared sooner in all four immediate comparisons. Cue and display results changed direction on recheck, so we archived the trial. All 48 private loads kept the playing deck sample-exact. [R1540](r1540-stable-effects-drawer.md)

**24 December, browser dismissal before Music replies.** The expanded browser shortened the slowest repeat cue by 7.26 to 15.18 ms in both unprofiled comparisons. With the browser partly open, the trace found more deck content work before layout and more Core Animation commit samples after it. All 32 private loads kept the playing deck sample-exact. [R1539](r1539-held-dismissal-layout-profile.md)

**24 December, complete waveform strip reuse.** The trial avoided a 6.7 MiB index rebuild when all strips were ready. The slowest repeat full waveform arrived sooner in all six comparisons. Both held-reply rechecks delayed the first cue and increased the first display gap. We archived the trial. All 48 private loads kept the playing deck sample-exact. [R1538](r1538-complete-waveform-strips.md)

**24 December, Load guard phase read.** The guard reads one phase from the published transport snapshot bank. The Swift probe measured 3–4 ns for that read and 1.69–7.11 µs for the full path. All 48 private loads kept peer audio exact. The early cue limit remains open. [R1537](r1537-load-phase-read.md)

**24 December, same-build replay.** On the same executable, the first immediate cue differed by up to 16.11 ms and the first full waveform by 19.14 ms. All 32 held cues changed the signal before Music released the source. All 64 loads kept peer audio exact. [R1536](r1536-replay-repeatability.md)

**24 December, identical browser panel writes.** The trial suppressed all six redundant notifications in the open and closed checks. The worst repeat display gap grew in all four immediate-reply pairs. We archived the trial. All 48 loads kept the playing deck sample-exact. [R1535](r1535-equal-browser-panel-state.md)

**24 December, zoom observation and first layout.** SwiftUI graph updates appeared in 206 of 213 running samples before pending mount on immediate replies. Deck-local zoom passed its observation checks. Both held-reply rechecks delayed the slowest repeat cue, so we archived the trial. All 48 loads kept the playing deck sample-exact. [R1534](r1534-deck-zoom-observation.md)

**24 December, waveform renderer and opening wait.** With immediate Music replies, the main thread ran for 93–100% of the measured handoff in both renderer modes. Stationary rendering also showed a later surface wait. All 32 profiled loads kept the playing deck sample-exact, and all early cues exceeded the limit. [R1533](r1533-renderer-surface-waits.md)

**24 December, Music opening wait.** The current `main` replay caught 6.64 ms of render surface waits during a 7 ms opening handoff window. The archived trial showed the same stack. All 16 profiled loads kept the playing deck sample-exact. [R1532](r1532-opening-scheduler-trace.md)

**24 December, waveform bin interpolation.** Reusing adjacent bins cut close-zoom sampling CPU by 19–30% with identical columns. Both held-reply comparisons delayed the first full waveform by 10–12 ms. We archived the trial. All 40 private loads kept the playing deck sample-exact. [R1531](r1531-interpolated-waveform-bins.md)

**24 December, detail waveform acceptance.** Holding the detail opening through acceptance shortened the asset return wait in all eight matched load-request comparisons. The slowest repeat full waveform arrived 24–34 ms later in all four timing pairs. We archived the trial. All 32 private loads kept the playing deck sample-exact. [R1530](r1530-detail-waveform-acceptance.md)

**24 December, mounted cue timing.** At 48 ms after selection, held Music replies met the first-signal limit in all four loads. Immediate replies missed it twice during waveform handoff. The mounted replay now schedules cues from the load request and transport commit. [R1529](r1529-mounted-cue-windows.md)

**24 December, section alignment.** Sharing the saved cue and waveform projection filled the readout before the first lookup in all 96 cold probes. Median CPU time did not improve. The trial delayed the slowest immediate waveform by 8.74 ms. We archived it. All 16 private loads kept the playing deck sample-exact. [R1528](r1528-shared-section-alignment.md)

**24 December, retained browser view.** The wrapper trial matched all 22 captures. The first held-reply gain reversed with order, and both immediate-reply pairs delayed the full waveform. We archived the trial. All 32 private loads kept the playing deck sample-exact. [R1527](r1527-retained-browser-view.md)

**24 December, first pending deck mount.** The same Mac binary produced first cues at 22 ms and 47 ms in two held-reply runs. Scheduler captures located the early wait in main-thread graph and layer work. The load report now measures main CPU from selection to pending mount. [R1526](r1526-pending-mount-cpu.md)

**24 December, completed waveform journal.** Two Mac runs reduced a waveform save during a new Music registration from 4.40–4.48 seconds to about 86 ms. The journal restored both registrations and the complete waveform. [R1525](r1525-waveform-publication-journal.md)

**24 December, waveform save contention.** A new Music registration waited 22 to 26 ms during a full waveform save on Mac. It previously waited about 2.2 seconds. The concurrent registration caused a second encode, which extended the save to about 4.3 seconds. [R1524](r1524-waveform-save-worker.md)

**24 December, pending hotcue labels.** Skipping hidden labels removed 16 drawing-layer marks from first layout on repeats. The same number of layers appeared after the full waveform mounted. The slowest repeat waveform took longer in all four held-reply pairs. We archived the trial. All 64 private loads kept the playing deck sample-exact. [R1523](r1523-pending-hotcue-drawing.md)

**24 December, scrolling beat grid.** A one-pixel beat row removed the separate Canvas from the prepared waveform. The first layout and full waveform took longer in all four ordinary immediate-reply pairs. We archived the trial. All 56 private loads kept the playing deck sample-exact. [R1522](r1522-waveform-beat-row.md)

**24 December, native opening handoff.** The load report now records worker resume and main-thread receipt separately. Immediate Music replies waited 27–43 ms between those stages in the Mac replay. In a separate trace of the archived R1520 trial, render-surface waits accounted for 6.75 ms of a 7.93 ms post-preview interval. [R1521](r1521-native-opening-handoff.md)

**24 December, waveform strip ownership.** A persistent cache owner delayed the slowest repeat full waveform in all four ordinary Mac pairs. With held replies, the main thread recorded opening return up to 11 ms after the preview was ready. We archived the trial. All 40 private loads kept the playing deck sample-exact. [R1520](r1520-waveform-strip-owner.md)

**24 December, waveform strip retention.** Skipping the filter when every strip fits shortened the worst repeat display gap in five of six ordinary Mac pairs. Strip dictionary cleanup remained in the profile, and the slowest profiled repeat cue took 13.75 ms longer. We archived the trial. All 56 private loads kept the playing deck sample-exact. [R1519](r1519-waveform-strip-retention.md)

**24 December, iPad Load direction (R1486-load).** On build 428 the device log contains a valid B request but no A request. The Load control measured the contact against its centre, so an off-centre swipe could fail to cross the detent. Both directions now measure from the initial contact. Ordinary library selections also leave an earlier cover-specific load scope. The actual transport still protects playing and queued decks. All 18 focused ARM64 Release tests passed; physical acceptance and the long-track freeze remain open.

**24 December, browser visibility observer.** The mounted browser opened, expanded and closed as expected with visibility observed in the browser view. First layout and the first full waveform took longer in all four timing pairs. We archived the trial. All 40 private loads kept the playing deck sample-exact. [R1518](r1518-browser-visibility-observer.md)

**24 December, dismissal thresholds.** The replay now loads by gesture at custom browser heights with the compact or tall slider. Crossing only the dock threshold delayed the first cue in both orders and shortened the worst repeat display gap. This reversed the repeat display result from the wider pair. All 88 private loads kept the playing deck sample-exact. [R1517](r1517-browser-height-thresholds.md)

**24 December, dismissal layer activity.** The expanded browser brought the slowest repeat cue forward by 6.13 to 6.86 ms in both run orders. Both heights used the same playlist. The partly open repeats marked 16 hidden pad labels for display. Keeping their previous height left those marks in place. All 48 private loads kept the playing deck sample-exact. [R1516](r1516-dismissal-layer-activity.md)

**24 December, deck height during browser dismissal.** The drawer used its measured frame at both tested heights. The immediate control-first recheck delayed the first full waveform by 17.32 ms. We archived the trial. All 64 private loads kept the playing deck sample-exact. [R1515](r1515-measured-deck-height.md)

**24 December, waveform strip cache reads.** The trial used one cache read per drawing update. The held recheck delayed the slowest repeat cue by 6.67 ms. Its worst repeat display gap grew by 10.80 ms. We archived the trial. All 56 private loads kept the playing deck sample-exact. [R1514](r1514-waveform-strip-cache-read.md)

**24 December, Music load preparation.** The trial used the pending Music selection to show deck preparation. The first cue arrived sooner in both held comparisons. The slowest repeat cue took longer in both immediate rechecks. We archived the trial. All 56 private loads kept the playing deck sample-exact. [R1513](r1513-music-selection-preparation-readout.md)

**24 December, waveform cache scheduling.** The trial drew exact strips while the full index worker waited. The immediate-reply recheck delayed the first cue and full waveform by 5.23 and 9.75 ms. We archived the trial. All 56 private loads kept the playing deck sample-exact. [R1512](r1512-waveform-cache-scheduling.md)

**24 December, cold waveform strip preparation.** The trial drew exact strips from small bin windows. The held recheck delayed the first cue and full waveform by 14.54 and 12.41 ms. We archived the trial. All 48 private loads kept the playing deck sample-exact. [R1511](r1511-waveform-strip-preparation.md)

**24 December, waveform layer writes.** The scrolling waveform skips equal transform and bounds writes. The slowest repeat cue and worst repeat display gap improved in all six Mac comparisons. All 22 pixel captures matched and all 48 private loads kept the playing deck sample-exact. The early cue deadline and physical acceptance remain open. [R1510](r1510-waveform-layer-writes.md)

**24 December, catalogue scrolling and dismissal.** The native table shortened the worst scrolling display gap in all four pairs. Both list paths spent about 93% of running samples in SwiftUI graph updates between selection and first host layout. All 40 loads kept the playing deck sample-exact. [R1509](r1509-catalogue-dismissal-cost.md)

**24 December, parked detail waveform.** The trial stopped the playing deck from refreshing the parked deck’s waveform. The worst repeat display gap grew by 6.60 and 7.16 ms in the immediate-reply rechecks. We removed the trial. All 64 timed loads kept the playing deck sample-exact. [R1508](r1508-detail-waveform-observation.md)

**24 December, recommendation work during dismissal.** Revoking the browser opening stopped a held ranking worker in the private catalogue probe. The worst repeat cue took longer in all four held Music comparisons. The trial was removed. All 48 timed loads kept the playing deck exact. [R1507](r1507-dismissed-recommendation-work.md)

**24 December, deck layout reads.** Reading deck state once per layout brought the first full waveform forward in all four Mac comparisons. The first headphone cue took longer in three. The trial was removed. All 32 timed loads kept the playing deck exact. [R1506](r1506-deck-layout-reads.md)

**24 December, rhythm save recovery.** The private archive replay kept four verified rhythm replies after a failed save and rejected a crossed reply. All four reopened offline with full waveforms and usable arrangements. The two unresolved recordings still lack exact matches. [R1505](r1505-retain-shared-rhythm.md)

**24 December, playback history encoding.** A new Music registration can enter the library actor while the playback journal encodes. All 64 candidate reads of the archived workspace returned before commit. All 20 private mix loads kept the playing deck’s audio exact. [R1504](r1504-playback-history-encoding.md)

**24 December, scrolling waveform motion.** The trial preserved raster motion and matched all 22 captures. The first headphone cue and full waveform took longer in all four immediate-reply comparisons. The trial was removed. All 48 loads kept the playing deck’s audio exact. [R1503](r1503-waveform-motion-observation.md)

**24 December, closed deck drawers.** The FX and mixer drawers keep their last visible height while closed. The slowest repeat display gap and headphone cue each improved in six of seven Mac pairs. All 56 loads kept the playing deck’s audio exact. [R1502](r1502-closed-drawer-height.md)

**24 December, Flex Grid playback readout.** The trial stopped playhead updates from refreshing the readout. Held-reply rechecks still showed longer first display gaps or waveform waits. The trial was removed. All 48 Mac loads kept the playing deck’s audio exact. [R1501](r1501-flex-grid-readout.md)

**24 December, cancel cold waveform reads.** The worker now checks cancellation after reading the file and after validating it. An abandoned request can skip bin decoding. The slowest repeat cue arrived sooner in all four matched Mac comparisons with those checks. All 32 loads kept peer audio exact. [R1500](r1500-cancel-saved-waveform-decoding.md)

**24 December, saved waveform decoder.** Filling the final bin buffer cut median decoder CPU time from 3.10 to 2.35 ms in the production probe. The slowest repeat headphone cue and full waveform both arrived sooner in all four matched Mac comparisons. All 32 loads kept peer audio exact. [R1499](r1499-saved-waveform-decoding.md)

**24 December, cold saved waveform read.** The read finished before the pending view mounted. Early publication brought forward the first full waveform but delayed some first cues. Giving the early read straight to transport delayed the slowest repeat cue in all four pairs. The trials were removed. All 80 loads kept peer audio exact. [R1498](r1498-start-saved-waveform-read.md)

**24 December, clipped Load slider.** The slider stops observing the playhead when the tablet browser closes and resumes its beat pulse when it opens. The slowest repeat cue arrived sooner in six matched Mac comparisons. First-load timings varied. All 48 loads kept peer audio exact. [R1497](r1497-hidden-load-slider-pulse.md)

**24 December, deck expansion after dismissal.** Deferring expansion to the next display callback reduced the worst repeat display gap in all four Mac comparisons. The slowest repeat full waveform took longer in all four. All 32 timed loads kept peer audio exact. The trial was removed. [R1496](r1496-frame-aligned-deck-resize.md)

**24 December, internal deck placement.** Direct placement matched all 22 workspace and raster captures. The slowest repeat cue improved in two comparisons and took longer in two. All 32 loads kept peer audio exact. Keep the current deck stack. [R1495](r1495-deck-region-placement.md)

**24 December, isolate each deck resize.** Holding both deck heights during dismissal shortened the slowest repeat cue by 2.00 to 17.79 ms in four matched Mac comparisons. Holding either deck alone gave mixed results. All 64 loads kept peer audio exact. [R1494](r1494-isolate-deck-resize.md)

**24 December, fixed waveform layer bounds.** The ten raster captures matched the shorter-layer trial. Both shorter-bitmap versions delayed the slowest repeat cue in all four comparisons with build 429. All 48 loads kept peer audio exact. Keep the build 429 renderer. [R1493](r1493-fixed-waveform-layer-bounds.md)

**24 December, shorter waveform bitmaps.** Trimming transparent rows reduced the median private mix bitmap height from 518 to 380 pixels in the closed view. Both immediate pairs brought repeat cues forward. Both held pairs delayed repeat cues. Keep the build 429 renderer. All 32 loads kept peer audio exact. [R1492](r1492-trim-waveform-bitmaps.md)

**24 December, waveform section paint.** Skipping the empty neutral paint pass matched all 1,056 bitmap pairs. The slowest repeat cue took longer in three of four matched runs. Keep the build 429 paint path. All 32 loads kept peer audio exact. [R1491](r1491-single-section-raster.md)

**24 December, peer waveform bitmap size.** Smaller fixed bitmaps shortened the slowest repeat cue by 0.95 to 10.09 ms. Fixing the bitmap at its full closed height made that cue slower in both rechecks. Keep the build 429 renderer. All 64 loads kept peer audio exact. [R1490](r1490-peer-raster-resize.md)

**24 December, scrolling waveform surface.** The native surface stayed mounted through resize and all 12 captures matched. The slowest repeat cue took longer in all four Mac comparisons. Keep the build 429 surface. All 32 loads kept peer audio exact. [R1489](r1489-retained-waveform-surface.md)

**24 December, deck heading during resize.** The eight workspace captures matched. Splitting out the heading increased the worst repeat display gap by 0.07 to 11.45 ms across four matched Mac comparisons. Keep the current heading. All 32 timed loads kept peer audio exact. [R1488](r1488-stable-deck-heading.md)

**24 December, deck resize during dismissal.** Resizing at selection delayed the slowest repeat cue by 5.98 to 19.42 ms compared with deferring the whole close. The separate browser-state update after resize took 3.48 to 9.36 ms. All 48 timed loads kept peer audio exact. [R1487](r1487-isolate-deck-resize.md)

**24 December, isolated browser dismissal.** Keeping the partly open browser through track preparation shortened the slowest repeat cue by 13.30 to 28.40 ms in all four Mac pairs. The separate close took 14.83 to 28.24 ms. All 32 timed loads kept peer audio exact. The cue deadline remains open. [R1486](r1486-isolate-browser-dismissal.md)

**24 December, deck geometry grouping.** All eight playing workspace captures matched. Removing the group delayed the first cue in three of four pairs and the first full waveform in all four. Keep the current group. All 32 loads kept peer audio exact. [R1485](r1485-deck-geometry-group.md)

**23 December, utility strip layout.** The peer deck uses a direct row when its utility controls fit. The worst resize before selection fell by 4.52 to 14.59 ms in four matched Mac pairs. Cue and waveform timings varied after selection. All 32 timed loads kept peer audio exact. [R1484](r1484-utility-strip-fit.md)

**23 December, performance dock isolation.** With the rail absent, the worst resize before selection still took 38 to 42 ms. Scroll work occupied about a quarter of the resize samples in all three rail conditions. A surviving stack included the peer utility strip. All 36 loads kept peer audio exact. [R1483](r1483-performance-dock-resize-isolation.md)

**23 December, matched deck resize profile.** Both browser heights retain the same playlist selection. In held-Music runs, the partly open browser took 19 to 22 ms longer to reach the first host layout. Resizing before any load also took 22 to 51 ms. The trace includes SwiftUI scroll sizing during that resize. All 40 loads kept peer audio exact. [R1482](r1482-deck-resize-phases.md)

**23 December, partly open playlist dismissal.** The retained tablet browser keeps the drawn playlist selection when a live load closes it. On the combined build 427 source, the first cue signal changed 11 to 18 ms sooner in both immediate pairs. All 80 replay loads kept peer audio exact. The cue deadline, reported freeze and A10X response remain open. [R1481](r1481-partly-open-playlist-dismissal.md)

**23 December, matched playlist dismissal.** The partly open browser served the first cue 23 to 33 ms later from the same playlist. Clearing the clipped selection at the expanded height added 14 to 18 ms. All 48 offline loads kept peer audio exact. The reported freeze and physical A10X response remain open. [R1480](r1480-matched-browser-dismissal.md)

**23 December, dismissal and handoff profile.** The partly open Songs replay took longer to service the early cue than the expanded playlist. Time Profiler reproduced the result without the SwiftUI template. All 20 profiled loads kept peer audio exact. The cue deadline and physical A10X response remain open. [R1479](r1479-swiftui-handoff-profile.md)

**23 December, pending waveform timing.** The complete saved waveform reached the pending view before Music returned. The loaded deck drawing mounted later. The trial removed one deck-state update. The slowest repeat cue took longer in every held pair. Keep the current handoff and the opt-in Mac replay measurement. The reported freeze and A10X response remain open. [R1478](r1478-waveform-handoff-state.md)

**23 December, expanded browser dismissal.** During playback, the fully expanded tablet browser clears the load target and keeps the clipped selection until reopen. The private playlist's first and slowest repeat headphone cues arrived sooner in both orders with immediate and held Music replies. The early cue deadline, reported freeze and A10X response remain open. [R1477](r1477-clipped-browser-selection.md)

**23 December, waveform resize index trial.** The forced-eviction probe restored exact detail strips without rebuilding the index. All 32 paired loads kept peer audio exact. The slowest repeat headphone cue took longer in every pair, so keep the current renderer. The reported freeze and A10X response remain open. [R1476](r1476-waveform-resize-index.md)

**23 December, waveform transport handoff.** The private mix kept 128 saved detail bins through transport acceptance while the overview index waited. All 32 paired loads kept peer audio exact. All cues missed the deadline. The reported freeze and A10X response remain open. [R1475](r1475-saved-opening-transport-handoff.md)

**23 December, cold waveform opening.** The private mix showed the exact opening while the Music reply and overview index waited. All 32 paired loads kept peer audio exact. The reported freeze and A10X response remain open. [R1474](r1474-cold-saved-waveform-opening.md)

**23 December, artwork on dismissal.** Closing the browser stops queued reads for retained rows. The held queue kept the shared deck cover, and reopening restored the browser row. All 32 real mix loads kept peer audio exact. [R1473](r1473-browser-artwork-read-lifetime.md)

**23 December, artwork prefetch.** Active playback now skips new speculative cover requests. All 32 paired loads kept peer audio exact. First Songs cues arrived sooner, and repeat cues still need work. [R1472](r1472-browser-artwork-idle.md)

**23 December, playlist dismissal.** The real mix replay now loads from its saved Music playlist. All 32 paired loads kept peer audio exact. The layout trial shortened repeat display gaps and gave mixed cue results. Keep the current layout. [R1471](r1471-playlist-dismissal.md)

**23 December, held Music reply.** The private mix replay kept the playing deck sample-exact during a 13.25-second source wait. The early headphone cue still missed its deadline. The reported freeze and physical acceptance remain open. [R1470](r1470-long-music-source-wait.md)

**23 December, local Flex and browser candidate.** The reviewed Q transition now retains the source cursor and eases to the next bar. Saved analysis coverage and live progress remain separate; Resume asks before ending a performance. 78 interface tests and 13 focused native transport tests passed before merging the other Mac's saved-waveform reload work. [R1469 local](r1469-local-flex-browser-analysis.md).

**23 December, cover recommendation reconciliation (R1236-cover).** The tapped cover supplies the reference track. The browser targets the idle deck of the pair. If both decks play or have queued starts, the cover opens the regular browser. Four focused native Mac tests passed against the combined R1444 source, including both deck orders and both recall conditions. R1445 was documentation-only. Physical iPad acceptance remains open.

**Gig hold, 19 December.** Do not contact the iPad until Erik returns. The Mac delivery, campaign and recovery jobs are paused.

**23 December, tablet browser placement.** The direct placement trial matched all eight workspace captures. Cue timing varied with run order. All 32 loads kept the peer audio exact and missed the headphone deadline. Keep the current layout. [R1469](r1469-browser-viewport-placement.md)

**23 December, saved waveform after a track swap.** The private mix showed all 1,024 overview ranges with the Music source held. All 32 mounted loads kept the peer audio exact. Expanded handoff and early cue timing remain open. [R1468](r1468-saved-waveform-reload.md)

**23 December, dock scroll policy.** The trial matched the dock pixels at both heights. The first headphone buffer took longer in all six pairs. All 48 loads kept the peer audio exact. Keep the current policy. [R1467](r1467-dock-scroll-policy.md)

**23 December, overview on repeat loads.** The mounted overview kept every pixel when a repeat load found its shared index evicted. All 48 mounted loads kept the peer audio exact. The early cue deadline stays open. [R1466](r1466-mounted-overview-repeat.md)

**23 December, saved waveform at source opening.** The private mix keeps its exact detail when Music opens the same recording. The overview still waits for the full index. All 48 mounted loads kept the peer audio exact. Repeat display and cue timing still vary. [R1465](r1465-waveform-after-source-open.md)

**23 December, retained opening waveform.** After an index eviction, the detail drew the saved opening before the overview was ready. The detail pixels matched after the index rebuilt. All 48 timed loads kept the peer audio exact. The repeat cue results and remaining device checks are in [R1464](r1464-retained-opening-waveform.md).

**23 December, ready waveform index.** The mounted overview keeps its exact pixels after cache eviction. The lazy holder showed the first full waveform and changed headphone buffer sooner in all four pairs. All 32 loads kept the peer audio exact. The early cue deadline and physical A10X response remain open. [R1463](r1463-ready-waveform-index.md)

**23 December, clipped browser controls.** The mounted cue trace puts most of the wait before layout. The trial delayed the first headphone buffer in three of four pairs. Keep the current controls. All 32 paired loads kept the peer audio exact. [R1462](r1462-retained-detail-controls.md)

**23 December, mounted headphone cue.** The Mac replay now clicks the actual headphone button while the mix loads. All 24 mounted cues missed the deadline, including eight checks on build 422 source. Most of the delay came before the main-thread handler. All 40 loads kept the peer audio exact. [R1461](r1461-mounted-peer-cue.md)

**23 December, playing waveform after browser dismissal.** The mounted slider restored four original closed-height strips. The worst repeat display gap fell in three of four pairs. All 32 timed loads kept the peer audio exact. The early cue deadline and physical A10X response remain open. [R1460](r1460-exact-height-waveform-reuse.md)

**23 December, browser height at slider release.** The fully expanded start shortened the worst repeat display gap by 11 to 14 ms. It also showed the first full waveform sooner in both run orders. All 16 timed loads kept peer audio exact. [R1459](r1459-slider-layout-profile.md)

**23 December, mounted Load slider replay.** The private mix now loads through the browser slider in the Mac replay. The gesture reached model selection within 0.82 ms on build 421 source. All 18 loads kept peer audio exact. [R1458](r1458-browser-slider-replay.md)

**23 December, repeat Music overview.** A repeat load rebuilds a missing drawing index from the retained waveform. The private mix overview matched all 1,024 ranges with audio still held. All 40 timed loads kept the peer audio exact. [R1457](r1457-repeat-music-overview.md)

**23 December, verified rhythm recovery.** The copied library now reopens with full rhythm for 6,034 of 6,036 recordings. The 17 added results retain their saved grids and complete waveforms. [R1456](r1456-consolidated-rhythm.md)

**23 December, offline playback of recovered recordings.** Both decoders matched through the last frame of all 32 retained exports. All 64 saved-ID loads reached the headphone bus. The peer master matched 32 loop wraps and the workspace reopened with its saved preparation. [R1455](r1455-recovered-offline-playback.md)

**23 December, saved Music overview.** The first overview query uses all 388,443 saved bins for the private mix after index preparation, up from 128. The partly open handoff display gaps shortened in both run orders. All 48 loads kept peer audio exact. The early cue deadline remains open. [R1454](r1454-saved-overview-index.md)

**23 December, tablet deck placement.** Direct placement matched all eight workspace captures. The first handoff display gap grew in both browser positions and both run orders. All 32 mix loads kept peer audio exact. Keep the existing layout. [R1453](r1453-tablet-deck-placement.md)

**23 December, exact waveform recovery.** The offline Mac replay rebuilt 32 waveforms from verified iPad audio exports. The copied workspace reopened 167 complete waveforms and preserved the saved preparation. [R1452](r1452-retained-caf-waveforms.md)

**23 December, waveform loop prefetch.** The trial reused the same strip request for Loop In edits within a tile. The first partly open display gap still grew in both recheck pairs. All 48 mix loads kept the peer audio exact. Set aside the trial. [R1451](r1451-waveform-loop-prefetch.md)

**23 December, scrolling loop overlay.** A filled shape changed six loop renders and increased the first selection-to-commit display gap in three of four pairs. All 32 mix loads kept peer audio exact. Keep the Canvas. [R1450](r1450-scrolling-loop-overlay.md)

**23 December, display timing during Music loads.** The Mac replay measures display gaps during browser positioning, selection to transport commit, and commit to writes. Four scheduler traces found a synchronous RenderBox wait before the first source result reached the main thread. [R1449](r1449-display-phase-cadence.md)

**23 December, catalogue row layout.** During the longest display gap in the profile, 100 of 122 running main-thread samples included host layout. Giving each entry one row ID increased the largest scroll display gap from 48.05 to 59.15 ms. All 32 comparison loads kept peer audio exact. Keep the current row layout. [R1448](r1448-catalogue-row-layout.md)

**23 December, catalogue timing.** The shared clock separated a CPU-heavy layout step from an 88 ms queue gap that used 0.16 ms of main-thread CPU. The follow-up recorded a 126.89 ms display gap during scrolling. The peer audio stayed sample-exact across all 52 mix loads. [R1447](r1447-catalogue-clock-timeline.md)

**23 December, waveform touch during load.** The detail waveform and overview now wait for the incoming audio load before accepting a new contact. Both private replays kept the outgoing playhead in place. The focused tests verified the exact seek on a fresh touch after acceptance. [R1446](r1446-waveform-input-handoff.md)

**23 December, waveform strip publication.** Publishing groups of strips shortened both first headphone buffers after selection with the browser partly open. The longest peer display interval rose from 66.16 to 90.08 ms. Keep the current renderer. [R1445](r1445-waveform-strip-publication.md)

**23 December, Music deck recall.** The private 64-minute mix reopened with its full waveform and one source read. A cold grid cache requests audio when the editor opens. Eight browser handoffs kept the peer loop exact. All eight early headphone cues missed the limit. [R1444](r1444-native-recall-grid-preparation.md)

**23 December, Music catalogue cleanup.** A protected performance can browse and load from the refreshed catalogue while unavailable recordings wait for End Performance. Both private runs archived the same 63 records after playback and kept the peer audio exact. [R1443](r1443-catalogue-reconciliation-during-performance.md)

**23 December, waveform resize.** Reusing prepared strips kept the waveform visible through a height change. The first early headphone buffer took longer in all four pairs. Keep the current renderer. [R1442](r1442-raster-height-transition.md)

**23 December, scrolling waveform replay.** The Mac replay now exercises the tablet raster renderer and its frame clock. All 33 private loads kept peer audio exact. All 32 paired loads missed the early headphone cue limit. [R1441](r1441-scrolling-waveform-replay.md)

**23 December, sustained Music handoff.** All 512 Mac loads restored the full mix waveform. The peer loop matched 25.9 million stereo frames, and the median physical footprint fell from 470.77 to 444.08 MiB. All early headphone cues missed 16.67 ms. [R1440](r1440-sustained-clocked-replay.md)

**23 December, missing Music downloads.** A confirmed missing local file now shows the download-or-sync message. In the private replay, the failure cleared queued Play, and retry by saved ID restored the exact mix and its preparation while the peer loop stayed intact. [R1439](r1439-offline-music-recovery.md)

**23 December, offline Music playback.** The private mix and peer decoded bit for bit through their final frames with networking denied. The mix reached headphones with its saved preparation and eight usable cues. All 99 saved priority-crate registrations reopened preparation in a separate replay. [R1438](r1438-offline-music-playback.md)

**23 December, open utility controls.** Giving the open controls their own view reduced late handoff cues from ten to five. The first cue after selection took longer in both closed-browser pairs. Keep the current utility pane. [R1437](r1437-utility-control-view.md)

**23 December, deck utility strip.** Retaining the closed strip removed five new workspace layers from each handoff pass. Later cue misses fell from 12 to six. The first early cue took longer in three of four closed-browser pairs. Keep the current strip. [R1436](r1436-deck-utility-strip.md)

**23 December, per-deck layout timing.** The playing deck evaluates before first layout during a partly open resize. Its measured functions use at most 1.38 ms of CPU. The later deck-to-transport wait still reaches 28.84 ms with the browser closed. [R1435](r1435-deck-layout-profile.md)

**23 December, deck handle track reads.** The trial shortened the slowest partly open repeats. The first headphone buffer finished later in three of five pairs. Keep the current track reads. [R1434](r1434-deck-handle-track-read.md)

**23 December, first callback profile.** The partly open dock mask shortens the interval after layout by 1.95 ms in the first capture. The SwiftUI graph still runs for about 23 ms before layout. Finer sampling finds repeated deck content and track reads in that interval. [R1433](r1433-selection-phase-profile.md)

**23 December, dock bevel edges.** The trial removes eight sampled paint layers from the partly open dismissal pass. The first headphone cue due after selection took longer in two of three pairs. Keep the current renderer. [R1432](r1432-dock-edge-rendering.md)

**23 December, first hotcue row.** The trial removes nine pad backing layers from the first deck handoff. Headphone response to the early closed-browser cue takes longer in both pairs. Keep the current row. [R1431](r1431-retained-hotcue-surfaces.md)

**23 December, Music handoff layers.** The first hotcue row adds nine backing layers before transport. A partly open browser also marks 14 dock layers for display before the first callback. The dock count holds with pads disabled. [R1430](r1430-handoff-layer-activity.md)

**23 December, Music transport handoff.** The trial starts transport sooner and shifts the wait to the asset worker return. All eight closed-browser cues tied to the deck request missed the deadline. Keep the current task order. [R1429](r1429-music-transport-task.md)

**23 December, registration handoff trace.** Snapshot adoption took at most 0.22 ms. SwiftUI graph and layer work accounted for most samples from the deck request to the transport request. [R1428](r1428-registration-handoff-profile.md)

**23 December, first Music registration.** Appending the lookup saved worker time. All four held-worker comparisons had longer main-queue gaps after release. Keep the current registration path. [R1427](r1427-registration-lookup.md)

**23 December, priority crate replay.** The app reopened full waveforms, rhythm, arrangements and actionable cues for all 99 matching saved registrations. The same checks passed for 39 simulated registrations in the older fixture. [R1426](r1426-priority-crate-replay.md)

**23 December, private analysis archive.** All 93,624 plan payloads passed exact identity and full rhythm checks. The saved library replay reopened 100 full waveforms and resolved 1,856 arrangements. [R1425](r1425-original-pool-audit.md)

**23 December, waveform section paint.** Limiting colour regions cut the isolated opening render CPU and preserved every sampled pixel. Both early selection comparisons reached the first callback and full waveform later. Keep the current paint path. [R1424](r1424-waveform-section-coverage.md)

**23 December, hotcue row observation.** The trial cue reader ignored waveform hydration and all six pad captures matched. The first deck-to-transport wait stayed above 27 ms with the browser closed. Keep the current pad row. [R1423](r1423-hotcue-row-observation.md)

**23 December, deck-to-transport timing.** The traced wait after the header update reached 29.29 ms with the browser closed. The main thread used 28.92 ms of CPU in that wait. All 32 private loads kept peer audio exact. [R1422](r1422-deck-task-timing.md)

**23 December, closed browser during playback.** Making the closed tablet browser transparent shortened both early selection callbacks. It delayed both first callbacks with a cue tied to the deck request and added a late repeat cue. Keep the current browser presentation. [R1421](r1421-closed-browser-opacity.md)

**23 December, drawer layout during browser resize.** The trial kept closed FX and EQ drawer heights steady. Browser captures matched, but the FX-to-EQ transition differed in both comparison orders. Keep the current drawer layout. [R1420](r1420-closed-drawer-height.md)

**23 December, waveform index and cue timing.** All eight traced first loads with immediate Music replies accepted the cue before the full index request. With the normal worker, the exact overview drew 3.82 to 5.13 ms after the loaded view mounted with all bins. All 56 private loads kept peer audio exact. [R1419](r1419-waveform-index-draw-timing.md)

**23 December, waveform index storage.** The 64-minute mix index shares the track’s bins and saves 4.66 MB of separate storage. All 5,621 reference columns matched. The peer loop matched across all 64 private loads. [R1418](r1418-shared-waveform-index-bins.md)

**23 December, tablet workspace placement.** Both layouts matched all 12 captures and kept peer audio exact across 48 private mix loads. Direct placement delayed both early selection callbacks and added two late repeat cues. Keep the current tablet stack. [R1417](r1417-tablet-workspace-placement.md)

**23 December, pending detail redraws.** All 12 private mix loads evaluated the pending detail once. The header change caused no extra evaluation in either mode. The current Mac replay still waited up to 20.51 ms between the pending mount and the first callback. [R1416](r1416-pending-detail-reuse.md)

**23 December, Music deck clock.** The pending time row follows the requested start until transport accepts the load. The private R1235 replay showed 0:00 at handoff in both fixed runs. [R1415](r1415-pending-deck-clocks.md)

**23 December, Music overview timing.** The overview uses the incoming track's grid while the waveform remains pending. In both private R1235 runs the fix held all 8,208 sampled pixels after a deck grid change. All 48 ordinary loads kept peer audio exact. [R1414](r1414-pending-overview-timing.md)

**23 December, browser header close.** The header releases straight to the closed stop in one geometry update. The private comparison verified the release during eight held Music loads. All 48 ordinary mix loads kept peer audio exact. [R1413](r1413-browser-header-close.md)

**23 December, headphone cue delivery.** All 24 partly open Mac loads missed the cue deadline before the native queue, across all three delivery routes. All 48 private mix loads kept peer audio exact. [R1412](r1412-cue-run-loop-replay.md)

**23 December, Music waveform colours.** The first waveform uses the selected palette while the track loads. Both pending header states passed the Mac render check. All 32 private mix loads kept peer audio exact. [R1411](r1411-pending-waveform-colours.md)

**23 December, browser drag at its limits.** Repeated moves at the closed limit went from 12 host layout calls to zero in each private mix check. All 48 regular loads kept peer audio exact. [R1410](r1410-clamped-browser-drag.md)

**23 December, browser drag ownership.** The control that starts a browser drag keeps it through the load. The header kept its movement while both private mix loads reached headphones. All 32 regular loads kept peer audio exact. [R1409](r1409-browser-drag-ownership.md)

**23 December, adaptive grid during Music loading.** The pending beat lines and section colours use the same accepted timing. Both header states passed the pixel check. All 64 private mix loads kept the peer loop exact. [R1408](r1408-pending-waveform-timing.md)

**23 December, closed browser during Play and Stop.** The two-deck tablet browser keeps its clipped layout across six offline playback transitions. All 12 settled workspace captures matched. All 32 private mix loads kept the peer loop exact. [R1407](r1407-closed-browser-playback-layout.md)

**23 December, verified Music opening.** The first 50 waveform bins of the private mix now carry its accepted grid and 168 sections while the saved waveform file waits. All 32 paired Mac loads kept the peer loop exact. [R1406](r1406-verified-opening-timing.md)

**23 December, detail waveform during an index read.** A detail view draws the visible passage from bins already in memory. All 18 private mix raster checks matched the full index, and all 48 playback loads kept the peer loop exact. [R1405](r1405-visible-waveform-before-index.md)

**23 December, browser resize during a mix load.** The browser now keeps an active drag through the deck handoff. All eight private mix loads preserved the drag. The slowest first callback during a drag fell from 36.54 to 20.61 ms. [R1404](r1404-browser-resize-ownership.md)

**23 December, interrupted library preparation.** The idle queue keeps a cancelled job eligible for retry. All 18 private R1235 recordings recovered from saved replies without a second audio request. [R1403](r1403-retry-interrupted-library-preparation.md)

**23 December, saved arrangement upgrade.** Idle preparation uses a verified version 8 reply from disk before it opens audio for a migrated cache. All 18 paired R1235 recordings upgraded without an audio request. [R1402](r1402-saved-arrangement-upgrade.md)

**23 December, interrupted arrangement save.** The catalogue retains an exact section reply before saving it, including when rhythm is current. A private R1235 restart recovered five sections and five cues without a service response. Both private replays reopened 152 arrangements. [R1401](r1401-interrupted-arrangement-save.md)

**23 December, dock control layout.** The trial matched all 13 captures and kept peer audio exact across 64 loads. Half-open first callbacks took longer in both selection pairs. The deck-request cue had one more late buffer overall. Set aside the trial. [R1400](r1400-dock-control-layout.md)

**23 December, separate browser dismissal.** Delaying the resize shortened the first queue gap. All eight cues due near the later dismissal missed the limit. The equivalent cues met it with ordinary dismissal. Keep the current timing. [R1399](r1399-split-dismissal-replay.md)

**23 December, Music preview dismissal.** A ready preview skips its browser dismissal task when the selection no longer owns the browser. All 48 R1235 loads kept peer audio exact. Waveform timing varied and all early headphone cues missed the limit. [R1398](r1398-preview-dismissal-ownership.md)

**23 December, headphone cue boundary.** The Mac renderer took all 32 cue commands in the first callback after native acceptance. Of 23 late headphone buffers, 16 were late at acceptance and seven waited for a callback. [R1397](r1397-cue-render-boundary.md)

**23 December, section header.** Horizontal inputs preserved the section colours during height changes. The trial added late headphone cues in all four deck-request pairs. Keep the existing header. [R1396](r1396-section-header-geometry.md)

**23 December, host layout.** Forcing layout moved about 24 ms of first-load CPU into the measured call with the browser partly open. All 32 cues still missed the Mac limit. Earlier traces put graph work before that call and layer commits after it. [R1395](r1395-host-layout-boundaries.md)

**23 December, pending adaptive grid.** Both trials drew the accepted bar in the opening. Each delayed the first full waveform in both partly open pairs under one cue schedule. Keep the existing drawing. [R1394](r1394-pending-adaptive-grid.md)

**23 December, waveform observation.** The trial removed all 16 cross-deck zoom notifications. With the browser closed, late headphone cues rose from five to eight during zoom. Keep the existing observation. [R1393](r1393-waveform-position-observation.md)

**23 December, idle section editor.** A deck skips editor geometry writes until it has a section-editor session. In both partly open Mac comparisons, the slowest repeat callback after pending mount arrived sooner. [R1392](r1392-idle-section-editor.md)

**23 December, ready deck waveform.** A load with waveform bins already in memory reuses them without a preparation update. The private check kept all 388,443 bins and all 64 handoffs kept peer audio exact. [R1391](r1391-ready-deck-waveform.md)

**23 December, two-deck tablet clipping.** Keep the shared clip. Removing it preserved the workspace pixels. The worst repeat wait after pending mount increased in both partly open comparisons. [R1390](r1390-tablet-deck-clipping.md)

**23 December, browser and deck handoff profile.** The partly open first load spent 8.68 ms more between pending mount and the first callback in the Time Profiler pair. Graph and layer work still occupied the later deck handoff in both browser positions. [R1389](r1389-handoff-profile.md)

**23 December, live section readouts.** The Mac index cut median readout CPU time from 12.98 to 1.80 µs per update on the 64-minute mix. Cue timelines and header geometry matched. The deck handoff still missed cue deadlines. [R1388](r1388-live-section-index.md)

**23 December, transport task order.** The earlier queue position gave mixed cue results. The partly open first load still waited about 22 ms between the deck and transport requests. Set aside the trial. [R1387](r1387-transport-task-order.md)

**22 December, Music cover handoff.** The loaded deck keeps the local file from the accepted Music opening. The embedded cover matched before and after load. [R1386](r1386-local-music-cover-handoff.md)

**22 December, colour waveform raster.** The raster can use prepared colour bands while the peak worker waits. All 16 private-recording pixel comparisons matched. [R1385](r1385-colour-raster-without-peak-index.md)

**22 December, Music preview publication.** Music now publishes waveform bins in memory once while the audio source opens. The complete preview still dismisses the browser as scheduled. [R1384](r1384-inline-waveform-publication.md)

**22 December, waveform contour buffer.** Keep the existing contour builder. The trial built all 507 paths with less CPU. Both post-commit first cues from a partly open browser took longer. [R1383](r1383-waveform-contour-buffer.md)

**22 December, dock column observation.** Keep the existing dock. The trial isolated track updates by deck and reduced late repeat cues after the deck request. Early repeat cue response took longer in both partly open pairs. [R1382](r1382-dock-deck-observation.md)

**22 December, cue after the deck request.** The Mac replay can now place a cue in the same load phase across browser positions. The cue missed six of eight times with the browser closed and two of eight when partly open. [R1381](r1381-deck-request-cue.md)

**22 December, section-editor resize trial.** Keep the current editor state. The trial added a late first cue. The Mac replay located that delay between the deck and transport requests. [R1380](r1380-section-editor-observation.md)

**22 December, partly open browser.** Dismissal from the partly open browser added 7.16 to 16.01 ms before the first main-queue callback in the Mac replay. All 36 loads kept the peer loop exact. [R1379](r1379-browser-start-geometry.md)

**22 December, waveform cache ownership.** The playing deck keeps its waveform when Music replaces the audio under the same ID. Two recordings with the same Music revision can now keep separate waveform files. All 40 private replay loads kept the peer loop exact. [R1378](r1378-native-waveform-cache-ownership.md)

**22 December, waveform index identity.** A replacement Music opening now draws its own bins even if its source revision stays the same. The revised key kept the peer loop exact across 32 private loads. Headphone cue timing remains open. [R1377](r1377-native-waveform-index.md)

**22 December, live section ownership.** The playing deck keeps its own section colours and edits when Music replaces the recording under the same ID. The private replay kept the peer audio exact across 64 loads. Dismissal cues still missed the response deadline. [R1376](r1376-live-arrangement-source.md)

**22 December, saved arrangement recovery.** [R1375](r1375-arrangement-source-recovery.md) saves verified replacement sections when the older section file belongs to different audio. The private replay reopened 152 arrangements and kept the other recording's file in recovery.

**22 December, browser dismissal ownership.** [R1374](r1374-browser-selection-dismissal.md) keeps a newer browser highlight when an earlier Music load finishes. Both held-source cases kept the browser open and played the queued start.

**22 December, pending Music waveform.** [R1373](r1373-pending-music-waveform.md) switches the pending waveform when Music opens a different recording under the same library ID. The Mac regression holds registration and verifies the new opening, saved grid and corrected key.

**22 December, deck metadata observation.** [R1372](r1372-deck-metadata-observation.md) separated waveform publication from the deck metadata read in the Mac trial. Both closed-browser runs delayed the first 4 ms cue and full waveform. Set aside the trial.

**22 December, native asset preparation.** [R1371](r1371-native-asset-worker.md) moved allocation ahead of the transport request in the Mac trial. Queued Play reached the headphones sooner. Both closed-browser trials delayed the first 36 ms cue and full waveform. Set aside the trial.

**22 December, pending deck handoff.** [R1370](r1370-pending-deck-handoff.md) shortened the first deck-to-transport interval by combining two pending updates. Both run orders at 36 ms added late repeat cues. Set aside the trial.

**22 December, colour waveform.** [R1369](r1369-colour-waveform-source.md) ties PCM, pending band reads and the deck's colour waveform to the source. The Mac baseline reused the old bands for a same-length Music replacement.

**22 December, Music waveform handoff.** [R1368](r1368-native-waveform-ownership.md) ties a completed waveform to the registered source and preview that started the job. The Mac baseline reopened the old recording's bins after a same-length replacement. The library now rejects that result.

**22 December, waveform index retention.** [R1367](r1367-ready-waveform-index.md) retained an already visible index without notifying its reader. The first native cue after commit took longer in both immediate dismissal pairs. Set aside the trial.

**22 December, dock Loop observation.** [R1366](r1366-dock-loop-observation.md) kept the dock layout observer quiet through a waveform refresh. The trial added two late cues in the held closed-browser pair. Set aside the trial.

**22 December, retained deck drawers.** [R1365](r1365-deck-drawer-content.md) shortened the 28 ms deck handoff with immediate replies. The trial added a late first cue in both 4 ms dismissal pairs. Set aside the trial.

**22 December, cue deadlines during loading.** [R1364](r1364-selection-cue-deadlines.md) found two waits. Of 15 late cues, 11 reached the native queue before the deck load request and four reached it at the transport request. The later waits occurred with immediate Music replies in both browser states. All 64 timed loads preserved the peer loop and exact waveform data.

**22 December, pending section layer.** [R1363](r1363-pending-section-canvas.md) shortened the first native cue wait in four dismissal pairs. Both first headphone cues missed the Mac deadline with the browser already closed. Set aside the trial.

**22 December, browser headphone badges.** [R1362](r1362-track-cue-badges.md) removed 256 unrelated badge notifications in the focused check. The first transport handoff took less time in five of six real-mix pairs. Five repeat cues still exceeded the Mac deadline. A10X acceptance remains open.

**22 December, live tablet pane placement.** [R1361](r1361-tablet-pane-placement.md) matched the workspace pixels at each stop. The first headphone buffer changed sooner in all six Mac pairs. Main-thread timing varied and both layouts had four late repeats. Keep the stack.

**22 December, browser detail layout.** [R1360](r1360-recommendation-task-scope.md) moved recommendation reads out of the detail layout in the Mac trial. Detail evaluations stayed the same. The first native cue took longer in all four pairs. Set aside the trial.

**22 December, repeat headphone cues.** [R1359](r1359-repeat-cue-buffer-phase.md) measured six late signal changes in 16 loads at 512 frames and two at 256 frames. Both shorter-buffer misses followed three completed buffers before native submission. The comparison runs in the Mac replay.

**22 December, tablet browser motion.** [R1358](r1358-tablet-browser-stop.md) removed 144 catalogue request evaluations from the repeated panel pulls. The final browser observes the closed stop separately. Four repeat headphone buffers still missed the deadline in the final Mac runs.

**22 December, rapid dismissal profile.** [R1357](r1357-profile-rapid-dismissal.md) found about 12 ms of main-thread work before selection on the current path. The ranking trial used less total CPU across the selection window. Its first callback took about 7.4 ms longer in both direct replay pairs.

**22 December, rapid browser selection.** [R1356](r1356-recommendation-highlight.md) removed 24 duplicate ranking starts in the trial. All 16 rapid trial loads missed the headphone cue deadline. The app keeps the current ranking request, and the Mac replay keeps the short highlight wait.

**22 December, saved waveform read.** [R1355](r1355-waveform-read-scheduling.md) started all six first reads within 0.5 ms in the trial. The full waveform arrived sooner with immediate replies. Both held dismissal pairs delayed the first headphone buffer, so the app keeps the current scheduling.

**22 December, tablet deck geometry.** [R1354](r1354-workspace-deck-size.md) matched the rendered layout with a direct size. Both immediate dismissal runs delayed the full waveform by 8 to 12 ms. The app keeps the geometry reader.

**22 December, detail waveform position.** [R1353](r1353-detail-waveform-viewport.md) removed 48 parked-deck position reads in the Mac trial. All four first callbacks took longer. Late headphone buffers rose from 11 to 13 per 16 loads, so the rendering path stays in place.

**22 December, first control interval.** [R1352](r1352-first-control-interval-profile.md) found a graph flush in all 50 first-load samples before mount. All 21 samples after mount contained a Core Animation commit. The earlier 11.03 ms increase did not recur under Instruments.

**22 December, waveform publication after mount.** [R1351](r1351-waveform-publication-after-mount.md) moved the full overview draw past the first callback. Three of four first callbacks still took longer. Set aside the trial.

**22 December, highlighted mix waveform.** [R1350](r1350-highlighted-mix-waveform.md) drew the full overview earlier in all four first-load pairs. The first callback took longer in all four. Set aside immediate publication of the prepared waveform.

**22 December, empty pending overview.** [R1349](r1349-empty-pending-overview.md) skipped the empty Canvas in all six first trial loads. Expanded-browser callbacks arrived sooner. The closed-browser trial with a held reply delayed the first headphone buffer. Set aside the trial.

**22 December, waveform draws.** [R1348](r1348-waveform-canvas-handoff.md) tracked the first non-empty Canvas draw. In the three immediate first loads, the opening waited about 21 to 25 ms for the main actor.

**22 December, live dismissal transaction.** [R1347](r1347-live-dismissal-transaction.md) set aside the animation transaction trial. The expanded-browser first callback took longer in three of four pairs. All 48 loads kept the exact waveform and peer audio.

**22 December, replay thread states.** [R1346](r1346-replay-thread-states.md) tied 13.91 ms of a 55.26 ms trial gap to preemption. The current build spent 16.53 ms on CPU in its 18.29 ms first cue wait. The earlier 100.73 ms gap remains open.

**22 December, layer work after commit.** [R1345](r1345-post-commit-layer-work.md) found graph, layout or layer work in every sampled stack during three first cue waits. Set aside the combined overview Canvas after the paired timing comparison.

**22 December, tablet layout at transport commit.** [R1344](r1344-tablet-playback-policy.md) removed one extra workspace geometry evaluation after the first commit in all eight paired Mac checks. Late headphone buffers occurred once per 32 loads in each path. Other layout and cue waits remain open.

**22 December, browser and waveform handoff.** [R1343](r1343-waveform-handoff.md) measures when the Mac mounts the loaded waveform view and receives the full bins. The header layout trial delayed native cue submission in all six pairs. Keep the waveform trace for the dismissal and layout checks.

**22 December, selection layout.** [R1342](r1342-selection-layout-isolation.md) found zero playing-deck content evaluations before the first callback in 32 loads. The closed-browser profile still had a 21.54 ms queue interval. Set aside the deck reuse trial and keep the paired replay.

**22 December, artwork source checks.** [R1341](r1341-artwork-file-admission.md) removed 4,746 missing-cover opens and 7,216 unsupported-URL errors from the paired Mac profiles. The cue delay still includes SwiftUI and layer work.

**22 December, transport snapshots.** [R1340](r1340-transport-snapshot-publication.md) keeps the previous complete snapshot available while the render callback publishes the next one. The held writer probe returned all 3,000 reads. Both versions missed the cue limit in seven of eight private loads.

**22 December, artwork paths.** [R1339](r1339-deferred-artwork-paths.md) cut worst descriptor time from 17.62 to 5.08 ms for 7,208 catalogue entries in a trial. Late selection cues rose from 21 to 26 per 32 loads. Set aside the trial.

**22 December, transport read-ahead.** [R1338](r1338-stream-readiness-signal.md) signals a load when its read-ahead ticket is ready. A 17-block reserve on the private mix reached readiness within 1.78 ms across all signal trials. Polling took up to 6.43 ms. The early selection cue delays remain open.

**22 December, retained recommendation rows.** [R1337](r1337-closed-recommendation-rows.md) kept the rows in the clipped browser during a trial. Late cues fell from 28 to 23 per 32 loads. The worst first cue rose to 32.13 ms, and the trial was set aside.

**22 December, saved arrangements on battery.** [R1336](r1336-saved-arrangements-on-battery.md) restores a saved arrangement during idle library preparation when fresh analysis waits for power. The private R1235 case recovered its arrangement on simulated battery power without opening audio.

**22 December, local section recovery.** [R1335](r1335-library-arrangement-recovery.md) lets the library structure pass use a saved arrangement reply before it opens audio. The private Mac replay recovered the repaired recording during catalogue backoff and reopened all 152 arrangements.

**22 December, original arrangement replies.** [R1334](r1334-arrangement-replies-through-rhythm-upgrade.md) retains an original until the rhythm upgrade and arrangement save finish. Both sections-first Mac replays kept all 139 required originals, including 13 that the baseline discarded.

**22 December, shared rhythm upgrades.** [R1333](r1333-pool-rhythm-upgrades.md) applies the existing profile upgrade policy when the catalogue selects and saves a reply. Two private replays upgraded all 13 seeded older results and preserved the current results. One run covered 17 simulated record failures.

**22 December, retained FX selectors.** [R1332](r1332-retained-effect-selectors.md) shortened both immediate-source first headphone cues during ordinary dismissal. In the held-source profile, all four cue handlers took longer to start. The trial was set aside.

**22 December, headphone signal timing.** [R1331](r1331-cue-signal-timing.md) separates the first changed sample from the replay threshold. All 32 cues changed in the first buffer with the new target. One threshold crossed 31.38 ms after that buffer. All eight first changed buffers exceeded 16.67 ms.

**22 December, browser song rows.** [R1330](r1330-song-row-options.md) captured shared row settings once per pane. The first headphone buffer improved in all four catalogue refresh pairs. The trial was set aside after late immediate-source repeat buffers during ordinary dismissal increased from 3/6 to 5/6.

**22 December, selection-time cue.** [R1329](r1329-selection-clocked-cue.md) measures the peer headphone buffer during selection. An injected catalogue refresh delayed all four first commands. The held-source profile found layout and layer work while the source reply was still pending.

**22 December, saved arrangement recovery.** [R1328](r1328-damaged-waveform-recovery.md) lets the catalogue continue past a damaged waveform. Idle Music matching can repair the cache from exact audio. Both private reply orders reopened 152 arrangements and cue sets.

**22 December, waveform markers.** [R1327](r1327-waveform-marker-observation.md) stopped peer motion from invalidating the parked detail markers. Both immediate-source first headphone buffers arrived later. The app keeps the current waveform path.

**22 December, headphone cue report.** [R1326](r1326-clocked-headphone-cue.md) reads the native cue state on the control tick. The worst first SwiftUI cue report fell from 49.34 to 25.10 ms. The first cue deadline and physical acceptance remain open.

**22 December, waveform handoff.** [R1325](r1325-waveform-index-handoff.md) lets the first draw use a full waveform index that is ready. The private comparison removed 14 opening redraws. First-cue and queue timings still varied.

**22 December, waveform worker.** [R1324](r1324-abandoned-waveform-indexes.md) skipped abandoned index builds in the real 388,443-bin waveform check. The trial added a late first cue in the held-source replay. The comparison rules out this version.

**22 December, audio callback timing.** [R1323](r1323-late-callback-timing.md) keeps the largest later sample-clock gap and deadline overrun after the first 64 fault slots fill. Both events retain their exact callback times.

**22 December, long-set resource history.** [R1322](r1322-hourly-resource-history.md) retains up to 24 sampled hours of memory and thermal summaries. The simulated eight-hour test kept the early resource readings after the detailed history wrapped. The Mac also checked 42 saved A10X samples.

**22 December, stream allocation.** [R1321](r1321-stream-pool-first-write.md) lets the read-ahead worker fill PCM blocks before publication. The Mac probe cut median stream open from 4.35 to 2.09 ms and added footprint from 33.36 to 1.31 MiB. The first cue delays remain open.

**22 December, main actor pause.** [R1320](r1320-main-pause-replay.md) paused the Mac main actor for 13.23 seconds during eight real mix loads. The separate worker matched all 5,083,136 peer frames during the pauses. Each first supplied display callback read the current peer playhead.

**22 December, arrangement source identity.** [R1319](r1319-arrangement-source-identity.md) rejected six crossed Music decodes with equal frame counts and kept the exact PCM for all six valid sources. The checks run on the arrangement worker.

**22 December, diagnostic display gaps.** [R1318](r1318-longest-display-gaps.md) keeps the 32 longest Audio Check gaps with their clocks and audio frames. The archived 16.40-second load had a 174.44 ms display gap before registration. The original 13.23-second stall still lacks an individual event.

**22 December, cue refresh.** [R1317](r1317-cue-arrangement-refresh.md) moved the header to the next regular refresh. That refresh still published it before cue observation in all four first loads. Both held first cues took longer. The app keeps the complete refresh.

**22 December, arrangement readouts.** [R1316](r1316-arrangement-readout-restore.md) published the header within 0.46 ms of the saved sections. The main cue handler waited longer in all four first-load pairs. The app keeps the existing readout timing.

**22 December, overview section paint.** [R1315](r1315-overview-section-paint.md) used six masks for 168 sections. The grouped paint changed quiet waveform detail, used more CPU in the isolated render and left all first cues late. The app keeps the existing paint path.

**22 December, cue timing.** [R1314](r1314-cue-deadline-witness.md) measured the first cue on a worker, the main queue and the native command queue. All eight first cues reached the native queue before 16.67 ms. All eight SwiftUI observations exceeded that limit.

**22 December, fixed hotcue slots.** [R1313](r1313-fixed-hotcue-slots.md) replaced the dynamic list for a Mac trial. Both immediate first cues took longer. Host layout and layer display still occupied the first cue wait. The app keeps the existing list.

**22 December, archived preparation.** [R1312](r1312-cross-decoder-preparation-audit.md) reopened 24 exact-identity rhythm records and rebuilt 23 waveforms from verified audio. Two deep analyses disagreed by up to 13.93 ms on adaptive downbeats over identical PCM. The original iPad AAC waveform source remains missing.

**22 December, hotcue pad backgrounds.** [R1311](r1311-hotcue-pad-background.md) drew the same shape behind each label. All 16 Mac renders matched. Both immediate first cues took longer. The app keeps the existing pad layout.

**22 December, held-pad touch surfaces.** [R1310](r1310-held-pad-surface-cost.md) kept the visible row and compared eight, one and zero surfaces. All four first cues stayed late with zero surfaces. Both held-source profiles still found layer commits and host layout during the handler wait.

**22 December, stable hotcue slots.** [R1309](r1309-stable-hotcue-pad-layout.md) kept the label layout when saved cues arrived. The eight Mac pad renders matched. Both worst pre-commit gaps grew. The app keeps the original pad controls.

**22 December, pending hotcue mount.** [R1308](r1308-pending-hotcue-mount.md) mounted the hidden row earlier. All eight held controls still appeared near the cue deadline. The first pre-commit gap grew in every pair. The app keeps the existing mounting path.

**22 December, first hotcue row layout.** [R1307](r1307-hotcue-row-cost.md) kept the row height and waveform markers while isolating pad work. All four first cues were late with the full row. All four met the deadline with a spacer of the same height. The app keeps its pad controls.

**22 December, overview waveform worker.** [R1306](r1306-overview-worker-window.md) used the worker’s exact paths in all four matched first draws. Canvas command time fell to 0.47 to 0.50 ms. The worst immediate first cue rose to 34.17 ms. The app keeps the current renderer.

**22 December, overview contours.** [R1305](r1305-overview-contour-reuse.md) matched the waveform pixels and found one dense overview draw per first diagnostic load. Both draws missed the cache during the cue wait. The app keeps the current renderer.

**22 December, commit-relative cue replay.** [R1304](r1304-commit-relative-cue-replay.md) aligned each cue deadline to the recorded transport commit. At 18 ms after commit, first cue responses exceeded 16.67 ms with immediate and held sources in the optimised Mac replay. The matched traces found main-thread graph, layer and layout work in both waits.

**22 December, overview cue order.** [R1303](r1303-overview-cue-order.md) matched the original cue flag pixels. The longest held repeat queue gap ending after commit rose from 10.99 to 18.48 ms in the Release trial. The app keeps the current renderer.

**22 December, optimised catalogue replay.** [R1302](r1302-optimised-catalogue-replay.md) runs the full R1235 catalogue workload in Release. One profiled first cue took 19.56 ms. Its handler wait included Core Animation commits, host layout and overview cue drawing.

**22 December, waveform contours.** [R1301](r1301-waveform-contours.md) matched all 24 deck renders. The trial shortened first cues in the debug replay, but the longest held repeat queue gap reached 21.06 ms. The app keeps the current renderer.

**22 December, post-commit cue profile.** [R1300](r1300-post-commit-profile.md) reproduced late first cues with immediate and held source replies. All 26 handler-wait samples in the two traces contained graph or layer work. Both traces included fallback waveform drawing.

**22 December, retained song rows.** [R1299](r1299-retained-song-rows.md) removed 148 row builds during a closed-browser refresh. At the original scroll cadence the worst held first queue gap fell from 37.30 to 29.57 ms. The first cue delay and A10X freeze remain open.

**22 December, first selection profile.** [R1298](r1298-first-selection-profile.md) reproduced a 36.42 ms first queue gap after browsing and an injected catalogue refresh. The trace found clipped song rows building before pending mount and host layout after it.

**22 December, closed browser.** [R1297](r1297-closed-catalogue-requests.md) defers song projection while the retained tablet browser is closed. The private Mac replay applies the new catalogue on reopen. The first selection interval and the A10X freeze remain open.

**22 December, artwork reads.** [R1296](r1296-abandoned-artwork.md) skips queued thumbnail work after its last caller cancels. The private MP3 cover check and 48 paired mix loads passed. Native artwork timing on iPad remains open.

**22 December, song highlight updates.** [R1295](r1295-per-recording-row-selection.md) removed all 148 background evaluations on highlight and 140 during load after a long catalogue walk. It kept the peer audio in 48 paired loads. Immediate first-cue timing remains open.

**22 December, catalogue browsing.** [R1294](r1294-catalogue-scroll-replay.md) visited 3,594 rows in the private catalogue. After returning to the top, highlight reevaluated 148 backgrounds and load reevaluated 140. The stationary run reevaluated ten. The four first queue gaps grew after browsing.

**22 December, overview drawing.** [R1293](r1293-overview-canvas.md) matched all 24 deck renders. All four first cues with a held source exceeded 16.67 ms with asynchronous drawing in the main comparison. The app keeps synchronous overview drawing.

**22 December, shared section alignment.** [R1292](r1292-shared-section-alignment.md) tested one alignment for cue restore and waveform drawing. The longest first queue gap rose from 17.04 to 25.52 ms in the closed-browser repeat. The app keeps the current path.

**22 December, Traktor cue load.** [R1291](r1291-traktor-cue-load-reuse.md) reused the validated cue bank on 48 of 56 revised reloads in the main private replay. A changed invalid reference still failed validation. The timing of first cues remains mixed.

**22 December, grid cue publication.** [R1290](r1290-grid-cue-publication.md) published zero preparation updates for unchanged markers in the private catalogue check. The native-grid mix replay kept the exact marker and reduced the worst held first queue gap from 25.12 to 18.88 ms. Immediate first cue delays remain open.

**22 December, section cue publication.** [R1289](r1289-section-cue-publication.md) publishes the saved cues and prepared flag together. The Mac streamed playback check recorded one incoming read-ahead request and zero on the playing peer. First-load cue timing remains mixed.

**22 December, saved arrangement restore.** [R1288](r1288-saved-arrangement-at-load.md) published saved sections and cues at commit in all eight first loads with an earlier background read. Every paired first queue gap grew. The app keeps the existing restore path.

**22 December, deck header controls.** [R1287](r1287-deck-header-controls.md) checked moving live button state out of the deck header. The closed-browser repeat reported a 25.29 ms first cue after transport commit. The app keeps the current header.

**22 December, playback buffer timing.** [R1286](r1286-native-asset-overlap.md) finished allocating the buffer before transport requested it in all 64 private Mac trial loads. The worst held first queue gap grew from 22.01 to 26.16 ms. The app keeps the existing load path.

**22 December, local decoder.** [R1285](r1285-local-decoder-reader.md) removed a duplicate file open and matched all 768 opening checks. The worst held first queue gap rose from 21.86 to 25.35 ms after the source reply. The transport handoff remains open.

**22 December, Music lookup cancellation.** [R1284](r1284-queued-music-lookups.md) stopped 32 superseded reads in the private Mac replay. With four deliberately slow obsolete reads ahead of each selection, the latest source reply took at most 7.07 ms, down from 225.25 ms. The iPad Music service remains unverified.

**22 December, section alignment.** [R1283](r1283-section-boundaries.md) reuses a shared section boundary. The private mix kept identical sections, landmarks and cue slots. Median adaptive alignment CPU fell from 46.52 to 34.05 µs. Held-source load gaps remain open.

**22 December, long registration wait.** [R1282](r1282-long-registration-replay.md) held the first registration for about 13.24 seconds. The worst held main queue gap was 17.71 ms. The private Mac replay matched 2,914,304 stereo master frames against the peer loop control.

**22 December, pending waveform drawing.** [R1281](r1281-pending-waveform-drawing.md) found one pending detail view evaluation per load in both modes. The trial increased first queue gaps in all six main replay pairs. The app uses the R1280 drawing path.

**22 December, tablet browser dismissal.** [R1280](r1280-browser-dismissal-observation.md) kept the clipped song information and removed one browser update per load. Held-source cues over 16.67 ms fell from 46 of 64 to 15 of 64 in the Mac replay. The slowest first transport commit took 3.59 ms longer.

**22 December, cue read-ahead.** [R1279](r1279-reuse-cue-warming.md) removed repeated peer cue requests in a trial. In the same-binary replay, the first cue took longer in all four pairs. The app uses the original ticket behaviour.

**21 December, waveform colour drawing.** [R1278](r1278-waveform-section-bounds.md) compared clipping only sections near the sampled waveform. The worst held first-load cue rose from 23.26 to 28.45 ms. The app uses the original renderer.

**21 December, cue response after commit.** [R1277](r1277-transport-window-cues.md) found four late Mac cues on first loads with the browser expanded. All 64 repeat cues near commit met 16.67 ms. The early held-source repeat delays remain open.

**21 December, song details.** [R1276](r1276-retained-detail-metadata.md) keeps the song information in the clipped tablet browser during a live load. The worst Mac repeat gap before a held source replied fell from 24.34 to 23.06 ms. Physical response remains open.

**21 December, song highlights.** [R1275](r1275-row-highlight-observation.md) removed ten row background updates per load in a trial. The same-binary replay still recorded more long repeats with a held source. The app keeps the shared selection ID.

**21 December, browser dismissal.** [R1274](r1274-hidden-browser-display.md) keeps the current browser rendering. In a same-binary comparison, a song highlight raised early gaps over 16.67 ms from 20 to 25 per 30 repeats. The extra selection work remains open.

**21 December, opening read-ahead.** [R1273](r1273-opening-read-ahead.md) reached read-ahead readiness sooner in 56 of 64 Mac pairs. The longest held first wait fell from 11.49 to 4.49 ms. Early queue gaps remain open.

**21 December, transport timing.** [R1272](r1272-transport-load-trace.md) measured up to 17.58 ms before the transport task started on the Mac. The command took at most 0.07 ms to reach observed commit. Both versions had one late simulated cue.

**21 December, arrangement cues.** [R1271](r1271-arrangement-cue-work.md) matched 4,626 cue readouts. The median calculation fell from 19.07 to 1.14 µs near the mix opening. All 128 Mac loads kept the peer loop. First-load queue gaps still reached 23.06 ms.

**21 December, cold overview jumps.** [R1270](r1270-retained-cold-stripe-replay.md) reached three distant bars in the retained mix in both Mac runs. Four jumps landed on the queued bar and two kept their target after late preparation. All 386,048 compared master frames matched the peer loop control.

**21 December, first mix output.** [R1269](r1269-first-mix-output.md) queued Play and measured the first headphone signal on eight private mix loads. All 198,656 compared master frames matched the peer loop control. Headphone output followed transport commit by 74.07 to 81.41 ms.

**21 December, paired pool identities.** [R1268](r1268-paired-pool-identities.md) checked 1,627 paths with both Mac and iPad archives. One hundred pairs had equal frames and different digests. The Mac reproduced both identities for four MP3s. The remaining AAC still matches only the Mac archive.

**21 December, observation cleanup.** [R1267](r1267-observation-stack-audit.md) found the watchdog set-copy stack in two saved A10X profiles. Within the four matched loads it clustered before transport. The earlier gap after pending mount had no such sample.

**21 December, headphone badges.** [R1266](r1266-headphone-badge-observation.md) removed 256 unrelated observations in a focused check. Immediate repeat gaps over 16.67 ms rose from two to five per 28 loads. The app keeps the current badge.

**21 December, saved waveforms.** [R1265](r1265-private-waveform-replay.md) rebuilt 35 exact waveforms from the private transfer. The copied workspace reopened 135 full waveforms. One AAC file still lacks an exact decoded match.

**21 December, detail waveform cursors.** [R1264](r1264-detail-waveform-observation.md) matched all 24 renders. Held repeat gaps over 16.67 ms rose from six to 19 per 28 loads. The app keeps the current detail cursor.

**21 December, overview markers.** [R1263](r1263-stripe-observation.md) keeps the parked deck's marker quiet when the peer moves. All 64 revised simulated cues met 16.67 ms. A first queue gap after commit reached 24.08 ms.

**21 December, archived sections.** [R1262](r1262-archived-arrangement-cache.md) restored sections and actionable cues for 57 exact recordings. Ten caches needed a distinct ID for a split section. The reopened copy has 1,896 usable arrangements.

**21 December, retained load.** [R1261](r1261-retained-load-contention.md) verified both saved Music revisions. All four Mac loads reached transport with the library worker held. One simulated cue took 17.36 ms before the load request.

**21 December, sustained replay.** [R1260](r1260-sustained-mac-replay.md) ran 512 real mix loads with zero audio read misses. The Mac footprint peaked at 662 MiB during startup. Seven simulated cues missed 16.67 ms. The replay now logs the timer interval at each cue deadline.

**21 December, waveform layout.** [R1259](r1259-waveform-layout-handoff.md) tested a shared detail layout during the load. All 24 isolated renders matched. Held first gaps grew in three of four pairs, and the trial had another late cue.

**21 December, load handoff.** [R1258](r1258-main-queue-handoff.md) recorded larger first queue gaps with a main-queue resume. All 61 first-load samples after the header update showed graph or layer work. The replay can now time cues near the held-source handoff.

**21 December, deck metadata.** [R1257](r1257-deck-metadata-replay.md) separated the header from waveform cache updates in a trial. Three of four held first loads had a longer queue gap through transport. The app keeps the current header.

**21 December, offline preparation.** [R1256](r1256-offline-preparation-coverage.md) applied 1,522 exact rhythm replies in the saved catalogue. The Mac reopened 6,017 full rhythm results, 1,839 usable arrangements and 1,851 recordings with actionable cues. The transfer supplied 100 matching waveforms.

**21 December, first transport handoff.** [R1255](r1255-cold-handoff-profile.md) measured 16.46 to 19.05 ms between the header update and the first transport request. Graph or layer work appeared in 127 of 131 sampled stacks. Six of eight first loads had their longest gap after commit.

**21 December, dock loading ring.** [R1254](r1254-loading-ring-layer.md) keeps a rotating layer mounted on each dock deck. Held-source layout CPU after the first callback fell from 57.17 to 1.93 ms on the median repeat. A later first-load gap still reached 25.68 ms.

**21 December, loading ring.** [R1253](r1253-loading-ring-replay.md) reduced the median number of later Mac layout calls from 569 to three when the ring held its angle. The worst repeat gap before the source reply still reached 19.56 ms.

**21 December, replay sizing.** [R1252](r1252-replay-host-sizing.md) still found hundreds of AppKit layout calls with content-derived constraints disabled. The replay keeps its default sizing.

**21 December, held-source profile.** [R1251](r1251-held-source-profile.md) found graph flushes before the pending mount and layer commits after it. The worst first callback took 20.47 ms during a repeat. Later samples mainly came through AppKit window layout.

**21 December, source wait.** [R1250](r1250-source-wait-replay.md) recorded gaps over 16.67 ms in 21 of 28 Mac repeats while the provider held its reply. Each gap began at selection. The pending deck and simulated cue still updated before the source arrived.

**21 December, loop readouts.** [R1249](r1249-loop-readouts.md) isolated loop-size updates in the trial. The worst repeat queue gap grew in all four Mac comparisons. The app keeps the current readouts.

**21 December, cue imports.** [R1248](r1248-unchanged-cue-import.md) skips publication when the cue import leaves the saved state unchanged. The tests retained edited keys and deleted cues. Replay timing remained mixed.

**21 December, load handoff.** [R1247](r1247-scheduled-load-profile.md) found view graph or layer work in 65 of 68 first-load samples between the load and transport requests. The Mac used scheduled layout.

**21 December, scheduled layout.** [R1246](r1246-scheduled-layout-replay.md) added a separate Mac replay mode. The first layout pass used about 1.5 ms of CPU. One queue gap before transport still reached 24.24 ms.

**21 December, host layout.** [R1245](r1245-view-body-profile.md) measured under 1 ms in view bodies during the first gap. Layout and constraint updates used about 4.4 ms after commit.

**21 December, cue display.** [R1244](r1244-cue-display.md) keeps cue changes on the decks that hold the recording. The Mac verified the observation change. First-load and cue timing still vary by layout.

**21 December, cue save.** [R1243](r1243-cue-save-path.md) removed a main-thread file lookup in the trial. The first gap grew in six of eight Mac pairs. The app keeps the existing cue saver.

**21 December, first-load profile.** [R1242](r1242-first-gap-profile.md) found view updates and layer commits in 66 of 67 main-thread samples during the first gap. One sample showed a file metadata lookup during cue save.

**21 December, section drawing.** [R1241](r1241-empty-waveform-paths.md) kept the same pixels when it skipped empty paths. The first queue gap grew in three of four pairs. The app keeps its original drawing code.

**21 December, first-load trace.** [R1240](r1240-first-load-trace.md) puts the first gap after commit around the section update. The full waveform arrives later.

**21 December, browser layout trial.** [R1239](r1239-stationary-decks.md) found mixed times when the deck pair stayed in place during dismissal. The app keeps the current layout.

**21 December, retained mix.** [R1237](r1237-browser-replay.md) restores the private replay and locates the repeat-load browser cost in first layout. The iPad and campaign holds continue.

**21 December, pool matching.** [R1238](r1238-mp3-boundaries.md) reproduced both archived identities for seven MP3s. The common decoded samples matched exactly in all seven comparisons.

**21 December, saved cues.** [R1236](r1236-arrangement-read.md) shares one saved-cue read during waveform handoff.

**21 December, second Mac.** [R1235 handover](r1235-mix-handoff.md) covers the replay, pool matching and remaining A10X checks.

**21 December, scrolling waveform.** [A late touch after selection moved the outgoing playhead by one second](r1234-waveform-contact.md). All 26 Mac cases passed with the selection check. Physical input remains open.

**21 December, pool identities.** [The original plan matched 4,515 registered Music entries](r1233-source-check.md). Of these, 4,513 already had deep rhythm. The Mac found no verified match for the two remaining registered entries in the private replay.

**21 December, display gaps.** [The longest load gaps in the clean 418 replay ended before the Music request](r1232-display-stages.md). The waveform update crossed a second gap on three loads. The Mac checked saved A10X reports only.

**21 December, pending waveform.** [The Mac drew the pending opening once per load](r1231-waveform-handoff.md). Median drawing CPU time fell from 2.16 to 1.04 ms on repeats. The host stayed busy during the separate timing window. Cue response remains open.

**21 December, earlier registrations.** [The Mac recovered all 17 unlisted recordings](r1230-unlisted-audio.md). Private and embedded rhythm coverage reached 6,034 of 6,036 earlier recordings. The original catalogue excluded the 17. The iPad remains on hold.

**21 December, pool audit.** [The 64-minute mix accounted for one skipped reply](r1229-library-coverage.md). The Mac has full rhythm coverage for 6,017 of 6,036 saved recordings. The wider replay still left 1,009 bar checks open in the build 411 copy.

**21 December, section headers.** [The header stopped following the other deck](r1228-section-header.md). Loads with a long gap fell from 16 to 11 per 192 Mac loads. The revised version had two late cues and a 31.66 ms gap.

**21 December, saved cues.** [The deck can read saved sections during other library file operations](r1227-saved-cues.md). Both held replays restored all eight cues. The worst revised gap in 96 untraced Mac loads was 23.15 ms. Trace the first load before transport.

**21 December, first registration.** [The Mac replay caught a saved track with no sections or cues at the first check](r1226-first-registration.md). Both returned on the next load. The original pad code remains in place. Isolate the saved file read and the deck update.

**21 December, loading indicator.** [The dock shows progress around Play](r1225-selection-components.md). Each version missed two cues in 192 saved loads. All eight first registrations had a long gap before transport.

**21 December, pool retry.** [The two readers now keep the longer retry delay](r1224-pool-retry.md). The six Mac storage replays matched the previous results. The crate copy still has 19 flagged recordings.

**21 December, dock display.** [Moving the dock cut redraws from 24 layers to one](r1223-dock-position.md). Both display changes reduced long gaps on the Mac. The worst cue delay rose to 59.18 ms.

**21 December, hotcue display.** [The hidden pads stopped marking 16 labels for redraw](r1222-first-callback.md). Late cues fell from 18 to 14 per 384 Mac loads. The worst revised queue gap was 44.30 ms.

**21 December, missing sections.** [The reader now requests sections for an empty arrangement](r1221-empty-sections.md). It restored all 138 temporary crate copies and kept the same 19 flags.

**21 December, main thread timing.** [The Mac measured CPU time across the full queue interval](r1220-queue-samples.md). The worst gap was 39.58 ms. One of 192 simulated cues missed 16.67 ms.

**21 December, hotcue row.** [The Mac kept the pads mounted and cancelled held contacts when hiding them](r1219-deck-handoff.md). The 20 ms cue missed 4 of 48 deadlines, down from 28. The worst queue gap rose to 50.85 ms.

**21 December, overview touches.** [Cancelling a Music selection could move the previous track by eight or twelve seconds](r1218-pending-overview.md). The Mac kept frame zero in all four cases. Timing still varies.

**21 December, pool cancellation.** [The file queue now stops between tracks when playback starts](r1217-pool-cancellation.md). The ordinary Mac load still had a 22.84 ms queue gap.

**21 December, saved originals.** [The pool reader now checks the contents of a saved section reply](r1216-check-saved-sections.md). It recovered all 280 damaged copies in temporary Mac libraries.

**21 December, selection layout.** [The pending deck skips a duplicate waveform drawing](r1215-selection-layout.md). Long queue gaps fell from 142 to 127 per 312 Mac loads. The worst early cue took 1.28 ms longer.

**21 December, load replay.** [The Mac test now watches the playing deck once per run](r1214-load-observers.md). All nine late cues followed selection. One 24.28 ms gap crossed transport commit.

**21 December, section recovery.** [The Mac restored all 338 blocked deck writes during offline retries](r1213-section-write-retry.md). It kept the original error and page position. The tests used temporary libraries.

**21 December, memory warnings.** [Both waveform caches now stay clear when earlier jobs finish](r1212-waveform-pressure.md). Both readers kept the full drawing. The Mac still recorded a 23.63 ms queue gap in ordinary loads.

**21 December, first layout.** [The waveform trial saved three microseconds on the opening alone](r1211-selection-profile.md). The complete load had more long queue gaps in both run orders. The app keeps the original drawing code.

**21 December, arrangement paths.** [The deck and pool use one filename function](r1210-arrangement-paths.md). All earlier paths matched. Of 42 long queue gaps in the Mac replay, 36 began at selection.

**21 December, pool recovery.** [The reader can restore sections offline before deep rhythm arrives](r1209-pending-sections.md). The Mac recovered 280 interrupted copies in three temporary libraries. The failed request kept the page position.

**21 December, pending header.** [Both decks show the artist once and keep the mix badge](r1208-pending-header.md). The worst Mac cue callback took 20.13 ms. Run order limits the comparison.

**21 December, saved arrangement.** [The beat fitter now sums attacks in time order](r1207-repeatable-grid.md). Six Mac launches returned the same grid. The crate replay retained all 926 usable cues and the same 19 flags.

**21 December, analysis cancellation.** [The worker checks both passes through an audio buffer](r1206-analysis-cancellation.md). On the Mac the worst stop at the first read fell from 320.52 to 3.81 ms for full analysis.

**21 December, library selection.** [The Mac trial updated only the affected song highlights](r1205-row-highlights.md). The app keeps the original code because long queue gaps increased.

**21 December, playing cues.** [The tests now check cue positions inside and outside a loop](r1204-loop-cue-tests.md). The Mac also recorded 5 late headphone cue responses and 50 long queue gaps across 144 loads.

**21 December, hotcue pads.** [The waveform keeps its height during the load](r1203-hotcue-height.md). With pads open, 23 of 192 Mac cue responses and 75 queue gaps still exceeded 16.67 ms.

**21 December, grid cues.** [The deck uses the library index when checking a grid marker](r1202-grid-lookup.md). This saves main thread work on tracks without Traktor preparation. The 64-minute mix skips this check.

**21 December, cue coverage.** [The Mac installed 926 usable cues across the 138 crate recordings](r1201-effective-cues.md). Of those recordings, 119 passed all audit checks. The replay used 39 simulated registrations.

**21 December, early cue.** [The Music loader now gives queued controls a turn before changing the header](r1200-cue-handoff.md). Of 432 Mac loads, 13 cue responses and 144 main queue gaps exceeded 16.67 ms.

**21 December, saved downloads.** [The Mac opens downloaded Music tracks directly from a saved ID](r1199-command-order.md). The median saved ID cue fell from 18.26 ms to 15.28 ms across the revised runs. The worst detail cue still took 24.76 ms.

**21 December, pool replies.** [The reader now keeps verified records when another lookup needs a retry](r1198-partial-lookup.md). All 99 simulated failures recovered. The crate replay still has 19 recordings with audit flags.

**21 December, song selection.** [The Mac separated the selected song from the load command](r1197-library-request.md). Of 192 cue responses, 101 exceeded 16.67 ms. The trial change to recommendations increased slow cues and was removed.

**21 December, tablet history.** [The Mac replay now uses the tablet recommendation logic with the tablet panel policy](r1196-tablet-history.md). Of 96 tablet replays, 49 early cue responses exceeded 16.67 ms.

**21 December, grid editing.** [The deck now reads saved sections even when the grid editor replaces the label](r1195-pending-layout.md). All 64 Mac loads retained the mix cues. The worst early cue response took 25.47 ms.

**21 December, repeat loads.** [The worst early cue took 25.82 ms to reach SwiftUI](r1194-refresh-cost.md). The 256-load Mac replay retained the playing loop. Skipping either extra refresh failed to improve the slow cue count.

**21 December, local recovery.** [The Mac restored the pending arrangement after a failed request](r1193-local-recovery.md). The reader kept the page position. Both reply orders matched the earlier 152 recordings.

**21 December, final mix.** [Hello Sailors reopened with 623 aligned sections and eight suggested cues](r1192-final-mix.md). Both reply orders restored all 48 simulated registrations. Every recording still had at least one audit flag.

**21 December, early cues.** [The handler took at most 0.25 ms in six traced loads](r1191-early-cue.md). SwiftUI reported the change up to 7.34 ms after the handler returned. The binding trial increased slow responses.

**21 December, cue timing.** [All 72 cues during the first three updates reached SwiftUI within 16.60 ms](r1190-cue-response.md). Five of the 24 earlier inputs exceeded 16.67 ms. The Mac test now measures both periods.

**21 December, pool recovery.** [One missing waveform stopped a 152-track lookup](r1189-paired-replies.md). The reader now continues the scan. After repair, both reply orders restored every arrangement and cue set. Seventy tracks had no audit flags.

**21 December, cue layout.** [Median layout CPU time at the second update fell from 10.51 to 7.88 ms](r1188-first-layout.md). Six of 72 normal Mac loads still had a long gap. The worst gap reached 22.28 ms.

**21 December, long recordings.** [Retro Party now fits in 56,055 bytes](r1187-long-record-ids.md). The Mac reopened 47 of 48 historical arrangements. The private result requires an updated reader.

**21 December, playback updates.** [The second playback update fell inside the longest later gap on all six first loads](r1186-playback-timing.md). The worst normal queue gap reached 20.79 ms. The app code stays unchanged.

**21 December, first waveform read.** [All four single selections progressed from 50 opening bins to 388,443 bins](r1185-waveform-updates.md). The trial increased long queue gaps. Only the tests changed.

**21 December, historical readback.** [The 207-minute mix retained all 462 original sections and 273 landmarks](r1184-identity-readback.md). The app reopened 453 aligned sections and eight suggested cues. Two recordings remain in the Mac run.

**21 December, reply order.** [Music Box (Remix) reopened with 15 sections and eight cues](r1183-sections-first.md). The 138 recordings kept the same audit flags with either reply order. The last 80 Mac loads had a worst queue gap of 19.14 ms.

**21 December, transport handoff.** [The Mac kept the prepared track through commit](r1182-commit-gap.md). Gaps over 16.67 ms fell from 48 to 20 in 96 loads. The worst cue response in a separate run rose to 19.78 ms.

**21 December, waveform repair.** [The Mac reopened both copies of the 77-minute recording](r1181-native-waveform-repair.md). All 80 separate loads of the 64-minute mix delivered cue changes to SwiftUI before commit. The longest queue gap took 19.34 ms.

**21 December, pool coverage.** [The Mac separated rhythm coverage from bar analysis](r1180-archive-bars.md). It also restored sections and usable cues for 45 of 48 earlier registrations.

**21 December, waveform cache.** [Both long recordings now fit in the original cache](r1179-waveform-cache.md). In a separate test all 96 prepared loads retained their sections and cues.

**21 December, overview.** [The Mac kept the overview through the handoff](r1178-overview-handoff.md). In 200 further prepared loads the worst cue response took 18.10 ms. The worst queue gap took 19.87 ms.

**21 December, prepared mix.** [The Mac restored all 388,443 waveform bins and eight usable cues for the 64-minute mix](r1177-prepared-mix.md). The slowest scheduled cue took 24.83 ms to reach SwiftUI.

**21 December, waveform drawing.** [The Mac restored the first full vocal result and drew all 177 sections in 5.24 ms at the median](r1176-section-drawing.md). The largest gap in the separate 64-minute test started at selection.

**21 December, pool size.** [The Mac reopened a large arrangement within the 64 KiB limit](r1175-large-arrangements.md). The diagnostic sample omitted vocal phrases. Keep the 42 confirmed results separate until the new analyses finish.

**21 December, long recordings.** [The Mac reopened 42 of 48 historical recordings with sections and suggested cues](r1174-mix-analysis.md). The six long mixes need separate export checks.

**21 December, timing evidence.** [Each load now records the endpoint of the longest display interval](r1173-load-timing.md). The handler and callback for the longest touch wait stay together.

**21 December, crate preparation.** [The Mac replay cleared 83 of 99 earlier registrations and 36 of 39 simulated registrations](r1172-crate-preparation.md). Four refreshed grids moved. The conservative replay kept their earlier timing.

**21 December, stored pool results.** [All 99 historical crate recordings reopened with deep rhythm, waveforms, sections and suggested cues](r1171-pool-readback.md). The separate 39 Mac candidates still need device confirmation.

**21 December, waveform handoff.** [The header now updates before the waveform preview clears](r1170-pending-handoff.md). The longest cue delay fell in the matched Mac comparison. The saved ID median rose by 1.94 ms.

**21 December, arrangement checks.** [The Mac reader accepted 18 arrangements across 48 historical recordings](r1169-offline-arrangements.md). The first six new results passed. The analysis continues locally.

**21 December, input timing.** [The worst Mac cue response took 28.24 ms](r1168-cue-phases.md). Later cues exposed a second wait before the transport request. Both displays, physical input, audio and the sustained set still need A10X verification.

**21 December, first registration.** [The Mac trace isolated two browser updates before the playback task started](r1167-registration-layout.md). The revised browser reduced that wait. The slowest cue still took 27.54 ms to reach SwiftUI. Repeat selections and physical response remain open.

**21 December, historical Music identities.** [The original pool plan included 32 of 48 earlier iPad recordings](r1166-historical-audio.md). All 48 now have private Mac results. The iPad must confirm each current identity after the hold.

**21 December, live library layout.** [Grouping the decks separately from the library reduced the median wait after layout](r1165-panel-layout.md). All 240 Mac cues reached SwiftUI before transport commit. The largest gap on each route included the first registration. Check both displays and physical input after the hold.

**21 December, waveform and cue timing.** [The populated waveform first drew after SwiftUI reported the cue](r1164-cue-layout.md). Shorter paths reduced later drawing work. The longest interval still began at selection on 118 of 120 loads. Hardware checks remain open.

**21 December, Mac audio copies.** [All copies agreed for 107 more entries](r1163-mp3-copies.md). The private comparison found 980 Mac candidates for 1,120 entries without a saved iPad identity. Device adoption remains open.

**21 December, library detail.** [The load slider checks the selected song at release](r1162-library-detail.md). The first layout improved on the Mac. The slowest scheduled cue still took 33.29 ms to reach SwiftUI. Physical response remains open.

**21 December, Mac history and replay.** [The history write now reuses track positions](r1161-pool-write.md). All 20 loads during or after a pool write retained both the results and the load history. The separate Mac replay still took up to 32 ms to report a cue. Check the first layout and live performance after the hold.

**21 December, interrupted pool saves.** [The library can now register a mix during a shared analysis save](r1160-pool-save.md). The separate Mac replay still took up to 34 ms to report a scheduled cue. Check the first layout, the final write and live performance after the hold.

**21 December, Mac replay.** [Clearing the song highlight](r1159-selection-layout.md) now updates the row backgrounds and controller separately. All 240 regular loads kept the playing loop intact. The slowest cue took 33.76 ms to reach SwiftUI. Check for delays during a pool save.

**20 December, Mac replay.** [Queued Play feedback](r1157-play-feedback.md) now stays on the selected deck. [Saved tracks](r1158-saved-selection.md) can start opening during layout. The slowest scheduled cue took 30.49 ms to reach SwiftUI. Check the first layout delay. [Crate candidates](r1156-crate-candidates.md) still need current iPad identities.

**20 December, local checks.** The [linked mix](r1151-linked-mix.md) keeps its opening preview. The [full waveform](r1152-waveform-read.md) now takes one read, with a median of 145 ms. The [saved catalogue replay](r1153-saved-aac.md) supplied exact private rhythm results for 1,572 of 1,574 registered misses. Check the remaining first layout delay, iPad adoption and live performance after the hold.

**20 December, Brisbane.** Mac restarts resumed device work. The local recovery log records a 103-byte analysis request on the iPad at 17:11 and 17:23. The Mac now blocks automatic startup for `org.generikdj.resume.matched-analysis` and `org.generikdj.resume.cloud`. The workers remain suspended. After Erik returns, check the jobs before resuming transfers. Restore each launch agent with `launchctl enable` in the user GUI domain. Resume only confirmed suspended workers. If a restart removed a job, load its original property list instead.

**Mac tests during the gig.** The [catalogue reader](r1113-shared-analysis.md) can now use verified version 6 sections. [MP3 recovery](r1122-mp3-matching.md) reproduced the full mix and located the remaining registered crate results on the Mac. [Section generation](r1123-verified-sections.md) now keeps the IDs of split sections distinct. [Deck updates](r1114-load-display.md) are more selective. [Shutdown](r1115-arrangement-shutdown.md) released the audio buffers after 120 and 240 loads. [Artwork](r1120-load-artwork.md) uses a shared logo and avoids file checks during track selection. [Waveform motion](r1121-waveform-motion.md) now uses the display transaction. The [prep list](r1124-browser-lookup.md) uses an index for each queued ID. The [offline recovery](r1125-local-recovery.md) writes to a private Mac folder. These changes await A10X testing.

**Saved catalogue replay on the Mac.** A [full library rewrite](r1142-library-replay.md) delayed registration of the 64-minute mix by 7.08 seconds. The [journal](r1143-load-journal.md), [source lookup](r1144-registration-lookup.md) and [library scheduling](r1145-library-priority.md) changes brought the first transport commit to 133 ms in the latest run. The worst main queue interval remained near 49 ms. The cause of the earlier multi-second iPad display stall remains open.

**Build 418 handed back at 18:24 Brisbane on 19 December.** Normal DJ workspace verified. Device testing stopped for departure. [Load timings](r1111-post-sync.md) · [Music coverage](r1112-analysis-readback.md)

**A10X release blocker.** Build 400 stopped updating the display for 102.31 seconds with deck B playing. SwiftUI observation cleanup accounted for 35 of 43 CPU samples. The waveform change awaits acceptance. [Incident report and comparison](r1110-a10x-stalls.md)

**Build 406** installed and launched on the A10X. The device reported version 406 and a running process. Live acceptance is open. [Audio timing evidence](tdj1-performance-2.0.md#build-406-audio-timing) · [Build record](../testing/builds/406.json)

**Build 405** is signed and staged. It includes the build 404 memory change. The iPad browser can now reuse the full song list when the query or sort changes. Build 403 remains on the A10X. [Search comparison](tdj1-performance-2.0.md#build-405-library-search) · [Build record](../testing/builds/405.json)

**Build 404** is signed and staged. Build 403 remains on the A10X. The Mac browser test used 89% less maximum resident memory with 115,000 unprepared Music items. Check repeated library switches, playlist order and cueing during paired playback. [Measurements](tdj1-performance-2.0.md#build-404-library-memory) · [Build record](../testing/builds/404.json)

**Build 403** installed and launched on the A10X. The one-hour silent diagnostic still failed responsiveness. Both runs had clean audio counters. The longest paired display gap was 13.23 seconds on the latest source. Do not treat this as gig acceptance. [Device measurements](tdj1-performance-2.0.md#build-403-sustained-a10x-checks) · [Build record](../testing/builds/403.json)

**Build 402** installed and launched on the A10X after the first install timed out. The saved source checksum matches 6f63fc13a, including R1099 and R1100. Six host checks passed. The eight-hour clock test checks report order only. Check library switches, paired starts and the 64-minute mix during playback. [Build record](../testing/builds/402.json)

**Build 401** installed and launched on the A10X. With one deck playing, load the same 64-minute mix on the other deck. Check when the pending deck appears and whether both waveforms and controls respond throughout the load. Listen for any break in the playing deck. The deck-screen freeze remains open. [Build record](../testing/builds/401.json)

**Build 400** installed and launched on the A10X. The paired history test confirmed immediate storage and deferred publication. Check both waveforms when B starts while A plays. No build 399 timing report was available. [Build record](../testing/builds/400.json)

**Build 399** installed and launched on the A10X after a disconnected install and retry. The paired history test stalled during import and passed with prepared fixtures. The battery presentation test passed. Check Deck B starts during Deck A playback and compare battery readings with iPadOS when power changes. [Build record](../testing/builds/399.json)

**Build 398** installed and launched on the A10X. Build 397 still flashed at Loop In. The host test confirmed that the cache retains Loop In images across long loops and releases them after Loop Off. Check short and long loops on both decks. Sync on exit remains open. Erik lifted the freeze until development and testing are complete. [Build record](../testing/builds/398.json)

**2.0 work order.** The paired two-deck mix passed on the A10X. Erik signed off the FX drawers on build 379 and Deck B waveform visibility on build 380. The current priorities are TDJ1 waveform throws and Music-library cueing during a mix. Individual dropped frames stay in the device notes. [Mix evidence](tdj1-performance-2.0.md) · [Vendor workflow and release gates](../superpowers/plans/2026-12-10-full-fidelity-2-0-plan.md)

**GenErik DJ 2.0 RC 6** was first signed for iPad testing as build 356. It combines the Sync, Loop Off and Stutter work with stripe Key Lock, the mixing hints switch and idle track preparation. The A10X transition and vendor round trips remain open. [Release notes](handover-2.0-rc6.md) · [Build record](../testing/builds/356.json)

**Build 395** was the frozen candidate for Saturday 19 December. It keeps the scratch sound continuous during a waveform throw on a playing or stopped deck. The archive and Mac replays passed. Physical throw feel and Music-to-Z1 cue timing remain open. [Current build](../testing/builds/395.json) · [Throw evidence](tdj1-performance-2.0.md#scratch-audio-during-a-waveform-throw)

**Build 390.** Erik reported a large stall just before the decks aligned and a difference in the feel of fast waveform drags. The device report measured a 357 ms display callback gap just before both decks entered playback. [Device report](tdj1-performance-2.0.md#build-390-pre-alignment-stall-and-fast-drags) · [Build record](../testing/builds/390.json)

**Build 389.** Erik reported better cueing and starting on Deck B. The first synced start and steady two-deck playback still stutter. The longest paired stretch delivered 117 display callbacks per second, with gaps up to 29 ms. [Device report](tdj1-performance-2.0.md#build-389-synced-start-and-two-deck-microstutter) · [Build record](../testing/builds/389.json)

**Build 388.** Deck A ran smoothly on its own in the latest test. Erik reported large stutters while lining up and starting Deck B, then smaller stutters with both playing. The app logged 338 ms and 330 ms display callback gaps around the Deck B transition. [Device report](tdj1-performance-2.0.md#build-388-deck-b-transition) · [Build record](../testing/builds/388.json)

**Build 387** reduced display callback gaps. Erik still reported a brief stutter every two bars. [Build record](../testing/builds/387.json)

**Build 386** reduced the severity of the single-deck freeze. Erik reported a shorter stall every beat. The largest recorded gap was 116 ms. [Device report](tdj1-performance-2.0.md#build-386-shorter-single-deck-stall)

**Build 384** moved time, tempo, ending cue and the dock Loop button onto stable display values. Build 385 includes those changes. [Build record](../testing/builds/384.json)

**Build 383.** The A10X report measured 51.8 callbacks per second early with A alone, 27.1 just before B and 22.8 with both decks playing. Matched CPU samples show more main-thread view work with both decks. The earlier A-only slowdown remains open. [Trace results](tdj1-performance-2.0.md#build-383-a10x-one-deck-and-two-deck-comparison) · [Build record](../testing/builds/383.json)

**Build 382.** Erik heard Deck A within one second of the first Play press and reported less smooth scrolling with both decks playing. The report had six intervals with one scrolling waveform and zero with multiple waveforms. [Trace results](tdj1-performance-2.0.md#build-382-a10x-time-profiler)

**Build 381.** Erik reported smooth motion with one deck playing and a slowdown with both playing on the A10X. The trace measured about 22 app surface swaps per second across the portion with app data. Deck B's start time is unconfirmed. Erik also reported a long Deck A start before the trace. [Build record](../testing/builds/381.json)

**Build 380.** Erik verified that Deck B's waveform stays visible through Play and Pause while Deck A plays on the A10X. Playback still stuttered and frame rate dropped. On Pause, the audio stopped while the display lagged. [Build record](../testing/builds/380.json)

**Build 379.** Erik signed off the FX drawers on the A10X. The display report measured about 28 callbacks per second with uneven gaps. [Build record](../testing/builds/379.json)

**Build 378** is installed and launched on the A10X. It reveals the deck when the opening Music waveform is ready and reuses a matching saved preview during loading. The Music load retest is open. [Build record](../testing/builds/378.json)

**Build 377.** Erik verified on the A10X that the app discards silent recordings and that the brighter loop edges are much easier to see. [Build record](../testing/builds/377.json)

**Build 376.** Erik confirmed the recording field contrast and loop outline alignment fixes on the A10X. [Build record](../testing/builds/376.json)

**Build 375** updates the scrolling waveform as soon as a nearby live Hot Cue takes effect. The Mac transition recording matched build 373 byte for byte. The A10X waveform check and Inspector Norse freeze retest remain open. [Build record](../testing/builds/375.json) · [Mac replay](tdj1-performance-2.0.md#waveform-position-after-a-nearby-hot-cue)

**Build 374** indexes Music links when the catalogue loads, so opening recommendations during a mix avoids a full catalogue scan. A10X browser responsiveness and memory use remain open. [Build record](../testing/builds/374.json) · [Mac measurements](tdj1-performance-2.0.md#ready-the-recommendation-seed-without-scanning-the-catalogue)

**Build 373** keeps cleared Hot Cue slots empty after a reviewed library edit. [Build record](../testing/builds/373.json)

**Build 372** preserves imported cue names during section preparation. [Build record](../testing/builds/372.json)

**Build 371** keeps automatic Hot Cue names and colours tied to the displayed sections when preparation refreshes. [Build record](../testing/builds/371.json)

**Build 370** aligns new automatic Hot Cues from saved analysis with the displayed section bars. It includes the build 369 fix for the suggested first downbeat and its promoted cue. [Build record](../testing/builds/370.json)

**Build 368** was used for Erik's recorded A10X mix with loops and Hot Cues. He reported the two visual issues addressed in build 376. Recordings recovers complete audio frames saved before an interruption. The Mac forced-exit check recovered all 8,192 frames byte for byte. [Build record](../testing/builds/368.json) · [A10X handover](completion-programme.md#r994-two-deck-transition-against-tdj1)

**Build 367** makes the Sections editor and new Hot Cues use the displayed bar for a suggested landmark after a grid edit. [Build record](../testing/builds/367.json)

**Build 366** applies channel EQ and Filter after the FX rack. On the Mac it passed the five-minute two-deck rehearsal and preserved both output buses and the recording through a simulated interruption with a live Delay tail. [Build record](../testing/builds/366.json)

**Build 365** opens the first Music track while the saved workspace loads. The Mac checks verified queued Play, saved preparation, audio continuity on the other deck and idle colour repair. [Build record](../testing/builds/365.json) · [Startup evidence](tdj1-performance-2.0.md#first-music-track-after-launch)

**Build 363** defers Play until the selected cold loop is ready. A second Play cancels the pending start. The focused tests and full two-deck mix passed on the Mac. The app is signed and ready for the next iPad handover. [Build record](../testing/builds/363.json) · [Mac comparison](tdj1-performance-2.0.md#play-after-a-cold-loop-selection)

**Build 362** reuses the native waveform preview audio when playback prepares the incoming deck. It is signed and ready. The Mac replay kept deck A sample-exact across a 20-minute cold load. Confirm the transition on the A10X with the original Z1. [Build record](../testing/builds/362.json)

**Build 361** requires the LOAD handle on iPad. The host loader matched all 128 TDJ1 deck decisions. The build includes the relaunch fix from 360 and is ready for the next A10X handover. [Build record](../testing/builds/361.json)

**Build 360** restores saved loop bounds with the loop off, so the first Play continues past Loop Out. It is signed and ready for the A10X relaunch check. [Build record](../testing/builds/360.json)

**Build 359** draws saved and newly analysed section colours on the displayed bar grid and brightens every section colour. A Mac replay of Inspector Norse's iPad cache matched all nine colour starts to bar lines. The A10X visual check remains open. [Build record](../testing/builds/359.json)

**Build 358** aligns newly generated sections and intelligent markers to bars. Each live hot cue recalls its own position. A cue outside an active loop ends that loop. The Inspector Norse freeze remains an A10X release blocker until Erik retests it. [Build record](../testing/builds/358.json)

**Build 352** uses reference Key Lock audio around the selected bar and blends back to live Key Lock. The paired replays verify the incoming fade, peer continuity and late preparation fallback. [Replay evidence](fidelity-1.5.1.md#r994-prepared-reference-audio-for-spectral-stripe-jumps) · [Build record](../testing/builds/352.json)

**Build 351** crossfades a prepared spectral Key Lock voice into a queued stripe jump. The selected source frame still lands at the bar. The musical replay isolates the remaining waveform difference. [Musical comparison](fidelity-1.5.1.md#r994-spectral-stripe-phase-on-musical-pcm) · [Build record](../testing/builds/351.json)

**Build 350** crossfades a prepared stripe jump into the selected bar. It keeps the outgoing track audible during preparation. [Replay evidence](fidelity-1.5.1.md#r994-continuous-stripe-crossfade-before-the-bar) · [Build record](../testing/builds/350.json)

**Build 348** aligns the prepared opening of a parked saved loop at higher output rates. It also corrects an exact Loop Out read after repeated wraps. [Replay evidence](fidelity-1.5.1.md#r994-prepared-loop-openings-on-the-play-clock) · [Build record](../testing/builds/348.json)

**Build 347** aligns prepared saved-loop Play audio with the 44.1 kHz reference clock at higher output rates. The signed test archive is ready. Physical acceptance stays deferred. [Phase comparison](fidelity-1.5.1.md#r994-reference-sample-phase-during-parked-loop-play) · [Build record](../testing/builds/347.json)

**Build 345** blends into matching prepared Key Lock audio when it arrives after Play from a parked loop. The loop keeps its current source position during the switch. [Delayed Play evidence](fidelity-1.5.1.md#r994-prepared-audio-that-arrives-after-play-from-a-parked-loop) · [Build record](../testing/builds/345.json)

**Build 349 fidelity review** confirms 37.00 match points in the 40-case rubric. The paired checks confirm differences in saved-loop Play and active-loop recall on relaunch. [Reviewed benchmark](fidelity-1.5.1.md#13-december-build-349-source-benchmark)

**Build 343** uses prepared Key Lock audio on Play from a parked loop. The focused host checks and the TDJ1 replay passed. [Play evidence](fidelity-1.5.1.md#r994-prepared-audio-on-play-from-a-parked-loop) · [Build record](../testing/builds/343.json)

**Build 342** retains prepared audio when Erik returns to an earlier parked memory loop. Eight focused host tests passed. [Memory-loop evidence](fidelity-1.5.1.md#r994-reuse-prepared-audio-when-returning-to-a-memory-loop) · [Build record](../testing/builds/342.json)

**Build 341** adds flexible beat grid review for linked Traktor Pro tracks. The host checks passed. Native restart and physical iPad acceptance remain open. [Grid evidence](external-library-sync-2.0.md#review-traktor-pro-flexible-beat-grids) · [Build record](../testing/builds/341.json)

**R650–R656 fidelity follow-up.** The host benchmark confirms 34.60 match points across the eight weighted workflows. New WAV exports carry the XML tracklist. The focused host run covers audible history, centre-range overlap and queued load warnings. Human and device testing remain open. [Verification and remaining comparisons](fidelity-1.5.1.md#offline-fidelity-follow-up).

**R634–R643 fidelity implementation.** Local `main` includes the consolidated source changes made after build 312. Testing is deferred. The fidelity record maps the changes and remaining comparisons to all 15 audit categories. [Implementation record](fidelity-1.5.1.md#consolidated-implementation-after-build-312).

**Build 312 (R630, R633)** is signed and ready. Movement within a fixed-rate SuperSlicer slice keeps its pending audio read. Nineteen focused host tests passed. The paired A10X iPad was unreachable during installation. Physical audio and touch remain open. [Build record](../testing/builds/312.json).

**R632 Fidelity audit.** Local `main` includes the remaining branch history. Build 311 matches 14 of 87 scoped TDJ1 checks. Five show a difference. Complete A10X evidence remains open in all categories. [Build 311 audit](fidelity-audit-r632.md).

**R566 Community beatgrids** is a developer pilot in source. Seven host cases and the offline moderation command passed. No device build, CloudKit schema change, or public release. [Scope and verification](shared-grid-r566.md).

**Build 270 (R565)** installed and launched on the Duo over USB after CoreDevice failed to start. The front and inside layouts use the active display contour. The inner Library handle is gone. Eighteen focused host cases passed. Physical layout, touch and playback checks remain open. [Build record](../testing/builds/270.json).

**Build 269 (R564)** installed and launched on the Duo. The front Library button moves inward, the bottom controls clear the corners, and Info is hidden. The inner right rail returns to one column. Physical layout, touch and audio checks remain open. [Build record](../testing/builds/269.json).

**Build 268 (R563)** installed and launched on the Duo. The inner screen matches preview strip heights, extends the lower preview into the display inset and wraps controls along the right edge. Physical layout, touch and listening checks remain open. [Build record](../testing/builds/268.json).

**Build 267 (R562)** installed and launched on the A10X iPad. Key notation is in Library & Preparation. The three formats passed the 24-key round-trip check. Display and persistence checks remain open on device. [Build record](../testing/builds/267.json).

**Build 266 (R558, R559, R560)** installed and launched on the A10X iPad and Duo. It includes the shared analysis pilot and synced Play rewind. Live catalogue lookup, audio and touch checks remain open. [Build record](../testing/builds/266.json).

**Build 264 (R557)** installed and launched on the Duo. The library lists songs with on-device audio. The Music change listener still refreshes the library after downloads. Duo A/B touch and live purchase refresh checks remain open. [Build record](../testing/builds/264.json).

**Build 263 (R556)** installed and launched on the Duo. The inner-screen library uses a compact A/B loader when the pane is short. Eight focused layout and gesture checks passed. Physical taps and drags remain open. [Build record](../testing/builds/263.json).

**Build 262 (R555)** installed and launched on the Duo. The signed app matches main. Duo layout, touch and audio checks remain open. [Build record](../testing/builds/262.json).

**Build 262 (R554)** installed and launched on the A10X iPad after USB reconnection. Eight offline playback scenarios passed. Listening verification remains open. [Build record](../testing/builds/262.json).

**Build 261 (R553)** installed and launched on the A10X iPad. With Beat Lock on, the first Play on a newly loaded synced deck starts immediately at the nearest matching point in the playing deck’s bar. Listening verification remains open. [Build record](../testing/builds/261.json).

**Build 260 (R552)** installed and launched on the A10X iPad. Beat Lock matches the incoming track’s position within the reference bar on its first Play. Eight offline transport scenarios passed. Erik checks the entry by ear against the TDJ1 recording. [Build record](../testing/builds/260.json).

**Build 259 (R550)** installed and launched on the A10X iPad. A Sync press aligns a playing deck to the reference bar when Sync is off or needs alignment. Listening and touch checks remain open. [Build record](../testing/builds/259.json).

**Build 258 (R549)** installed and launched on the A10X iPad. Live waveforms use the display clock and published audio positions. With both decks playing, 707 display swaps over 12.04 seconds gave 58.6 fps. The longest gap was 37.5 ms. Sustained 120 fps and listening acceptance remain open. [Build record](../testing/builds/258.json).

**Build 257 (R548)** installed on the A10X iPad. iPadOS requires an unlock to launch it. Erik checks divider and side pane motion during two-deck playback. Presented frame times and audio continuity remain open. [Build record](../testing/builds/257.json).

**Build 256 (R547)** installed and launched on the A10X iPad. The library follows a downward pull from its search header. Erik checks swipe response and audio during playback. [Build record](../testing/builds/256.json).

**Build 255 (R545)** installed and launched on the A10X iPad with the updates from R529–R544. The signed app matches the latest app source on main. Physical acceptance remains open. [Build record](../testing/builds/255.json).

**Build 253 (R528)** installed and launched on the A10X iPad. The original Z1 uses its reported Left and Right labels for rear RCA master. Erik confirmed headphone audio on build 252. Physical master and cue verification on build 253 remains open. [Build record](../testing/builds/253.json).

**Build 252 (R527)** installed and launched on the A10X iPad. The Z1 audio path now supplies a four-channel layout for master and cue. The offline channel check passed. Physical listening and touch acceptance remain open. [Z1 routing](z1-audio-routing.md) · [Build record](../testing/builds/252.json).

**Build 251 (R524–R526)** installed over USB on the A10X iPad. iPadOS accepted launch. Waveform snapping defaults to off. A stopped deck retains the exact drop position. The build also includes the Beat Fix and Z1 changes. Erik requested immediate installation. Audio, physical Z1 operation and waveform behaviour await his feedback. [Build record](../testing/builds/251.json).

**Build 233 (R506/R510)** installed on the A10X iPad, and iPadOS accepted launch. All 83 focused host tests pass. The build protects extended performances, bounds waveform cache retention, rotates long recordings, saves health reports and exports tagged audio with timed tracklists. Full developer access remains enabled. Four installation attempts failed before a Mac device-service restart restored the connection. The same signed app then installed successfully. No further device actions followed. Sustained audio, touch, thermal and physical controller acceptance remain open. [Performance scope](extended-performance-r506.md) · [Export scope](recording-export-r509.md) · [Build record](../testing/builds/233.json).

**Build 232 (R505)** installed on the A10X iPad, and iPadOS accepted launch. Local developer builds now unlock all features without purchases or access time limits. Three focused access checks and five distribution checks passed. The first installation timed out. The retry used the same signed app. Physical acceptance and sustained audio and touch qualification remain open. [Scope](developer-access-r505.md) · [Build record](../testing/builds/232.json).

**R500 App Store compliance:** Both agreements are active. The published Data Not Collected answer needs reconciliation with the privacy policy's persistent CloudKit sync disclosure. New age-rating answers, the local-library Content Rights rationale, regional applicability, and final-build checks need Account Holder review. [Readiness record](../app-store/compliance-readiness.md).

**R501 App Store legal pages:** The public terms and credits pages load. The linked licence notices include development cache content that needs comparison with the final binaries. [Readiness record](../app-store/compliance-readiness.md).

**R502 App Store compliance:** Erik confirmed the private CloudKit access model and that music comes only from each user's local library. The published Data Not Collected answer is consistent with that access model. Shared Location and Dating and Relationships are saved as No, with a 4+ rating. Content Rights is saved as Yes. China mainland is enabled, but its ICP Filing Number section is still at Set Up. The corrected public notice is live at source revision `ac40c10602384c9093fd0492dbf112c772c8ac9b`. [Readiness record](../app-store/compliance-readiness.md).

**R503 China filing:** Prepared an MIIT filing guide with GenErik DJ's app details. Erik must confirm eligibility with a filing provider and complete real-name identity checks. The filing number is still required before China mainland distribution. [Guide](../app-store/china-icp-filing.md).

**R504 website layout:** The long controller directory now uses the full document width. The build and 351-target site check passed. Publication stopped before transfer because this machine has no SSH configuration for `glasscode`. Browser checks and publication remain open. [Request](requests.md#r504).

**Build 228 (R428)** installed over Wi-Fi. The build 227 watchdog report identifies a stall in browser-opening observation notifications. Build 228 bypasses the observed request ID setter. Compilation and signing passed. Four focused host tests passed, including 128 requests with 10,000 pending observers and exact offline-audio agreement. Erik reports initial operation, but sustained audio and touch acceptance remains open. Earlier remote launch timeouts remain recorded. [Evidence and scope](ipad-freeze-r428.md) · [Build record](../testing/builds/228.json).

**R427 screenshots:** Apple accepted four native 10.5-inch iPad captures and three Duo captures in the English (Australia) iOS 1.0 draft. R429 added four accepted 2752 × 2064 copies to the required 13-inch iPad slot. The required standard iPhone set remains open. [Files and upload evidence](../app-store/screenshots-r427/README.md).

**Build 227 (R425)** installed on the A10X iPad after an initial connection timeout. iPadOS accepted launch. Control labels stay on one line, and grid editing uses the full header width. Long help and error text remains readable. Erik checks both orientations, narrow panes, audio and touch. [Scope](ui-text-r425.md) · [Build record](../testing/builds/227.json).

**R426 App Store:** Saved English (Australia) metadata in both 1.0 drafts. Both show the approved build 226 icon. The subtitle, Music category, 4+ rating and seven purchase draft localisations are saved. Erik confirmed publication of the Data Not Collected declaration in App Store Connect. Apple saved the Content Rights declaration. Current screenshots, pricing and release qualification remain open. [App Store record](../app-store/README.md).

**R292–R295 websites:** All seven catalogue sites link back to GlassCode Academy About. PACtrack retains GlassCode Academy attribution and The Epstein Files link. R296 removes the unrelated DJ promotion. Project previews are live, and PiDay styles are repaired. [Publication evidence](website-links-r295.md).

**R291 website:** The product, manual, support and legal pages are live at https://dj.generik.au on Glasscode. HTTPS and public-route checks pass. The site describes the development app. Fresh captures, final privacy reconciliation and full browser/device checks remain open. No app build ran. [Source and verification](website-r291.md).

Use `main` in `/Users/veland/GenErik DJ` for every test build. Work serially on short-lived `feature/` branches and merge before building. Other chats and historical working folders remain inactive.

The [project north star](../product-direction.md) guides every feature. Clean, continuous audio comes first. Immediate, fluid multi-touch control comes second. TDJ1 sets the standard for both. Features, analysis, polish and repository cleanup are subordinate to these priorities. Background work must yield before it compromises performance. [Performance acceptance](release-gates.md) requires actual A10X evidence and Erik's listening and touch checks.

**R171 integration:** The ethos consolidation and R170 natural mix review branch are merged into `main`. R171 replaces the duplicate R170 integration ID. Historical branch names and evidence remain unchanged. Signed iPad and physical acceptance remain open. See the [request ledger](requests.md).

**R169 controller catalogue:** The pinned source set produces 107 MIDI data recipes. Offline generation reproduced both JSON files. Source-reuse review, model checks and A10X acceptance remain open. [Catalogue and release gaps](controller-coverage.md#r169-complete-source-catalogue).

**R165 grid downbeat:** Tap the intended beat to move the live playhead and mark beat one. Done saves the downbeat and any phase change. No build or device check has run. [Interaction and remaining checks](grid-downbeat-r165.md).

**R162 merged candidate:** Solo adaptive playback retains human timing. Starting the second synced deck uses one-bar correction without cursor jumps. Thirty-six focused Swift checks and 13 native scenarios passed in the isolated candidate. The A10X build and acceptance remain open. [Design and results](groove-sync-r162.md). The original review is [PR 4](https://github.com/ErikVeland/GenErik-DJ/pull/4).

**R170 natural mix:** One bass-assistance implementation is consolidated on `main`. [PR 5](https://github.com/ErikVeland/GenErik-DJ/pull/5) is merged. Playback Settings retains Off, Measure only and Bass handover, with Off as the default. R162 owns groove timing. Installation and physical listening remain open. [Plan and evidence](natural-mix-r170.md).

**Build 225 (R160)** installed on the A10X, and iPadOS accepted launch. Interrupted analysis retains completed jobs, track matches and review warnings per pass during the app session. Ten focused tests passed, including resume after 3402 jobs. Check continued progress during Mac transfers, audio and touch. Full app restarts still check saved results again. Physical acceptance remains open. [Build record](../testing/builds/225.json).

**R156 library run:** Four signed Mac workers process the frozen iPad inventory and upload results automatically. Build 224 is installed on the iPad and Duo. The iPad snapshot contains 733 exact Mac deep results. All 940 protected grids checked retain their timing. The Duo is locked, and the iPhone is unavailable. The remaining full library follows after iPad processing and receipt. Processing, all-device delivery and live acceptance remain open. [Run and evidence](library-analysis-r156.md).

Preserve the TDJ1 touch workflow. Phone front-screen changes must not replace the iPad or Duo inside layouts.

**Build 219 (R159)** installed on the A10X, and iPadOS accepted launch. Sync applies retained downloads before network transfer and fetches before uploading. Both sync modes have deadlines. Newer same-version analysis takes priority while manual preparation stays protected. Fourteen focused host checks passed. Check progress beyond 4899, cross-device receipt, audio and touch. The reported stall remains open until Erik confirms recovery. [Build record](../testing/builds/219.json).

**Build 218 (R157/R158)** installed on the A10X, and iPadOS accepted launch. MIDI and preparation setup now have dedicated pages. The Library icon opens the full browser height from hidden or partly open states. All 261 focused panel checks passed. Check page navigation, imports, controller mapping, audio and touch. [Scope and evidence](settings-r154.md#r157-and-r158--detail-pages-and-library-opening).

**Build 217 (R154)** installed on the A10X, and iPadOS accepted launch. Settings now has six task groups. The deck utility panel separates live controls from lasting preferences and labels their scope. Check navigation, live adjustments, saved choices, audio and touch. [Scope and remaining refinements](settings-r154.md).

**First on A10X (R155).** Test two decks in Mix mode with the original Z1. Start with crossfader return, then load a long unanalysed track while the other deck plays. Defer four decks and live stems until the two-deck baseline holds. [Test order and acceptance](completion-programme.md#first-test-on-the-a10x).

**R139 analysis check:** The Mac app now corrects Untouched’s downbeat and Dune’s beat phase. Reference differences fell to 9 ms and 19 ms. All 180 fresh excerpts retained their scores, and all 574 earlier policy results retained playback timelines. Dune’s bar and physical device checks remain open. [Results and evidence](analysis-phase-r139.md).

**R129 analysis check:** The final Mac first pass took 129 seconds, down from 308, on the same 12 tracks. Review downbeat F1 rose from 56.22% to 57.40% on 99 new labelled recordings. The gain remains uncertain, and recovered grids require review. Erik’s reference corrections give 6/9 downbeat agreement in both baseline and final results. At that stage, Untouched and Dune remained unresolved. All 574 policy results reopened. [Results and evidence](analysis-first-pass-r129.md).

**R124 analysis check:** Key-feature preparation was about 2.9 times faster on the same 12 tracks. New versioned confidence reduced prediction error on 94 fresh rhythm excerpts. Downbeat review scores improved on prior cohorts but fell slightly on fresh validation. All 572 benchmark results and the original 12 tracks reopened. Key decisions and the 80 BPM correction stayed unchanged. Both drift fixtures remain below 2.5 ms. Full-track confidence and physical device checks remain open. [Results and limits](analysis-downbeats-r124.md).

**R118 learned key and rhythm:** The MIT key model is bundled with versioned evidence and resumable windows. Final automatic key results improved from 41/78 to 56/78 held-out matches, with 15 corrections and no paired losses. Fresh rhythm review proposals improved event scores, but confidence remains too high and full grids still require review. All 478 benchmark and 12 original-track results reopened. Both drift fixtures stayed below 2.5 ms. Duo throughput, physical iPad sharing and A10X performance acceptance remain open. [Measured results and limits](analysis-confidence-r118.md).

**R116 analysis benchmark:** The Mac app measured 378 excerpts with published human references. The external learned-key candidate improved held-out exact matches from 41/78 to 63/78. It is not enabled in normal library analysis. Rhythm testing found an automatic deep-grid regression. Policy 7 preserves first-pass timing and requires review for full-grid proposals. The separate 80/160 correction remains active. All 200 replay results and the original 12 fresh Mac results reopened. Both drift fixtures stayed below 2.5 ms. Device acceptance and production key-model selection remain open. [Measured results and remaining work](analysis-verified-r116.md).

**Build 180** installed on the A10X iPad Pro, and iPadOS accepted launch. R115 adds independent S3 C/D playback, shared Sync, four-channel mixing, recording attribution and recovery. Forty-three focused host tests passed. Physical S3 and sustained four-deck A10X acceptance remain open. [Build record](../testing/builds/180.json) · [Scope and checks](s3-native.md#r115-independent-c-and-d-decks).

**Build 179** installed on the A10X iPad Pro, and iPadOS accepted launch. R114 adds S3 headphone Preview, EXT and the stereo master meter. Twenty-five focused host tests passed. C/D playback and physical S3 acceptance remain open. [Build record](../testing/builds/179.json) · [Scope and evidence](s3-native.md#r114-preview-ext-and-master-meter).

**Build 178** installed on the A10X iPad Pro, and iPadOS accepted launch. R113 adds automatic S3 A/B controls and blue beat and amber track-end lights on the jog rings. Twenty-eight focused host tests passed. Physical S3 acceptance remains open. [Build record](../testing/builds/178.json) · [Mappings](s3-native.md).

**Build 177** installed on the A10X iPad Pro, and iPadOS accepted launch. R112 adds S2 Mk3 Shift+Browse eject, Move loop roll and headphone GRID ticks. Thirty-four focused tests passed. This build also includes the R111 dark launch screen. Physical S2 Mk3 acceptance and cold-launch appearance remain open. [Build record](../testing/builds/177.json) · [Mappings](s2-mk3-native.md#r112-eject-loop-roll-and-grid-metronome).

**Build 175** installed on the A10X iPad Pro, and iPadOS accepted launch. R110 maps S2 Mk3 browse, load, Samples, FX, Grid and MIC. Seventeen focused tests passed across 20 cases. Physical S2 Mk3 acceptance remains open. [Build record](../testing/builds/175.json) · [Protocol and scope](s2-mk3-native.md).

**Build 173** installed on the A10X iPad Pro, and iPadOS accepted launch. R108 adds native S2 Mk3 deck and mixer controls and blue beat and amber warning lights on pad 8. Thirty-five focused host tests passed across 41 cases. Physical S2 Mk3 acceptance remains open. [Build record](../testing/builds/173.json) · [Protocol and scope](s2-mk3-native.md).

**Build 172** installed on the A10X iPad Pro, and iPadOS accepted launch. R98 adds a detailed waveform and overview to the full-height editor. The edit cursor sets placement. Split Section and Add Landmark stay above the edit lists. Erik checks placement and layout. [Build record](../testing/builds/172.json).

**Build 171** installed on the A10X iPad Pro, and iPadOS accepted launch. R107 restores support for earlier key history. The fixed reader reopened all 5,799 tracks in the copied iPad library and preserved the file hash. Erik checks that the decks and library appear. [Build record](../testing/builds/171.json).

**Build 170** installed on the A10X iPad Pro, and iPadOS accepted launch. R106 gives the Z1 a brighter blue hit and a curved fade through each beat. Thirty-one focused host tests passed. Erik checks the physical pulse, audio and touch. [Build record](../testing/builds/170.json).

**Build 169** installed on the A10X iPad Pro, and iPadOS accepted launch. R98 moves the sections editor to a filled bookmark before Settings and opens it at full iPad height. Sync and Grid, the loop controls, and the utility strip each have a shared border. Erik checks the layout and controls. [Build record](../testing/builds/169.json).

**Build 168** installed on the A10X iPad Pro, and iPadOS accepted launch. R105 holds the source cursor during starvation and returns to the live beat when samples refill. The other deck and master clock keep running. Six focused host tests passed across nine cases. Physical recovery remains open. [Build record](../testing/builds/168.json) · [Refill checks](source-starvation-recovery.md).

**Build 167** installed on the A10X iPad Pro, and iPadOS accepted launch. R104 detects a stalled renderer even without a route notification. The monitor can rebuild output while preserving deck positions and Sync. Ten focused host checks passed. Physical output recovery remains open. [Build record](../testing/builds/167.json) · [Stall detection and limits](output-stall-recovery.md).

**Build 166** installed on the A10X iPad Pro, and iPadOS accepted launch. R102 starts Music playback before saving waveform data. Six focused host checks passed. Erik checks audible start time while the waveform is still loading. [Build record](../testing/builds/166.json).

**Build 165** installed on the A10X iPad Pro, and iPadOS accepted launch. R101 keeps library analysis warnings read and adds a fresh unread warning when the affected track loads. Erik checks the badge and notice order. [Build record](../testing/builds/165.json).

**Build 162** installed on the A10X iPad Pro, and iPadOS accepted launch. R99 requests iPadOS alert protection for call banners. A host probe also reproduced a silent hold after a short clip release. Check call banners with Silent Mode off. [Build record](../testing/builds/162.json) · [Remaining gaps](system-audio-interruptions.md).

**Build 161** installed on the A10X iPad Pro, and iPadOS accepted launch. R98 puts the utility button at the waveform's left edge and opens the strip to its right in one row. Freeze, Cues and Flux use icons. The loop selector shows the beat count. Erik checks the layout and touch controls. [Build record](../testing/builds/161.json).

**Build 158** installed on the A10X iPad Pro, and iPadOS accepted launch. R91 raises the preview strip from 24 to 60 points when the deck has room. Erik checks strip size and drag precision against TDJ1. [Build record](../testing/builds/158.json) · [Preview workflow](preview-strip-navigation.md).

**Build 157** installed on the A10X iPad Pro, and iPadOS accepted launch. R95 restores Music loading when old app audio copies are missing. A fresh refresh removes records with no available local source and repairs records with playable Music audio. Load failures appear on the deck and block Play from restarting the previous track. Twelve initial focused host tests and six follow-up tests passed. The actual Hannah audio with saved iPad metadata passed on the final source. Build 156 was stopped before installation to include Erik's cleanup request. Physical loading, cleanup, audio and touch acceptance remain open. [Build record](../testing/builds/157.json) · [Cause and checks](track-source-recovery.md).

**Build 160** installed on the A10X iPad Pro, and iPadOS accepted launch. R97 selects original Z1 main and headphone outputs automatically. The Z1 routing controls show Automatic. Nine focused host checks passed on the signed source. Headphone listening, real port detection, reconnect and A10X acceptance remain open. [Build record](../testing/builds/160.json) · [Routing contract and checks](z1-audio-routing.md).

**Build 159** installed on the A10X iPad Pro, and iPadOS accepted launch. R96 retains mixer and effect values under queue pressure, retries gesture release and preserves Sync during output recovery. Eleven focused host tests passed across thirteen cases. Physical Z1 routing, listening and touch acceptance remain open. [Build record](../testing/builds/159.json) · [Audit and verification](reliability-audit-155.md).

**R96 reliability audit:** Build 155 had blocking control-delivery gaps. Three focused cases reproduced silence after channel/master volume return and a waveform release that remained held. Output-change recovery and current-source A10X performance qualification also remain open. No app or device change was made in this audit. [Findings and evidence](reliability-audit-155.md).

**Build 155** installed on the A10X iPad Pro, and iPadOS accepted launch. It came from committed `main`. R90 retains the latest Z1 crossfader position under queue pressure. R91 preserves preview-window contact and grid-aligned beat taps. R92 retains waveform drawings and pauses optional whole-track work during performance. Eighteen combined host tests passed across nineteen cases. Earlier R89 playhead and R93 Sync fixes remain included. Physical acceptance of all five live-test issues remains open. Build 154 was rejected after concurrent source changes and was not installed. [Build record](../testing/builds/155.json) · [Long-track changes](live-waveform-continuity.md) · [Preview workflow](preview-strip-navigation.md) · [Crossfader checks](z1-crossfader-continuity.md).

**R109 adaptive fix:** The release Mac app reduced the drift-fixture error at beat 120 from 2990.862 ms to 1.474 ms. Maximum error across all 128 beats was 2.493 ms. Adaptive downbeats now use the map’s own beat times. Twenty focused tests passed across 56 cases. The same 12 music files retained their tempo and key results, and all 164 model windows matched R103. Erik confirmed that the Traktor bar for “99 Problems” is one beat early. GenErik’s independent bar choice agrees with his correction. Newer analysis and manual preparation remain protected. [Results, versions and remaining checks](analysis-adaptive-r109.md).

**R103 accuracy check:** The release Mac app repeated the same 12 files. Against nine saved references, tempo agreement improved from 8/9 to 9/9 and exact key agreement from 5/9 to 6/9. Downbeats remain 4/9. The 80 BPM correction leaves the downbeat unresolved. Combined analysis took 422.70 seconds, compared with 418.24 seconds before. Thirty-seven focused tests passed across 46 cases. A pre-existing adaptive drift failure remains open. [Results, versions and remaining work](analysis-accuracy-r103.md).

**R94 Mac check:** The release Mac app analysed 12 tracks with 78.23 minutes of audio. Fresh first-pass work took 310.24 seconds. The additional deep pass took 108.00 seconds. All 164 deep windows completed, and all 12 saved results reopened unchanged. Against nine compatible saved references, final agreement was 8/9 for tempo, 7/9 for beat phase, 4/9 for downbeat and 5/9 for key. Deep analysis improved some timings but did not change those aggregate counts. These references are not human ground truth. No iPad or Duo action was part of this check. [Results, source and limits](mac-analysis-audit.md).

**Build 153** is signed and ready from committed `main`. R88 adds full-track Beat This final0 analysis, versioned window checkpoints and automatic private iCloud result sharing. All matching groups finish before deep work. Deep analysis waits for external power and idle performance controls. Model upgrades declare their benefit and preserve usable preparation until replacement evidence passes. Forty-one focused host tests passed before the final review-notice change. Five follow-up tests passed on the final source. Three real tracks completed the full path, and interrupted analysis resumed to the same result. The Duo install failed because its trusted device connection was unavailable. The iPad received these changes with build 155. Actual Duo throughput, cross-device transfer and A10X live acceptance remain open. [Build record](../testing/builds/153.json) · [Engine contract and verification](tiered-analysis.md).

**Build 151** installed on the A10X iPad Pro, and iPadOS accepted launch. R93 retains Sync until explicitly disabled. Stops park on the grid. Starts, seeks, cues, gesture releases, vinyl resume and loop transitions restore beat alignment. Streamed preparation follows the same positions. Forty-two focused host tests passed across fifty-nine cases. Erik checks two-deck alignment, audio continuity and touch response with the Z1. R89 and R93 await physical acceptance. R90–R92 remain open. [Build record](../testing/builds/151.json) · [Sync contract and checks](persistent-sync.md).

**Build 149** installed on the Duo. R88 checks the whole library for beats and key before structure analysis. Automatic structure work waits for external power and suitable thermal state, then resumes from saved results. Ten focused tests passed across fifteen cases. Build 153 adds deep ML profiles and automatic sharing, but its Duo installation failed. The iPad moved to build 155. [Build record](../testing/builds/149.json) · [Approved policy and rollout](tiered-analysis.md).

**Build 150** installed on the A10X iPad Pro, and iPadOS accepted launch. R89 starts the waveform at the file beginning, follows ready and playing audio, and rejects stale playhead positions during a reload. Nine focused host tests passed across twelve cases. Erik checks load/reload position and playback. Build 144 live testing confirmed original Z1 operation and custom lights, but found five blocking issues. Crossfader silence, preview-strip feel and long-track flicker remain open as R90–R92. The R93 Sync candidate is in build 151. [Build record](../testing/builds/150.json) · [Live-test feedback and transport contract](live-test-144.md).

**TestFlight build 147 (0.1.0)** uploaded from committed main with Xcode 27.1. Apple completed processing. The build shows Ready to Submit, and its test notes are saved. R86 adds explicit private iCloud preparation sync and next-launch recovery. The CloudKit schema is deployed to Production. Thirteen focused Swift tests and four release-tool tests passed. Device sync, restoration and A10X audio/touch acceptance remain open. The iPad is now on build 155. [Build record](../testing/builds/147.json) · [Test steps](cloudkit-testflight.md).

Erik handed R87 to the “Choose analysis data sync” chat on 8 November 2026. The implementation is merged and pushed. Continue from build 148 feedback. TestFlight build 147 does not include R87.

**Build 148** installed on the Duo, and iOS accepted launch. R87 adds a Float16 Beat This model and foreground CPU + Neural Engine execution on capable iOS devices. Six focused tests passed across seven cases. The original A10X CPU model remains. Actual Duo throughput, musical accuracy and playback checks remain open. [Build record](../testing/builds/148.json) · [ML audit and rollout](neural-analysis.md).

**Build 144** installed on the A10X iPad Pro, and iPadOS accepted launch. R83/R84 add amber warnings every four beats at 30 seconds remaining and every beat at 10, plus a subtle blue beat pulse. Filter/FX actions remain unchanged. Twenty-one focused tests passed across 24 cases. Physical light timing, brightness, control and audio checks remain open. [Build record](../testing/builds/144.json) · [Test steps](../testing/controller-test.md).

**Build 143** installed on the A10X iPad Pro, and iPadOS accepted launch. R85 runs both analysis passes for shorter tracks before mixes over 19 minutes. Eight focused tests passed across 15 cases. Saved results are reused. Erik checks phase 2 progress and playback. R83/R84 lights follow in build 144. [Build record](../testing/builds/143.json).

**Build 142** installed on the A10X iPad Pro, and iPadOS accepted launch. R82 adds the native Z1 accessory session, calibration, direct controls and light feedback. Native discovery is on by default. Thirteen focused host checks passed. Physical Z1 and A10X performance acceptance remain open. [Build record](../testing/builds/142.json) · [Protocol evidence](z1-native-accessory.md) · [Test steps](../testing/controller-test.md).

**Build 140** installed on the A10X iPad Pro, and iPadOS accepted launch. Erik released the analysis hold for R81. Controllers now shows the first Z1 connection test and shares MIDI, accessory and audio details. Direct iPad Z1 accessory control remains unimplemented. Physical input and routing checks remain open. [Build record](../testing/builds/140.json) · [Test steps](../testing/controller-test.md).

**Build 139** installed on the Duo, and iOS accepted launch. R80 releases audio hash buffers after each chunk. The iPad analysis was left running for that update. [Build record](../testing/builds/139.json).

**Build 138** installed and launched on the A10X iPad Pro after Erik released the hold. Beat This uses up to 90 seconds on long mixes and requires a supported opening downbeat. Speed, accuracy and playback checks remain open. [Build record](../testing/builds/138.json).

**Build 137** installed and launched on the A10X iPad Pro. Pass 1 reports Traktor grid only, key only and both separately. [Build record](../testing/builds/137.json).

**Build 136** installed on the A10X iPad Pro, and iPadOS accepted launch. [Build record](../testing/builds/136.json). R76 adds the first measurement increment from Erik's analysis optimisation audit. It records stage timings, source/cache paths and interrupted attempts. Musical decisions remain unchanged. The [rollout record](analysis-optimisation.md) lists measurement limits, report commands and the remaining corpus, A10X and Traktor comparisons.

**Build 135** installed and launched on the A10X iPad Pro. Pass 1 logs reuse, fresh analysis and failures every 100 checks and when the pass stops. [Build record](../testing/builds/135.json).

**Build 133** installed and launched on the A10X iPad Pro. Pass 1 reuses validated Traktor grids and keys. A file path or date change alone does not mark audio as changed. Erik checks Pass 1 speed. [Build record](../testing/builds/133.json).

**Build 134** installed and launched on the A10X iPad Pro. The app keeps the screen awake during foreground analysis on external power. Erik checks Auto-Lock during and after analysis. [Build record](../testing/builds/134.json).

**Build 131** installed and launched on the A10X iPad Pro. The analysis badge shows the current pass and its song count. [Build record](../testing/builds/131.json).

**Build 132** installed and launched on the A10X iPad Pro. The information dropdown shows Music library notices and includes Mark all as read. Erik checks the unread badge. [Build record](../testing/builds/132.json).

**Build 130** installed and launched on the A10X iPad Pro. The battery icon shows a bolt while charging. It turns orange below 20% and red below 10%. Erik confirmed that the bolt follows plug and unplug events. Library analysis reached 504 of 11918 checks. Erik reported slower analysis than original Traktor. [Build record](../testing/builds/130.json).

**Build 129** installed and launched on the A10X iPad Pro. All Songs opens on the left. The deck shortcut opens Recommendations on the right. Erik checks both entry points. [Build record](../testing/builds/129.json).

**Build 128** installed and launched on the A10X iPad Pro. Erik confirmed the master tempo reset. Library analysis paused at 389, then restarted at 14:37 Brisbane time after deck analysis finished. [Build record](../testing/builds/128.json).

**Build 124** came from `main` at `a7acf07d9`. The A10X iPad Pro launched the new analyser and saved a 71.0058 BPM grid for 3CAG. All 56 reference bars are within 20.5 ms of the fitted grid. The iPad kept the manual grid and key and saved sections and automatic cue candidates. [Build record](../testing/builds/124.json).

The Duo test scope for **build 149** covered first-pass ordering, unplug and reconnect behaviour, and playback. [Build record](../testing/builds/149.json).

Duo **build 126** came from `main` at `c4202fbe8`. It saves the beat grid and key before it analyses structure and automatic hot cues. On the Duo, the first check advanced the counter to 1 of 376 after the 13-second “Catchphrases”. The queue resumed after reconnecting and had 88 saved matching results at the last reachable check. [Build record](../testing/builds/126.json).

**Build 127** is signed and ready. The deck flag controls cue visibility. The battery icon follows the reported level, shows full at 100% and turns red below 10%. [Build record](../testing/builds/127.json).

**Build 125** is signed and ready to install. It adds background library analysis on supported systems. The test iPad and Duo were unavailable. Verify system scheduling and playback on the devices. [Build record](../testing/builds/125.json).

Build 114 was profiled on the actual A10X with two playing decks, five active FX slots, recording and the existing read-only analysis comparison. The steady run used 25.8 seconds of main-thread CPU in 30 seconds, with a mean 28.4 FPS. The combined run used 36.8 seconds in 45 seconds, with estimates from 21 to 60 FPS. The 116.2-second stereo AIFF saved successfully, and the comparison completed 120 songs. Erik reported no obvious problem during the first listening/touch run. Instruments exposed no client audio I/O events, so no deadline or underrun count is claimed.

R50 remains open for the same-workload A10X comparison of the latest installed build and direct audio timing checks. Normal automatic analysis still pauses during playback. Temporary UI automation was removed, and the earlier FX settings and comparison report were restored. Evidence, symbols, recordings and failed attempts remain under ignored `TestBuilds/r50/build-114/`. R51/R52 UI changes remain included, with their checks under `TestBuilds/r51/` and `TestBuilds/r52/`.

R48 is recorded in [the cleanup report](../maintenance.md). The stem model, original media, private candidates and failed evidence remain preserved.

- [Requests](requests.md) retain every request ID and remaining work.
- [Testing](../testing/README.md) defines the single-change iPad loop.
- [Release gates](release-gates.md) separate build evidence from real-setup acceptance.
- [Known issues](known-issues.md) record unresolved limitations.
- [Completion programme](completion-programme.md) lists unfinished product work.
- [History](../history.md) locates archived designs, coordination metadata, logs and captures.

No full-session A10X or gig-readiness claim follows from compilation or launch. Historical private-source reconciliation remains open under R19.

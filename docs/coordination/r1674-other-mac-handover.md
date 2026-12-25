# GenErik DJ · Handover to the other Mac

## Start here

**Development is paused.** Erik owns the next test and decides when to lift the iPad, delivery and cloud holds. Keep one Mac responsible for active development. Use GitHub `main` as the consolidated source. This handover covers the work from the [original R1235 transfer](r1235-mix-handoff.md) at `263fe4e4` through the [A10X booth checklist](r1673-a10x-load-handover.md) at `cc16e277`.

The next acceptance test is the **64-minute R1235 mix on the 2017 A10X iPad Pro with the original Z1**, alongside TDJ1 1.6.8.67. The latest recorded signed iPad test install is **build 433** from `2d884f25`. Its install record predates the final Mac Load changes. Confirm the actual build in **Settings → About** before a test. [Build 433 record](../testing/builds/433.json)

The sustained Mac replay kept the playing deck sample-exact. Early Cue exceeded its deadline throughout. The original reported 13-second freeze, current-source physical feel and eight-hour set remain open. Keep audio continuity, touch response and waveform readability as separate observations. [Product direction](../product-direction.md) · [Performance acceptance](release-gates.md)

## Set up the checkout

Open the existing GenErik DJ checkout on the other Mac. If you need a clone, use the [GitHub repository](https://github.com/ErikVeland/GenErik-DJ). Check for local changes first. Preserve changes and investigate any divergent history before updating `main`.

```sh
git status --short --branch
git fetch origin main
git switch main
git merge --ff-only origin/main
git merge-base --is-ancestor cc16e277 HEAD
git log -1 --oneline
```

Use the [working rules](../../AGENTS.md), [architecture](../../ARCHITECTURE.md) and [numbered iPad test loop](../testing/README.md). After Erik resumes work, make one focused change on a short `feature/` branch. Merge the verified change into `main` before a signed test build. Keep the saved app, symbols and result tied to that build.

## Work completed

The table gives the changes to carry forward and the conditions that establish each result. The [request ledger](requests.md), [current work index](README.md) and [Git comparison](https://github.com/ErikVeland/GenErik-DJ/compare/263fe4e4...cc16e277) give the item-by-item record, including diagnostics and archived trials.

| Area | Result to carry forward |
| --- | --- |
| Physical iPad baseline | Erik reported a clean paired two-deck mix on build 377 with TDJ1 and the original Z1. Later feedback accepted the FX drawers and Deck B waveform visibility through Play and Pause. The later signed build records include Load contact, cover-origin selection, analysis Resume and browser convenience changes. Verify those workflows on the build under test. [Paired mix](completion-programme.md#r994-two-deck-transition-against-tdj1) · [Build history](../testing/builds/) |
| Browser dismissal and Load | The retained playlist selection advanced first audible Cue by 11–18 ms in both immediate-reply Mac comparisons on the build 427 source. Keep the scoped browser observation and the clipped playlist selection. Leave the Songs dismissal on its existing path. [Scoped observation](r1280-browser-dismissal-observation.md) · [Playlist dismissal](r1481-partly-open-playlist-dismissal.md) · [Songs comparison](r1604-clipped-songs-selection.md) |
| Waveform drawing | Guards on equal layer writes shortened the worst repeat display gap by 1.06–7.91 ms in all six Mac comparisons. All 22 capture pairs matched pixel for pixel. Keep these guards and the existing loop Canvas. [Layer writes](r1510-waveform-layer-writes.md) · [Loop render decisions](r1600-verified-load-work.md#why-the-trials-stayed-archived) |
| Waveform handoff and saved preparation | Keep the matching preview through source opening and transfer its raster window to the loaded deck. Across browser heights all 12 repeats reused every visible strip. The slowest repeat exact raster mounted 6.55–20.99 ms sooner across four Mac pairs. Alternating real recordings verified that each deck gets its own pending bins, full waveform, rhythm, grid and saved arrangement. [Height reuse](r1645-waveform-reuse-across-browser-heights.md) · [Alternating loads](r1670-mixed-preparation-replay.md) · [Held source](r1671-alternating-pending-waveforms.md) |
| Cold Music export and library contention | Exact replacement verification saved 1.59–1.61 seconds to Ready in the same-clock Mac case. Journalled relinks saved 2.13–2.23 seconds in a separate export case. Background staging cut registration during a managed audio import from 2.49–2.59 seconds to 27–31 ms. The held library queue replay still loaded the prepared waveform and transport while the queue was held. [Exact check](r1599-same-clock-export-check.md) · [Relink journal](r1592-journal-music-relinks.md) · [Managed import](r1634-audio-import-persistence.md) · [Held queue](r1642-mounted-library-contention.md) |
| Audio continuity and memory | Across 192 mounted real-mix Mac loads, the peer matched 11,798,016 stereo frames and all 4,251 checked headphone buffers after the fade. Each load restored the expected preparation. Over 246 seconds, the median physical footprint fell from 469.26 to 455.85 MiB across the warm windows. Every early Cue exceeded 16.67 ms. The slowest took 58.15 ms. [Sustained replay](r1647-sustained-mounted-playlist.md) |
| Pool matching and offline preparation | The private Mac copy reopened with full generation 14 rhythm for 6,034 of 6,036 recordings. The 17 recovered recordings reopened offline with their saved grids, full waveforms, 1,593 sections and 136 eligible cues. Seven original MP3s reproduced both archived identities through verified decoder-boundary recovery. A recovery fix restored three independent arrangements while preserving a failed rhythm reply and its retry. [Recovery](r1456-consolidated-rhythm.md) · [MP3 boundaries](r1238-mp3-boundaries.md) · [Independent arrangements](r1646-mixed-preparation-page.md) |

## Findings that should guide the next change

- **The main wait comes after browser dismissal.** In the sustained Mac replay, dismissal itself took at most 0.132 ms. Both host layouts finished before Cue and opening result receipt in all 192 ordinary loads. In 159 loads the Cue budget had already expired before first layout. Profiles at both heights place the work largely in the scheduled SwiftUI update. They identify the interval for the next trace. [First graph update](r1669-immediate-dismissal-trace.md) · [Sustained phase timings](r1647-sustained-mounted-playlist.md)
- **Measure source delivery and display separately.** The transport asset was ready before the full waveform mounted in all 208 checked Mac loads. The main thread received it after the mount in 207. Measure the preview, exact waveform, source result receipt, transport commit and audible Cue as separate events. [Handoff timing](r1668-waveform-handoff-timing.md)
- **The long hold reproduced a restore gap on the Mac.** In R1671 the held mix reached Ready before its saved sections and cues appeared. The timed recheck saw them by 31.79 ms after commit. The archived R1672 candidate cut a focused duplicate read from two to one and passed its own long-hold check. Both expanded comparisons had slower first Cue, and all 64 ordinary Cue responses exceeded the limit. Keep the `main` implementation. The cause of the device freeze remains open. [R1671](r1671-alternating-pending-waveforms.md) · [R1672](r1672-arrangement-read-restart.md)
- **Preserve the whole gesture when comparing changes.** The faster picker, list and layout variants, loop redraw changes and Load knob changes each had downstream regressions. A repeatable gain must hold in the mounted gesture with exact peer audio and preparation. Use matched first loads and slowest repeats at both heights, reverse the order and check same-build variation. Keep the 16.67 ms Cue gate and the original audio block settings. [Archived trials and criteria](r1600-verified-load-work.md) · [Same-build controls](r1536-replay-repeatability.md)

For the next trace, use [BrowserView](../../Replica/Sources/TDJInterface/BrowserView.swift), [NativeMusicModel](../../Replica/Sources/TDJInterface/NativeMusicModel.swift), [ArrangementModel](../../Replica/Sources/TDJInterface/ArrangementModel.swift) and [MixReplayTests](../../Replica/Tests/TDJInterfaceTests/MixReplayTests.swift) as entry points. Start with the existing markers before adding probes.

## What remains and recommended order

| Priority | Next action and exit evidence |
| --- | --- |
| 1. Paired A10X Load | After Erik lifts the hold, run the [booth checklist](r1673-a10x-load-handover.md) on the same iPad, Z1 and audio in both apps. Keep the four-second loop on Deck B while loading the mix to Deck A. Run both browser heights where available. Check first load and repeat, listening and touching during Load. Record the build, video and performance report. If it freezes, capture the exact action, timings, master and headphones separately, and the matching Instruments trace or `.ips` if available. |
| 2. Remove the first measured blocker | Use the physical result to choose the next change. If the hold continues and Erik resumes Mac work, use the existing profiles to isolate one operation after dismissal and before first layout. Check post-layout Cue and source receipt too. Remove duplicate work at its source. Keep the current rendering and Load order until a trace identifies a change with a measurable benefit. Repeat the full mounted gesture before handing back. [Verified control](r1600-verified-load-work.md#next-check) |
| 3. Finish the pool audit with the right source files | The 142 transferred files supplied no exact substitute for the **904 missing originals** or either of the **two unresolved recordings**. Use the saved source list to locate the authorised originals on the other Mac. Match decoded identity, sample rate, channels and boundaries before adopting any result. Check registration, lookup, download, validation, adoption and offline reopen separately. Audit full rhythm, waveform, arrangement and actionable cues separately, with corrected grids, keys and manual cues protected. Leave live adoption and bulk changes behind the hold. [Missing source audit](r1648-transfer-audio-alias-audit.md) |
| 4. Qualify performance and endurance | On the final signed source, check physical Sync entry, scratch and loop gestures, frame pacing, route recovery, recording and tracklist. Follow with a representative rehearsal and the eight-hour set on the A10X. Retain the performance report, recording, memory and thermal history and any interruption evidence. Require zero audio faults, missed controls and visible stalls. [Physical coverage](completion-programme.md#remaining-device-coverage) · [Release gates](release-gates.md) |
| 5. Close public 2.0 gates | Finish the source-bound fidelity review. The dated build 382 audit records 16 matches, seven differences and 17 unverified cases. Qualify rekordbox, Traktor Pro and Serato in disposable libraries. Prove both directions on the same existing entries after each exact vendor version restarts. Verify writable iPad provider access and recovery. Keep Serato edits tag-only with encoded audio unchanged byte for byte. Obtain Erik's final release approval after the physical, fidelity and vendor gates pass. [Frozen audit](fidelity-1.5.1.md#16-december-build-382-source-benchmark) · [Vendor acceptance](external-library-sync-2.0.md#acceptance) · [Public release gates](handover-2.0-rc6.md#public-release-gates) |

Prioritise the paired Load and its first repeatable fault over more speculative picker, spring or renderer trials. Keep broader feature and controller work behind the two-deck performance gate. [Deferred scope](completion-programme.md#deferred-work)

## Private transfer and replay inventory

GitHub carries the code, request history, build records and written evidence. Bring the following private assets across separately. Keep the recorded copies and verify their manifests before use. Keep raw audio, Music library data, private logs, symbols and device captures in authorised private storage.

| Asset or archive | What the other Mac needs |
| --- | --- |
| **GenErik DJ Private R1235** | The authorised 64-minute mix, the peer recording *Calling Africa*, copied workspace, saved preparation and the transfer manifest. Use the same file identities for the replay. Preserve the original workspace. [Transfer contents and original setup](r1235-mix-handoff.md) |
| `TestBuilds/r1572`, `r1670`, `r1671`, `r1672` | Prepared fixtures, archive digests, settings and paired replay reports. Keep the failed long-hold logs and the archived R1672 patch. The runners use `TestBuilds/r1439/no-network.sb` and `TestBuilds/r1449/run-offline-exec.zsh`. For a new run, use a copy of the runner with a fresh output path. Run it from the checkout root. |
| `TestBuilds/r1646`, `r1647`, `r1669` | Sustained replay receipts, timing and memory samples, and the two Time Profiler traces. The R1647 runner uses the R1646 executable and `TestBuilds/r1260/memory-sample`. The historical R1232 iPad traces belong with the original transfer evidence. This checkout has the R1232 report and lacks its local trace directory. [R1232](r1232-display-stages.md) |
| `TestBuilds/r1238`, `r1425`, `r1456`, `r1470`, `r1648` | Identity proof, offline workspace and arrangement readback. Start missing-source work with `r1648/remaining-source-pairs.json` and `r1648/unresolved-recordings.json` within `TestBuilds`. Use the recorded hashes and full source identities. |
| Signed iPad app and symbols | Retrieve the signed build that ran and its matching `.dSYM` before analysing a device trace. The build 433 app, log and symbols are absent at the recorded paths in this checkout. Locate them on the Mac that built it. This checkout has the historical builds 394 and 395 archives. Use the numbered build record to verify any saved rollback. [Build 394](../testing/builds/394.json) · [Build 395](../testing/builds/395.json) · [Build 433](../testing/builds/433.json) |

Some manifests and replay settings refer to the sending Mac's absolute paths. Check or remap paths in a working copy. Keep original hashes, settings, logs and binaries for comparison. Rebuild the scoped Mac replay against the recorded source and local Xcode if the saved executable cannot run. Use a synthetic fixture only as a separately labelled check. Keep device and vendor writes out of offline verification.

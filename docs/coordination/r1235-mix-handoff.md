# GenErik DJ · Handover to the second Mac

21 December 2026 · R1235 · Application source e2a308ab8

For the return handover, use the [current source, results and private transfer inventory](r1674-other-mac-handover.md).

**The goal is paused. Keep the iPad untouched until Erik returns.** Leave sync, delivery, recovery and pool campaigns stopped. No device build or install occurred during this handover. Work from local copies. Keep one Mac responsible for changes at a time.

The target is an eight-hour set on the 2017 A10X iPad Pro with TDJ1's audio continuity, touch response and waveform clarity. Erik reported a clean paired Z1 transition on build 377 and TDJ1. No sustained run establishes parity. Audio faults, visible stutter and late or missed touches each block acceptance.

## Start on the second Mac

The transfer includes an incremental Git bundle. Its base is d26fba1eebb95d1c6eb28890f08e523d6131708b. Use a clone that contains that commit. Keep local edits and divergent commits. In the unpacked directory, verify the files and record the bundle path.

```sh
shasum -a 256 -c SHA256SUMS
bundle="$PWD/main.bundle"
```

In the same shell, change to the project directory. Run these checks. Stop if the tree has changes or verification fails. Obtain missing base history from the project repository before retrying.

```sh
git status -sb
git bundle verify "$bundle"
git fetch "$bundle" refs/heads/main:refs/remotes/handoff/r1235
git log -2 --oneline handoff/r1235
git diff --exit-code e2a308ab8 handoff/r1235 -- Replica
```

Expect R1235 above R1234. Compare local main with the imported branch. If local main is its ancestor, switch to main and run `git merge --ff-only handoff/r1235`. Preserve divergence for review. Read AGENTS.md, docs/coordination/README.md, requests.md in that directory and docs/testing/README.md. Assign the next free request ID. Use a short feature branch and merge each verified change into main.

The bundle carries tracked history since the base. Private TestBuilds files, Music assets and device containers stay on the first Mac. For exact repeats, arrange a private copy of the R1177 retained fixture, R1231 scripts and logs, R1233 inputs and R1229 helper. Check file digests and local paths before use. Without them, label synthetic tests separately. Start with this focused Mac check from the repository root.

```sh
swift test --package-path Replica --no-parallel --jobs 2 --disable-automatic-resolution --filter 'pendingMusicDetailRejectsOutgoingTouches|loadedDeckReadsSavedCuesWhileLibraryFilesAreBusy'
```

## Where the screen stalls

[Saved device traces](r1232-display-stages.md) show two windows. On 416 the expanded browser added a median 99.71 ms to the first callback compared with the closed browser. Run order could affect this estimate. Expanded selection to callback fell from 145.90 ms on 416 to 118.89 on 417 and 98.94 on 418. The longest load gap on 418 was 108.32 ms. Three loads also showed gaps around waveform handoff.

On the worst 418 load, main thread 259 published pending state at 0.36 ms. Mount followed at 48.86 and the next display callback at 101.15. Music received its request at 101.36. Worker 79875 started decoding at 129.85. Worker 84755 finished the preview at 170.01. The main thread mounted the waveform at 207.47 and committed transport at 282.49. A callback cannot establish when pixels appeared or sound began.

Investigate browser dismissal, layout and display work first. Keep source opening and file work independent of UI updates. A separate 409 load took about 16.4 seconds to commit. About 15.36 seconds elapsed from the registration request to the deck load request. The trace showed the library saving history during the replay. The worst display gap on that load was about 174 ms. The reported 13-second screen freeze still lacks a matching trace. Keep stress cleanup outside the real selection interval.

### What changed on the Mac

- [R1227](r1227-saved-cues.md) moved saved arrangement reads off the busy library file queue. Holding the old queue reproduced missing cues. The separate queue restored 168 sections and eight cues with the same hold.
- [R1228](r1228-section-header.md) stopped the header from following the other deck. Long gaps fell from 16 to 11 per 192 loads. Two late cues remained.
- [R1231](r1231-waveform-handoff.md) draws the pending opening once at default zoom. Median repeat drawing CPU time fell from 2.16 to 1.04 ms.
- [R1234](r1234-waveform-contact.md) rejects a contact that spans a new Music selection. A stale touch previously moved the outgoing playhead by one second. All 26 targeted Mac cases passed. Physical touch remains open.

### Latest comparison

R1235 replayed the R1231 control 7f56e100f and revision 362113270. The private logs are in TestBuilds/r1231 under runControlCycle3early17 and runOpeningCycle3early17. Each run loaded the same 64-minute mix 48 times. A simulated headphone cue on B was due at 4, 12, 20 or 28 ms. Times below are milliseconds.

| Mac measure | Control median | Revised median | Control worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Due to cue handler | 5.50 | 3.55 | 10.72 | 10.52 |
| Due to SwiftUI observation | 9.56 | 7.76 | 15.89 | 12.74 |
| Longest main queue gap per load | 14.31 | 13.51 | 18.73 | 19.50 |
| Selection to transport commit | 41.69 | 40.15 | 53.70 | 56.81 |

Each run had two gaps above 16.67 ms. The first control showed 388,443 bins and the revision showed 50 at the check. Across the 47 matching repeats the median cue response was 9.38 versus 7.74 ms. The worst gap rose from 16.87 to 18.42 ms. Keep the drawing saving. The evidence cannot establish smooth display.

The reverse order Cycle0 runs used a fixed 4 ms cue. The revised run passed. The overloaded control failed three checks. The first load showed a preview with zero sections and cues. The next load had 168 and eight while still showing a preview. On load 10 the scheduled cue preceded selection by 0.78 ms. Offline counters showed zero read misses, missing frames and I/O errors. Keep this failed run separate. The partial metrics script stopped on repeated previews. Use the raw logs.

## Next performance experiment

1. On a quiet Mac, inspect Replica/Tests/TDJInterfaceTests/MixReplayTests.swift and the private R1231 fixture script. Repeat localMixWithLoopReplay in both orders. Use the tablet history, expanded browser, hotcue pads, 6,036 recordings, 7,208 entries and 69 playlists. Loop Calling Africa for four seconds on B. Load A with playback fingerprint prefix 0ff6b5db5b1b and 171,300,286 frames. The saved analysis spans 171,303,025 frames. Keep warm and cold runs separate.
2. Trace request, queue entry, file read, cancellation and publication in ArrangementViews.swift and ArrangementModel.swift. Hold the saved file queue through the preview change. The SwiftUI task key includes waveform readiness. R1227 saw a second request cancel the first waiter. Test whether this explains the failure. Check scheduling delays independently.
3. If duplicate reads matter, share one pending read per deck, load token and audio identity. Reject stale completions. Preserve manual cues and background priority. Test a changed selection, cancellation and a held queue. Keep timing checks intact. Record cue scheduling against actual selection.
4. Profile main thread CPU and elapsed time around browser dismissal and waveform mount. Change one dependency at a time. Compare the same workload against a known good revision and isolate the first regression with a single revert. Preserve all failures, source hashes, settings and cache state.

## Why the global pool missed tracks

[The original plan](r1233-source-check.md) held 93,624 audio identities. It covered 4,495 of 6,036 distinct saved recordings. Among 6,088 registered Music entries, 4,515 matched and 4,513 already had deep rhythm. Another 1,120 entries lacked current registered identities. A plan alone proves neither server availability nor device adoption.

[Private recovery](r1230-unlisted-audio.md) brought generation 14 deep rhythm coverage to 6,034 of 6,036 saved recordings. This count excludes proof of full arrangement, waveform, cue or offline coverage. Of 911 same-path pairs, 908 differed in frame count. Three had equal lengths and different hashes. The median absolute MP3 difference was 17.41 ms. The file history cannot distinguish decoder changes from edits.

1. Repeat the interrupted seven-MP3 check on an idle Mac. Compare playback and preparation reader versions, sample rate, channels, decoded boundaries, frame counts and hashes. Check encoder delay and padding. The direct reader differed on 49 of 53 M4A openings. Use the Music playback path and the positive controls in R1233.
2. Inspect the two unresolved recordings in R1233. None of 95 candidate openings matched. Both equal-length candidates failed full hashes. Use names and paths only to find candidates. Require verified audio identity and full coverage before adoption. Preserve corrected grids, keys and manual cues.
3. Separate registration, pool lookup, verified download, adoption and local usability in the audit. Check generation, complete beat coverage, grid, waveform, arrangement and actionable cues independently. Report every exception by title. Keep results local during the hold.

## Device acceptance after Erik returns

Use tools/ipad_test.py for one incremental signed build from main in an agreed window. Record the build, source and feedback. Keep qualification separate. Compare TDJ1 and GenErik DJ with the same A10X, output route, controller, settings, cache and audio. Repeat with the emergency loop held, both screens active and the other deck playing.

Measure tap to visible pending state, worst display gap on each screen, physical touch to visible response during loading, first playable audio, transport commit and audible continuity separately. Record thread IDs and timestamps through source open and waveform handoff. Compare cold and warm loads. Check waveform attacks, quiet gaps and touch placement against TDJ1. Preserve existing deadlines. Any multi-second gap blocks release.

Outside timed playback, verify offline decoding and full preparation for the whole library. Report H&D 00 Floor Run (59), FNAF 00 Floor Run (68) and FNAF Priority Requests (25) separately. Finish with an authorised eight-hour set. Log audio faults, missed controls, worst gaps, memory and thermal trends throughout. Keep the goal open until Erik confirms the result.

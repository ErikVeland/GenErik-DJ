# GenErik DJ 1.5.1 fidelity

The reference is the original iPad Traktor DJ 1.6.8.67. Keep the signed build, its source and its acceptance evidence together.

## R994 weighted baseline for 2.0

### 16 December build 382 source benchmark

Checkout `e9dd8838` matches the application inputs for signed build 382 source `cd303403`. All 37 frozen Mac tests and six review tests passed. All 12 archived reference probe groups completed. The full two-deck replay saved 477,568 audio frames without drops. Its AIFF matched the build 377 take byte for byte. [Build 382 replay](tdj1-performance-2.0.md#build-382-full-transition-replay)

The current review records **16 matches, 7 differences and 17 unverified cases**. The matched cases account for 39.40 points. The upper bound remains 80.40% if every unverified case matches. The Z1 framing, outside-loop Hot Cue and saved-position relaunch differences repeat on the current Mac source against the retained TDJ1 evidence. The 5,996-entry NML imported and the ten sampled entries agreed. P05 still needs the original 5,999-entry reference. Keep the automated result, reviewed result and evidence hashes in `TestBuilds/r994-build-382-rubric/`. [Build 382 record](../testing/builds/382.json)

### Check the collection used for P05

The GenErik DJ iPad inbox retained a real TDJ1 NML17 collection with 5,996 entries. Its SHA-256 starts with `c5fce062`. The build 375 production reader imported and reopened every entry from a disposable Mac workspace. An independent XML comparison found no differences in native identity, duration, tempo, keys, grid positions or raw entry fields. The archive kept the exact input bytes. This check covers the collection and its stored preparation. It does not verify matched audio.

The frozen P05 case uses the 5,999-entry R843 collection with SHA-256 beginning `30fd4e00`. The benchmark previously gave full P05 credit to the recovered 5,996-entry file. It now checks that the app inspected the same bytes as the independent comparison and requires the frozen reference digest for credit. It still writes `nml-comparison.json` for a different collection. The repeated benchmark leaves P05 open and preserves the other 39 classifications. The source, comparison and saved results are in `TestBuilds/r994-p05-build-375/`. [Retained reference checksum](#14-december-build-373-source-benchmark)

On 16 December, the local copy of the R842 analysis archive contained the original checksum and comparison result. The five gzip candidates in the analysis archive and local test artefacts each had a different checksum. P05 still needs the saved TDJ1 iCloud collection or a byte-identical backup.

### 14 December build 375 source benchmark

The checkout at `4975f44c` matches the app and benchmark inputs for signed build 375 source `8c036aa2`. All 37 frozen Mac tests and six review tests passed. All 12 archived TDJ1 probe groups completed. The additional archive runs reproduced the Z1 combined-read difference, 48 live cue and source-read cases, and 96 decoded-media first starts. The build 375 Mac transition also saved all 477,568 audio frames with zero drops and matched the build 373 recording byte for byte.

The reviewed result is **16 matches, 7 differences and 17 unverified cases**. Confirmed matches account for **39.40 points**. Differences account for 19.60 points and open cases account for 41.00. The upper bound is **80.40%** if all open cases match. The nearby Hot Cue now updates the detail waveform at its next simulated display tick. Physical display pacing, touch timing and the Inspector Norse freeze remain open. The original 5,999-entry NML is still unavailable for P05. Keep the result, evidence hashes and hardware inventory in `TestBuilds/r994-build-375-rubric/`. [Build 375](../testing/builds/375.json) · [Current release gates](handover-2.0-rc6.md#public-release-gates)

### 14 December build 373 source benchmark

The checkout used for the benchmark matches the app inputs of signed build 373 source `6cc8e3d0`. All 37 selected Mac tests and 12 archived TDJ1 probe groups passed. Four further Mac checks passed across ten cases for relaunch, Z1 input and cue preparation. The archive repeated the first report in the combined length-prefixed Z1 read, sent representative outside cues to Loop In, and selected frame 0 or 5 in all 48 fresh relaunches.

The reviewed result remains **16 matches, 7 differences and 17 unverified cases**. Confirmed matches account for **39.40 points**. The upper bound is **80.40%** if all unverified cases match. The build 373 recorded mix also kept the latest Hot Cue and both audio paths running with the standard command queue full. The paired physical mix is the next performance check. [Build record](../testing/builds/373.json) · [Recorded transition](tdj1-performance-2.0.md#build-373-recorded-transition)

The original collection was absent from the recorded TDJ1 iCloud path and its equivalent under the current Mac account. The retained R842 checksum for the required 5,999-entry `collection.nml.gz` is `30fd4e008f0365408b9a22398dd5a390881281e3100106a57c5f5e0ca037abb3`. P05 remains unverified for this build. The automated and reviewed results, source identity and evidence hashes are in `TestBuilds/r994-build-373-rubric/`.

### 14 December build 370 source benchmark

Signed build 370 uses source `a08f5e1c`. All 37 selected Mac tests and 12 archived probe groups passed. The full Mac two-deck transition passed again, including the newer Hot Cue taking over when all 127 standard slots were full. Session recall and both Z1 framing checks also passed.

The review records **16 matches, 7 differences and 17 unverified cases**, the same classifications as build 369. The supported range remains **39.40% to 80.40%**. The new automatic Hot Cue regression verifies that saved sections and their new cues use the same displayed boundaries. The reviewed score and logs are in `TestBuilds/r994-build-370-rubric/`. [Signed build](../testing/builds/370.json) · [Cached cue regression](tdj1-performance-2.0.md#automatic-hot-cues-from-saved-sections)

### 14 December build 369 source benchmark

Signed build 369 uses source `2f0b2268`. All 37 selected Mac tests and 12 archived probe groups passed. The full two-deck Mac transition passed, including a Hot Cue recall while all 127 standard command slots were full. The resident and streamed session recall and the two Z1 framing checks also passed.

The review kept all 40 classifications from build 368. There are **16 matches, 7 differences and 17 unverified cases**. The rubric bounds fidelity at **39.40% to 80.40%**. The suggested downbeat now follows an edited bar in the Sections editor and when promoted to a Hot Cue. A10X acceptance and the three native vendor round trips remain open. The source-bound result and logs are in `TestBuilds/r994-build-369-rubric/`. [Signed build](../testing/builds/369.json) · [Marker regression](tdj1-performance-2.0.md#suggested-first-downbeat-after-a-grid-edit)

### 14 December build 368 source benchmark

| Reviewed source | Matches | Differences | Unverified | Match points | Difference points | Unverified points |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Build 363 | 16 | 6 | 18 | 39.40 | 15.60 | 45.00 |
| Build 368 | 16 | 7 | 17 | 39.40 | 19.60 | 41.00 |

All 37 selected Mac tests and 12 archived TDJ1 probe groups passed. Benchmark checkout `f81fdba7` has the same app inputs as signed build 368 source `08cedeb1`. The current review bounds fidelity at **39.40% to 80.40%**. The match score stays at 39.40 points. The Z1 replay confirms a difference worth 4.00 previously unverified points. [Build 368](../testing/builds/368.json)

- **A03, original Z1 input burst.** Both engines preserved the 28 fader positions and six button edges in the legacy burst. For the same 28 reports in one length-prefixed read, GenErik preserved the report sequence and matched its serial master and cue output. TDJ1 repeated the first report and delivered one fader position and zero button edges. The current Mac pressure test also preserved peer audio and the newest Hot Cue with all 127 standard command slots full. [Burst and pressure checks](tdj1-performance-2.0.md#build-368-live-control-pressure)
- **T05, live Hot Cue.** The Mac replay used a cold 20-minute track and original Z1 input reports. It completed load, headphone cue, Sync and blend. Deck A stayed sample-identical to the control on the master. Deck B reached three distinct Hot Cues, with continuous headphone audio. A cue outside the active loop released it. The archived renderer sent both outside cues to Loop In. R1048 specifies distinct pad destinations.
- **B04, relaunch position.** All 48 fresh archived launches started at source frame 0 or 5 with decoded media. All 48 reuse controls kept their positions. Five focused Mac cases passed. The candidate retained the saved position and left the loop off. R579 governs the saved position.

The automated score, initial review and source-position results are in `TestBuilds/r994-build-368-rubric/`. The updated review and Z1 evidence are in `TestBuilds/r994-live-pressure-368/`. The next performance check is the paired A10X transition with the original Z1, including the reported Inspector Norse Hot Cue freeze and the section bar boundary. P05 still needs the original 5,999-entry NML. Public release also requires the sustained physical set and native vendor round trips. [Performance check](tdj1-performance-2.0.md#first-a10x-pass) · [Vendor qualification](external-library-sync-2.0.md#acceptance)

### 14 December build 363 session position review

The reviewed result is **16 matches, six differences and 18 unverified cases**. The confirmed matches account for **39.40 points**. Differences account for 15.60 points and unverified cases for 45.00. This bounds fidelity under the frozen rubric at **39.40% to 84.40%**. The new B04 result applies to the same signed app source `6638c8d3`. It records the first Play position after a cold relaunch. Keep the updated review and original results in `TestBuilds/r994-session-media-ready/` and `TestBuilds/r994-build-363-rubric/`. [Position comparison](#r994-first-play-after-media-attachment)

### 14 December build 363 source benchmark

All 37 selected Mac tests passed and 12 archived TDJ1 probe groups completed on signed build 363 source `6638c8d3`. The reviewed rubric still records **16 matches, five differences and 19 unverified cases**, or **39.40 match points**. The cold-loop fix preserves the selected loop through Play. The parked-loop audio pre-roll and active-loop Hot Cue differences remain in T05. The renderer is identical to the build 362 replay. P05 still needs the original collection. Keep the automated and reviewed results in `TestBuilds/r994-build-363-rubric/`. [Build 363](../testing/builds/363.json) · [Cold-loop mix](tdj1-performance-2.0.md#play-after-a-cold-loop-selection)

### 14 December build 362 source benchmark

| Reviewed source | Matches | Differences | Unverified | Match points | Difference points | Unverified points |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Build 349 | 15 | 7 | 18 | 37.00 | 18.00 | 45.00 |
| Build 362 | 16 | 5 | 19 | 39.40 | 13.20 | 47.40 |

The frozen rubric bounds build 362 fidelity at **39.40% to 86.80%**. All 37 selected Mac tests passed. The first reference pass skipped the timing comparisons because the C probe used an old snapshot field. The probe now reads `splice_command`. The repeat used the same built app code and host test results. All 12 reference probe groups completed against the hash-verified TDJ1 executable. The Mac source at `cdf2d3ad` matches app source `916d83c5` in signed iPad build 362. [Build 362](../testing/builds/362.json)

The separate probe check passed 36 Key Lock Freeze cases at 0.8× and 1.25×. Worker preparation, full-cache hits and short-cache fallback each produced identical resident and streamed output.

- **B02, iPad load handle.** Both outside-handle taps leave the decks alone. All 126 directional selections still agree. B02 is a match in the frozen host vectors. [Loader evidence](tdj1-performance-2.0.md#choose-a-deck-from-the-ipad-library)
- **B04, session recall.** The loop loads off and retains its saved bounds. The resident and streamed first-Play checks continue past Loop Out. The original decoder's media-ready launch position still needs paired evidence, so B04 is unverified. [Recall evidence](tdj1-performance-2.0.md#first-play-after-relaunch)
- **T05, saved-loop Play.** Eight paired stereo replays confirm that TDJ1 reads 254.4 to 256.25 source frames before the selected frame at 44.1 kHz. GenErik starts at the selected frame. Both become audible on the same output sample in these cases. T05 still differs. [Stereo Play comparison](#r994-stereo-music-on-play-from-a-parked-loop)
- **P05, collection import.** The current reader retained all 5,999 entries in a generated version 17 NML, both as XML and gzip. All ten sampled entries agreed and truncated gzip failed. The original TDJ1 collection remains unavailable, so P05 is unverified.

Keep the first run, repeat and focused evidence in `TestBuilds/r994-build-362-rubric/`, `TestBuilds/r994-build-362-rubric-repeat/` and `TestBuilds/r994-build-362-supplemental/`. The physical two-deck and sustained A10X checks and the vendor round trips remain open. [A10X gates](release-gates.md) · [Vendor qualification](external-library-sync-2.0.md#acceptance)

### 13 December build 349 source benchmark

The reviewed 40-case rubric records **37.00 match points**, **18.00 difference points** and **45.00 unverified points**. It has 15 matches, seven differences and 18 unverified cases. The evidence bounds fidelity under this rubric at **37.00% to 82.00%**.

The automated benchmark ran on local `main` at `fe6d21c5`, with app and benchmark files identical to signed build 349 source `846c7b2e`. All 37 selected host tests passed and all 12 archived probe groups completed. The automated run kept all 40 classifications from the build 345 run. The reviewed result adds the focused checks below. [Build 349](../testing/builds/349.json)

- **T05 saved-loop Play.** Eight paired stereo replays confirm the pre-roll difference at both loop positions and both rates. TDJ1 read about 255 source frames before the selected frame. GenErik began at the selected frame. [Stereo Play comparison](#r994-stereo-music-on-play-from-a-parked-loop)
- **B04 session recall.** All 48 archived restores cleared the active-loop flag. The 192 first-Play cases verified playback past Loop Out and the armed-loop control. The focused GenErik relaunch test passed with the saved loop armed and wrapped on first Play. B04 now counts as a confirmed difference. [First Play after recall](#r994-first-play-after-session-recall)
- **A01 audio continuity.** The paired stripe replay covers ready, late and mid-window delivery at unity rate. Other streamed seeks and loop transitions remain open. [Pre-bar crossfade](#r994-stripe-jump-crossfade-before-the-selected-bar)

The reviewed result, input hashes and host logs are in `TestBuilds/r994-build-349-rubric/`. P05 still needs the original 5,999-entry NML. Same-record vendor restart checks remain open. Physical A10X acceptance stays deferred. [Vendor qualification](external-library-sync-2.0.md#acceptance) · [Physical gates](release-gates.md)

### 13 December build 345 source benchmark

The reviewed 40-case rubric records **37.00 match points**, **15.60 difference points** and **47.40 unverified points**. There are 15 matches, six differences and 19 unverified cases. These results bound fidelity under the rubric at **37.00% to 84.40%**.

The run used local `main` at `466dfc4c`, with app files identical to signed iPad build 345 source `aa5f1b19`. The automated run kept all 40 case classifications from the build 335 source benchmark. The stereo Play comparison changes T05 from unverified to different under the same one-source-frame tolerance. [Build 345](../testing/builds/345.json) · [Stereo Play comparison](#r994-stereo-music-on-play-from-a-parked-loop)

All 12 archived probe groups completed. One queued-loop preparation reported a cold source during the concurrent host run. It passed in isolation, and all 37 host tests passed in the repeat. The automated result and test logs are in `TestBuilds/r994-build-345-rubric-repeat/`. The reviewed result is `reviewed-rubric.json` in `TestBuilds/r994-parked-play-stereo/`.

P05 still needs the original 5,999-entry NML. The public release also needs same-record round trips after each vendor app restarts. Physical A10X acceptance stays deferred. [Vendor qualification](external-library-sync-2.0.md) · [Physical gates](release-gates.md)

### 13 December build 335 source benchmark

The frozen 40-case benchmark records **37.00 match points**, **12.40 difference points** and **50.60 unverified points**. It has 15 matches, five differences and 20 unverified cases. Every case kept its classification from `229606cc`.

The run used local `main` at `f9b6ebda`. The app files and benchmark tools match signed test build 335 source `e651cb7d`. All 37 selected host tests passed and all 12 archived ARM groups completed. The rubric hash matched the previous run. The supplied ARMv7 payload matches the slice in the frozen executable byte for byte. Results are in `TestBuilds/r994-main-rubric-f9b6ebda/`. [Build 335](../testing/builds/335.json)

T05 still needs paired evidence for the remaining saved-loop paths. P05 needs the original 5,999-entry NML. B04 also has a recorded difference outside this score. TDJ1 clears its active loop on relaunch. GenErik restores it under R579. [Case evidence](#evidence-outside-the-frozen-score) · [Session save and recall](#r994-session-save-and-recall)

The 2.0 release still requires a same-record round trip after restart in each vendor app. Physical A10X acceptance stays deferred. [Vendor qualification](external-library-sync-2.0.md) · [A10X gates](release-gates.md)

### 13 December long-loop recall benchmark

The frozen 40-case benchmark on local `main` at `229606cc1955ba0955ee06985734d842e0d7f843` recorded **37.00 match points**, **12.40 difference points** and **50.60 unverified points**. All 37 selected host tests passed and all 12 scored ARM groups completed. Every case kept its earlier classification. Logs and per-case results are in `TestBuilds/r994-main-rubric-229606cc/`.

The focused stereo replays verified the prepared opening of an oversized loop and the transition back to live Key Lock. T05 stays open for other cold recall paths, sustained playback and long-loop wrap fidelity. [Long-loop evidence](#r994-prepared-audio-at-the-start-of-a-long-saved-loop)

### 13 December prepared-rate recall benchmark

The frozen 40-case benchmark on local `main` at `363d44f58e3429d3a809bf4b67bfde4e42237749` recorded **37.00 match points**, **12.40 difference points** and **50.60 unverified points**. All 37 selected host tests passed and all 12 scored ARM groups completed. Every case kept its earlier classification. The source, logs and per-case results are in `TestBuilds/r994-main-rubric-363d44f5/`.

The focused recall check verified that GenErik reuses an available cache at the earlier rate. T05 stays open for genuinely cold Key Lock audio and other recall paths. [Prepared-rate recall evidence](#r994-recall-at-an-earlier-prepared-rate)

### 13 December saved-loop benchmark

The frozen 40-case benchmark on local `main` at `1148f8bda5d5dff229519571783070e5598e7709` recorded **37.00 match points**, **12.40 difference points** and **50.60 unverified points**. All 37 selected host tests passed and all 12 scored ARM groups completed. Every case kept its earlier classification. The source, logs and per-case results are in `TestBuilds/r994-main-rubric-1148f8bd/`.

The focused seam replay verified the half-speed Flux fix. T05 stays open for other saved-loop paths, including cold Key Lock audio. [Varispeed seam evidence](#r994-varispeed-report-at-loop-out)

### 13 December recommendation benchmark

The frozen 40-case benchmark on local `main` at `aeb015705364b48bfac2e28cfda0605a45072e2a` confirmed **37.00 match points**, **12.40 difference points** and **50.60 unverified points**. There were 15 matches, five differences and 20 open cases. The score range is **37.00% to 87.60%**.

R05 was the only case to change classification. The top-ten recommendation order differed in all six shared catalogue scenarios. The app ranker and rubric stayed the same. The original compatibility indicators and history from an actual catalogue still need a paired check. [Recommendation replay](#r994-paired-recommendation-order) · [Score terms and row grades](#r994-recommendation-score-terms-and-row-grades)

All 37 selected host tests passed and all 12 scored ARM probe groups completed. The TDJ1 ARMv7 payload matched the supplied executable byte for byte. The container and rubric hashes match the 12 December run. P05 stays open because the original NML was unavailable. T05 stays open for other recall rates and loop seams. The scored results and captures are in `TestBuilds/r994-main-rubric-aeb01570/`.

Signed 1.5.1 test build 325 contains `6e784c7af9731b20fef2c228528f4c95ac9e14fb`. A10X acceptance stays deferred. rekordbox, Traktor Pro and Serato still require two-way edits to the same existing entries, read-back after a vendor restart and writable iPad provider access. [Build 325](../testing/builds/325.json) · [A10X gates](release-gates.md) · [Vendor qualification](external-library-sync-2.0.md)

### 13 December earlier run

On 13 December 2026, the frozen 40-case benchmark on local `main` at `9e83ac0df0c093002640ad964a16e5eae552e9f0` confirmed **37.00 match points**, **11.00 difference points** and **52.00 unverified points**. All 40 case results stayed the same as on 12 December. There were 15 matches, four differences and 21 open cases. The score range remains **37.00% to 89.00%**.

All 36 selected host tests passed. All 11 scored ARM probe groups completed. The TDJ1 1.6.8.67 ARMv7 payload matched the supplied executable byte for byte. The container and rubric hashes match the 12 December run below. The original NML was unavailable, so P05 remains open. Logs and per-case results are in `TestBuilds/r994-main-rubric-9e83ac0d/`.

Signed 1.5.1 test build 324 contains `20688ca473a1922de99a9abd5dbe504e10cc4e19`. Its signature and archived app digest verify. This earlier host run includes saved-loop changes after build 324. A10X acceptance stays deferred. The shared sync core and capture tools are available. rekordbox, Traktor Pro and Serato all still require same-entry round trips after vendor restart and writable iPad provider access. [Build 324](../testing/builds/324.json) · [A10X gates](release-gates.md) · [Vendor qualification](external-library-sync-2.0.md)

### 12 December run

On 12 December 2026, the frozen 40-case host benchmark confirmed **37.00 match points**, **11.00 difference points** and **52.00 unverified points**. It records 15 matches, four differences and 21 open cases. The range under this rubric is **37.00% to 89.00%**.

The run used local `main` at `c44048648eb23fe4bca67375320dc53563751a81`. Tracked `origin/main` at `d26fba1eebb95d1c6eb28890f08e523d6131708b` had identical `Replica` and `tools/fidelity` trees. The TDJ1 executable container matched SHA-256 `9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7`. Its ARMv7 payload matched the supplied slice byte-for-byte. The rubric hash was `569eab4af7c917cdd47054ff171f9a676ecc36505566244620daca8a776a79df`.

The 31 selected host tests passed and all 11 scored ARM probe groups completed. The first host run missed the tracked audio fixtures in the temporary checkout. The rerun restored them from the same commit and passed. Both runs and the initial sandbox replay failure are retained in `TestBuilds/r994-fidelity-2026-12-12.TPuVNp/`. The final per-case result is `verified/result.json` in that folder.

- **Audio timing (A02).** All 18 Hotcue onsets stayed within the 20 ms limit. The largest difference was 5.828 ms after removal of the scheduled wait. The continuity, queue pressure, sustained performance and interruption cases still need paired or physical evidence. See [continuous audio and physical touch](#continuous-audio-and-physical-touch) and [audio session recovery](#audio-session-recovery-after-an-interruption).
- **Saved-loop recall (T05).** The maximum first-audible-position difference in 16 stopped auditions fell from 257.9 to 0.883 source frames. All 12 promoted Flux lifts with playable reference PCM settled within 0.045 source frames. The overall case remains open for other rates and loop seams. See the [paired release replay](../../tools/fidelity/compare_saved_loop_release.py).
- **Confirmed differences.** GenErik keeps exact-frame Stop (T04), band-shaped waveforms (W03), direct A/B edge taps (B02) and elapsed audible overlap learning (R04). See [R842's comparison](#weighted-benchmark-after-the-hotcue-and-scratch-changes). These cases still count as differences in the frozen score.
- **Collection import (P05).** The original NML fixture was unavailable. This accounts for the 1.60-point reduction in confirmed matches since R843. R843's import evidence remains tied to that run.
- **Other open evidence.** The case record lists open touch and display (W04–W05), library and session (B03–B05), DSP and contact overlap (M04–M05), music analysis (P01–P04), recommendation order (R05), routing (S01), long recording (S04), and backup and help (S05) comparisons.

The release still requires the signed candidate and physical A10X acceptance, plus two-way verification for each external library. [A10X gates](release-gates.md) · [External library plan](external-library-sync-2.0.md)

### Evidence outside the frozen score

| Rubric cases | Current evidence and remaining check |
| --- | --- |
| A01, A03–A05 | Paired replays cover peer-deck continuity during saved-loop Play and streamed stripe jumps outside a loop. Other streamed seeks and loop transitions remain open. Verify audio, recording and touch through a sustained A10X set. [Two-deck loop Play](#r994-synced-saved-loop-play-with-a-running-peer) · [Streamed stripe jumps](#r994-cold-stripe-jumps-at-the-requested-bar) · [Audio and touch](#continuous-audio-and-physical-touch) · [Interruption recovery](#audio-session-recovery-after-an-interruption) |
| T04–T05 | GenErik retains the selected frame on Stop. The newer saved-loop replays cover prepared recall, slow rates, file edges and more source formats. The 36 kHz tempo edit reduced the tested handoff error. Packed 24-bit WAV now supplies the archived sample values to preparation. GenErik keeps 32-bit WAV audible where the archived loader supplied silence. Cold Key Lock and the remaining seam differences still need evidence. [Tempo edit](#r994-reference-frame-for-a-queued-tempo-replacement) · [Packed WAV](#r994-packed-24-bit-wav-input-for-prepared-recall) · [32-bit WAV](#r994-32-bit-wav-decoder-dispatch) |
| W03–W05 | GenErik shapes the waveform by frequency band. The Freeze replay covers hit targets and movement. Complete the paired gesture sequence and measure presentation and touch timing on the A10X. [Waveform difference](#weighted-benchmark-after-the-hotcue-and-scratch-changes) · [Freeze hits](#r994-freeze-waveform-hit-targets-and-movement) |
| B02–B05 | GenErik keeps the direct A/B edge taps. Host tests cover queued and playing-deck load protection. The archive writes loop bounds but clears the active loop and omits parked frames. GenErik restores both under R579. Decide whether 2.0 retains that behaviour. Paired cold-start and load-protection comparisons remain open. [Track source recovery](track-source-recovery.md) · [Session save and recall](#r994-session-save-and-recall) |
| M04–M05 | Focused checks cover Key Lock, mixer queue pressure, Freeze and effect release. The complete paired mixer and FX comparison and the physical overlapping-gesture check remain open. [Effects and gestures](#effects-and-overlapping-gestures) · [Freeze lift orders](#r994-freeze-lift-orders-through-the-app) |
| P01–P05 | Compare automatic tempo, key, downbeat and energy on identical labelled tracks. P05 needs the original 5,999-entry NML used for R843. [Analysis and NML evidence](#music-analysis-and-recommendations) |
| R04–R05 | GenErik counts elapsed audible overlap. TDJ1 counts display updates. The top-ten order differs in all six synthetic catalogue cases. Compatibility indicators and real catalogue history remain open. [Recommendation replay](#r994-paired-recommendation-order) |
| S01, S04–S05 | Host captures cover Z1 route rebuild and recording recovery. Verify routing, long recording and transfer in the physical setup. The paired backup, conflict and contextual-help workflows remain open. [Z1 rebuild](#master-and-recording-continuity-across-a-z1-output-rebuild) · [Recording and browser](#browser-preparation-and-recording) |

### R994 saved-loop recall investigation

The 12 December host follow-up used the same `c4404864` transport probe and verified TDJ1 binary as the weighted baseline. The two routines in `TestBuilds/ipad/r599-tdj1-loop-release.asm` match all 187 decoded instructions and operands from that binary. The replay follows the restored cue record through the preview, Play handoff and pad lift. The new decompilation was unavailable in both copies of `TestBuilds/ipad`. [Cue round trip](../../tools/fidelity/arm_native_stored_loop.py) · [Audio and release replay](../../tools/fidelity/arm_playing_hotcue_render.py)

| Replay | Host comparison |
| --- | --- |
| 180 varispeed lifts near Loop Out | At 0.8×, 1.25× and 1.5× and 64-, 96- and 128-frame callbacks, all requested source frames and deadlines agree. The largest blended source-tag difference was 0.574 frame-equivalent. The largest settled difference was 0.061 source frame. All three result files reproduce R852 byte-for-byte. |
| 24 lifts around the Sync release threshold | The archive rounds the release position down to a beat through a loop span of 2,456 ticks. It rounds up from 2,457 ticks. Both engines chose the same source frame and deadline on both sides of Loop Out. The largest settled difference was 0.052 source frame. |
| 192 file-start auditions | All first audible output frames, parked cues and loop bounds agree. All 96 Flux exits match the requested source and deadline. The matrix covers Key Lock on and off at 0.8× and 1.25×. |
| Six tagged varispeed previews | All audible onsets match after alignment. The largest source position difference was 0.049 source frame before lift. |
| 24 stereo varispeed lifts and 24 hold controls | With the same music excerpt in both engines, all release requests agree. The largest level difference across the preview, handoff and settled windows was 0.00029 dB. |
| 24 stereo Key Lock lifts and 24 hold controls | All release requests agree. The largest level difference was 4.59 dB before lift, 8.44 dB during the handoff and 1.20 dB after it. The largest handoff difference occurred at 1.5× with Sync off and 64-frame callbacks. |

The file-start and stereo probes initially expected unity gain on the isolated cue channel. The R871 mixer applies TDJ1's 85% deck cue gain. The calibrated probes still check every peer sample. [Cue gain evidence](#deck-headphone-cue-switch)

The earlier stereo fixture muted the host reference deck. GenErik needs an audible reference deck to quantise the preview. The tagged source trace confirmed that the muted fixture started 257 output frames early in all three synced varispeed cases. This also affects the synced comparisons in R853 and R854. The corrected fixture keeps the peer deck audible and subtracts its known constant from the captured right channel. It checks the scheduled preview frame and release request. Both stereo runs preserve resident and streamed agreement and contain no silent stereo frames in the measured windows. The first attempts, calibration diff, probe source and replay outputs are in `TestBuilds/r994-saved-loop.G0QLVp/`.

T05 stays open for Key Lock and the remaining recall paths. The difference starts during the Key Lock preview and persists after the fade. See the [common PCM comparison](#r994-key-lock-fade-with-identical-voice-audio). Physical acceptance stays deferred until the remaining work is done.

### R994 Current-source saved-loop recall

The 13 December host replay used GenErik source `691b36deab86b4c526171c92f91baf68906802c4`. The TDJ1 1.6.8.67 ARMv7 payload matched the supplied executable byte for byte. The replay ran the original routines documented in `TestBuilds/ipad/r599-tdj1-loop-release.asm`. The input hashes and results are in `TestBuilds/r994-t05-current/`.

All 16 unity-rate parked auditions started on the same output sample and stayed within 0.883 source frames at onset. The playing Hotcue reached the same source frame at output frame 384. Across all 18 Hotcue timing cases, the largest onset difference was 5.828 ms after removal of the scheduled wait. GenErik retained the exact selected frame in all ten Stop cases.

All 12 unity-rate Flux lifts with playable TDJ1 audio matched the destination and deadline. The largest settled difference was 0.045 source frames. Two early archive requests named a source frame before file start. GenErik used Loop In and preserved each deadline. All 180 varispeed lifts near Loop Out matched the destination and deadline at 64, 96 and 128 frames per callback. The largest difference during the fade was 0.574 source-frame equivalents. The largest settled difference was 0.061 source frames. [Paired release replay](../../tools/fidelity/compare_saved_loop_release.py)

The prepared Key Lock replay used two 44.1 kHz music excerpts. It tested each excerpt at both callback sizes (96 and 128 frames), both speeds (0.5× and 0.625×), two lift times and both Sync settings. All 32 releases matched the destination and deadline. Resident and streamed GenErik samples matched. The largest level difference was 0.0000038 dB during the prepared handoff. The measured preview, fade and return contained no silent stereo frames.

With GenErik's cache withheld, the live Key Lock fallback stayed audible and kept the same timing. Its largest handoff level difference against the prepared TDJ1 reference was 10.99 dB at 0.625×, with Sync off and 96 frames per callback. This comparison measures the fallback against ready reference audio. The [cold TDJ1 replay](#r994-cold-saved-loop-release-within-the-file) shows that TDJ1 can stay silent until its own cache arrives. The slow-rate replay supplies the host cache directly. Cache availability under live load and the audible cold difference remain open. [Prepared and fallback replay](../../tools/fidelity/compare_saved_loop_cache_handoff.py)

T05 remains open for the cold fallback, file boundaries and other recall paths. Physical A10X acceptance stays deferred. Each weighted result applies to its recorded source.

### R994 Saved-loop preparation retry

A failed read left the completed preparation task in its slot. Every later idle check reused that task for the same loop and rate. The deck could keep using live Key Lock after the source became readable again.

The transport now clears the failed cache ticket and lets the next idle check retry after one second. The delay limits how often a persistent failure can start work. The existing performance gate still blocks preparation during playback. A ready cache remains available for the matching generation, loop and rate. [Preparation](../../Replica/Sources/TDJCore/SampleTransport.swift)

At 0.625×, both a missing source file and a short read reproduced the failed retry. Both now publish the cache after the same file returns. The checks also cover the retry delay and the performance gate. All 25 focused host cases passed, including the existing preview, Flux, file-end and Freeze comparisons. Logs and source hashes are in `TestBuilds/r994-saved-loop-cache-retry/`. [Regression test](../../Replica/Tests/TDJCoreTests/KeylockTests.swift)

The cold fallback still applies when the cache is unavailable at recall. Its audio difference and physical iPad acceptance remain open.

### R994 Key Lock fade with identical voice audio

The host probe uses the current `mix_hotcue` routine from `c4404864`. Both mixers receive the two TDJ1 voice buffers captured immediately before the archive applies gain. The reconstructed TDJ1 mix matches the captured output sample for sample across six 256-frame fades. The cases use 0.8×, 1.25× and 1.5× with Sync on and off at 44.1 kHz and 64-frame callbacks.

TDJ1 uses complementary linear ramps. GenErik's linear control matches to within two of the archive's fixed-point sample units. GenErik's level recovery increases the fade level by up to 1.47 dB with the same input. The largest sample difference is 0.046 of full scale. This isolates the mixer difference. The full playback path still has different Key Lock PCM before, during and after the fade.

The aligned full-render comparison covered 48 lifts and 48 held-loop controls across the two R854 stereo excerpts. Both native variants used the current stretch processor. The diagnostic linear variant reduced the worst handoff level error against TDJ1 from 8.44 to 6.99 dB. It increased the mean error against TDJ1's release-to-hold level from 2.46 to 2.78 dB. It also deepened the worst release-to-hold dip from 10.87 to 11.27 dB. Both variants had zero silent frames in the handoff windows. Keep the existing recovery gain while the underlying stretch difference is open.

The tracked stereo probe now checks the scheduled preview frame. It keeps the peer audible for Sync and subtracts the known signal only from the capture. The saved-loop probes check the R871 cue gain at the appropriate output. The original probe waited zero frames in the 512-frame check. The corrected probe passed. It reproduced 24 aligned stereo lifts and 24 hold controls, 192 file-start cases, 48 early releases and 16 auditions. No app audio code changed.

The voice trace, controlled comparison and diagnostic source are in `TestBuilds/r994-shared-keylock.A2o4wW/`. [Host fade](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Stereo replay](../../tools/fidelity/compare_saved_loop_stereo.py)

### R994 Key Lock preview history

The replay used the same TDJ1 binary, GenErik transport at `c4404864` and two 44.1 kHz stereo excerpts. It compared the isolated stretch output with each engine's saved-loop preview at 0.8×, 1.25× and 1.5×. All 12 checks aligned at frame zero for immediate recall or frame 257 for a 512-frame Sync wait. After the opening fade, the TDJ1 cache differed from the mixed output by up to 0.0041 of full scale. The GenErik standalone output differed by less than 0.00000006 of full scale.

The comparison kept the same source position and tested GenErik with its normal history and with an extra 512, 2,200, 4,400 or 8,800 rendered frames before that position. Across 24 preview windows, the mean absolute stereo level difference fell from 1.41 dB to 1.26 dB at best. Even the extra 8,800 frames left a 3.91 dB difference in one window. The waveform shift that gave the best correlation varied across windows. More history alone did not resolve the stretch difference.

T05 remains open. Keep the current preview processor and gain while investigating how the two stretch engines place attacks and preserve phase around recall. The scripts, failed alignment attempts and verified results are in `TestBuilds/r994-keylock-history.UqO9rI/`. Physical acceptance remains deferred.

### R994 TDJ1 stretch configuration at saved-loop recall

The original cache renderer uses a 4,096-frame FFT and a 1,024-source-frame analysis hop at 44.1 kHz. Its internal synthesis hop is 1,280 frames at 0.8×, 818 at 1.25× and 682 at 1.5×. At 1× the original cache reads 2,200-frame blocks and calls no FFT. GenErik's Signalsmith preset uses a 5,292-frame analysis window and a 1,323-frame output interval at 44.1 kHz.

Before the FFT, TDJ1 builds two signals from the stereo source. They are `0.6L + 0.4R` and `0.6L - 0.4R`. It weights each with a squared Hamming window with coefficients 0.53836 and 0.46164, then rotates each weighted block by half its length for the FFT. The formula reproduced 130 captured inputs from the fully populated windows. Maximum relative RMS error was 0.000000125. The traced and untraced cache requests returned identical PCM digests. The source and output hops describe the internal stretch stages. The earlier saved-loop replay measured the launch deadlines and parked cues.

An offline control applied only the TDJ1 stereo matrix before GenErik's current stretch and inverted it on output. Across 24 preview windows from the two stereo excerpts, the mean absolute level error moved from 1.41 to 1.36 dB. The maximum stayed near 4.03 dB. Median waveform correlation at the same clock position fell from 0.32 to 0.17. This change did not qualify for the app.

The same TDJ1 cache request returned different preview PCM when the worker began filling the cache at different earlier chunks. The replay covered 30 cache histories across both excerpts and the same three rates. Once filled, every repeated request returned the same PCM digest without reading the source again. For a fixed entry and preview window, the range of TDJ1 levels reached 4.20 dB. GenErik's level was outside the tested TDJ1 range in 15 of 24 windows. Future paired replays need to record the first cache chunk as well as the saved-loop entry. T05 remains open for Key Lock.

The trace, controls and input digests are in `TestBuilds/r994-keylock-fft.K2n0i2/`.

### R994 Saved-loop Key Lock window and hop comparison

The host test compared GenErik's current processor with three 4,096-frame candidates. One used the 1,024-frame output interval from the R836 experiment. One used TDJ1's measured output interval at each of the three test speeds. The third also used TDJ1's squared Hamming analysis window and a normalised synthesis window for Signalsmith. The candidates each used the existing saved-loop pre-roll calculation and exact playback rate.

The squared Hamming candidate had the smallest mean absolute level error across 120 music windows and 30 TDJ1 cache histories. The mean moved from 1.22 to 1.17 dB. The largest error moved from 7.93 to 7.65 dB. Median waveform correlation at the same clock position fell from 0.16 to 0.10.

All three candidates preserved both test pitches within 0.002% and reproduced the Key Lock off control sample for sample. Across 14 synthetic attacks, the squared Hamming candidate reduced the median attack energy centre error from 21.98 to 17.28 frames. Its largest error rose from 61.20 to 65.83 frames. The median width containing 90% of attack energy was 89 frames for the candidate and 274 for TDJ1.

The full host mixer replay compared the squared Hamming candidate with current playback in 24 lifts and 24 hold controls. Both matched TDJ1's source requests and deadlines. Resident and streamed output agreed in every case. The measured windows contained no silent stereo frames.

The candidate reduced the largest handoff level error from 8.44 to 6.99 dB. The mean error increased from 2.55 to 3.10 dB. The deepest dip relative to holding the loop increased from 10.87 to 12.74 dB. The candidate did not qualify for the app. T05 remains open for the Key Lock handoff and physical acceptance stays deferred.

The candidate source, both control sets and the live mixer replay are in `TestBuilds/r994-keylock-candidate.iVKWbK/`.

### R994 Saved-loop Key Lock phase and resets

The TDJ1 cache groups FFT bins around selected spectral peaks. It uses the estimated frequency of each bin to assign it to a peak and applies that peak's phase rotation across the group. The primary stereo lane advances the peak's prior synthesis phase by its measured analysis phase advance, scaled by the ratio of the synthesis hop to the analysis hop.

The primary lane resets a peak when the sum of squared magnitude changes exceeds the prior energy in that peak's region. The calculation includes bins whose magnitude changed by more than `1e-7` and adds a small floor to the prior energy. The side lane calculates its rotation from the primary lane's stored analysis and synthesis phase at the same peak.

GenErik's current Signalsmith processor predicts phase from each bin's earlier state and neighbouring frequencies. It then aligns the other stereo lane to the dominant lane per bin. This accounts for a difference beyond the original window and hop. [Current phase processing](../../Replica/Sources/CTDJTransport/Vendor/signalsmith-stretch/signalsmith-stretch.h#L734)

The archive used 2,048 active bins at 0.8×, 1.25× and 1.30×. It used 1,024 active bins at each tested rate from 1.35× to 1.51×. At 1.5× the forward FFT still contained input energy above that limit. The inverse FFT input cleared the interior bins from 11.025 kHz upwards in both stereo lanes. The separately packed Nyquist value retained its magnitude. The last peak's reset calculation can still use magnitudes above the synthesis limit. The tested transition lies between 1.30× and 1.35×.

Six replays covered stereo noise and tones with an attack at 0.8×, 1.25× and 1.5×. The 32-bit calculation reproduced the recorded reset scores exactly. The 80 non-silent stereo FFT blocks contained 9,061 continuing anchors and 2,404 resets. Rebuilt inverse FFT inputs had a maximum relative RMS error of `5.72e-8`. Across bins within 80 dB of the peak in both lanes, 81,814 of 82,126 rotations agreed within `2e-6` radians. All 24 traced cache requests returned the same PCM as their untraced controls.

This replay took the selected peaks and prior state from TDJ1. The [spectral reconstruction](#r994-saved-loop-key-lock-spectral-reconstruction) extends the comparison to independent peak selection and phase history. The earlier traces, controls, failed checks and digests are in `TestBuilds/r994-keylock-phase.oEYzYc/`. [Phase replay](../../tools/fidelity/arm_key_lock_phase.py)

### R994 Saved-loop Key Lock spectral reconstruction

The offline model starts with the archive's forward FFT and measured hop sizes. It estimates each bin's frequency from the current and previous analysis phases. TDJ1 forms peak candidates where the rounded frequency moves from above the bin to at or below it. It keeps the lowest candidates, checks mid-range candidates against their region edges, and checks high candidates against adjacent candidates. The model maintains the candidate buffer, prior magnitudes and synthesis phase across blocks. [Independent spectrum model](../../tools/fidelity/key_lock_spectrum.py)

Operation order matters near a half-bin boundary. Adding the nominal advance to the previous phase before subtracting reproduces the archive's 32-bit rounding. The first calculation chose the next bin in one block of each music excerpt and shifted one selected peak. The corrected calculation matches both cases. The 1.25× synthesis hop must be 818 frames in these replays. Rounding `1,024 / 1.25` down to 819 caused phase error to accumulate in the independent output.

TDJ1 packs DC and Nyquist into one complex value. It uses their absolute magnitudes and applies a `1e-8` floor to DC. The independent inverse FFT reconstructs both time-domain lanes before synthesis weighting.

The 12 replays covered two synthetic fixtures and two music excerpts at 0.8×, 1.25× and 1.5×. All 36,871 selected peaks, their bin groups and the packed DC and Nyquist values matched across 192 stereo blocks. The 160 non-silent blocks had a maximum relative RMS error of `1.95e-5` in the independent inverse FFT samples. All 48 traced cache requests returned the same PCM as the untraced controls. The captures, earlier attempts and input digests are in `TestBuilds/r994-keylock-peaks.TQgfmm/`.

The [cache synthesis replay](#r994-saved-loop-key-lock-cache-synthesis) extends this work from the inverse FFT to the stored PCM. Physical iPad acceptance stays deferred.

### R994 Saved-loop Key Lock cache synthesis

TDJ1 halves the inverse FFT samples, rotates them by half a block, and applies the same symmetric squared Hamming window used during analysis. It adds each block to the pending overlap and emits one synthesis hop. The gain at each position in that hop is the reciprocal of the sum of squared window weights at that position across the overlapping blocks. TDJ1 includes the endpoint, where the index wraps to the first weight.

The stereo decode uses `(primary + side) / 1.2` for left and `(primary - side) / 0.8` for right. A four-point Hermite resampler keeps three previous samples and its fractional position across output requests. The input step is 1 at 0.8×, 0.99853515625 at 1.25× and 0.9990234375 at 1.5×. TDJ1 converts the result to integer PCM at 512 units per input sample unit. Consecutive cache records share 255 frames.

Across 12 replays, the weighting and overlap-add matched all 192 stereo blocks. The stereo decode and resampler matched all 160 output blocks. Using the archive's inverse FFT samples, the replay rebuilt all 48 integer cache records exactly, including the 36 shared boundaries. All 48 records also matched their untraced controls.

Starting from the captured forward FFTs, the independent model rebuilt the cache with maximum relative RMS error of `1.48e-5`. The maximum on the two music excerpts was `2.47e-6`. The replay supplies the archive's pre-roll and cache fill schedule. The [host mixer replay](#r994-saved-loop-key-lock-cache-backed-handoff) uses this PCM for the saved-loop handoff. Physical iPad acceptance stays deferred. The traces and input digests are in `TestBuilds/r994-keylock-ola.IL3aZs/`. [Cache synthesis replay](../../tools/fidelity/arm_key_lock_synthesis.py)

### R994 Saved-loop Key Lock cache-backed handoff

The host probe selects precomputed cache samples on GenErik's source clock. It supplies them to the active Key Lock voice and to the outgoing tail at release. The four controls use current playback, TDJ1's cache with GenErik's existing fade, the reconstructed cache with the existing fade, and the reconstructed cache with complementary linear gains. Each GenErik render checks resident and streamed playback, the peer deck and the requested source and deadline. [Host mixer replay](../../tools/fidelity/compare_saved_loop_cache_handoff.py)

The 64-frame replay covered 24 lifts and 24 hold controls across both excerpts, three rates, Sync off and on, and two lift times. One excerpt added 24 lifts and 24 hold controls at 96 and 128 frames. Across all 48 lift cases, the worst handoff level error fell from 8.44 to 1.47 dB with precomputed cache PCM and the existing fade. The linear fade reduced it to 0.031 dB. Its deepest release-to-hold dip matched TDJ1 at 10.55 dB. The two cache sources produced the same handoff measures to the reported precision. All source requests and deadlines matched. The measured windows contained no silent stereo frames.

The probe uses the existing transport and reads prepared audio from a host fixture. Native cache generation, bounded delivery to the renderer and the device acceptance gates remain open. The original runs, failed build logs and input digests are in `TestBuilds/r994-keylock-mixer.DEgEYE/`. The [source-only replay](#r994-saved-loop-key-lock-source-only-cache) verifies the same handoff with cache audio generated from track PCM.

### R994 Saved-loop Key Lock source-only cache

The host model generates consecutive cache records from signed 16-bit stereo PCM, the first cache chunk and the speed. The first source frame is the cache chunk times 2,200 times the speed, rounded down. TDJ1 processes two silent warm-up blocks at 0.8× and three at 1.25× and 1.5×. The first audio window has 2,048 leading zero frames. Each later window advances by 1,024 frames. The model uses the warm-up blocks to initialise the synthesis state, then discards the initial resampled frames before it stores the first cache record. [Source-only generator](../../tools/fidelity/key_lock_source.py)

Nine ARMv7 replays covered fresh fills at cache chunks 0, 6 and 18 at the three rates. The weighted input and packed forward FFT matched exactly for all 144 stereo analysis blocks. The 36 stored noise records had a maximum relative RMS error of 0.00232% against TDJ1. The 134 music cache records had a maximum error of 0.00222%. All six music cache sequences were byte-for-byte identical to the model that used captured FFTs. All four host mixer reports were also identical, covering 48 releases and 48 hold controls. The largest handoff level error with the linear fade remained 0.031 dB. The results and input digests are in `TestBuilds/r994-keylock-analysis.lr37aH/`. [Trace comparison](../../tools/fidelity/arm_key_lock_synthesis.py)

The music mixer evidence covers fixed-rate spans at 0.8×, 1.25× and 1.5×. The [rate sweep](#r994-saved-loop-key-lock-rate-sweep) extends the source-only comparison. Native preparation and delivery, file-end behaviour, rate changes and the remaining recall paths need verification. Physical iPad acceptance stays deferred.

### R994 Saved-loop Key Lock rate sweep

The ARMv7 replay matched the fixed-rate geometry at 43 sampled speeds from 0.125× to 8×. At unity TDJ1 reads 2,200 source frames directly and calls no FFT. The other cases use a 4,096-frame FFT and an analysis hop of 64, 128, 256, 512 or 1,024 frames. TDJ1 multiplies that hop by the inverse rate in Float32 and rounds down to an even synthesis hop. It uses 2,048 active bins when the Float32 rate lies strictly between 0.7 and 1.3. It uses 1,024 active bins elsewhere. [Geometry replay](../../tools/fidelity/arm_key_lock_rate_geometry.py)

The source model now uses a cubed Hamming window and the older magnitude buffer at the slower analysis hops. It derives the warm-up from the worker's output deficit. At 0.97× TDJ1 feeds 60 silent synthesis frames to the resampler before the first source read. The model keeps that fractional resampler position and discards the early output. All six earlier music sequences, covering 134 cache records, remained byte-for-byte identical. [Source model](../../tools/fidelity/key_lock_source.py)

In the initial sweep, 22 of 29 source replays passed the PCM comparison. Seven slow-rate fills exceeded the PCM tolerance after their weighted inputs and forward FFTs passed. Their first failing records differed by up to 9.46%. At 0.25×, 0.5× and 0.625×, the first divergent blocks had matching peak selections. Overlap-add also matched when supplied with the captured inverse FFT samples. The initial results and input digests are in `TestBuilds/r994-keylock-rates.HhcTR3/`.

### R994 Saved-loop Key Lock DC phase

TDJ1 clears the analysis phase advance for the DC bin before it assigns frequency bins to peaks. The model kept that advance. At slow rates it could place the initial peak cursor several anchors ahead. Each later bin can move that cursor back by one position, so the error changed several low-frequency groups. The captured integer frequencies reproduced the affected groups exactly. The correction clears the DC advance and preserves the phase derived from the packed DC sample. [Spectrum model](../../tools/fidelity/key_lock_spectrum.py)

All 29 noise replays passed after the correction, including the seven previous failures. Ten music replays and four tone replays also passed. Across the 171 cache records, the largest relative RMS error was 0.00289%. Consecutive archive records retained their 255-frame overlap. The six earlier music sequences supplied to the host mixer, covering 134 records, remained byte-for-byte identical. The source comparison covers fresh cache fills at chunks 0 and 2. Native cache preparation, bounded delivery and physical acceptance remain open. The replay results and input digests are in `TestBuilds/r994-keylock-slow-phase.aw32gk/`.

### R994 Saved-loop Key Lock slow-rate mixer replay

The `--slow-rates` host replay covers 0.5× and 0.625× at 64 frames per callback. Two music excerpts, two lift times and Sync off and on give 16 releases and 16 hold controls. The source PCM model supplies 164 cache records across the two excerpts. The largest relative RMS error against archive cache PCM was 0.000733%. [Host mixer replay](../../tools/fidelity/compare_saved_loop_cache_handoff.py)

The largest handoff level error fell from 5.46 dB with current playback to 1.94 dB with reconstructed cache audio and the existing fade. It fell to 0.017 dB with the linear fade. The renderer matched source requests and deadlines in every case. Resident and streamed output agreed, and the measured windows contained no silent stereo frames. The default 0.8×, 1.25× and 1.5× report for the first music excerpt was byte-for-byte identical to the earlier report. The probe uses prepared PCM on the Mac. The app still needs native cache delivery and physical acceptance. [DC phase results](#r994-saved-loop-key-lock-dc-phase)

### R994 Native fixed-rate Key Lock cache

`CTDJTransport` now contains a preparation worker for normalised 44.1 kHz stereo PCM. Each step processes at most one stereo analysis and synthesis block and reads at most 2,048 source frames. A failed read leaves the span available for retry. Each record contains 2,200 frames and a 255-frame overlap. The worker uses 363,968 bytes of state on the Mac before Accelerate allocates its FFT setup. AddressSanitizer and UndefinedBehaviorSanitizer passed the later-read retry and end-of-input checks at four speeds. These checks cover the worker contract. TDJ1 parity at the file end remains open. [Native worker](../../Replica/Sources/CTDJTransport/TDJKeylockCache.cpp)

All 43 fixed-rate fills matched the archive within 0.0000344% relative RMS across 171 cache records. The first native build changed a low-frequency peak selection at 0.125× and 0.2×. Aligning the FFT buffers resolved both differences. The macOS Swift package built the native object. [Cache comparison](../../tools/fidelity/compare_native_key_lock_cache.py)

The host mixer replay used 298 native cache records across two excerpts at five rates. Across 40 releases and 40 hold controls, the native cache with the linear fade reduced the largest handoff level error from 8.44 to 0.027 dB. Source frames and deadlines matched TDJ1. Resident and streamed playback matched in the measured cases. The app still needs a live worker and delivery to the renderer. Rate changes, other source sample rates and physical iPad acceptance remain open. The results and input digests are in `TestBuilds/r994-native-keylock.C1eszd/`. [Native mixer comparison](../../tools/fidelity/compare_saved_loop_cache_handoff.py)

### R994 Saved-loop Key Lock cache delivery

The transport can adopt a prepared cache for a saved-loop preview and use it for the outgoing release tail. One lazily allocated slot per deck holds at most 141,055 interleaved stereo frames. The worker copies the PCM and publishes it before the renderer takes ownership. The renderer checks the ticket, track generation, playback rate, loop bounds and coverage before it accepts the cache. It follows the existing source clock and keeps the PCM across loop wraps. A cold or late request keeps the current playback path for that preview. [Renderer source](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The native check kept one prepared buffer immutable across a loop wrap. Seven negative cases reproduced cold playback sample for sample at the same start frame. They covered cancellation, a changed ticket, a different generation, rate or loop bounds, insufficient coverage and late publication. The focused streaming checks passed.

Across 40 paired releases and 40 hold controls, the published preview matched the earlier cache fixture exactly in 31 cases. The largest sample difference in the other nine was `5.96e-8` of full scale over the measured 256-frame preview windows. The largest preview level error against TDJ1 was 0.034 dB. Source frames and deadlines matched in every case. The incoming release still used the current processor and fade. That kept the largest handoff error at 6.38 dB, compared with 0.027 dB when the earlier probe supplied both voices and used the linear fade. Application-side scheduling and the incoming release remain open. Physical acceptance stays deferred. The results are in `TestBuilds/r994-keylock-delivery.gO8fnK/`. [Paired host replay](../../tools/fidelity/compare_saved_loop_cache_handoff.py)

### R994 Saved-loop Key Lock release

At 44.1 kHz, the saved-loop release can use the same immutable cache for both voices. It uses TDJ1's linear gains when the cache covers the outgoing tail, incoming handoff and return fade. A short span keeps the existing incoming processor and overlap gain. After the prepared audio plays, the renderer blends back to the live processor over 512 frames. [Renderer source](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The paired replay checks the production renderer at five fixed rates from 0.5× to 1.5×, with Sync on and off. All 40 releases matched the original source frame and deadline. Resident and streamed PCM matched, and the peer deck's cue audio matched its control. The maximum level error was 0.0273 dB during the handoff and 0.0076 dB in the measured settled window. The previous published-preview path reached 6.38 dB during the handoff. [Paired host replay](../../tools/fidelity/compare_saved_loop_cache_handoff.py)

The native check exercised a short span that could serve the preview and had too little audio for the incoming handoff. It also checked the end of a full span against a synthetic constant source. The release stayed audible, the cache slot became reusable and no C++ allocations occurred during the tested callbacks. The results are in `TestBuilds/r994-keylock-release.j8qgdB/`. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

The streaming check and iOS ARM64 syntax check passed. The transport transition suite stopped at the same cue gain assertion on both revisions. A diagnostic run with the current cue gain reached the same first-sample Pause assertion on both revisions. These failures stay open.

The host fixture still supplies the cache ticket and PCM. Automatic preparation in the app, spans beyond the cache limit, other sample rates, rate changes and the remaining recall paths stay open. Physical iPad acceptance stays deferred.

### R994 Automatic saved-loop Key Lock preparation

The playback controller starts preparation for a parked, armed loop while both decks are idle. A serial background worker reads the loaded asset and produces 44.1 kHz PCM. It checks for cancellation and an active clock between native worker steps. The producer cancels preparation for a replaced source, rate or loop. The renderer can reuse a completed cache for the same track, rate and loop.

Pad press submits through the existing recall path with the optional ticket. A cold or invalid cache uses live Key Lock at the existing launch time. The release uses the output rate to read both prepared voices and measures the return fade on the cache clock. [Preparation source](../../Replica/Sources/TDJCore/SavedLoopKeylockPreparation.swift) · [Transport integration](../../Replica/Sources/TDJCore/SampleTransport.swift)

The first app plan started earlier than the archived preview request. In a replay against a cache with different history, the worst handoff level difference was 6.83 dB. The cold replay traced the original first request at five speeds with Sync on and off. The app now starts at the chunk for that request. With both workers starting there, all 40 paired releases kept the source frame and deadline. The largest level differences were 0.034 dB in preview and 0.025 dB at the handoff. [Cold-start comparison](../../tools/fidelity/compare_saved_loop_cache_handoff.py)

Six focused Mac cases checked the launch, rate-change cancellation and release at 44.1 and 48 kHz output. The playback-controller case warmed both a streamed and a resident asset. Their preview and release samples matched. The earlier 40 paired releases with identical prepared history also reproduced exactly. The logs and input digests are in `TestBuilds/r994-keylock-app.XurxIU/`. [Host launch check](../../Replica/Tests/TDJCoreTests/KeylockTests.swift) · [Controller integration check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

Longer loops, other source rates, changes during playback, other recall paths and matching the archive's full cache history remain open. Physical iPad acceptance stays deferred.

### R994 Reuse prepared audio when returning to a memory loop

Parking a second memory loop discarded the prepared audio for the first loop. An idle return then started another preparation task. A return during performance protection used live Key Lock because the earlier cache was gone.

The existing two cache slots now keep prepared audio for different loop bounds on the same track. The renderer checks the track generation, exact bounds and playback rate. New preparation still requires an idle transport. [Transport](../../Replica/Sources/TDJCore/SampleTransport.swift#L687)

The test parks two memory loops through the app and returns to the first. In the idle case, the app reuses the original preparation task. Under performance protection, it plays from the retained cache. In both cases, the streamed preview and Flux return match the prepared resident playback sample for sample.

Both cases failed before the change. All eight focused Swift tests passed after it. Logs are in `TestBuilds/r994-parked-loop-cache-reuse/`. Cache delivery on the A10X and the remaining T05 comparisons stay open.

### R994 Prepared audio on Play from a parked loop

The TDJ1 1.6.8.67 replay ran 32 starts from an armed loop on a parked deck. It covered 0.8× and 1.25×, both Sync settings and 64- and 128-frame callbacks. The starting position was Loop In or just before Loop Out. Across the measured entries and bounds, rounding differed by at most 0.684 source frames.

In all 16 ready cases, TDJ1 read the prepared cache and became audible one frame after the scheduled start. The tagged PCM shows an initial linear fade. All 16 cold controls stayed silent in the measured window. The fixture arms the loop before Play and supplies the cache record.

GenErik now checks the two existing saved-loop slots on the first render of ordinary Play. It checks the generation, bounds, rate and available PCM. A ready cache starts on the selected frame and uses the linear entry fade when the deck is silent. The cold path keeps live Key Lock and the existing start clock. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The native test covers immediate and queued Play, both slots, wrong bounds and cancelled tickets. It checks the first audible sample and early fade gain. The queued case preserves the start frame and keeps the peer audible. The app test uses the memory-loop command with streamed audio at 44.1 and 48 kHz output. Both regressions failed before the fix.

The native checks, 17 focused Swift tests and iOS ARM64 syntax check passed. All 96 held-loop control records matched the earlier replay byte for byte. The scripts and outputs are in `TestBuilds/r994-parked-loop-play/` and `TestBuilds/r994-parked-loop-play-recall-control/`. Physical iPad acceptance and wider paired PCM checks remain open.

### R994 Prepared audio that arrives after Play from a parked loop

The TDJ1 1.6.8.67 replay ran 80 starts at 0.8× and 1.25×. It used both Sync settings, 64- and 128-frame callbacks and starts at Loop In or just before Loop Out.

In the 48 delayed cases, the replay supplied tagged prepared audio 128, 512 or 1,024 output frames after Play. TDJ1 became audible one frame after delivery in every case. The start time, entry, loop bounds and cursor matched the 16 ready and 16 cold controls. The cold controls stayed silent in the measured window.

GenErik starts live Key Lock on time when prepared audio is missing. The renderer checks the original preparation tickets at callback boundaries. A matching cache takes over at the current source position with the existing two-millisecond blend. If file pages are missing, the renderer requests them through the existing read-ahead worker. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The native regression checks immediate and queued Play, both cache slots, invalid bounds and continuous peer audio. It starts a long loop away from the warm file pages and checks that read-ahead restores prepared audio without stopping playback. The ARM replay, input digests and check logs are in `TestBuilds/r994-parked-play-late/`. Physical acceptance and wider music comparisons remain open. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

The native renderer and iOS ARM64 syntax checks passed. Native SwiftPM passed all four focused playback-controller tests across seven cases. [Signed iPad build 345](../testing/builds/345.json)

### R994 Stereo music on Play from a parked loop

The build 345 source replay compares two stereo excerpts with TDJ1 1.6.8.67. Both engines use the same source and prepared PCM. The 44.1 kHz cases cover 0.8× and 1.25×, both Sync settings, and starts at Loop In or just before Loop Out. Each run plays one deck. The follow-up adds an audible peer and a running reference clock. [Two-deck loop Play](#r994-synced-saved-loop-play-with-a-running-peer)

All 32 ready cases started audio at output frame one in both engines. In the 64 delayed cases, TDJ1 stayed silent until the prepared audio arrived. GenErik started with live Key Lock and blended into the cache. It measured zero silent stereo frames after the first frame in all 96 cases. Each engine settled to its own ready-case PCM.

TDJ1 read 318 prepared frames before the selected position at 0.8× and 204 at 1.25×. Both leads are about 255 source frames, or 5.8 ms. GenErik started at the selected position. In 32 extended replays, the offset stayed within one output frame of that lead through at least two wraps. After alignment, all 224 measured windows had a relative RMS difference below 0.17%.

T05 is a confirmed difference. The exact-frame Play contract still applies. Release acceptance needs a decision on whether saved-loop Play should keep that contract or use TDJ1's audio pre-roll. The replay and verification receipts are in `TestBuilds/r994-parked-play-stereo/`. [Transport contract](../../ARCHITECTURE.md#musical-state-must-remain-trustworthy)

### R994 Synced saved-loop Play with a running peer

The replay adds an audible reference deck to the build 345 and TDJ1 comparison. The 192 cases use two stereo excerpts, 64- and 128-frame callbacks, and 0.8× and 1.25× on the incoming deck. The replay supplies the reference clock phase. It tests ready, delayed and absent cache delivery at Loop In and just before Loop Out.

The reference deck matched its own uninterrupted control sample for sample in each engine. GenErik's resident and file-backed renders agreed in all cases. Both streamed decks reported zero source misses. All 64 delayed host cases reached the ready-case PCM after the blend.

- At Loop In, the 48 queued launches differed by one output frame. The 48 immediate starts agreed on the launch sample and differed by at most 0.9375 source frames in their requested entry. In ready queued cases, TDJ1 audio entered 254 output frames before its launch. GenErik entered one frame after its launch.
- Near Loop Out, the proposed aligned position reached or passed the loop end. TDJ1 selected Loop In in all 96 cases. It queued the start in 48 cases, with waits from 310 to 2,637 output frames. GenErik started immediately at the exact selected position and kept the loop armed. This follows the playable-bounds rule in the Play contract.

The core regression checks source preparation and Play against an audible peer with an in-range advance, a rounded Loop Out and a position past Loop Out. It verifies both deck positions through the next buffer. All six focused Swift cases passed. The reference and host receipts are in `TestBuilds/r994-queued-loop-peer/`. [Beat Lock tests](../../Replica/Tests/TDJCoreTests/BeatLockTests.swift)

T05 remains different. A01 still needs paired streamed seeks and other loop transitions. Physical iPad acceptance stays deferred.

### R994 Parked loop Play at 48 and 96 kHz output

The RC 3 source replay added 384 host cases at 48 and 96 kHz output. It replayed the 192 earlier 44.1 kHz controls and used the archived TDJ1 mixer at its original rate. The replay mapped each callback boundary from the 44.1 kHz clock.

At both rates, the peer matched its uninterrupted control sample for sample. Resident and streamed output matched, with zero missed reads or silent frames after onset. All 128 delayed cases settled to the ready-case PCM. At Loop In, the largest difference in queued launch time against TDJ1 was 33 microseconds. Near Loop Out, all 192 higher-rate cases kept the exact selected frame and started immediately.

The prepared PCM still differs from the resampled 44.1 kHz GenErik control by up to 13.56% relative stereo RMS. A fractional reference-frame shift reduced the error below 0.42% in the four highest-error prepared cases at Loop In and near Loop Out. The fitted shifts were within 0.012 reference frames of the initial cache-frame rounding difference. The probe measured alignment on the captured audio. The renderer still uses fractional cache reads at higher output rates. [Cache reader](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The native check now covers all three output rates, both cache slots, immediate and queued starts, and delayed or invalid cache delivery. It verifies the source clock and each fade duration. The paired receipts, phase measurements and input digests are in `TestBuilds/r994-parked-play-output-rates/`. T05 stays different, and physical iPad acceptance stays deferred. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [RC 3 build record](../testing/builds/346.json)

### R994 Reference sample phase during parked loop Play

At higher output rates, the renderer interpolates between the two samples that the 44.1 kHz mixer would read. It uses the original Play time, including when the cache arrives late. When the two reads straddle Loop Out, it wraps each reference sample separately. The musical cursor and queued launch keep their existing timing. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

All 576 music comparisons retained their launch, source position and peer continuity results. Resident and streamed output matched, with zero missed reads or silent output after onset. In the 256 higher-rate cases with ready or delayed PCM, peak settled relative RMS error against the resampled 44.1 kHz GenErik control fell from 13.56% to 0.0010%. Twelve 44.1 kHz and cold higher-rate controls matched their original PCM byte for byte.

The focused native regression reproduced the mismatch before the fix. It passed after the fix with ready and late cache delivery through repeated fractional wraps. The signed iPad archive passed signature, embedded framework and digest checks. The receipts are in `TestBuilds/r994-parked-play-reference-phase/`. The TDJ1 Play pre-roll decision and physical A10X acceptance remain open. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [Build 347](../testing/builds/347.json)

### R994 Prepared loop openings on the Play clock

If preparation supplies only the opening, parked-loop Play now reads that PCM on the same 44.1 kHz reference clock as a complete cache. The renderer still fades to live Key Lock at the end of the opening. The complete-cache reader applies its rounding tolerance before wrapping, so an exact Loop Out read uses Loop In. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The 288 paired music cases kept their launch, source position, uninterrupted peer audio and zero missed source reads. The largest opening error at 48 or 96 kHz fell from 11.96% to 0.000008% relative stereo RMS against the resampled 44.1 kHz GenErik control. The 128 higher-rate prepared cases include ready and late delivery. Resident and streamed playback matched and stayed audible after onset.

The native checks reproduced the phase error in a prepared opening and the incorrect reference read on the eighth wrap of a complete cache. Both checks passed after the change. They also verified the fade into live Key Lock. The signed archive and the replay receipts are recorded for build 348. Physical A10X acceptance stays deferred. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [Build 348](../testing/builds/348.json)

### R994 Recall at an earlier prepared rate

A deck can retain prepared Key Lock audio for two rates. Recall carried only the ticket for the last selected rate. If the tempo returned to the earlier rate while the peer deck played, GenErik used live Key Lock even when the matching cache was ready.

Recall now sends the two saved-loop tickets for the track generation. The renderer checks the current rate, loop bounds and PCM coverage. A queued preview can recheck both tickets when its first audio is due. The renderer rejects cancelled and replaced tickets. Preparation still requires an idle transport. [Recall command](../../Replica/Sources/TDJCore/SampleTransport.swift) · [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The regression queued the tempo change and recall together. It reproduced the miss with both Sync settings and in either cache slot. The corrected preview and Flux release matched the prepared control sample for sample. All nine selected Swift tests passed. The native check covered early delivery, cancellation, replacement and late delivery at 44.1, 48 and 96 kHz output. The iOS ARM64 syntax check passed. Evidence is in `TestBuilds/r994-saved-loop-rate-readmission/`. Missing or insufficient prepared audio still uses live Key Lock. Physical acceptance remains deferred.

### R994 Prepared audio at the start of a long saved loop

At 0.5× and 0.625×, the four- and six-beat test loops require 143,482 to 267,002 prepared frames. The slot holds up to 141,055 frames. GenErik now prepares the opening while idle when the whole loop cannot fit. It leaves one cache record between the prepared span and Loop Out, and blends into live Key Lock as the prepared samples run out.

The original TDJ1 renderer played the opening with the same bounded source PCM. All 64 early lifts on long loops matched the destination and deadline. The largest handoff level difference fell from 7.80 dB with live Key Lock to 0.0024 dB with the prepared opening. The largest relative stereo RMS error during the handoff was 0.052%. The 32 one-beat controls reproduced their prepared output. [Preparation](../../Replica/Sources/TDJCore/SavedLoopKeylockPreparation.swift)

The 128 host replays near the cache end included 64 Flux lifts. Simply admitting the opening caused a jump when the cache ran out. Blending into live audio reduced that jump, but six lifts still showed a larger step at the start of the release fade. The release now captures both parts of the outgoing blend. All 128 replays kept their source and output timing. The largest handoff step fell from 35.65% to 32.30% of full scale against the live-only control. Resident and streamed PCM matched with no silent frames. Both modes recorded four samples above full scale in the measured windows. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The replays used two 44.1 kHz stereo excerpts and host decoders with prepared source reads. The Swift regression failed before the change and then passed at both speeds with 44.1 and 48 kHz output. All nine focused Swift tests, the native renderer check and the iOS ARM64 syntax check passed. The cache budget and idle preparation gate apply. Sustained A10X playback, other source rates and the long-loop wrap still need evidence. Logs, fixture scripts and source digests are in `TestBuilds/r994-long-saved-loop/`.

### R994 Repeated long saved-loop wraps

The host replay compared the original TDJ1 ARMv7 mixer with GenErik source `229606cc`. It used two 44.1 kHz stereo excerpts, four-beat loops at 0.5× and 0.625×, both Sync settings and 64- and 128-frame callbacks. The 16 held replays each crossed Loop Out twice. All 32 wraps matched the reference frame. All 48 Flux lifts near the first wrap matched the release destination and deadline.

The 138,855-frame prepared opening matched TDJ1 within 0.000016% relative stereo RMS error. After the transition to live Key Lock, the stereo error in the measured wrap windows reached 175%. The largest Flux handoff level difference was 7.11 dB. Resident and streamed output matched sample for sample. The measured windows contained zero silent frames or samples above full scale. The streaming decoder reported zero missed output frames, and the reference deck remained audible.

An isolated host build kept 185,055 prepared frames through Loop Out and the Flux handoff at 0.5×. Across 16 replays of one excerpt, the largest relative RMS error was 0.000051% across the wrap windows and 0.000147% at the handoff. All tested positions and deadlines matched. The longer span used 369,600 additional bytes of stereo PCM for this fixture. The app still needs a memory-bounded way to retain TDJ1 output through longer loops. Physical acceptance remains deferred. Replay scripts, input hashes and results are in `TestBuilds/r994-long-loop-wrap/`.

### R994 Long loops within the PCM budget

Two host prototypes used the current 1,128,440-byte PCM budget per cache slot. One kept floating-point PCM at the opening and tail. The other kept the whole span in packed 24-bit PCM for four-beat loops or 16-bit PCM for six-beat loops. The packed spans used 881,020 to 1,110,330 bytes. The comparison used two 44.1 kHz stereo excerpts at 0.5× and 0.625×, both Sync settings and 64- and 128-frame callbacks.

Keeping the opening and tail reproduced audio at both wraps. The missing middle needed live Key Lock. Relative stereo RMS error during a Flux lift from that section reached 214%. Packed PCM kept the error below 0.006% across both passes of every held loop. It also stayed below 0.022% for the 118 Flux handoffs with matching timing. The packed renderer had zero silent frames and matched TDJ1's above-full-scale sample counts in the measured windows. Resident and streamed output matched sample for sample, with zero missed reads.

Both layouts matched all 64 held wrap frames and all 128 Flux destinations. Ten synced lifts around the 0.625× six-beat wrap differed by one output frame in this comparison. The largest handoff error in those cases was 32.8% relative RMS. The later [matched-clock replay](#r994-flux-lift-from-the-same-master-clock) checks that difference with the same clock in both engines.

The first packed prototype could round a positive peak past the signed 24-bit limit. A polarity-inverted fixture reproduced the sign change. Limiting the integer magnitude before storage reduced its maximum absolute sample error from 2.84 to `2.39e-7` of full scale. The updated prototype passed the iOS ARM64 syntax check and two host sanitizer replays.

Across eight Mac runs, the median 95th-percentile render time for the same 128-frame workload rose from 19.52 to 20.13 microseconds. The prototype uses a temporary full float buffer during preparation. Production needs to bound that buffer as well as the published cache. Longer spans, other output rates and physical acceptance remain open. Replay data and input digests are in `TestBuilds/r994-bounded-long-loop/`.

### R994 Flux lift from the same master clock

The first archive fixture anchored the master clock at the preview. The host kept the clock from the start of the reference deck. At 75 BPM, TDJ1 schedules beat nine at frame 317,520 from beat zero, or at frame 317,519 from beat two. The original comparison used different anchors. Re-anchoring the host to beat two through the tempo command exposed the same one-frame difference with both engines on the same clock.

Fixed-grid synced Flux lifts now convert the target beat from the reference clock at 44.1 kHz as well as at other output rates. The native regression reads the loop state immediately before and after the release frame. It covers the running reference and the re-anchor. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Native check](../../Replica/Scripts/keylock-render-check.cpp)

Across 128 paired lifts, the corrected renderer matched every TDJ1 deadline and source destination. The previous renderer landed one frame late in 20 cases with the same clock anchors. Resident and streamed output matched, with zero missed source reads. A separate packed-cache prototype with the correction had at most 0.011% relative stereo RMS error at the handoff. The production path still uses live Key Lock when the prepared opening runs out.

The 28 earlier nominal releases reproduced their baseline results. All 84 stereo varispeed seam controls, 30 focused Swift tests, the native renderer check and the iOS ARM64 syntax check passed. Physical acceptance remains deferred. Clock traces, replays and input hashes are in `TestBuilds/r994-loop-exit-clock/`.

### R994 Packed saved-loop preparation

GenErik can now prepare the whole Key Lock span for saved loops that exceed the float cache and fit in packed PCM. It uses 24-bit storage when that fits the full span and 16-bit storage when the longer span needs it. The worker packs each finished record from its existing synthesis queue. Only the final overlap stays in the buffer. One scale per record keeps the quantisation step small in quiet passages and supports peaks above full scale.

Both the preparation buffer and each published payload stay within 1,128,440 bytes. The largest tested four-beat payload used 1,110,666 bytes. The longest tested six-beat payload used 1,092,716 bytes for 273,055 frames. The renderer reads the packed records in place. Preparation keeps the idle gate. Recall checks the track generation, rate and ticket before it admits the cache. Loops that exceed both packed limits still get a prepared opening and continue with live Key Lock.

The production worker and renderer completed 184 paired host replays against TDJ1. They used two stereo excerpts, four- and six-beat loops at 0.5× and 0.625×, and both Sync settings. The 32 held cases each ran through two wraps. All 152 Flux lifts matched the reference deadline and destination. The largest relative stereo RMS error was 0.0027% over a held loop and 0.013% at a handoff. Resident and streamed audio matched sample for sample with zero missed reads. The replay also rejected stale tickets and truncated payloads.

The focused Swift tests passed, including ten loop cases across 44.1 and 48 kHz output. The native renderer and iOS ARM64 syntax checks passed. Two streamed Flux lifts passed AddressSanitizer and UndefinedBehaviorSanitizer. Across eight Mac trials at 128 frames, the median 95th-percentile render time was 18.73 microseconds with packed PCM and 18.75 microseconds with float PCM. Physical acceptance remains deferred. Source digests and results are in `TestBuilds/r994-packed-saved-loop-production/`.

### R994 Prepared loop seams at other output rates

At fractional output positions just before Loop Out, the held voice read its second interpolation sample from the audio beyond the loop. TDJ1's reference output returns to Loop In at that point. The renderer now prepares the two cache offsets when it publishes PCM. The held voice and outgoing Flux voice use the same interpolation from the last loop sample into Loop In.

The host replay compared 432 cases at 44.1, 48 and 96 kHz output. It used two 44.1 kHz excerpts and four- and six-beat loops at 0.5× and 0.625×. The higher-rate comparisons linearly resampled TDJ1's 44.1 kHz mix from matched absolute clock times. The largest held seam error fell from 14.13% to 0.044% relative stereo RMS at 48 kHz and from 11.85% to 0.037% at 96 kHz. The 144 cases at 44.1 kHz reproduced their previous PCM byte for byte. All 336 Flux lifts kept the reference deadline and source destination. Resident and streamed playback matched with zero missed source reads.

One synced six-beat lift at 48 kHz still showed 9.34% handoff error. Both renderers reproduced it. The [late-lift clock check](#r994-clock-phase-for-late-flux-lifts) revisits that case. The seam fix passed the native regression at 32, 48 and 96 kHz, five focused Swift tests and the iOS ARM64 syntax check. Physical acceptance remains deferred. Inputs, regressions and replay data are in `TestBuilds/r994-packed-output-rates/`.

### R994 Clock phase for late Flux lifts

When a lift arrived after the scheduled fade start, the mixer converted the difference between two rounded output frames back to the reference rate. In two synced six-beat lifts at 48 kHz, it read one prepared cache frame too early. The mixer now measures the late start directly on the absolute 44.1 kHz reference clock. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

Across 432 paired host replays at 44.1, 48 and 96 kHz, all 336 Flux lifts matched TDJ1's deadline and source destination. Handoff error on the two affected 48 kHz lifts fell from 9.34% to 0.025% on Dune and from 3.44% to 0.013% on I Like It, measured as relative stereo RMS. Error stayed the same in the other cases. Resident and streamed audio matched sample for sample, with no missed reads or silent frames in the measured windows. Eighteen replays with the production renderer reproduced the diagnostic results across the three output rates.

The native regression failed before the fix and passed after it. It checks late starts at 22.05, 32, 48 and 96 kHz against 44.1 kHz. Four focused Swift tests and the iOS ARM64 syntax check passed. Physical acceptance remains deferred. Replays, logs and digests are in `TestBuilds/r994-late-flux-clock/`. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

### R994 Whole-loop cache for eight-beat recalls

Eight-beat loops at 0.5× and 0.625× exceeded the 16-bit stereo cache. The opening was prepared, and live Key Lock took over for the rest of the loop. The preparation worker now uses 12-bit PCM when the whole loop fits only at that depth. It packs two samples into three bytes with a scale per record. The renderer reads each frame directly from the cache. [Preparation](../../Replica/Sources/TDJCore/SavedLoopKeylockPreparation.swift) · [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The four test payloads used 872,493 to 1,083,821 bytes. The slot limit is 1,128,440 bytes. The largest full-payload error against the same float cache was 0.042% relative stereo RMS. The largest error in one record was 0.082%. All eight 16-bit and 24-bit control payloads reproduced their previous bytes. Longer loops that exceed the 12-bit capacity still use a prepared opening and continue with live Key Lock.

The 96 paired host replays used two stereo excerpts at 44.1, 48 and 96 kHz output. A repeated second at the end of each excerpt supplied source audio beyond Loop Out. The higher-rate comparisons resampled TDJ1's 44.1 kHz mix at the same clock positions. The replays included 24 holds through two wraps and 72 Flux lifts. All 72 lifts matched TDJ1's deadlines and source positions. Resident and streamed output matched, with no missed reads or silent frames in the measured windows.

The largest wrap error fell from 195.36% to 0.090% relative stereo RMS. The largest Flux handoff error fell from 261.70% to 0.220%. The largest opening error rose from 0.011% to 0.037%. The production worker and renderer reproduced 24 of the paired replays and both tested payloads exactly.

Eight Mac trials measured 128-frame callbacks in the middle of the half-speed loop. The median 95th-percentile time fell from 47.62 to 17.90 microseconds. A streamed 48 kHz lift passed AddressSanitizer and UndefinedBehaviorSanitizer.

The Swift regression reproduced the cache fallback before the fix. All four focused Swift tests passed after the fix. They include the eight-beat cases and a 12-beat fallback control at 44.1 and 48 kHz. The native renderer and iOS ARM64 syntax checks passed. Physical acceptance remains deferred. Replays, source digests and validation logs are in `TestBuilds/r994-oversized-loop/`.

### R994 Bounded read-ahead for sixteen-beat loops

The 16-beat loops at 0.5× and 0.625× need 572,255 to 713,055 prepared frames, including pre-roll and post-roll. Packed 12-bit PCM takes 1.72 to 2.14 MB. The best tested compression estimate for independent records still exceeds the 1,128,440-byte slot limit on both I Like It fixtures. The reference uses the original TDJ1 mixer and supplied prepared records. The two host excerpts include a repeated tail beyond Loop Out.

In 96 paired replays, the full float cache reduced the worst wrap error from 153.14% to 0.012% relative stereo RMS. The worst Flux handoff error fell from 210.83% to 0.247%. All 72 lifts matched TDJ1's release deadlines and source positions. The replays used both Sync settings and 44.1, 48 and 96 kHz output. The higher-rate comparisons resampled the 44.1 kHz reference at the same clock positions.

The disk-backed prototype reused the app's streaming tables and 8,192-frame blocks. It kept the opening and Loop Out resident and moved a read-ahead window with the playhead. It used 1,102,448 bytes for PCM and reader state. Its 96 outputs matched the full float cache byte for byte, with resident and streamed track sources. The host fixture writes the prepared file before playback. The worker services reads outside the render callback.

The first prototype covered a simulated 0.74-second worker stall in both tested holds. A 1.49-second stall exhausted the read-ahead and produced about 0.6 seconds of silence. A 512-reference-frame fade to live Key Lock removed those gaps from all 12 repeated stall cases. They used all three output rates and both source paths. The 12 paired cases without the stall kept their previous samples.

An unsynced lift on Dune still read past the ready pages during the worker stall. The prototype now checks the incoming fade range before it admits prepared audio. It also fades the released voice to live Key Lock when the read-ahead runs out. All 48 stalled lifts across the three output rates kept their transport reports and completed without missed reads or silent runs. The guarded prototype also reproduced all 96 replays without stalls.

Eight Mac trials measured the thread CPU time of 128-frame audio callbacks at 44.1 kHz. The median 95th-percentile time rose from 17.06 to 18.56 microseconds with the guarded file reader. The measurement excludes worker service. The iOS ARM64 syntax check and the sanitised replay of the original failing lift passed.

At source `80fcf671`, the app used live Key Lock after the prepared opening of these loops. The prototype established the reader and fallback behaviour for integration. Physical acceptance remains deferred. Results and failed attempts are in `TestBuilds/r994-sixteen-beat-loop/`.

### R994 File-backed cache in saved-loop playback

Long saved loops now use a file-backed cache when the complete loop exceeds the packed PCM limit. The idle worker writes one stereo synthesis record at a time and publishes the reader only after its opening and wrap pages are ready. The reader owns the open file after the worker removes its temporary path. If preparation fails, the app can still prepare the opening under the existing policy.

The render callback reads ready pages and requests read-ahead. The playback worker loads up to two blocks per active reader per pass. The cache keeps the opening and wrap pages ready while the playhead moves. A stale ticket cannot admit a reader after a track change. The worker reclaims the reader after the voice releases it.

All 96 production replays matched the full-memory control sample for sample. They cover 16-beat holds and Flux lifts at 0.5× and 0.625×, with 44.1, 48 and 96 kHz output. The reader used 1,102,480 bytes per cache. All 60 simulated stalled holds and lifts kept their transport reports and completed without silent gaps or missing cache reads.

The lifecycle check rejected stale and truncated files, kept the two deck clocks aligned through a wrap and reclaimed both readers. It passed with AddressSanitizer and UndefinedBehaviorSanitizer. Eight Mac trials measured a median 95th-percentile callback CPU time of 18.57 microseconds with the production file reader. The same workload took 17.57 microseconds with the full-memory control. The measurement excludes worker service.

The Swift regression reproduced the change in audio after a wrap on the old source. The prepared audio now repeats at both tested output rates. All four focused Swift tests, the native renderer check and the iOS ARM64 syntax check passed.

Physical acceptance remains deferred. The replays, failed attempts and source digests are in `TestBuilds/r994-production-long-loop/`. [Preparation](../../Replica/Sources/TDJCore/SavedLoopKeylockPreparation.swift) · [Transport](../../Replica/Sources/CTDJTransport/TDJTransport.c)

### R994 Read-ahead at both prepared saved-loop rates

An alternate tempo prepared while parked could fall back to live Key Lock during a held loop. Its file reader kept the opening and wrap pages, so the middle of the loop was cold. Both prepared rates now follow the playhead during the hold. The playback worker serves the active reader first, then reads up to one block for each standby reader per pass.

All 48 host replays matched the full-memory control sample for sample and kept the same transport positions and states. They cover 16-beat loops at 44.1, 48 and 96 kHz output, with Sync on and off. The replays change from 0.625× to 0.5× and back, then lift with Flux. They use two stereo excerpts and both resident and streamed sources. The previous source differed in all 24 mid-loop cases.

The focused Swift and native renderer checks passed. The evidence is in `TestBuilds/r994-long-loop-tempo-read-ahead/`. Physical acceptance remains deferred.

### R994 Reference tick before a long-loop tempo return

TDJ1 rounds the elapsed-frame conversion before it multiplies by tempo. The GenErik calculation could land one tick later when it multiplied first. A synced 16-beat loop reproduced the difference. Changing from 0.625× to 0.5× just before Loop Out and back read the returning cache nine frames late. GenErik now follows the reference operation order for this clock.

The paired replay used the supplied TDJ1 ARMv7 code, two stereo excerpts, both Sync settings and 44.1 kHz output. All 48 tempo deadlines and all 24 Flux deadlines and destinations matched. Resident and streamed GenErik playback matched sample for sample. Twenty-two cases reproduced the previous output byte for byte.

In the two affected cases, the largest settled return error fell from 55.83% to 0.000017% relative stereo RMS. The largest fade error across the full matrix was 0.225%. The Swift regression reproduced the nine-frame discrepancy on the previous source. All 17 focused Swift tests, the native renderer check and the iOS ARM64 syntax check passed. Physical acceptance remains deferred. Evidence is in `TestBuilds/r994-long-tempo-tdj1/`.

### R994 Held-loop tempo changes at 48 and 96 kHz output

The held loop now schedules a tempo change from the absolute 44.1 kHz reference deadline. The prepared voice keeps the corresponding fractional read phase. The next tempo edit and an unsynced Flux lift use the reference cache index before projecting the source position.

The host replay uses the same 24 TDJ1 captures at 48 and 96 kHz output. One pass uses fixed 128-frame callbacks. Another maps each TDJ1 callback to the output clock. Each comparison resamples the original stereo mix at the same absolute frame times.

All 192 tempo deadlines and all 96 Flux deadlines and source positions matched the reference. Before the fix, 76 tempo deadlines differed by one output frame and four Flux positions differed by five source frames. The largest settled error fell from 72.79% to 0.128% relative stereo RMS. The largest fade error fell from 61.06% to 1.74%.

Resident and streamed playback matched sample for sample, with no missed source reads. All 24 controls at 44.1 kHz reproduced the previous PCM byte for byte. Eight replays with an unprepared alternate tempo kept their audio and exited the loop.

The Swift regression passed at both output rates. All 18 focused Swift tests, the native renderer check and the iOS ARM64 syntax check passed. Physical acceptance remains deferred. Evidence is in `TestBuilds/r994-long-tempo-output/`.

### R994 Prepared tempo phase at 11.025 and 22.05 kHz

At these output rates each sample spans a whole number of TDJ1 reference frames. The 512-frame lead also spans a whole number of output samples. The held loop keeps the prepared cache on that reference clock through the next tempo edit and Flux lift.

The 96 stereo comparisons use two excerpts, both Sync settings and two callback schedules. They match all 192 tempo deadlines and all 96 Flux deadlines and source positions. The largest settled error fell from 33.95% to 0.23% relative stereo RMS at 11.025 kHz and from 33.82% to 0.23% at 22.05 kHz. All measured fades improved. The largest fade error is 21.30% at 11.025 kHz and 20.32% at 22.05 kHz.

All 216 controls from 44.1 to 192 kHz reproduced the previous audio, deadlines and positions. At 88.2 and 192 kHz the host replays also match the TDJ1 deadlines and Flux destinations. Their largest settled errors are 0.104% and 0.128%.

The initial 16, 24 and 32 kHz comparisons used different reference command frames in some cases. The [matched command replays](#r994-matched-command-timing-at-16-24-and-32-khz) separate that difference from the prepared read phase.

The Swift stereo regression failed before the fix. All ten focused Swift tests, the native renderer check and the iOS ARM64 syntax check passed. Eight replays that lacked the alternate cache kept audible playback and completed Flux. A fresh run of the supplied ARMv7 executable produced the same stereo reference bytes in the before-wrap case. Physical acceptance remains deferred. Evidence is in `TestBuilds/r994-long-tempo-additional-rates/`.

### R994 Matched command timing at 16, 24 and 32 kHz

At these rates one output sample can represent multiple TDJ1 reference frames. The replay uses the nearest 44.1 kHz frame for the output sample that received each tempo edit or lift. This moved 82 of 216 commands by one reference frame. All 24 archive cases that kept their command times reproduced the previous PCM byte for byte.

GenErik now schedules the held-loop edit on the same reference clock. It records the correction when it rounds the deadline to an output sample. Queued edits keep that correction until the prepared voice starts. The queue keeps its previous capacity.

All 144 stereo replays match the 288 tempo deadlines and 144 Flux deadlines and source positions. Across the three rates the largest settled error fell from 75.74% to 0.231% relative stereo RMS. The largest fade error fell from 67.77% to 4.98%. All four closely spaced tempo replays matched their deadlines and Flux destinations.

Two 16 kHz lifts without a tempo change now match the TDJ1 destination. Their largest settled error fell from 72.15% to 0.114%. The other 46 lifts and all 312 earlier output-rate controls reproduced the previous audio and positions.

The new Swift regression caught a five-frame destination difference at 32 kHz. All ten focused Swift tests, the native renderer check and the iOS ARM64 syntax check passed. Playback stayed audible and completed Flux in all 12 replays without the alternate cache. Physical acceptance remains deferred. Evidence is in `TestBuilds/r994-long-tempo-canonical/`.

### R994 Phase correction at the prepared loop wrap

The transport could wrap the playhead before the phase-corrected cache read reached Loop Out. The reader then took one sample from before Loop In. After the queued preview lead-in, the corrected read now wraps within the prepared loop. This applies to both the held voice before a tempo change and the new voice during its fade.

The largest stereo fade error fell from 21.30% to 1.94% relative RMS at 11.025 kHz and from 20.32% to 0.82% at 22.05 kHz. At 48 kHz it fell from 1.74% to 0.42%. A fresh run of the supplied ARMv7 executable reproduced the reference PCM for the 22.05 kHz case.

All 456 music replays match the previous tempo deadlines and Flux destinations. The measured settled windows keep the same error. Resident and streamed playback match sample for sample. Of the 456 replays, 388 reproduce the previous audio byte for byte. Four queued edits also reproduce their previous output.

The native regression places a distinct sample immediately before Loop In. The settled repeat at half and quarter reference rate now matches the samples at 44.1 kHz. All ten focused Swift tests and the iOS ARM64 syntax check passed. Physical acceptance stays deferred. Evidence is in `TestBuilds/r994-held-loop-fade-phase/`.

### R994 Reference gains for independent held-loop tempo fades

The original TDJ1 replay gives the retiring and incoming voices separate stereo tags. The retiring voice starts to fade one reference frame before the new voice enters. At the deadline the old voice reaches zero and the new voice reaches full gain. GenErik now uses the 44.1 kHz clock to set those gains for an independent fade between two prepared voices. The test compares all 65 samples of the tagged fade at 11.025 kHz, including the deadline. Both gains match.

In 456 music replays the largest fade error fell from 1.94% to 0.53% relative stereo RMS at 11.025 kHz. At 48 kHz it fell from 0.416% to 0.275%. Nine individual windows rose by at most 0.035 percentage points. All replays kept their tempo deadlines, Flux destinations and measured settled error. The native regression verifies each voice at half and quarter reference rate. All ten focused Swift tests, the native renderer check and the ARM64 iOS syntax check passed.

The 12 replays that lacked the alternate cache kept audio and completed Flux. Physical acceptance remains deferred. Evidence is in `TestBuilds/r994-held-loop-reference-gain/`.

### R994 Reference timing for overlapping held-loop tempo fades

TDJ1 starts to retire the middle voice one reference frame before the third voice enters. In a 32 kHz replay with 128-frame callbacks, GenErik started that retirement 58 output samples early. The renderer now schedules the retirement on the TDJ1 reference clock and captures a full prepared tail when two fades overlap. The native regression uses a distinct stereo tag for the middle voice and checks the two callback schedules.

The archived ARMv7 binary replay covered two stereo excerpts, 0.5× and 0.625× tempo, Sync on and off, and edits 128 reference frames apart. Across 48 comparisons, the largest fade error fell from 34.97% to 0.40% at 24 kHz, from 34.28% to 0.72% at 32 kHz, and from 12.53% to 0.47% at 48 kHz. The figures use relative stereo RMS. Individual windows rose by at most 0.35 percentage points. All comparisons matched the projected TDJ1 deadlines and Flux destinations. Resident and streamed sources produced identical captures. The measured windows outside the tempo fades reproduced their previous results.

The 456 isolated-fade controls reproduced their audio samples. In four further comparisons with 256 reference frames between edits, the largest error at 24 kHz fell from 0.98% to 0.55%. Both 32 kHz comparisons reproduced their audio samples. The 12 replays without an alternate cache kept audio and completed Flux. The native renderer check, ten focused Swift tests with Xcode and the ARM64 iOS syntax check passed. Physical acceptance remains deferred. Evidence is in `TestBuilds/r994-overlapping-held-loop-clock/`.

### R994 Saved-loop recall at the file boundaries

An early lift can start the incoming voice before frame zero, including when the outgoing preview has become audible. The prepared cache now serves the incoming voice after its first readable segment. A silent outgoing preview can retire without reading from the file. When both voices can meet at the handoff, the outgoing preview starts its fade at the beginning of that mixer segment. The renderer retains the outgoing fade when the incoming voice still needs silent pre-roll. [Renderer source](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The 90 file-start replays matched all release deadlines. All 60 playable TDJ1 requests matched their source frame. The other 30 used GenErik's existing Loop In fallback for requests before the file. All 60 playable cases stayed within 0.23% relative RMS error after the handoff. Fifty-five of 59 audible handoff windows stayed within 0.3%. The [reference-clock replay](#r994-early-saved-loop-lift-on-the-reference-clock) revisits the other four handoffs. The earlier 40 paired releases away from the file boundary also reproduced exactly.

The file-end PCM test runs TDJ1's original PCM16 decoder against a finite audio fixture. The decoder zero-fills the part of a request past the end of the file. All 58 native cache records from 20 short-read replays matched within `4.53e-7` relative RMS error. The archive can also synthesise later tail records. The native worker stops requests whose chunk starts beyond the source. This comparison covers cache output, and it leaves TDJ1's terminal playback mix open.

Eleven focused Mac cases passed. The playback controller test kept a loop that ends at EOF active through a wrap. After lift, the deck reached Ended at the file length. Resident and streamed audio matched sample for sample, with no streaming continuity errors. Physical iPad acceptance stays deferred. The evidence, failed attempts and input digests are in `TestBuilds/r994-keylock-boundary.HIlPA8/`. [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 Early saved-loop lift on the reference clock

Before this change, output-frame rounding moved eight unsynced Key Lock releases one grid tick at 48 and 96 kHz.
The transport now projects the read head and delay on the 44.1 kHz reference clock.
The audio handoff still uses its scheduled output frame. Stream preparation uses the same projection and supports native-rate file-end destinations.
[Transport](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Stream preparation](../../Replica/Sources/TDJCore/SourceControlPlanning.swift)

The early file-start stereo replay uses the original TDJ1 mixer and cache with one 44.1 kHz WAV excerpt.
All 180 playable destinations and all 270 deadlines match across 44.1, 48 and 96 kHz output.
The 90 destinations before the file use Loop In. Resident and streamed renders match, with zero missed reads.

Three of the four earlier 44.1 kHz fade differences now match within 0.00019% relative RMS.
In the fourth case, TDJ1 leaves 129 silent frames between voices. GenErik mixes the incoming voice earlier to shorten that gap.
For the other playable cases, maximum fade RMS error is 0.00019% at 44.1 kHz, 6.52% at 48 kHz and 0.772% at 96 kHz.
The higher-rate comparison uses linearly resampled TDJ1 PCM. At 48 kHz some settled reads differ by about one cache frame.
An isolated deadline-phase trial reduced several 48 kHz errors and increased some fade errors. It remains outside the app source.
A second trial kept that phase through signed pre-roll. Its largest settled 48 kHz error fell from 5.94% to 0.221%.
Its largest 96 kHz settled error fell from 0.722% to 0.221%. Positions and deadlines stayed the same in both sets.
The largest fade error in that trial was 3.06% in a synced lift. Further checks of `deadline-signed-phase.c` remain open.
The stereo differences and physical acceptance remain open.

The three-case native regression failed before the fix and passed after it.
All 576 cold file-end comparisons reproduced their previous PCM, destinations and deadlines.
The native renderer, 25 focused Swift cases and iOS ARM64 syntax check passed.
The parked-loop test now checks the preparation task that the controller started while idle.
The replay, source, failed attempts and stereo captures are in `TestBuilds/r994-early-file-boundary/`.
[Native check](../../Replica/Scripts/keylock-render-check.cpp)

### R994 Prepared stereo phase through signed file-start lift

The outgoing loop now keeps its reference phase when a synced preview starts before file start.
The incoming prepared release uses the handoff deadline to align its first cache read.
It keeps that phase through signed pre-roll and the settled read.

The largest fade RMS error fell from 6.52% to 0.584% at 48 kHz and from 0.772% to 0.480% at 96 kHz.
Settled error stays within 0.221% at both rates. These comparisons use linearly resampled 44.1 kHz TDJ1 output.
All 90 renders at 44.1 kHz match the previous PCM byte for byte.
All 180 playable destinations and all 270 deadlines match. The 90 negative destinations still use Loop In.
The maximum error excludes the [documented continuity case](#r994-early-saved-loop-lift-on-the-reference-clock), where GenErik shortens the archive's silent gap.

An offline gain check also traced part of the remaining error to the output-clock fade ramp.
At 0.8× with Sync on, reference-clock gains reduced the middle of the 48 kHz fade from 0.610% to 0.00791% relative RMS.
The check uses the captured voice audio and covers reference frames 8 to 240 of the fade.

The native regression checks a signed release with Sync off and the outgoing stereo fade with Sync on.
It failed before the correction and passed after it. The stereo lane traces, cache captures and runs are in `TestBuilds/r994-early-file-boundary/`.
The 108 prepared file-end windows and the 576 cold file-end captures reproduced their previous stereo PCM.
The native renderer, 25 focused Swift cases and iOS ARM64 syntax check passed.
Residual stereo differences and physical iPad acceptance remain open. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

### R994 Reference-clock gains for prepared Flux release

The incoming prepared voice now uses the same 44.1 kHz phase for its gain and cache read during a standard release.
A settled outgoing preview uses that gain clock too, including when a tempo edit captures its remaining audio.
The fade keeps the partial preview's starting gain. A signed incoming entry keeps its existing independent fade after the first readable segment.

In 270 early file-start comparisons, the maximum fade error fell from 0.584% to 0.367% at 48 kHz and from 0.480% to 0.290% at 96 kHz.
The 48 kHz synced 0.8× case that exposed the gain difference fell to 0.0134% relative RMS across the complete fade window.
All 270 deadlines, 180 playable destinations and 90 Loop In fallbacks match the preceding replay. All 90 captures at 44.1 kHz match byte for byte.
The error figures exclude the documented continuity case. The remaining stereo differences and physical iPad acceptance stay open.

The native regression uses different cache levels in the two voices to check the gain independently of the read phase.
It failed before the change and passed after it. The native renderer, 25 focused Swift cases and iOS ARM64 syntax check passed.
The 108 prepared file-end windows and 576 cold file-end comparisons reproduce the preceding PCM byte for byte.
All 48 prepared tempo-edit comparisons keep their handoff frames. The largest 96 kHz error fell from 0.430% to 0.304%.
The largest increase in an individual 48 kHz tempo-edit comparison was 0.059 percentage points.
Evidence is in `TestBuilds/r994-early-file-boundary/`. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

### R994 Reference gain for a partly faded saved-loop preview

A Flux lift can start retiring a prepared preview before its fade-in
finishes. The old renderer counted the starting gain in hardware output
frames. In the 0.625× file-start replay, the original voice began the
handoff with 67 gain steps. At 48 kHz, the old ramp started almost one
reference gain step too loud.

The renderer now counts that prepared voice's remaining gain on the
44.1 kHz reference clock. The ramp starts when retirement begins and
continues through the handoff. It uses the same cache reads, destination
and deadline. The change applies above 44.1 kHz.

The worst affected 48 kHz stereo fade error fell from 0.3672% to 0.0102%
across seven replays. In the case that exposed the bug, the retiring
voice's error fell from 3.6582% to 0.0353%. Seven 96 kHz replays also
improved. The other 256 captures kept their samples, including all 90
at 44.1 kHz. All 270 replays kept their cue and deadline. Resident and
streamed PCM matched with no missed source reads.

Three original ARM replays matched their retained stereo audio and
command traces. The native stereo regression failed before the fix and
passed after it. Five focused Swift tests and the iOS ARM64 syntax
check passed. All 420 tempo and file-end controls kept their PCM and
timing. At this revision the largest fully audible fade error was
0.2901%, including the gain at shared cache record boundaries.
Physical A10X acceptance stays deferred.
Evidence is in `TestBuilds/r994-resampled-early-lift/`.

### R994 Shared cache record gain at 48 and 96 kHz

TDJ1 applies 255/256 gain at shared Key Lock cache records. An isolated
voice comparison showed that GenErik used full gain in that interval
when it rendered above 44.1 kHz.

The saved-loop renderer now evaluates that gain at both reference-clock
taps and interpolates it. The retiring loop uses the same cursor and
Loop Out wrap as its PCM read. The incoming voice applies the gain as it
reads each prepared record.

Across 270 paired file-start replays, the largest fully audible fade
error fell from 0.2901% to 0.0198% at 48 kHz and from 0.2901% to 0.0426%
at 96 kHz. The 90 captures at 44.1 kHz kept their samples. All 270 kept
the same cue and deadline. Resident and streamed PCM matched.

All 420 tempo and file-end controls kept their cues, clocks, end states
and last audible frames. The handoff error fell in 75 controls, rose in
25 and stayed the same in 320. The largest increase was 0.0452 percentage
points. The 252 measured terminal windows kept the same end-fade audio.

The native overlap regression failed before the change and passed after
it. Five focused Swift tests and the iOS ARM64 syntax check passed.
Physical A10X acceptance stays deferred. Logs and source digests are in
`TestBuilds/r994-resampled-cache-overlap/`.

### R994 Saved-loop release at end of file

The archived TDJ1 release can schedule a destination at or beyond EOF. At unity rate with Key Lock on, the incoming voice plays any readable pre-roll and the outgoing voice completes its fade. GenErik had replaced the destination with the loop cursor, which replayed part of the loop. It now keeps the live release destination, bounds stream preparation to the source, and ends at the file length after the fade. The unity-rate projection uses the mixer read head. An extra source frame in the report had moved some requests one grid tick. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Stream preparation](../../Replica/Sources/TDJCore/SourceControlPlanning.swift)

The ARMv7 replay used finite PCM and 64-frame callbacks at 44.1 kHz. All 31 unity-rate comparisons matched the requested source frame and deadline. In the 17 cases with a destination at or beyond EOF, the left-channel handoff and last audible frame matched exactly. Resident and streamed host audio matched in both channels. In the other 14 unity-rate cases, GenErik played its existing 88-frame smoothing tail after reaching EOF. The archive poll confirmed Ended when an active voice reported a position strictly beyond the file before the report was clamped.

In the 48 non-unity replay cases, the archived mixer still had synthesised incoming audio near the end of the 2,048-frame capture after the handoff. These replays invoke the original mixer voices directly with records from the original PCM16 decoder and Key Lock worker. The original player's retirement of those voices needs a follow-up comparison. That cache tail and the remaining unity-rate smoothing difference stay open.

Four native cases check the destination, deadline and final deck state, with the peer deck still playing. The 48 kHz playback-controller check passed with identical streamed and resident audio and no streaming continuity errors. Evidence and input digests are in `TestBuilds/r994-keylock-terminal.rC0R3g/`. Physical iPad acceptance stays deferred. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 TDJ1 stretched voice retirement at EOF

The replay runs the original mixer dispatcher and deck status routine on finite stereo PCM. It covers 120 cases at five speeds with Sync on and off. The deck status routine requests a stop when it first reads a source report beyond EOF. The replay checks status after each 128-frame callback, after every fourth callback, or leaves it unpolled as a control.

In all 80 polled cases, the first report beyond EOF stopped the deck and requested the mixer to retire its voice. In 14 stretched cases where the stop preceded the handoff deadline, the outgoing voice finished its fade at the deadline. In 49 of the other 50 stretched cases, the last audible sample was 254 frames after the stop. The remaining stop arrived during the handoff fade. The unpolled controls show why a cache sample after EOF cannot establish how long the player plays it.

For a parked loop near EOF, the idle 44.1 kHz Key Lock worker now prepares the stretched PCM past EOF. It uses the same 4,096-frame post-roll window and keeps the existing cache capacity. The worker feeds zeros to the stretch processor after the last source frame. Fifteen paired fills compared 88 records, including 25 that start beyond EOF. The largest relative RMS error was 0.0038%. The reads all stayed within the source. Seven Mac cases passed across the preparation and playback-controller tests. [Cache worker](../../Replica/Sources/CTDJTransport/TDJKeylockCache.cpp) · [Preparation test](../../Replica/Tests/TDJCoreTests/KeylockTests.swift)

The replay, test results and input digests are in `TestBuilds/r994-keylock-retirement.GmXsHF/`. The [renderer follow-up](#r994-prepared-stretched-release-through-eof) checks playback and retirement of the prepared tail.

### R994 Prepared stretched release through EOF

The renderer keeps the projected release destination when a valid prepared cache covers the pre-roll and retirement fade. The cached voice can read past EOF while the transport and decoder stay within the file. At the next mixer segment after a read-head report passes EOF, the incoming voice fades from its current level. The outgoing voice completes its handoff fade. GenErik keeps the deck active until both voices finish, then publishes Ended at the file length. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

Two finite stereo excerpts gave 64 stretched comparisons at 0.5×, 0.8×, 1.25× and 1.5×, with Sync off and on. The original TDJ1 dispatcher ran at 44.1 kHz with one status check per 128-frame mixer segment. All 64 destinations, deadlines and last audible frames matched. Maximum stereo RMS error across the captured handoff and tail was 0.386%. Resident and streamed host PCM matched exactly, the peer deck stayed audible, and the streamed source reported zero misses.

Seven native cases covered the file-end release, including a stop during the incoming fade. Thirteen Mac cases passed, including streamed and resident controller playback at 48 kHz. All 40 earlier stereo release and hold comparisons reproduced. Evidence and input digests are in `TestBuilds/r994-keylock-eof-render.vW000M/`. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

The cold-cache and unity-rate follow-ups cover releases without prepared audio and the 88-frame smoothing difference. TDJ1’s status polling cadence on device and physical acceptance remain open. [Cold-cache release](#r994-cold-saved-loop-release-at-eof) · [Unity-rate taper](#r994-unity-rate-saved-loop-eof-taper)

### R994 Cold saved-loop release at EOF

The TDJ1 dispatcher replay tested 32 release scenes with the exact-rate cache ready, empty, ready late after press, or ready near the handoff. All 128 replays gave the same destination and deadline for a given scene. The 32 with an empty exact-rate cache stayed silent, even with the unity cache ready. Nine near-handoff deliveries also stayed silent.

GenErik keeps live Key Lock available when the prepared cache is cold. The transport now keeps the projected destination and deadline for a fixed-grid Key Lock release at or past EOF on a 44.1 kHz source. It keeps the outgoing fade and mixes readable incoming pre-roll. If pre-roll outlasts the fade, the continuing position still parks at the file length. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

In 64 cold host comparisons across two stereo excerpts, all destinations and deadlines matched the archive. All decks reached Ended. In the baseline, three of the first excerpt’s cold cases were still playing at the end of capture. In the 28 terminal cases, both the source and continuing positions stopped at the file length. Resident and streamed PCM matched, and no silent frames occurred in the measured window before the handoff. All 64 prepared comparisons retained their previous destinations, deadlines and last audible frames.

The native check covers a cold release whose pre-roll lasts longer than the outgoing fade. The 48 kHz Mac controller check covers cold and prepared playback. The cold audio difference remains by design to retain continuous playback. Evidence and input digests are in `TestBuilds/r994-keylock-cold-eof.B9exFA/`. Physical iPad acceptance stays deferred. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 Cold native-rate saved-loop release at EOF

Fixed-grid Flux release now retains its projected file-end position when
Key Lock has no prepared cache for a native-rate source. The old fallback
could restart within the loop, up to 0.500 seconds earlier in the replay.
The live renderer still mixes the readable pre-roll and finishes the fade.

The 32 original cold archive cases retained their release position and
deadline with an empty cache. All stayed silent. The host replay uses the
archive positions on the reference clock and converts them to native source
time. It keeps GenErik's live audio through the handoff.

Across 576 cold stereo comparisons at 44.1, 48 and 96 kHz source and output
rates, all destinations and deadlines match the reference clock. The fix
corrects 168 native-rate terminal cases. All 576 reach Ended, including 36
that were still playing at the end of the old capture. Every terminal case
parks both source and continuing positions at file end. The 408 control
renders match their previous PCM. Resident and streamed playback match,
with no silent frames or missed reads before the handoff.

The native regression covers a synced 48 kHz source and an unsynced 96 kHz
source. It failed before the fix and passed after it. The native renderer,
36 focused Swift scenarios and iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-cold-native-eof/`. Physical acceptance remains open.

### R994 Cold file-end release at additional WAV rates

The supplied TDJ1 executable reproduced all 32 cold release destinations and deadlines at 44.1 kHz. The host replay applies those reference positions and deadlines to 32, 88.2, 176.4 and 192 kHz WAV sources. It uses 44.1, 48 and 88.2 kHz output, two music excerpts and both Sync settings.

All 768 resident and streamed pairs produced identical samples. Every destination and deadline matched the reference clock. The releasing deck always reached Ended at the source file length.

The handoff windows had zero silent stereo frames and zero missed source reads. For all 336 releases scheduled at or past EOF, both reported positions parked at file end. For releases scheduled inside the file, the continuing position could remain up to 34.02 microseconds behind.

The native renderer check now includes one case at each added source rate. The checks verify the release clock and audible continuity with the cache withheld. The archived deck stayed silent with an empty cache. Cold-cache audio comparison and physical iPad acceptance remain open. The capture scripts, logs and digests are in `TestBuilds/r994-cold-eof-rate-extensions/`.

### R994 Cold saved-loop release within the file

The TDJ1 replay holds and releases a saved loop with Flux and Key Lock active. It keeps the raw
cache ready and varies delivery of the exact-rate stretch cache. All 32 interior release cases
keep the same destination and deadline. The cold preview, handoff and return windows stay silent.
When the stretch cache arrives 66–214 output frames after the deadline, the first audible sample
follows publication by one frame. The settled return then matches the prepared replay sample for sample.

GenErik keeps the same destination and deadline and stays audible from the last 256 frames before
lift through 1,536 frames after the deadline. The 32 resident and streamed pairs produce identical
PCM with the peer deck audible and no missed source frames. The fixtures cover two 44.1 kHz music
excerpts, 0.8× and 1.25×, Sync off and on, and callbacks of 64 and 128 frames.

In 16 host profiles, a cache published after lift kept the same PCM and state as the empty-cache
case. Both live paths primed Key Lock once at preview and again at the release. The largest
measured release prime took 0.56 ms with an empty cache and 0.67 ms with late delivery. With a
ready cache there was no live prime during the handoff. In the longer synced captures a live
prime ran after the prepared tail reached its crossfade. No profiled host callback overran.

Keep live Key Lock for continuity. The different cold PCM still needs Erik's acceptance and the
live prime needs the deferred A10X callback check. The app source is unchanged. Evidence is in
`TestBuilds/r994-cold-interior-release.E2CtFH/`.

### R994 Prepared audio before a queued saved-loop preview starts

The TDJ1 mixer used prepared audio when the cache arrived after the pad
press but before the queued lead-in. The 32 early-publication cases
matched the ready controls sample for sample. They cover two stereo
excerpts at 0.5×, 0.625×, 0.8× and 1.25× with 64- and 128-frame callbacks.

GenErik previously kept using live Key Lock in all 32 cases. It now
checks the original cache ticket once at the first preview render. The
same ticket, generation, rate, loop bounds and span checks apply. Cache
preparation still obeys the playback gate. A cache that arrives after
the preview starts leaves the live voice in place.

All 32 early-publication GenErik captures now reproduce the ready PCM.
The first audible sample stays at frame 258. All 80 resident and streamed
pairs kept their source request and deadline, with no missed source
frames. The other 48 captures kept their PCM, including 16 cases that
publish after the preview starts. In those 16 cases TDJ1 stayed silent
until frame 769. GenErik kept audible audio from frame 258.

The native stereo check failed before the change. It passed after the
change at 44.1, 48 and 96 kHz output, including both cache slots and the
cancelled-ticket checks. Five serial Swift tests and the iOS ARM64
syntax check passed. The first Swift run reached the shared streaming
capacity limit when its tests ran in parallel. The paired replay uses
44.1 kHz output and controls publication in the host. Physical A10X
acceptance stays deferred. Evidence is in
`TestBuilds/r994-saved-loop-pre-start-cache/`.

### R994 Prepared audio while the saved loop stays held

TDJ1 used the prepared audio one frame after publication in all 48 held-loop replays.
The test traced the original read head and delivered the cache early in the hold or one
callback before or after the first wrap. Every replay kept the same Flux destination and
deadline. The fixtures use two stereo excerpts, 0.8× and 1.25×, both Sync settings, and
64- and 128-frame callbacks at 44.1 kHz.

GenErik now blends from live Key Lock to the prepared cache over 2 ms at the running
loop phase. The cache must cover Loop In. The renderer keeps the blend in the retiring
voice if a fade takes over while the blend is still in progress. The preparation worker
keeps its playback gate.

All 48 delayed runs matched the ready GenErik audio from the measured settled point
through pad lift, including the first wrap in the early-publication runs. The largest
settled error against TDJ1 fell from 187.23% to 0.000011% relative stereo RMS. The 80
resident and streamed pairs matched and kept the TDJ1 release destinations and deadlines.
There were zero silent frames after publication and zero missed source reads. All 64
earlier Flux publication comparisons reproduced their previous results.

The native regression failed before the change and passed after it. The checks cover
both cache slots, cancelled and short caches, and 44.1, 48 and 96 kHz output. Nine focused
Swift cases and the iOS ARM64 syntax check passed. The paired music replay controls
publication at 44.1 kHz. Further T05 cases and physical iPad acceptance remain open.
Evidence is in `TestBuilds/r994-late-held-loop-cache/`.

### R994 Late saved-loop cache at slow and fast rates

The host replay used `83eb8461` and the supplied TDJ1 1.6.8.67 ARMv7 payload. The app source matches signed iPad build 341. The replay used the same prepared PCM in both renderers. [Build record](../testing/builds/341.json)

The 96 replays cover two stereo excerpts, one-beat loops and speeds of 0.5×, 0.625× and 1.5×. They use both Sync settings and 64- and 128-frame callbacks at 44.1 kHz. The cache arrives early in the hold, on either side of the first wrap, or on the final held callback.

TDJ1 resumed prepared audio one frame after publication in every case. GenErik kept live Key Lock through the first frame of its blend. All 72 earlier arrivals matched the ready control after the blend and through pad lift. Of the 24 final-callback arrivals, 12 gave the blend only 64 frames before lift.

Every Flux destination and deadline matched TDJ1. The largest settled return error was 0.000028% relative stereo RMS. All 144 resident and streamed pairs matched. There were no missed source reads or silent stereo frames from publication through the measured return.

All five focused Swift tests passed. Input hashes, the replay scripts and results are in `TestBuilds/r994-late-cache-rate-sweep/`. T05 still needs live cache delivery, longer loops and physical acceptance evidence.

### R994 Prepared audio at the Flux handoff

In all 16 TDJ1 ARMv7 replays, a cache published at pad lift supplied the
prepared audio after the Flux fade. With an empty cache, the tested
release stayed silent. The fixtures use two stereo excerpts at 44.1 kHz,
0.8× and 1.25×, Sync off and on, and 64- and 128-frame callbacks.

GenErik now keeps the recall ticket until Flux starts. If the matching
cache covers the handoff and the live voice has a full outgoing tail,
the mixer fades from live Key Lock to the prepared release. The first
fade frame matches the live control. The release keeps its existing
destination and deadline.

All 16 late-cache renders used the prepared release. The largest
settled-render relative RMS error against TDJ1 fell from 183.05% to
0.000049%. The 32 ready-cache and empty-cache controls kept identical
PCM. Each resident and streamed pair matched. The native renderer check
and 10 focused Swift tests passed. Replay evidence is in
`TestBuilds/r994-late-cache-at-flux/`. Physical iPad acceptance is pending.
[Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

### R994 Cache delivery after the Flux fade starts

The host replay used `main` at `82425f8c` and the supplied TDJ1 1.6.8.67 ARMv7
executable. The transport source matches signed build 336. The replay delivered the
same prepared cache at four points around the Flux fade.
The 64 cases cover two stereo excerpts, 0.8× and 1.25×, both Sync settings, and 64- and
128-frame callbacks at 44.1 kHz.

All GenErik release destinations and deadlines matched TDJ1. Each resident render
matched its streamed render. The checked handoff windows had no silent frames or
missed source reads. The ready and cold controls reported identical source and
continuing positions at every publication point.

| Publication point | Result |
| --- | --- |
| 41–127 frames before fade start | All 16 GenErik renders used the prepared return. The largest settled error against TDJ1 was 0.000042% relative stereo RMS. |
| 1–87 frames into the fade | TDJ1 resumed prepared audio one frame after publication. All 16 GenErik renders stayed on live Key Lock. |
| After the release deadline or after the fade settled | TDJ1 also resumed prepared audio one frame after publication. All 32 GenErik renders stayed on live Key Lock. |

In all 48 later cases, TDJ1 settled to its ready-cache audio. GenErik matched the
empty-cache control and differed from TDJ1 by up to 187.78% relative stereo RMS.
The renderer clears both recall tickets when the Flux fade starts, so it cannot
claim a matching cache afterwards. The equal source positions support testing a
blend at the running position without a second playhead jump.

Preserve the audible live return while the cache is unavailable. T05 stays open
for this transition and physical iPad acceptance stays deferred. Scripts, paired
results and source hashes are in `TestBuilds/r994-flux-cache-after-fade-start/`.

### R994 Blend a late Flux cache into the live return

GenErik now retains the two original recall tickets if the Flux return starts on live Key Lock.
It checks them once per audio callback. If a matching cache covers the running position and
the blend, the renderer fades into it over 2 ms. The original Flux fade, release deadline
and source positions keep their clocks. The preparation worker keeps its existing playback gate.

All 48 runs that delivered the cache during or after the Flux fade used the prepared return.
The largest settled error against TDJ1 fell from 187.78% to 0.000042% relative stereo RMS.
All 64 arrival cases and 32 control cases matched between resident and streamed playback.
The release destinations and deadlines matched TDJ1, with zero missed source reads or
silent frames in the checked handoffs.

The native check failed before the fix and passed after it. It checks the first blend sample
and the cold return at 44.1, 48 and 96 kHz output. The 44.1 kHz cases cover both cache slots.
Tempo edits, a cue jump and a track replacement prevented an old publication from entering
the mix. Twelve focused Swift cases and the iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-flux-late-cache/`.

The music replay controls publication at 44.1 kHz. A cache without enough readable audio at
the running position leaves the live return in place. Other T05 paths and physical iPad
acceptance remain open.

### R994 Unity-rate saved-loop EOF taper

TDJ1 goes directly from the last readable sample to silence. For a fixed-grid saved-loop release at unity rate with Key Lock on, GenErik now applies its existing two-millisecond taper within the file. The taper also applies to readable incoming pre-roll for destinations at or beyond EOF. The outgoing handoff fade keeps its own gain. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

All 32 paired dry stereo replays matched the TDJ1 deadline and last audible frame. The previous renderer added 88 frames in 16 cases. Across the two excerpts and the abrupt stereo test signal, the largest final step to silence fell from 38.12% to 0.164% of full scale. The taper intentionally changes the final samples to smooth the stop. Resident and streamed renders matched, and both deck positions parked at the file length. All 64 prepared and 64 cold stretched comparisons reproduced their previous results.

The native renderer check and 15 focused Mac controller cases passed. Evidence and input digests are in `TestBuilds/r994-unity-eof.8CknEv/`. Physical iPad acceptance stays deferred. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 Saved-loop tempo edits

The original TDJ1 deck rate handler and mixer dispatcher ran 88 fixed-grid Flux recall cases with Key Lock on. The fixture supplies tagged cache PCM at 44.1 kHz, local or master tempo edits, and 64- or 128-frame callbacks. It includes 16 fixed-rate controls, 64 edits with the new rate ready and eight queued-release edits with the new rate cold. [Archive replay](../../tools/fidelity/arm_saved_loop_tempo_edit.py)

All 72 edits scheduled a replacement voice with a deadline 512 output frames after the edit. The start position projects TDJ1’s internal source report by 512 frames at the old rate. TDJ1 truncates that projected source frame before dividing by the new rate and truncating the cache index. This reproduced all 72 incoming positions. The internal report differed from the last published mixer report by up to nine source frames.

In all 12 synced queued-release edits, the pending Flux voice retired before it advanced its cache cursor. The imminent unsynced release voice started in all 12 corresponding cases. The tempo replacement retired it by the scheduled handoff. All eight cold replacements were silent by the replacement deadline, including the four that cancelled a pending synced release.

The GenErik host replay ran 160 comparisons from `3381ff7b`, including cold and prepared initial playback. Resident and streamed output matched. The stereo constant signal stayed audible after launch, and the peer cue held its level. In all 16 synced queued-release comparisons the old jump stayed pending at the TDJ1 replacement deadline. It cleared between output frames 18,752 and 26,560 after the preview press.

The implementation needs to preserve the outgoing clock during the replacement and retire the pending jump at the correct handoff. It must keep audio running if the new rate is cold. Musical PCM, repeated edits, other sample rates and physical iPad acceptance remain open. Source and tool digests, dispatcher traces and paired host output are in `TestBuilds/r994-saved-loop-live-rate.D2M2eu/`.

### R994 Tempo edit during a queued synced release

For a fixed-grid saved loop with Key Lock on, a master tempo change can replace a queued Flux exit. The renderer keeps the old audio at its old speed until the replacement fade. It reuses the saved-loop tail buffer and starts the incoming voice with live Key Lock. The replacement deadline is fixed to the output clock 512 reference frames after the edit. The continuing position follows the incoming voice when playback leaves the loop. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

All 16 paired host cases retired the pending jump in the callback that contains the TDJ1 deadline. At 256 output frames after that deadline, the source report differed by at most nine frames. Resident and streamed PCM matched, and the constant stereo signal stayed audible with a cold replacement. The other 144 cases reproduced their earlier results. Six native cases checked the exact release frame and continuity on both decks. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

Two 48 kHz Mac playback-controller cases produced identical resident and streamed PCM through both directions of the tempo change. All 17 focused controller cases passed. [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

This path applies to 44.1 kHz sources when the replacement window precedes the original exit fade. Edits while holding the loop or during an overlapping handoff, exact musical PCM, other source rates and repeated edits remain open. Evidence and input digests are in `TestBuilds/r994-queued-tempo-replacement.nsCYuG/`. Physical iPad acceptance stays deferred.

### R994 Tempo edit during a held saved loop

A local or master tempo edit keeps the saved loop and its continuing position armed. When the handoff fits inside the loop, the renderer keeps the outgoing rate and schedules the replacement 512 reference frames after the edit. The existing stereo tail buffer carries the mix into live Key Lock. The later Flux lift projects from the new position. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

In 32 paired 44.1 kHz host comparisons, the source report 256 output frames after the handoff was within nine source frames of TDJ1. The later Flux lift reached its deadline in the same callback in every comparison. Lift destinations matched with Sync on and differed by five source frames with Sync off. Resident and streamed PCM matched, and the constant stereo signal stayed audible. The other 128 paired results reproduced. Six held-loop native cases checked the outgoing rate, the loop bounds and the later lift on both decks. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

The 48 kHz playback-controller cases matched resident and streamed PCM for both the master and local edit. All 19 focused Mac cases passed. [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

Eight archive cases with a cold replacement went silent by the handoff. Four of eight additional Loop Out cases installed the replacement past the loop boundary and wrapped it on a mixer segment. That seam timing, overlapping releases, repeated edits and exact musical PCM remain open. Evidence and input digests are in `TestBuilds/r994-held-loop-tempo.CQbLCp/`. Physical iPad acceptance stays deferred.

### R994 Held tempo edit across Loop Out

The archive replay traced 144 held Key Lock edits near Loop Out with 64-, 96- and 128-frame callbacks. In 46 cases the incoming cursor started past Loop Out. The mixer reset it to Loop In and skipped its read until the next segment. In eight cases the first read contained both sides of the loop. The source report uses a whole clock tick and a fixed 4,096-tick source grid. Rounding can change which segment reads Loop In.

GenErik now applies that clock conversion near Loop Out. If the incoming voice starts beyond the loop, it waits for the next segment and crossfades from Loop In within the remaining time. The outgoing voice stays audible during the wait. The loop bounds and the later Flux lift remain active. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

Across 288 paired host comparisons, resident and streamed output matched and the constant signal stayed audible. The source report 256 frames after replacement differed by about 11 source frames at most. The later Flux lift used the same callback in 286 comparisons. In the remaining 96-frame scenario, GenErik scheduled the synced lift three output frames early with both prepared and cold preview audio. The 160 earlier tempo-edit comparisons reproduced. Six native Loop Out cases and 21 focused Mac playback-controller cases passed. [Native check](../../Replica/Scripts/keylock-render-check.cpp) · [Controller check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

A wider Mac run also found two failures when transferring contact between the cold saved-loop pad and waveform. Both reproduced on parent `553e5b86`. Evidence and input digests are in `TestBuilds/r994-tempo-loop-out.2f8BWV/`. Physical iPad acceptance stays deferred.

### R994 Synced lift after a saved-loop tempo rebase

TDJ1 retains the last whole grid tick when it rebases the held loop's tempo. It converts the
next lift beat to an output frame from that reference clock. The reproduced 96-frame case
lifts at frame 45,506 after the preview press. GenErik previously lifted at frame 45,503.

GenErik now schedules the lift from the rebased reference clock. Playback and the displayed
master beat keep the continuous clock. Both prepared and cold previews lift on the measured
frame on either deck. The regression checks the pending release immediately before and after
that frame. [Renderer check](../../Replica/Scripts/keylock-render-check.cpp)

All 144 synced comparison pairs matched the archive's exact deadline. All 288 synced and
unsynced pairs matched the release callback and kept audible output. Resident and streamed
captures matched. The 26 focused Swift cases and the iOS ARM64 syntax check passed.
Overlapping releases, repeated tempo edits, musical PCM and A10X acceptance remain open.
Evidence is in `TestBuilds/r994-rebased-lift-clock.LAVJcI/`.

### R994 Repeat tempo edit during a held-loop fade

The archive replay scheduled each tempo handoff 512 output frames after its edit. When the
second edit arrived during an audible fade, the first fade finished before the second fade
began. GenErik previously adopted the second rate early and skipped that handoff.

GenErik now holds the first voice's rate, includes the remaining fade lead in its projection,
and starts the second fade at the scheduled frame. The saved loop and its continuing position
stay armed. If the first fade stalls, the second waits for it to finish.

All 16 paired app cases matched both archive handoff times. The second voice's first read
was within 14.4 source frames of TDJ1. All eight synced lifts matched the archive frame.
The unsynced lifts stayed two frames later, inside the same callback. The native checks
covered both decks. All 32 music comparisons produced identical resident and streamed output
and kept audio through both fades. The 26 focused Swift cases and the iOS ARM64 syntax check
passed. Evidence is in `TestBuilds/r994-repeated-tempo-edit.lZWA2D/`.

### R994 Early repeated tempo edits with overlapping fades

The original ARMv7 replay scheduled replacements at output frames 2,048 and 2,176 after edits
128 frames apart. Both fades start 255 frames before their respective deadlines. Three voices
overlap until TDJ1 retires the first two around the first deadline. The tagged output falls by
about 6.1 dB at that point.

GenErik now keeps the first edit pending, reserves stream coverage for both replacement voices,
and starts both fades on the archived frames. It combines the first two voices into a bounded
tail for the second fade. Complementary gains keep the transition audible. The native check
covers both decks, prepared and cold recall, stereo continuity and the unchanged continuing
position. [Renderer check](../../Replica/Scripts/keylock-render-check.cpp)

All eight early tagged cases matched both fade starts at 44.1 kHz. The first reads stayed
within 9.6 source frames of TDJ1. All four synced lift pairs matched the exact frame. All four
unsynced lifts landed two frames later, with a destination difference of up to five source
frames. The 24 tagged pairs with later edits retained their previous results. The 16 music
pairs had identical resident and streamed output. Each 32-frame stereo window through the
fades contained audible samples. The 26 focused Swift cases and the iOS ARM64 syntax check
passed. Evidence is in `TestBuilds/r994-early-held-tempo/`.

### R994 Longer tempo sequences during a held loop

The TDJ1 ARMv7 replay registered each tempo edit. Within one mixer segment, only the last
replacement due in that segment started reading. Edits due in successive segments kept
their own fade starts. The projection used the previous requested rate, including when
that request had yet to start.

GenErik now queues up to 32 future edits behind the next scheduled edit. It reserves the
source ranges and selects the last replacement due in each mixer segment. The outgoing
voice keeps its audible rate through the handoff. The renderer reuses the bounded stereo
tail for overlapping fades. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

All 204 tagged host pairs matched the selected fades and Flux lift frames at 44.1 kHz.
The tests covered 64-, 96- and 128-frame callbacks, repeated edits at one timestamp and
sequences of up to 24 edits. First reads differed by up to 21.6 source frames. Lift
destinations differed by up to 11 frames. The seven-frame offset from the original synced
ramp replay disappeared when the host and the archive used equivalent clock anchors.

All 152 music pairs had identical resident and streamed output and kept audible stereo
through the handoffs. The 36-edit saturation cases preserved the last requested tempo and
lift frame. One intermediate fade ran 12 frames early and used a different rate in those
cases. The native renderer check, 26 focused Swift cases and iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-held-tempo-burst/`.

Tempo bursts across release and other source rates remain open. Physical iPad acceptance
stays deferred.

### R994 Dense tempo sequences at the queue limit

The pending queue now holds 74 entries behind the active handoff. It stores
each deadline relative to the active clock and keeps the rate and cue at
full precision. Queue storage fell from 1,800 to 1,784 bytes per deck.
When it fills, the queue retains the two newest edits. They can start in
different mixer segments, so keeping only the final edit can lose a fade.

The held-loop replay covers 36, 64, 74 and 96 edits. The Flux replay covers 64
and 96 edits before and after loop clearance. With Sync on and off, all
96 resident and streamed comparisons match TDJ1's 372 voice starts and
first reads. All release frames match, and no measured handoff contains a
silent frame. The previous source matched every start in four of the held
pairs and none of the release pairs.

All 460 earlier tagged comparisons reproduced byte for byte. A separate
host check passed across the 32-bit clock rollover. The native fixture
checks an intermediate source position and the release after 96 edits.
The native renderer, 35 focused Swift cases and iOS ARM64 syntax check
passed. Evidence is in `TestBuilds/r994-tempo-queue-capacity/`. Longer or
different sequences and physical iPad acceptance remain open.

### R994 Prepared audio after returning to the saved-loop tempo

The stereo comparison renders two music excerpts through the original TDJ1 cache worker
and mixer. The native worker generated the same 110 cache records from the track PCM
within 0.000011% relative RMS error. The replay covers 0.8× and 1.25× at 44.1 kHz, with
Sync off and on.

GenErik now keeps the admitted cache immutable while a held loop plays at another rate.
It uses live Key Lock during the excursion and resumes the prepared samples at the
scheduled fade back to the cached rate. Both deck routes passed the native check, including
cancellation of future preparation while the original cache was still owned. [Renderer check](../../Replica/Scripts/keylock-render-check.cpp)

Across 24 prepared returns, the median settled stereo RMS error at the same output frames
fell from 141.34% to 28.11% of the TDJ1 signal RMS. The remaining offset was up to 13 output
frames. With the settled samples aligned, the largest error was 0.2675%. The 32 cold pairs
and eight prepared pairs that finished at a different rate reproduced their previous PCM.
Each resident and streamed pair matched, and the 204 tagged burst cases retained their
fade and lift timing. The native renderer, 26 Swift cases and iOS ARM64 syntax check
passed. Evidence is in `TestBuilds/r994-tempo-music/`.

Exact source entry and fade PCM remain open. A new rate still uses live Key Lock when
prepared audio is unavailable. Physical iPad acceptance stays deferred.

### R994 Source position after a held-loop tempo edit

TDJ1 snaps the edit time to a tick on the rebased master clock. It projects the mixer
report onto the source grid with the previous requested rate. The result determines
the first sample index at the new rate. GenErik now uses this projection for the held
loop and reuses the same clock rebase for the later Flux lift.

All 204 tagged comparisons matched their 656 first read indices and exact lift frames.
The 288 Loop Out comparisons kept continuous audio and matched the Flux lift callback.
The largest source report difference at Loop Out was 6.25 frames.

All 24 prepared stereo returns matched TDJ1's cache index at the same output frame.
Median settled stereo RMS error dropped from 28.11% to 0.22% of the TDJ1 signal RMS.
The largest settled error was 0.27%. The fade still differed by a median of 54.61%
relative RMS. That window includes audio at the temporary rate.

The new regression failed on the previous source and passed on both deck routes
after the fix. The native renderer, 26 focused Swift cases and iOS ARM64 syntax
check passed. The replay and logs are in `TestBuilds/r994-tempo-source-clock/`.
Fade PCM, other source rates and physical iPad acceptance remain open.

### R994 Prepared audio through overlapping saved-loop tempo fades

With both rates prepared, TDJ1 lets the first retiring voice finish its own gain
ramp. When another edit starts, the current voice fades from its last entry gain.
GenErik now preserves those ramps in the existing bounded stereo tail.

The app retains the current and previous completed preparation for the same
saved loop. It starts preparation only while idle and switches to a matching
cache at the scheduled handoff. The second slot allocates on demand and holds
up to 141,055 stereo frames per deck. A rate without a prepared cache still
uses live Key Lock.

The 44.1 kHz archive replay covered two stereo tracks at 0.8× and 1.25× with
Sync off and on. Across 32 prepared fades, median relative RMS error fell from
62.99% to 0.04%. The maximum was 0.29%. All 32 cold captures reproduced the
previous PCM. The 24 comparisons where only the original rate was prepared kept
the same live fallback PCM. All 204 tagged long sequences retained their first
reads and lift frames. The native renderer checked both outgoing ramps against
separate stereo tags on both decks. All 31 focused Swift cases and the iOS ARM64
syntax checks passed. In the two largest fade differences, the last 61 differing
frames followed TDJ1's 255/256 cache overlap gain. Evidence is in
`TestBuilds/r994-tempo-fade/`.

A rate that needs new preparation during playback, tempo bursts across release,
other source rates and physical iPad acceptance remain open.

### R994 Mixer segment timing for prepared tempo fades

When TDJ1 starts a replacement inside a mixer segment, the current prepared
voice starts retiring at the segment boundary. The replacement starts at its
scheduled sample. It holds the final gain step until the next segment. Prepared
loop reads also keep the 255/256 cache overlap gain through the relevant segment.

The stereo replay covered 64-, 96- and 128-frame callbacks at 44.1 kHz. The
largest 96-frame fade error fell from 31.74% to 0.00011% relative RMS. Across
64 prepared fades, the largest error was 0.096%. The maximum settled error
was 0.000024%. All 64 cold captures reproduced their previous PCM.

The archived mixer reached zero in some dense sequences. GenErik retains one
gain step when every retiring ramp reaches zero. This kept audio in all 204
tagged comparisons, including ten that reached zero before the gain floor.
All 204 retained their first reads and exact lift frames. The native renderer,
31 focused Swift cases and the iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-loop-cache-overlap/`.

The remaining overlap error affects retiring voices. The tested prepared Flux
release still differs by up to 8.24% relative RMS. Physical iPad acceptance
stays deferred.

### R994 Prepared Flux release at the cache loop boundary

TDJ1 wraps the retiring voice before it reads the exclusive Loop Out index in
the Key Lock cache. GenErik previously read one extra sample at 0.8×. The
retiring voice now wraps on the cache clock. Both voices retain TDJ1's cache
overlap gain, and the incoming fade holds its last step through the segment.

The worst stereo release error fell from 8.24% to 0.00017% relative RMS
across 64 prepared comparisons at 44.1 kHz. The replay used 64-, 96- and
128-frame callbacks. All 64 cold captures retained their previous PCM.
All releases retained their scheduled frames.

The 64 stretched file-end comparisons retained their destinations, deadlines
and last audible frames. The largest file-end error was 0.363% relative RMS.
The native regression caught the extra sample and checked both decks. All
35 focused Swift cases and the iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-flux-release-mix/`.

Tempo bursts across the release, other source rates and physical iPad
acceptance remain open.

### R994 Tempo edits during and after a saved-loop release

The TDJ1 ARMv7 replay covered 128 fixed-grid Flux cases with Key Lock at 44.1 kHz. A tempo
edit during an active release fade keeps the original release on its assigned frame. TDJ1
schedules a new voice 512 output frames after the edit. An edit after release uses the same
lead. All 64 cold archive replacements had a silent callback after the new deadline.

GenErik now retains the original release frame and keeps its old rate until the new fade.
It reserves the replacement source range during stream validation and uses live Key Lock
for the new voice. The new fade uses a tail from the current audio, including a prepared
release when available. The loop clears on the original schedule and the continuing
position follows the unlooped voice. [Renderer check](../../Replica/Scripts/keylock-render-check.cpp)

All 49 during-fade and 42 after-release pairs matched the archive's replacement fade start.
Synced releases matched the original frame. Unsynced releases retained their two-frame
offset. The largest settled source difference fell from 400.85 to 10.60 frames. The tagged
audio stayed audible. All 32 music pairs matched resident and streamed output. Each pair
matched its control without an edit up to the replacement fade. The native renderer check,
26 focused Swift cases and iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-release-tempo/`.

The 21 host pairs edited before the release fade became active reproduced their previous
results at that revision. The follow-up below covers that boundary and aligns the unsynced
reference clocks.

### R994 Tempo edits just before a saved-loop release

The ARMv7 mixer skips the original release voice when the new handoff deadline is earlier
or at most one frame later. Otherwise, the original release keeps its deadline and the
replacement gets its own 512-frame lead. When the fades overlap, GenErik carries the
existing mix through the next fade with complementary gains. [Native check](../../Replica/Scripts/keylock-render-check.cpp)

All 280 tagged pairs matched the selected route and fade starts at 44.1 kHz. The original
voice was skipped in 44 pairs. The two fades overlapped in 82 pairs. Source positions
stayed within 12 frames of TDJ1 at the start of the replacement and after it settled.
The earlier two-frame unsynced offset came from the host fixture's different beat phase.
With that phase aligned, the unsynced deadlines matched exactly.

All 56 music pairs had identical resident and streamed output and kept stereo audio through
the handoff. Twelve further host pairs checked the release and replacement at 48 kHz output
with a 44.1 kHz source. The native renderer check, 26 focused Swift cases and iOS ARM64
syntax check passed. Evidence is in `TestBuilds/r994-queued-release-overlap/`.

Wider sequences of tempo edits, archived musical PCM and other source rates remain open.

### R994 Tempo sequences across Flux release

TDJ1 retains replacements that start in distinct mixer segments. Within one
segment it starts the last eligible replacement. GenErik now retains the
same queue before, during and after Flux release. If a replacement displaces
the original release voice, the selected replacement owns the release. The
source calculation uses the rebased clock and the previous requested rate.

All 180 tagged comparisons matched TDJ1's 604 replacement and release starts,
their first cache indices and the frame where the loop clears. The cases cover
64-, 96- and 128-frame callbacks at 44.1 kHz. The previous source matched all
starts in 24 of the 120 cases at 64 and 96 frames. All 280 earlier single-edit
comparisons also matched their starts, first read indices and release frames.

The 24 music captures kept stereo audio and matched between resident and
streamed playback. In the 12 prepared cases the replacements still used live
Key Lock. Median error against TDJ1 was 76.97% relative RMS. Matching the
prepared replacement audio and overlapping gain ramps remains open.

The native regression checked the first replacement on both decks before
later edits took effect. The native renderer, 35 focused Swift cases and the
iOS ARM64 syntax check passed. Evidence is in `TestBuilds/r994-flux-tempo-burst/`.
Other source rates, sequences beyond the queue limit and physical acceptance
remain open.

### R994 Prepared audio across Flux release

When a tempo edit has a matching saved-loop cache, GenErik uses its prepared
stereo audio through the Flux handoff. The renderer keeps the retiring gains
independent. If several edits are due in one mixer segment, the old loop starts
to fade when the first edit is due. The last selected edit supplies the new voice.

All 26 prepared stereo comparisons on Dune and I Like It stay within 0.085%
relative RMS error of TDJ1. The median is 0.01247%. The earlier Dune replay had
a median of 76.97% and a maximum of 137.96%. The new captures cover edits before,
during and after release, including two that replace the scheduled release voice.

All 52 music comparisons and 460 tagged comparisons match between resident and
streamed playback. The first source reads and loop clearance frames match TDJ1.
No replay has a silent frame in the measured handoff. The earlier cold render
fixtures also retained their PCM.

The native regression passed with prepared alternate rates on both deck routes.
The native renderer check, 35 focused Swift cases and iOS ARM64 syntax check
passed. Evidence is in `TestBuilds/r994-flux-prepared-burst/`. It records the
source SHA-256, the paired PCM and the replay summary.

The remaining PCM differences, wider EOF cases, other source rates and sequence
queue limits remain open. Physical iPad acceptance stays deferred.

### R994 Saved-loop Flux handoff at 48 and 96 kHz output

The TDJ1 archive mixes at 44.1 kHz. The host replay kept the 44.1 kHz source
and used the same gesture timing at 48 kHz output. It first rounded each
callback length to a fixed frame count. In 34 of 180 tagged comparisons,
this moved tempo edits into the same callback and changed the voice sequence.
All 180 sequences matched when the replay scaled each callback boundary.
In those runs, voice starts and deadlines stayed within one output frame
of the scaled reference. First source reads differed by up to 6.4 frames.

Resident and streamed playback matched sample for sample. The measured
handoffs had no silent frames or missing stream frames. Twelve prepared
music comparisons had 2.01% to 11.83% relative RMS error against the
linearly resampled 44.1 kHz host control. The 48 kHz mix still needs work.
The largest adjacent sample step in the mapped tagged cases was 0.1066
on closely spaced edits around the original release.

At 96 kHz output, the renderer captured 557 outgoing frames for a 556-frame
fade. This rejected valid prepared audio at lift. The release now uses the
same length for the outgoing capture and the fade. The focused native case
failed before the change and kept the prepared audio after the change.

The 96 kHz replay retained the prepared audio in all 28 eligible cases and
kept the original release deadline in all 60. The two other prepared cases
scheduled a different release voice. All 30 cold 96 kHz controls and 120
48 kHz tagged comparisons reproduced the previous PCM byte for byte.
The native renderer check, 35 focused Swift scenarios and iOS ARM64 syntax
check passed. Evidence is in `TestBuilds/r994-output-48/`.

### R994 Source reads after Flux release at 48 kHz output

The tempo planner now measures the source report and the remaining fade from
the incoming voice's start on the 44.1 kHz reference clock. At 48 kHz, rounding
the live output cursor first could move the report to the next source-grid tick.
The planner uses the recorded phase when it selects the next source read.

Across 180 tagged comparisons with equivalent callback boundaries, all 604
voice starts select the same first cache sample as TDJ1. The previous replay
differed by up to 6.4 source frames. All 52 music comparisons also match the
first reads. The output starts and deadlines reproduce the previous timing.
Resident and streamed playback match, with no silent or missing frames in the
measured handoffs.

In the two affected music captures, relative RMS error fell from 11.83% to
2.57% on Dune and from 42.38% to 7.25% on I Like It. The comparison uses a
linearly resampled 44.1 kHz host control. Other prepared 48 kHz music captures
still differ by up to 33.20%, including the remaining fade and sample phase.

The 44.1 kHz controls reproduced their PCM byte for byte. The 60 checks at
96 kHz retained their voice sequences, source reads and prepared admission.
The new native regression failed on the old source and passed after the
change. The native renderer, 35 focused Swift scenarios and iOS ARM64 syntax
check passed. Evidence is in `TestBuilds/r994-output-phase/`.

### R994 Prepared stereo phase after Flux release

The renderer uses the fractional reference-clock phase for prepared PCM after
release, including each retiring tempo voice. If a tempo edit replaces the
original release, the read keeps the scheduled start of that edit. The
renderer uses the fade length for prepared tempo tails, which lets the
96 kHz mix keep its independent gain ramps.

The replay converts each absolute gesture time and callback boundary to the
nearest output frame. Rounding offsets from the press separately can move a
command across a reference-frame boundary. The comparison uses a linearly
resampled 44.1 kHz host control with the same prepared audio.

Across 26 prepared music comparisons at each output rate, relative RMS error
fell in every case. The median fell from 8.63% to 0.95% at 48 kHz and from
28.88% to 0.81% at 96 kHz. The largest 48 kHz error fell from 43.58% to
8.14%. The largest 96 kHz error is 84.63%. The final tempo edit in that
synced case still reads five source frames early.

Resident and streamed playback match, with no silent or missing frames in
the comparison windows. The 44.1 kHz controls and cold output-rate controls
reproduce the previous PCM. The tagged replays retain the prior voice
selection and timing. The two native regressions failed before their fixes
and passed after them. The native renderer, 35 focused Swift scenarios
and iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-stereo-phase/`.

### R994 Synced Flux deadlines on the reference clock

With Sync on and a fixed grid, Flux release uses the 44.1 kHz master clock
when there is no rebased release clock. The renderer converts that deadline
to the output clock and keeps the reference start for the incoming read.
The old fallback rounded in output frames first. At 96 kHz it released one
frame late in the 0.8× synced case and caused the later tempo edit to read
five source frames early.

The unsynced six-edit replay exposed a separate rounding error. The
resampled report at an exact half-frame was one representable value low.
The tempo planner now keeps the correct source-grid tick in that case.

With equivalent callback boundaries, the 180 tagged comparisons at each
output rate match TDJ1's first reads for all 604 voice starts. Resident and
streamed playback match, with no silent or missing frames in the measured
handoffs. The 44.1 kHz controls reproduce their prior PCM.

Across 26 prepared 96 kHz music comparisons, median relative RMS error fell
from 0.81% to 0.31% and the largest error fell from 84.63% to 1.57%.
The previous worst case fell to 0.60%. At 48 kHz the largest error is still
8.14%. The comparison uses the same prepared audio and a resampled 44.1 kHz
host control.

Both new native cases reproduced the errors before their fixes. The native
renderer, 35 focused Swift scenarios and iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-sync-reference/`.

### R994 Prepared preview phase through Flux lift

The synced saved-loop preview starts on the 44.1 kHz reference clock. At
48 kHz output, the old cache read could lead that clock by about 0.4 of a
reference sample. The outgoing tail carried the same shift into Flux lift.
The renderer now uses the preview's reference phase for both the live cache
read and the captured tail. The playhead still advances on the source clock.

Across 26 prepared music comparisons per rate, all 14 synced cases improved
and the 12 unsynced cases kept their PCM. At 48 kHz, median relative RMS error
fell from 0.95% to 0.38% and the largest error fell from 8.14% to 0.95%.
At 96 kHz the median fell from 0.31% to 0.25% and the largest error fell
from 1.57% to 1.31%. The reference is the same prepared audio on the
resampled 44.1 kHz host control.

The resident and streamed output match. The cold and 44.1 kHz controls
reproduce their previous PCM. The 120 tagged comparisons keep their
first reads and deadlines. The native test reads a known stereo cache
sample before lift. It failed before the change and passed after it.
The native renderer, 35 focused Swift scenarios and iOS ARM64 syntax check
passed. Evidence is in `TestBuilds/r994-preview-phase/`.

### R994 Resampled retiring loop at Loop Out

During a prepared Flux fade with a 44.1 kHz source, both interpolation taps
now wrap on the retiring cache's loop bounds. The sample at the exclusive
Loop Out index stays outside the retiring voice. At 48 and 96 kHz output
the old reader could interpolate that sample into the fade before it
wrapped the source cursor.

In the paired 1.25× marker fixture, the excluded sample changed the previous
mix by up to 0.00384 at 48 kHz and 0.00811 at 96 kHz. With the fix, the
marked and unmarked renders match through the fade. The 44.1 kHz control
already excluded the marker.

Seven prepared music comparisons improved at each output rate. The largest
relative RMS error fell from 0.95% to 0.61% at 48 kHz and from 1.31% to
0.51% at 96 kHz, against the resampled 44.1 kHz host control. The first
reads and deadlines match the previous replays. Resident and streamed
playback match, and the cold and 44.1 kHz controls preserve their PCM.

The native regression checks the boundary in both deck routes. The native
renderer, 35 focused Swift scenarios and iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-retiring-cache-wrap/`.

### R994 Retiring gain through closely spaced Flux edits

When tempo edits land close to Flux lift, TDJ1 can start retiring the first
release voice before the final replacement is ready. GenErik DJ dropped the
retiring gain at the end of the original fade and briefly restored full gain.
The renderer now keeps the retiring ramp through the scheduled takeover in
the same mixer segment.

In 108 constant-signal replays across 44.1, 48 and 96 kHz output, the largest
adjacent sample step fell from 0.231115 to 0.001953. TDJ1 also reached
0.001953. Across 48 music comparisons, the largest relative stereo RMS error
fell from 53.43% to 0.44%. The replay uses the same prepared PCM and maps the
original output to each tested rate. The source reads and deadlines match the
previous renders. Resident and streamed playback match in all 156 comparisons.

The new native regression reproduced the gain jump, then passed with the fix.
The native renderer, 35 focused Swift scenarios and iOS ARM64 syntax check
passed. Evidence is in `TestBuilds/r994-flux-gain/`. Physical acceptance remains
open.

### R994 Saved-loop tempo changes with 48 and 96 kHz sources

GenErik now schedules fixed-grid tempo fades for saved-loop recall at native file
rates. It plans the fade on the 44.1 kHz reference clock and converts the entry
back to the file clock. The old rate stays active until the selected handoff.
A matching prepared cache can supply the new voice.

All 56 tagged comparisons at 48 and 96 kHz match TDJ1's 168 fade starts and loop
clearance frames at 44.1 kHz output. Resident and streamed output match, with
no silent frames in the measured handoffs. The source positions match the
44.1 kHz control after conversion to musical time. The previous 48 kHz source
started 28 of the 84 voices and could move a synced loop clearance frame when
a tempo edit arrived before release.

The archived native WAV mixer can read a different musical position. The
largest measured differences are 0.202 seconds at 48 kHz and 4.081 seconds
at 96 kHz. The [native WAV clock trace](#r994-native-wav-loop-out-and-position-clock)
locates the conversion that causes these jumps.

Two 48 kHz stereo WAV excerpts passed 28 resident and streamed comparisons.
After the fade, the first measured span matched the prepared PCM within
0.000003% relative RMS error. This measures the GenErik cache read at its own
source position. All 460 earlier 44.1 kHz tagged comparisons reproduced byte
for byte.

The two native regressions check the retiring rate, entry position and prepared
return audio. The native renderer, 36 focused Swift cases and iOS ARM64 syntax
check passed. Evidence is in `TestBuilds/r994-flux-native-rate/`. Other output
clocks, broader EOF and physical acceptance remain open.

### R994 Native WAV Loop Out and position clock

The retiring prepared loop now uses its native source-to-cache ratio to wrap
both read taps at Loop Out. Before the change, an excluded marker changed six
of 18 fades by up to 0.00811. With the change, all 18 marker pairs match before
and through lift. The archived fade also excludes the marker in all six checks.

TDJ1 reads a native WAV position and divides it by 44,100 in both the synced
lift and tempo-edit projection. In 24 paired ARM replays, a diagnostic converted
the report to 44.1 kHz frames before those two calls. All lift destinations then
matched the 44.1 kHz control. All handoff deadlines stayed the same. The largest
prepared entry difference fell from 224,975 to 169 cache frames, with residuals
in closely spaced edits. GenErik retains the selected musical position.

In 72 stereo WAV comparisons, resident and streamed output match. Source reads
and deadlines match the pre-fix renderer. The 48 kHz WAV comparisons differ by
up to 0.42% relative RMS from the same file at 44.1 kHz output. The oversized
96 kHz WAV cache in this replay selected the file-end path early. The
[file-end phase replay](#r994-prepared-file-end-cache-phase) separates that
diagnostic from normal cache preparation.

The native regression failed before the fix and passed after it. The native
renderer, 36 focused Swift scenarios and iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-native-flux-clock/`.

### R994 Prepared file-end cache phase

The prepared file-end cache now uses the same reference-clock phase as other
saved-loop releases. Both the live read and the captured retiring tail apply
the phase. The source cursor and the file-end stop use their existing clocks.

The previous 10.24% result came from a cache longer than the app prepares for
that interior loop. Using the app's preparation bounds, the interior cases
stayed within 0.57% relative stereo RMS. A real file-end fixture built from the
same WAV audio and the app's cache bounds reproduced the phase error.

Across 108 file-end replays of 44.1, 48 and 96 kHz WAVs, the largest relative
stereo RMS difference fell from 39.37% to 0.54%. The comparison uses a
resampled GenErik 44.1 kHz output control. All 180 replays, including the
interior and oversized cache controls, keep the handoff clocks, end states
and last audible frames. Resident and streamed renders match, and 84 control
windows reproduce the previous PCM exactly.

The native regression checks the settled stereo cache offset for a 96 kHz WAV
at 48 kHz output. It failed before the fix and passed after it. The native
renderer, 36 focused Swift scenarios and iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-native-wav-phase/`.

### R994 Reference-clock gains at file end

The prepared Flux handoff uses the TDJ1 reference clock for its gain ramps
when the cache carries the release through file end. A tempo edit that
replaces the release uses its recorded reference phase. After the handoff,
the prepared voice holds the final gain step at 255/256. A stop fade that
starts after the handoff tapers from that gain on the existing output clock.

The replay uses the archived TDJ1 release and tempo schedules. It compares
48 and 96 kHz GenErik stereo output with the resampled 44.1 kHz GenErik
render of the same input. The 72 higher-rate handoffs all improved. The
largest relative stereo RMS error fell from 0.536% to 0.414% at 48 kHz and
from 0.497% to 0.360% at 96 kHz.

Across the complete handoff and stop, all 72 higher-rate cases improved.
The largest terminal-window difference fell from 0.486% to 0.466% at 48 kHz
and from 0.236% to 0.157% at 96 kHz. Eleven terminal windows increased by up
to 0.030 percentage points. In the six largest residual cases, 48 kHz output
starts the stop 0.431 reference frames after the 44.1 kHz control.

All 180 replays kept their scheduled transitions, end states and last audible
frames. Resident and streamed output matched. All 44.1 kHz file-end renders
and 36 bounded interior controls kept their PCM. Of 36 oversized-cache
controls, 16 kept their PCM and 20 improved against the 44.1 kHz control.

The native stereo regression failed before the change and passed after it.
Twelve focused Swift cases and an iOS ARM64 syntax check passed. Evidence
is in `TestBuilds/r994-prepared-eof-gains/`.

### R994 Reference phase of the prepared stop fade

The prepared voice now uses the phase of the 44.1 kHz mixer on a settled
stop above 44.1 kHz. GenErik applies this ramp when the stop callback aligns
with a reference frame and the ramp covers the scheduled last audible sample.
The stop keeps the existing output frame and end state.

The host replay uses the archived TDJ1 schedules and compares GenErik's
resampled 44.1 kHz output with its native stereo output at each rate. The
largest stop-window error fell from 0.466% to 0.110% at 48 kHz, from 0.157%
to 0.117% at 96 kHz and from 0.112% to 0.109% at 192 kHz. All 96 replays
at those three rates improved. The other 84 file-end replays, at 32, 44.1
and 88.2 kHz output, match the previous stereo PCM.

All 252 comparisons, including 72 interior and oversized cache controls,
keep their handoff PCM, transition clocks, end state and last audible frame.
The resident and streamed renders match. This replay found a difference
of up to 42.9% relative RMS before the stop ramp during a 32 kHz synced
tempo edit. The reference-frame change below addresses that handoff.

The native stereo regression failed before the phase change and passed
after it. Twelve focused Swift cases and an iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-prepared-stop-phase/`.

### R994 Prepared stop gain below 44.1 kHz

The settled saved-loop voice now uses the reference stop ramp below
44.1 kHz when the clocks coincide or only one reference frame maps to
the output sample. The ramp keeps the last audible sample. The stop
callback and deck end state stay the same.

All 78 affected stop windows improved across 420 replays with the original
TDJ1 command times. Every handoff window kept its PCM. Resident and streamed
renders match. When the tempo commands align to output samples, the worst
affected stop error falls from 0.227% to 0.063% at 22.05 kHz and from
0.118% to 0.075% at 24 kHz. The comparison uses the resampled 44.1 kHz
GenErik control. The native regression failed before the fix and passed
after it. Five focused Swift tests and the iOS ARM64 syntax check passed.

Two original ARM replays isolate the remaining tempo replacement difference.
Moving the final edit from reference frame 47,563 to 47,564 maps to the
same output command at both rates. The resampled TDJ1 stereo clips differ
by 26.49% relative RMS at 22.05 kHz and 24.51% at 24 kHz. The current
command carries the same rate and output frame in both cases. The exact
later replacement timing remains open when the reference times coincide
on the output clock.

Evidence is in `TestBuilds/r994-subrate-stop-gain/`. Physical acceptance
stays deferred.

### R994 Sync reference below 44.1 kHz

At 32 kHz, one output sample can represent two adjacent reference frames.
Reconstructing the reference frame from the output deadline shifted a
prepared cache read by one frame in the tested synced releases. GenErik
now keeps the queued Sync reference alongside the output deadline. When
command rounding takes the first prepared tempo replacement outside its
output sample, the replacement uses the original Sync reference if that
reference maps to the scheduled output sample.

In the first 36 file-end replays at 32 kHz output, the largest handoff error fell
from 42.909% to 0.502% relative stereo RMS. The largest error across the
full handoff and stop fell from 37.437% to 0.515%. The replay uses archived
TDJ1 schedules and compares GenErik's output with its resampled 44.1 kHz
render of the same input. Twelve 32 kHz file-end cases improved. Eighteen
more file-end cases improved at 22.05, 24 and 36 kHz. Sixteen cache
controls also improved.

All 348 comparisons kept their transition clocks, end states and last
audible frames. Resident and streamed renders match. The tested 44.1,
48 and 96 kHz controls kept their PCM. The original replay measured a
16.765% stop-window error in an unsynced 32 kHz case. The corrected
callback schedule below supersedes that stop measurement.

The native stereo regression checks the cache read after the 32 kHz Sync
handoff. It failed before the change and passed after it. The native
renderer, 12 focused Swift cases and iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-prepared-32k/`.

### R994 Map replay callbacks from the original reference clock

The replay rounded each callback from the previous output frame. At
32 kHz, that discarded the original reference frame when two adjacent
frames mapped to one output sample. The error accumulated between
commands. In the unsynced case, the 251st callback after the last tempo
command requested output frame 52,016 instead of frame 51,997.

The corrected replay maps each absolute 44.1 kHz callback boundary to
the output clock. It uses the archived command time as the origin for
each render call. With the same GenErik source, the unsynced stop begins
at frame 51,997 and its error falls from 16.765% to 0.439% relative
stereo RMS against the 44.1 kHz GenErik control.

The corrected replay covers 252 file-end cases across three WAV source
rates and seven output rates. Every stop begins on the mapped reference
callback. Resident and streamed renders match. The Sync phase change
still improves all 12 affected 32 kHz handoffs and keeps every last
audible frame. At 32 kHz, the largest error across the full handoff and
stop is 0.233%. The largest handoff-window error remains 0.502%.

One replacement case still differs at 22.05, 24 and 36 kHz when the replay
uses the original command times. A diagnostic aligns the control's
commands with the hardware sample times. In that case the handoff error
falls to 0.401% at 22.05 kHz and 0.195% at 24 kHz. At 36 kHz, that
diagnostic selects an earlier cache entry in the 44.1 kHz control. The
reference-frame choice below addresses the 36 kHz archival comparison.

Evidence is in `TestBuilds/r994-unsynced-eof-stop/`. The corrected probe
and the two source revisions reproduce the stop comparison there.

### R994 Reference frame for a queued tempo replacement

The archived TDJ1 tempo replacement starts at cache index 52,681 on
reference frame 82,444. At 36 kHz the edit falls on an output sample
that maps to two reference frames. GenErik selected the archived cue
but started its gain and cache clocks one reference frame early.

The queued edit now carries the adjacent reference frame choice when
that frame matches the prepared read head and projects to the same cue.
Both reference frames must map to the same output sample. The chosen
frame controls the replacement's gain and cache phase.

All six affected file-end cases improved at 36 kHz. The largest relative
stereo RMS difference fell from 23.811% to 0.338% in the handoff and from
36.186% to 0.228% across the handoff and stop. The PCM comparison uses the
resampled 44.1 kHz GenErik render with the archived TDJ1 commands.

Four interior and oversized-cache controls improved. The other 410
replays kept their PCM. All 420 replays kept their cue entries, deadlines,
end states and last audible frames. Resident and streamed renders matched.
The native stereo regression failed before the correction and passed after
it. Twelve focused Swift cases and an iOS ARM64 syntax check passed.

Evidence is in `TestBuilds/r994-tempo-reference-choice/`. The original
command time still falls between output samples in the tested 22.05 and
24 kHz archival comparisons.

### R994 Reference phase for an interior tempo replacement

After a synced Flux lift at 32 kHz, the first prepared tempo replacement
could read one 44.1 kHz reference frame ahead in its cache. The file-end path
already corrected this phase for caches that cover the whole tail. An
interior replacement with the same cue and deadline skipped the correction.

The phase correction now runs when the incoming prepared cache is ready,
including when the cache ends before the file ends. The existing check
still requires the reference to map to the same output sample. The
native stereo test failed before the change and passed after it.

The original ARM replay reproduced the archived stereo output and trace.
Across two music excerpts and both interior cache spans, the largest
32 kHz handoff error fell from 14.195% to 0.286% relative stereo RMS.
The PCM comparison uses the resampled 44.1 kHz GenErik render with the
archived TDJ1 commands. All 420 replays kept their event clocks, cues,
end states and last audible frames. Resident and streamed audio matched.
The other 416 captures kept their PCM. All five focused Swift tests and
the iOS ARM64 syntax check passed.

For the separate queued replacement at 22.05 and 24 kHz, reference
commands on frames 82,187 and 82,188 map to the same hardware sample.
Using frame 82,188 in the 44.1 kHz control reduces the largest handoff
error across the two excerpts to 0.401% and 0.214%, respectively. The
replay from the original command time still shows a difference.

Evidence is in `TestBuilds/r994-lower-rate-tempo-phase/`.

### R994 Retiring gain when a queued tempo edit is skipped

The first due tempo edit can start fading the saved-loop preview even
when a later edit takes over. GenErik counted that retirement in output
frames. The later prepared voice already used the 44.1 kHz reference
clock at file end, so the two gain ramps could drift apart.

The renderer now retains the first edit's reference deadline when it
starts retiring the preview. The prepared replacement carries that ramp
through the handoff, including when its cache ends before the file ends.
The correction applies above 44.1 kHz. The native regression checks the
two gains with stereo markers at 48 and 96 kHz.

All 40 affected host comparisons moved closer to the resampled 44.1 kHz
control driven by the archived TDJ1 commands. The largest stereo RMS
handoff error fell from 0.3977% to 0.1264%. The case with the largest
increase in the preceding cache overlap change fell from 0.1997% to
0.0163%. Of the preceding 25 increases, 10 returned to or improved on
their earlier error. The largest remaining increase is 0.0268 percentage
points.

All 420 tempo replays kept their cues, deadlines, end states and last
audible frames. The other 380 kept their PCM, as did all 270 early-lift
replays. The supplied TDJ1 ARM replay reproduced its retained stereo
audio and command trace.

The native regression failed before the fix and passed after it. Five
focused Swift tests and the iOS ARM64 syntax check passed. Physical A10X
acceptance stays deferred. Evidence is in `TestBuilds/r994-tempo-overlap-clock/`.

### R994 Reference phase of an unsynced prepared lift

At 22.05 and 24 kHz output, two reference frames can map to one output
sample. In the unsynced TDJ1 replay, the prepared release starts its fade
at reference frame 47,554 and reaches its deadline at 47,809. GenErik
reconstructed the deadline from the output sample and used frame 47,810.
That shifted both the prepared PCM read and the gain of the first fade.

GenErik now retains the unsynced reference deadline when it schedules the
release. It uses the stored phase when the deadline maps to the selected
output sample. The original ARM replay reproduced the command schedule.
The native stereo regression failed before the correction and passed after it.
Five focused Swift tests and the iOS ARM64 syntax check passed.

All 40 affected replays moved closer to the resampled 44.1 kHz GenErik
control. With the original TDJ1 command times, the worst affected handoff
error fell from 26.379% to 20.571% relative stereo RMS. With command times
aligned to output samples, the worst affected error fell from 16.185% to
0.450% at 22.05 kHz and from 14.719% to 0.265% at 24 kHz. The original
command times still leave a later tempo replacement difference.

All 420 replays kept their cues, deadlines, end states and last audible
frames. The other 380 kept their measured PCM. Resident and streamed PCM
matched. The file-end stop windows kept their PCM in all comparisons.
Evidence is in `TestBuilds/r994-subrate-tempo-phase/`. Physical acceptance
stays deferred.

### R994 Tempo edits during prepared file-end release

The prepared voice now keeps its playback rate through the file-end fade.
When a tempo edit cannot start a complete replacement before EOF, GenErik
keeps the scheduled release and its prepared audio. If a replacement starts
and its cache covers the tail, it uses that cache through retirement. Once
the file-end stop begins, a pending tempo fade cannot restart the voice.

In 72 prepared tagged replays, the largest sample step fell from 0.288 to
0.00195 on a ±1 sample scale. All 144 prepared and cold resident and
streamed pairs reached Ended. No comparison had a silent frame in the
measured handoff. The 72 cold captures and 460 earlier interior captures
reproduced byte for byte.

In 24 stereo comparisons at EOF, the retained voice matched the no-edit
control sample for sample. Both captures used the same callback boundaries.
The previous source differed in 20 of those comparisons. These checks
verify continuity through the retained release. In the prepared tagged
comparisons, 30 of 72 last audible frames now match TDJ1, up from 10.

Three new native cases cover edits before the scheduled fade and after the
loop clears. The native renderer, 34 focused Swift cases and iOS ARM64 syntax
check passed. Evidence is in `TestBuilds/r994-flux-tempo-eof/`. Exact terminal
replacement timing, cold EOF audio differences and physical acceptance
remain open.

### R994 Prepared tempo replacements at EOF

A tempo replacement can now start near EOF when its prepared cache covers
the remaining fade and retirement. The renderer claims and checks that
cache before it changes the current voice. If the cache is missing or the
ticket was cancelled, the original release continues. A replacement that
requires prepared audio does not ask the file decoder for frames past EOF.

All 104 prepared voice starts, first reads and deadlines match TDJ1 across
72 tagged cases. All 72 last audible frames also match. GenErik starts 16
replacements that it previously skipped. This replay runs until the archive
voices retire and skips redundant rate commands in the control. Under those
conditions the previous app source matched 56 last audible frames.

All 72 cold cases, 72 cases with only the original cache and 460 earlier
interior cases reproduced byte for byte. Resident and streamed output match
in every pair. The largest step across the prepared tagged fades is 0.00487
on a ±1 sample scale. Every tested deck reached Ended.

With the same prepared stereo PCM supplied to both mixers, the median error
fell from 30.86% to 0.20% across 24 music comparisons. The largest remaining
error is 24.86%. Twenty-three cases improved. One exact-EOF overlap on
I Like It rose from 11.98% to 21.72%. The stereo gain comparison remains
open for those short overlaps.

The native regression checks both callback sizes, a replacement after
release and cancellation of the alternate ticket. The native renderer,
34 focused Swift cases and iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-eof-tempo-admission/`. Physical iPad acceptance stays
deferred.

### R994 Stereo gain across exact-EOF tempo overlaps

GenErik now reads the outgoing prepared audio at its cache cursor after the
displayed position reaches EOF. If a tempo replacement overlaps the original
prepared release, each retiring voice keeps its own gain ramp. A single
retiring voice also keeps the gain of its cache record overlap.

The two stereo excerpts use the same prepared PCM in both mixers. Across
24 comparisons, the median relative RMS error fell from 0.20424% to 0.10937%.
The largest error fell from 24.86% to 0.25629%. The I Like It overlap that
previously rose to 21.72% now measures 0.13962%. Twelve comparisons improved
and twelve reproduced their previous error. The remaining small PCM
differences stay open.

All 72 prepared tagged replays still match the last audible TDJ1 frame.
The 104 voice starts, source positions and deadlines stay fixed. The largest
tagged sample step fell from 0.00487 to 0.00293 on a ±1 sample scale. The
cold, original-cache-only and 460 earlier interior cases reproduced
byte for byte.

The native fixture checks three overlapping gains and the first outgoing
sample after the displayed position reaches EOF. The native renderer,
34 focused Swift cases and iOS ARM64 syntax check passed. Evidence is in
`TestBuilds/r994-eof-tempo-gains/`. Physical iPad acceptance stays deferred.

### R994 Saved-loop pad and ordinary Freeze overlap

The archive passed 16 stopped-deck cases across both press and lift orders, Sync and Flux. Ordinary Freeze requested audio without loop bounds. Installing a one-beat saved loop switched the controller to Loop Slicer. A new waveform press then read a region of the installed loop. [ARM replay](../../tools/fidelity/arm_ordinary_freeze_contacts.py)

The two Mac failures expected a bounded slice before any loop was active. The updated test covers ordinary Freeze and a deck with an active loop. All four variants passed, including cancellation of the cold pad and a cold pad replacing the held waveform. All 66 focused Mac cases passed. The 64 earlier Loop Slicer overlap cases and 104 ordinary Freeze checks also replayed. [Mac test](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

If the archive replay sends a region lift directly to the controller after the pad takes over, TDJ1 stops the voice. Evidence is in `TestBuilds/r994-pad-waveform.zLeei3/`. The scrolling waveform has its own input route.

### R994 Scrolling waveform lift after a saved-loop pad press

The archived scrolling waveform sends `0x8A` on press and `0x92` on lift. The motionless lift fixture also emits `0x94`. The replay passes those packets through the original controller. It uses a fixed layout and clock, a stopped deck, a restored one-beat cue and no audible Sync reference. All 32 cases passed across both lift orders, Sync and Flux, and two waveform positions and contact IDs. [ARM replay](../../tools/fidelity/arm_scrolling_freeze_pad.py)

In the 16 cases that started with a scrolling waveform press, TDJ1 entered mode 7. The saved-loop pad then moved it to ordinary preview mode 2 and requested unbounded audio from the saved cue. Both waveform lift packets left the pad preview alone. The pad lift stopped it and requested a park at the cue. In the 16 control cases, a direct region press kept mode 6 and the pad entered Loop Slicer in mode 9 with the saved bounds armed. The waveform lift packets also left that preview alone.

At the time of the replay, GenErik armed the saved loop when the pad replaced a waveform finger in ordinary Freeze. The [hit-target follow-up](#r994-freeze-waveform-hit-targets-and-movement) covers the equivalent screen gesture. Initial evidence and input digests are in `TestBuilds/r994-freeze-lift-route.tBt4x9/`. Physical iPad acceptance stays deferred.

### R994 Freeze waveform hit targets and movement

With the Loop Slicer grid hidden, the native hit test selected the scrolling waveform in all eight ordinary Freeze columns. The column highlights have their touch flag clear. With the grid visible, the same points selected the grid. The archive replay uses a fixed view layout and the original child hit test. The mode 2 view handler also hides the ordinary Freeze columns and the Loop Slicer grid. [ARM replay](../../tools/fidelity/arm_scrolling_freeze_pad.py)

A 200-point horizontal move in the 800-point fixture added packets `0x8E`, `0x8B` and `0x8F`. The lift sent `0x92` and `0x93`. When the scrolling waveform finger lifted first, `0x93` replaced the pad preview with an unbounded read from the reported voice position. If the pad lifted first, it parked at the cue and the later waveform lift left it parked. The direct-region control stayed in Loop Slicer and the scrolling packets left its preview alone. The 32 moved cases and 32 motionless cases passed. The archived comparisons end at renderer requests. Mixed PCM and the GenErik moved-lift response remain open.

GenErik now exits ordinary Freeze when a saved-loop pad takes over a stopped waveform preview. The pad previews from the saved cue with the loop off. A motionless waveform finger lift during file preparation leaves the pad preview running. The Mac test checks both audio channels past the saved Loop Out and the exact cue position after the pad lifts. The test uses a 44.1 kHz file and a 48 kHz output clock. All 45 cases across seven focused Mac tests passed. Evidence is in `TestBuilds/r994-freeze-hit.VcV4QD/`. [Pad handler](../../Replica/Sources/TDJInterface/PerformanceModel.swift) · [Mac audio check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 Synced Freeze takeover and moved-lift clock

The TDJ1 replay uses a fixed grid at 120 BPM and a 44.1 kHz output clock. An audible Sync reference can delay the first Freeze preview. The saved-loop pad requests audio immediately from the exact cue, including a cue between grid beats. The deck enters mode 2 and keeps its loop off.

When a moved waveform finger lifts before the pad, TDJ1 schedules the replacement at the current clock plus a 512-frame lookahead. This gives 95 whole beat ticks in the fixture. The original position calculator projects the reported voice position to that deadline and rounds it to the beat-tick grid. Moving left or right changes the seek command. The replacement voice still uses the projected report. The ARM replay supplies the report and verifies the renderer request before mixing. All 128 cases passed, including both lift orders, three non-zero movements and an audible Sync reference control. [Clock replay](../../tools/fidelity/arm_scrolling_freeze_pad_clock.py)

GenErik now takes over a queued or audible ordinary Freeze preview at the exact saved cue with Sync still on. If the new file region is cold, the renderer cancels the old queued read before its deadline. The host regression checks the live peer mix while the pad waits and checks park at the saved cue. All 29 cases across six focused Mac tests passed. The moved-lift response and the paired handoff PCM remain open. Evidence is in `TestBuilds/r994-moved-lift-clock.4U9RFc/`. [Host tests](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 Moved Freeze lift during a held pad preview

GenErik keeps the superseded waveform contact linked to the pad that took over. When that finger moves and lifts before the pad, the transport schedules a new unbounded read from the projected pad voice position. The transport rounds the projection to the source beat-tick grid. Pad lift parks at the saved cue and clears any scheduled read.

GenErik uses its existing transport transition at the scheduled deadline. The archive uses an earlier audio handoff, as the mixed stereo replay below shows. [Archive clock replay](../../tools/fidelity/arm_scrolling_freeze_pad_clock.py) · [Transport](../../Replica/Sources/CTDJTransport/TDJTransport.c)

All 28 focused Mac cases passed. The moved-finger test checks both lift orders, cancellation before the deadline and the exact first source frame after restart. Its file runs at 44.1 kHz with 48 kHz output. The separate mixer-load check passed all 40 cases serially. Its parallel run returned 19 capacity errors in streamed cases. Evidence is in `TestBuilds/r994-moved-freeze-runtime.oOvqlU/`. [Host tests](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 Archived stereo audio on a moved Freeze lift

The first drag packet latches TDJ1's live deck report and starts a scratch voice 255 source frames before it. A later move and lift add the signed displacement to that latched position and request a read of the displaced region. In the full sequence, the scratch voice keeps advancing from its first read. The lift projects that voice to the replacement deadline and starts the replacement 255 frames early. [ARM replay](../../tools/fidelity/arm_scrolling_freeze_pad_mix.py)

All 24 full-sequence cases kept stereo output continuous at unity rate and 44.1 kHz. They covered both movement directions, two drag durations, and 64-, 128- and 256-frame callbacks. The prepared and cold displaced regions gave identical stereo PCM in each pair. For the 512-frame drag, the first move reported source frame 132,811. The scratch voice reached frame 133,068 at lift. The replacement started at source frame 133,321 and reached frame 133,576 at its deadline.

The 24 isolated lift controls use a pad voice without a preceding drag. In that state, the lift can start a separate seek voice that plays the displaced region. The 12 cold controls produced a 12-frame gap. The full sequence kept the scratch voice audible. Evidence and input digests are in `TestBuilds/r994-live-freeze-report.1J3FSx/`.

Before the scratch handoff change, GenErik kept the original pad voice during the drag. Its lift therefore projected from that pad voice. Five focused Mac controls passed on that source.

### R994 Scratch handoff during a saved-loop pad preview

At unity speed, GenErik starts an unbounded scratch read 255 reference frames before the deck report on the first horizontal move. The pad keeps ownership of the preview. Waveform lift projects from the scratch cursor and starts the replacement fade before its deadline. Pad lift cancels the pending replacement and parks at the saved cue.

All 15 focused Mac cases passed. Three cases matched the archived constant-signal stereo envelope at 44.1 kHz with 64-, 128- and 256-frame callbacks. Eight cases checked the scratch position, projected deadline, both lift orders and cancellation at 44.1 and 48 kHz output. Four cases checked takeover while the pad audio was cold, including a moved lift and uninterrupted peer audio during preparation.

The adjacent serial run passed 35 waveform, Freeze and Z1 cases. The 48-case S4 grid-reset check returned one cold-source error on each of two serial runs, in different streamed cases. The native scratch check stopped at the direct-waveform Flux position assertion on both this source and parent `131f69ad`.

The paired music replay below covers the unity-rate audio comparison. Non-unity rates and physical iPad acceptance remain open. Evidence is in `TestBuilds/r994-freeze-drag-host.1xRJJI/`. [Mixer test](../../Replica/Tests/TDJCoreTests/TransportTests.swift) · [Gesture tests](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

### R994 Musical Freeze drag at unity speed

The paired replay used the two R837 stereo excerpts at 44.1 kHz and the GenErik transport from `1611f6aa`. All 12 comparisons matched the scratch entry, cursor at lift, continuation and output deadline. They used 64-, 128- and 256-frame callbacks and drag durations of 512 and 3,584 frames. Resident and streamed GenErik PCM matched sample for sample. [Music replay](../../tools/fidelity/compare_freeze_pad_drag.py)

The largest stereo RMS error was 0.44% during drag entry and 0.071% during the lift fade. The largest level difference was 0.019 dB. The continuation matched at zero sample lag in every comparison. The comparison uses one gain correction from the audio before the drag to account for the difference between the two output buses.

### R994 Archived Freeze drag at non-unity speeds

The tagged archive replay passed 48 cases with Key Lock off at 0.8× and 1.25×. The fixture keeps the master clock at 120 BPM. The replacement starts 255 frames before the output deadline at both rates. Its first source read leads the requested position by 318 source frames at 0.8× and 204 at 1.25×. The measured replacement cursor continues at the set playback speed from that earlier read. [ARM replay](../../tools/fidelity/arm_scrolling_freeze_pad_mix.py)

The archive replays and their input digests are in `TestBuilds/r994-freeze-drag-music.oLFXOy/`.

### R994 Varispeed Freeze handoff on music

GenErik preserves the requested return position and derives the actual source cursor at the output deadline from the earlier source read. The scratch voice uses the archived four-point interpolation. It applies the fade gain before the low-pass filter on entry and exit.

All 24 paired music cases at 0.8× and 1.25× matched the scratch entry, requested return position and output deadline with Key Lock off. The settled cursors agreed within one source frame and the settled audio matched at zero sample lag. Resident and streamed GenErik output matched sample for sample. The replay aligns the audible pad voice before the first movement. [Paired music replay](../../tools/fidelity/compare_freeze_pad_drag.py)

The largest stereo RMS error was 0.251% during drag entry and 0.024% during the lift fade. All 12 unity-rate music cases and 19 focused Mac cases also passed. The Mac cases include both lift orders, cancellation, cold pad preparation and 48 kHz unity output. Non-unity Key Lock, initial pad admission, repeated moves and file boundaries remain open. Evidence is in `TestBuilds/r994-freeze-varispeed.mJgduq/`.

### R994 Archived Freeze drag with Key Lock

The TDJ1 1.6.8.67 ARMv7 replay used the saved-loop pad and scrolling waveform handlers from the iPad disassembly. The ARMv7 slice matched the supplied executable byte for byte. The archived mixer ran the captured press, move and lift commands. The raw and pitch-preserved caches held distinct stereo samples. The replay covered 0.8× and 1.25×, two move directions and two drag durations. It ran 64-, 128- and 256-frame callbacks at 44.1 kHz. [ARM replay](../../tools/fidelity/arm_scrolling_freeze_pad_mix.py)

The pad starts in the pitch-preserved cache. The first movement reads raw audio from 255 source frames before the reported playhead. The scratch voice then advances at the deck's playback rate. The displaced waveform position requests a separate raw read. Its availability leaves the audible handoff and continuation unchanged in the 24 paired cases.

Lift schedules a pitch-preserved replacement 255 output frames before the deadline. Its first read leads the requested cache position by 318 frames at 0.8× and 204 at 1.25×. The replacement advances one cache frame per output frame. In source time, the requested continuation was within 3.4 frames of the projected scratch position in all 96 cases.

The 48 warm returns had continuous audio. When the replacement cache arrived 65 to 261 frames after its scheduled start, the longest silence was one frame. A delay of 321 to 517 frames left 65 to 257 frames of silence, up to 5.83 ms. The incoming cursor advanced during the wait. It recovered at the same position it would have reached with a warm cache.

The replay checks routing and timing with tagged samples. Evidence is in `TestBuilds/r994-freeze-keylock.HRI7fe/`.

### R994 Freeze Key Lock handoff in GenErik

The first movement fades from the pitch-preserved pad into the raw scratch voice. Lift uses the archived source projection and output deadline. GenErik blends into the prepared stretch when it is ready at the start of the fade. If it is late, GenErik keeps the raw replacement audible and fades Key Lock in at the same source position.

Four host timing cases matched the archived scratch entry, lift deadline and settled source position at 0.8× and 1.25×. Eight stereo tone cases covered resident and streamed audio with preparation before and during the fade. They verified raw pitch during scratch and restored pitch after lift. The prepared return required no additional stretch prime in the callback.

The final host run passed all 76 cases, including the prior Freeze and S4 grid-reset checks. An earlier run reported one cold-source error in an S4 streamed case. All 48 S4 cases passed on the parent and on the final retry.

The host cases control preparation timing for the existing scheduled stretch worker. Initial pad admission, repeated movement, file boundaries and physical acceptance remain open. Evidence is in `TestBuilds/r994-freeze-keylock-host.EiYlmc/`.

### R994 Freeze Key Lock comparison on music

The paired replay used two R837 stereo excerpts at 44.1 kHz and the GenErik transport from `0e71fae5`. It compared 0.8× and 1.25×, two drag durations and 64-, 128- and 256-frame callbacks. It used the already admitted pad as its starting point. Each of the three variants ran 24 cases. Resident and streamed captures agreed sample for sample. [Music replay](../../tools/fidelity/compare_freeze_pad_drag.py)

| Maximum relative stereo RMS error | Current prepared return | Native cache diagnostic |
| --- | ---: | ---: |
| Pad before movement | 210.887% | 0.005% |
| Drag entry fade | 159.305% | 0.276% |
| Settled raw scratch | 0.038% | 0.038% |
| Lift fade | 158.533% | 0.346% |
| Settled return | 179.475% | 0.126% |

The current renderer matched the scratch entry, output deadline and settled source position from the archive. Its pitch-preserved output still differed on music. All 24 diagnostic returns matched at zero sample lag. The diagnostic substituted native cache samples for the pad, the outgoing pad tail and the return. It used the same mixer and transport clocks.

The native worker and TDJ1 cache differed by at most 0.000019% RMS across the four excerpt and rate combinations. Both started at the chunk containing the first archived pad read. Five consecutive records covered each replay. Each native source read stayed within 2,048 frames.

The diagnostic supplies the worker output before the gesture. The app must keep the cache available through both transitions. Live delivery, both lift orders on music and physical acceptance remain open. Evidence is in `TestBuilds/r994-freeze-keylock-music.xeubFA/`.

### R994 Published Freeze pad cache

The production transport can adopt a published stretch cache for an unlooped pad preview. It checks the deck generation, rate, cue and start position. It uses that PCM for the pad and its outgoing tail. It keeps the cache through the raw scratch and uses it for the lift when the return span fits.

All 24 published-cache music cases matched the archived scratch entry and lift deadline at 0.8× and 1.25×. The largest stereo RMS error was 0.346% during lift and 0.126% after it. All settled returns matched at zero sample lag. Resident and streamed PCM matched sample for sample. [Music replay](../../tools/fidelity/compare_freeze_pad_drag.py)

In 24 short-cache cases, the cached pad and outgoing tail still matched the archive. The return used the existing prepared stretch because the cache did not cover the lift. Audio stayed present through the fade and continuation. The unity and varispeed controls reproduced their earlier results byte for byte.

All 30 focused host cases and the native Key Lock check passed. The iOS ARM64 syntax check passed with the existing recorder conversion warning.

The probe publishes PCM from the native worker through the transport API. The app still needs to prepare these caches for its saved-loop pads and attach the matching ticket on recall. Initial pad admission, both lift orders on music and physical iPad acceptance remain open. Evidence is in `TestBuilds/r994-freeze-cache-delivery.uzfl02/`.

### R994 Automatic Freeze pad cache preparation

The app prepares the saved-loop pads on loaded tracks while the decks and clock are idle. Each pad has its own slot, with up to 12 consecutive cache records. Preparation uses the existing background worker and yields when performance starts. A load or eject cancels the old work for that deck.

Recall checks the track generation, cue, rate and current ticket before adopting a cache. The transport leaves the cache immutable through the pad, scratch and lift. If the matching slot is unavailable or too short, the existing live audio path carries the gesture.

The 96-case TDJ1 music replay reproduced the previous output byte for byte with automatic slot lookup. It covers full and short caches and resident and streamed audio. The replay checked 0.8× and 1.25× with 64-, 128- and 256-frame callbacks.

All 31 focused host cases passed. The streamed app test checked two distinct saved pads at 0.8× in both lift orders. The waveform-first lift used its pad cache, and the pad-first lift cancelled the return and parked at the saved cue. The native Key Lock check and iOS ARM64 syntax check passed. Paired music through the app and physical acceptance remain open. Evidence is in `TestBuilds/r994-freeze-cache-prep.v5BAEj/`.

### R994 Freeze lift orders through the app

The offline app test sends waveform touches and pad actions through the model with Key Lock on. It captures two stereo excerpts at 0.8× and 1.25× with 64-, 128- and 256-frame callbacks. Each condition uses a 512- or 3,584-frame drag and one of the two lift orders. All 48 conditions produce identical resident and streamed audio and state. [App capture](../../Replica/Tests/TDJInterfaceTests/FreezePadMusicFidelityTests.swift)

The paired replay uses the TDJ1 ARMv7 controller dispatcher and scratch return from `TestBuilds/ipad/r597-tdj1-superslicer-ui.asm` and `r597-tdj1-superslicer-scratch-return.asm`. It aligns the already audible pad read and accounts for the app's 0.5 master gain. The alignment leaves initial pad admission open. [Paired replay](../../tools/fidelity/compare_freeze_pad_app.py)

| Lift order | Compared behaviour |
| --- | --- |
| Waveform first | All 24 cases agree on the scheduled return frame and source position. Audio after the fade has zero sample lag. The maximum relative stereo RMS error is 0.330% in the lift fade and 0.154% after it. |
| Pad first after movement | GenErik parks at the saved cue and tapers the audio to silence after 88 frames. The archived controller ignores that pad release and schedules a return on waveform lift. TDJ1 produces audio through the end of the 1,024-frame capture. A second pad release after waveform lift parks at the same cue. |

The 12-case controller trace puts the change at drag start (`0x8B`). TDJ1 ignores pad release from that packet until waveform lift (`0x93`), including with an extra half-beat delay. The replay uses generated waveform packets and a typed pad release. The [later UI replay](#r994-pad-first-release-through-the-original-touch-handlers) supplies the pad release from the original touch handler.

The app source is `33ab4465`. The 96 tagged archive controls and 96 direct-transport music controls reproduce their previous results byte for byte. The captured audio, state and replay results are in `TestBuilds/r994-app-freeze-music.KcP3xq/`. Initial pad admission, repeated drags, other recall paths and physical acceptance remain open.

### R994 Pad-first release through the original touch handlers

The original iPad pad handler at `0xF2E20` emits one `0xA6` packet on lift. It supplies the deck, the pad slot and the pad panel flag. The original waveform handler supplies the move and lift packets. The harness provides separate contact IDs and runs the real controller on both sets of packets. It controls the event order and clock. [Pad release disassembly](../../TestBuilds/ipad/r597-tdj1-superslicer-ui.asm#L834) · [ARM replay](../../tools/fidelity/arm_freeze_pad_ui_release.py)

All 60 lift-order cases passed across slots 1 and 8, both drag directions, no movement and Sync off or on. A pad lift before drag start or after waveform lift parks the preview. A pad lift between drag start and waveform lift leaves the preview active. Waveform lift schedules a return in that case. Each of the 24 retained preview cases parks on another tap of the same pad or transfers to transport playback on Play. A repeated pad-up packet also parks it.

The app baseline at `30503f66` provides 96 recordings. The 48 paired conditions match between resident and streamed playback. With waveform first, the source and deadline match with zero settled sample lag. The maximum stereo RMS error is 0.3301% during the lift fade. With pad first, GenErik fades to silence after 88 frames. TDJ1 stays audible through the 1,024-frame window. [App and archive comparison](../../tools/fidelity/compare_freeze_pad_app.py)

The software replay confirms that the pad-first difference also occurs with the real UI packet fields. Evidence is in `TestBuilds/r994-freeze-pad-input.Xqu62e/`.

### R994 Pad-first Freeze release in GenErik

On the first waveform drag movement, GenErik keeps the saved-loop preview under the waveform contact. If the pad lifts during that drag, the waveform continues. Lifting the waveform schedules the return. Tapping the same pad again parks at the saved cue. Play transfers the preview to normal playback. A cancelled pad touch parks, as does cancellation of the waveform gesture after the pad already lifted.

The host cases check both lift orders, explicit exits and cancellation at 44.1 and 48 kHz. Across 48 paired music conditions, both lift orders match the TDJ1 return position and deadline with zero settled sample lag. The largest stereo RMS error is 0.3301% during the lift fade and 0.000022% after it. All 24 pad-first conditions stay audible through the 1,024-frame window. Waveform-first PCM matches the preceding app source byte for byte.

Physical event delivery and how the gesture feels remain part of deferred A10X acceptance. Evidence is in `TestBuilds/r994-pad-first-ownership.gfqjOB/`. [App and archive comparison](../../tools/fidelity/compare_freeze_pad_app.py)

### R994 Repeated Freeze drags across file boundaries

The original waveform handler emits a move notification and a displacement packet for each of four successive moves. The controller adds each displacement to the position it latched at drag start. The archive requests raw PCM at each displaced position, including negative requests near the start and requests beyond the end. Opposite movement sequences produced identical stereo PCM in all 30 pairs. The test varies cue location, rate, Key Lock and callbacks of 64 or 128 frames. It supplies tagged PCM within the fixture's file boundaries. [Scratch return disassembly](../../TestBuilds/ipad/r597-tdj1-superslicer-scratch-return.asm) · [ARM replay](../../tools/fidelity/arm_freeze_drag_boundaries.py)

At 0.8× near file start, the first scratch read is 104 frames before zero with Key Lock off and 40 frames before zero with it on. TDJ1 waits for a render segment with readable scratch audio. The outgoing pad keeps the mix audible in the tested cases. GenErik clamps both starts to zero. Its scratch cursor at lift is 37 to 101 source frames ahead in those four cases.

An additional half-speed control shows why the outgoing pad matters. With Key Lock on, the first scratch contribution arrives 320 or 384 output frames after drag start. The tagged TDJ1 mix has 128 or 256 silent frames in those captures. The GenErik handoff must keep available audio audible during that wait.

At the file end, all ten GenErik cases end without scheduling a replacement. The archived scratch handler still requests a replacement, and the last audible sample differs between the two renderers. The host probe aligns the reported pad position before the drag and compares 30 resident and streamed pairs. Both host source modes gave the same positions and silence counts, with zero missed stream reads. The probe runs the transport on the Mac with tagged PCM and ready source pages. The exact file-start and EOF handoffs remain open. Evidence is in `TestBuilds/r994-freeze-drag-boundaries.pEWRb2/`.

### R994 Signed file-start Freeze scratch in GenErik

GenErik keeps the signed scratch cursor when a drag starts before frame zero. It advances the cursor by the same segment rule that TDJ1 uses. The pad keeps playing until the renderer can read the scratch voice, then hands over to it. A lift during that wait projects the return from the signed scratch cursor. The pad supplies audio until that return starts.

All twelve native cases passed with both decks audible. They check the scratch cursor and early lift at 0.8× with Key Lock off and on, and at 0.5× with Key Lock on. A separate transport probe matched the archived cursor within one source frame in all six signed cases. Resident and streamed results agreed, with zero missed stream reads. All 26 other conditions in the boundary matrix matched the preceding source. The 96 app music captures matched the preceding source byte for byte.

GenErik starts the negative-entry fade when scratch audio is available. TDJ1 can start its fade earlier and leave a gap at half speed. The [music comparison](#r994-freeze-scratch-fade-at-file-start-on-music) follows that difference. Physical acceptance stays deferred. Evidence is in `TestBuilds/r994-signed-freeze-start.9QTXS3/`. [Transport](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Boundary replay](../../tools/fidelity/arm_freeze_drag_boundaries.py)

### R994 Freeze scratch fade at file start on music

The replay compares two stereo excerpts at 44.1 kHz with 64- and 128-frame callbacks. It aligns the playing pad
read before the drag and captures the pad and scratch contributions separately. At 0.8×, TDJ1 reduces the pad gain
while the scratch read is still before zero. At 0.5× with Key Lock on, the pad ends 128 or 256 frames before the
scratch voice reads its first samples. Both excerpts reproduce those silent intervals.

GenErik keeps the pad audible until the scratch voice has readable audio. It then uses the time left in the original
fade, with the existing two-millisecond transition time as a minimum. With a prepared outgoing tail, the 0.8×
handoff completes at frame 256. At half speed it completes within 88 frames of the first readable scratch block.
This gain policy preserves audio through the wait and gives a different envelope from TDJ1 around the first
readable sample.

All 12 music cases kept the deck audible through the drag and lift. The largest stereo RMS difference in the later
part of the drag fell from 116.43% to 32.12%. The signed cursor at lift stays within one archived source frame and
the resident and streamed renders agree. The native test checks that the other deck stays audible, including early
lifts. All 96 middle-of-track app audio controls reproduce byte for byte. Other source rates and physical acceptance
remain open. Evidence is in `TestBuilds/r994-freeze-head-music.njo54O/`.

### R994 Freeze file-start clock across source rates

The signed scratch lead-in now rounds each skipped segment on TDJ1's 44.1 kHz clock, then converts the result
to the file's source frames. The return rounds its grid position on the same reference clock. Previously, the
192 kHz raw fixture waited an extra 128-frame callback. The previous 48 kHz timing also shifted the read position
in several cases.

The archive compares tagged cache PCM with 44.1 and 48 kHz source metadata and several drag anchors. All 24
matched host traces agree on the first readable callback and the return target. The scratch position at lift differs
by less than one 44.1 kHz frame. A separate native fixture uses real source rates of 44.1, 48, 96 and 192 kHz at
a 44.1 kHz output rate. All 24 resident and streamed pairs agree on the normalised clock and keep stereo audio
audible through the drag and lift. All decoder reads stay within the file.

The app gesture test passed 28 cases with 44.1 and 48 kHz source files at either output rate. It checks the
scratch entry, scheduled return, lift order and cue parking. All 96 prior 44.1 kHz music captures reproduced
byte for byte.

The archive metadata check uses prepared tagged cache records. The native non-44.1 kHz Key Lock path uses its
live fallback. Paired music PCM, prepared cache support for other source rates and device acceptance remain open.
Evidence is in `TestBuilds/r994-freeze-source-rate.VwP2e2/`.

### R994 Key Lock input for WAV at other rates

The supplied ARMv7 executable matches the ARMv7 slice in the archived app. The WAV reader at `0x19A2C0`
keeps the rate in the file header. The Key Lock worker reads the original WAV frames through `0x19A946`.
Thirty-six WAV controls gave identical cache reads and PCM when only the header rate changed.
Twelve more cases checked reads from WAVs with music resampled to 48 kHz.

The other decoder at `0x1983F0` asks Core Audio for 44.1 kHz planar stereo with signed 16-bit samples. Its
reported length rounds down after it scales the file length to 44.1 kHz. Twelve archived calls verified that
format and length calculation using a Core Audio stub.

All 20 saved-pad preview requests use a cache rate of deck speed multiplied by the source rate divided by
44,100. A 48 kHz WAV at 0.8× requests a cache rate of 0.8707483. At 1× deck speed it requests 1.0884354.
The cache rate reaches 1 at 0.91875× deck speed.

The first read uses the cue on the 44.1 kHz clock divided by the deck speed. It subtracts the lead of
255 frames divided by the deck speed. TDJ1 truncates both quotients before subtraction. Using the rounded cache
rate to project the cue instead moves the first read one frame earlier in the 0.8× cases above 44.1 kHz.

The current native worker matched 12 stereo cache records from two 48 kHz WAV music excerpts at 0.5×, 0.8×
and 1.25×. It read the same native PCM at the measured cache rate. The largest relative RMS error was
0.000000200 of the reference level. The control used a 44.1 kHz version of the same music at the deck speed.
Its relative RMS error ranged from 1.13 to 1.82. Source preparation and the mixer still restrict prepared
Key Lock to 44.1 kHz files, so the app uses live Key Lock on the tested 48 kHz WAVs.

Pass the measured cache rate from preparation through cache admission and all preview, lift and EOF reads.
Keep the cache rate separate from the deck speed used to match a prepared ticket. Add a check for a cache
rate of 1, which uses a raw record in TDJ1. Check the range of rates the worker accepts. Compare the full
streamed and resident recall on 48 kHz music. The existing native renderer checks passed.
Evidence is in `TestBuilds/r994-keylock-source-ingress.kHOUpp/`. Physical acceptance stays deferred.

### R994 Native-rate WAV saved-loop preparation

GenErik prepares WAVs at their native sample rate. The worker takes the archived cache rate. The mixer
uses the source-to-cache frame ratio and keeps the deck speed for ticket matching. At a cache rate of 1,
preparation copies raw frames in bounded reads. The cache keeps the existing preparation and cancellation gates.

The 48 kHz validation used two WAV excerpts at 0.8× and 1.25×. All 48 pairs had identical stereo output
for resident and streamed playback through pad recall, scratch, both lift orders and return. The prepared
pad and settled return samples matched the corresponding archived cache records at the app read positions.
The largest relative RMS difference was 0.000000302 of the reference level.

All 49 targeted transport and app cases passed, including the 48 kHz EOF preparation and raw cache check.
The 96 earlier 44.1 kHz music captures kept their recorded positions and stereo samples byte for byte.
The native renderer and iOS ARM64 syntax checks passed. The syntax check retained the loop recorder warning.
Evidence is in `TestBuilds/r994-native-rate-saved-loop.DOwlwZ/`.

A separate 48-case archive mixer replay used the WAV rate in its voice metadata and supplied PCM at the
requested return positions. All lift deadlines matched. The archive requested source audio 265–267 ms
farther into the track at the return. The pad PCM matched before scratch started. Trace the source frame
conversion through the archived scratch voice and lift message before changing the app's return position.

### R994 Native WAV scratch lift source clock

The archived projection at `0x176610` divides the raw scratch source frame by 44,100 to get its timestamp.
The resulting beat passes through `0x1785F0` to the replacement cache. The cache reads the native WAV at
the file rate relative to 44.1 kHz. The replay reconstructed this calculation in 24 pairs across four file
rates and two deck speeds. Changing the sound metadata rate alone left the results the same.

The 48 kHz music replay compared both voices at the scheduled handoff. TDJ1 read 266.1–266.6 ms farther into
the file than GenErik. Using the declared WAV rate as the only changed divisor cut the remaining difference
to 0.25–7.69 ms. The lift deadlines stayed the same in all 48 cases. The remaining difference includes the
raw scratch entry and cursor advance.

GenErik projects the return from the held source frame on its native clock. All 16 host cases verified the
projected handoff, cached return and parking on the cue. They covered both lift orders and two pad slots
at 44.1, 48, 96 and 192 kHz. The continuous fixtures at 48, 96 and 192 kHz stayed audible in every tested
return block. At 44.1 kHz the sparse fixture includes silent passages.

The non-WAV decoder needs a separate cache input. The Mac Core Audio probe decoded first at the native rate
and then converted to TDJ1's 44.1 kHz signed stereo format. For a late seek it aligned the converter phase
to the file's encoder priming. It rounded that priming to the nearest 44.1 kHz frame for the output offset.
A read near the beginning used the sequential decoder.

With at least one conversion phase of lead, all 320 window checks matched sequential PCM byte for byte.
The inputs were 32 and 48 kHz MP3s and 48 and 96 kHz AIFFs from two stereo excerpts. At 48 kHz one phase
spans 160 file frames. Truncating the output priming caused a one-frame error at 32 kHz. A single
converter that sought directly in 48 kHz MP3s also differed from its sequential PCM after seeks with
packet-aligned lead. The next section covers app delivery. iPad codec qualification remains open.

Evidence is in `TestBuilds/r994-wav-lift-coordinates.zugTYd/`. Physical acceptance stays deferred.

### R994 Core Audio input for prepared recall

Saved-loop preparation can now read local AIFF and MP3 files at TDJ1's 44.1 kHz signed stereo format when
the file has a different rate. The deck keeps its native source frames and beat grid. The idle worker
checks cancellation at each read, then publishes the prepared audio through the existing cache ticket.

The reader aligns a seek to the conversion phase after it accounts for MP3 encoder priming. It opens the
decoder for reading and uses the MP3 packet padding to finish the resampler. The reader exposes the
original valid length. All 100 signed PCM windows matched the sequential reference byte for byte,
including the final samples. The checks used ten mono and stereo files. The source file digests stayed
the same. Cancelling at four checkpoints and retrying gave the same PCM.

The native and prepared return paths use the deck's source positions. All 192 resident and streamed
pairs produced identical audio across two excerpts at each of 32 and 48 kHz MP3 and 48 and 96 kHz AIFF.
Every tested music block stayed audible. The pad and settled return matched the archived cache at the
app's read positions within 0.00003% relative RMS error. The 96 WAV controls reproduced their prior PCM
byte for byte. The reader passed the iOS ARM64 type check. Evidence is in
`TestBuilds/r994-core-audio-recall.UimKuB/`.

Remaining work includes the raw scratch mix, other Core Audio file formats and physical A10X qualification.

### R994 MP3 input at 44.1 kHz

The playback PCM path produced the same prepared cache as sequential signed 16-bit Core Audio for a generated 44.1 kHz MP3. The regression compares every cache sample. GenErik keeps its existing preparation path at this rate.

The paired replay used a stereo constant-bitrate file with the reconstructed Serato loop tags and a stereo variable-bitrate control. All 100 reader windows matched sequential Core Audio byte for byte, including random seeks and the end of each file. [Serato fixture provenance](external-library-sync-2.0.md#serato-mp3-marker-ownership)

All 48 resident and streamed recall pairs produced identical audio. Both lift orders and both speeds stayed audible at 64, 128 and 256 frames per callback. The largest settled return error against the archived TDJ1 cache was 0.0000476% relative RMS at the reported source position.

The app source was `1a59d9c6`. The logs, fixture hashes, captures and archive comparison are in `TestBuilds/r994-mp3-44100-recall/`. Coverage applies to the tested MP3 formats and recall path. Physical iPad acceptance remains deferred.

### R994 AIFF and AIFC input at 44.1 kHz

The baseline 24-bit AIFF cache differed from the cache built with TDJ1's signed 16-bit input. The idle preparation worker now uses the existing reference reader for local linear PCM AIFF and AIFC at 44.1 kHz. The deck keeps its source clock and cue positions.

Two music excerpts with samples between 16-bit steps reproduced the difference in the app. They covered 24-bit AIFF and 32-bit float AIFC. Across 48 resident and streamed pairs, the largest settled return error against the archived cache fell from 0.377% to 0.0000273% relative RMS. All 96 higher-precision captures kept the same cue, lift and settled positions.

All 192 controls made from 16-bit PCM kept the same audio and timelines. All 144 resident and streamed pairs matched sample for sample. All 300 signed reader windows matched sequential Core Audio, including seeks near the file end. The nine focused Swift cases and the offline capture test passed. The iOS ARM64 Swift parse passed.

The checks cover two lift orders, two rates of playback and three callback sizes. Logs, hashes and the reference comparisons are in `TestBuilds/r994-aiff-44100-recall/`. Other recall paths and physical iPad acceptance remain open.

### R994 Packed 24-bit WAV input for prepared recall

The archived native WAV reader keeps the file's sample rate and passes
the high 16 bits of each packed 24-bit sample to Key Lock. The conversion
rounds negative values down. Core Audio's direct signed 16-bit conversion
can round the same samples differently.

The saved-loop worker now checks the WAV format and applies the archived
conversion to its local PCM reads. Playback keeps the decoded audio, the
native source clock and the existing cue and loop positions. The 16-bit
WAV controls keep their previous prepared PCM.

The archived reader matched the upper sample bits in 24 controlled mono
and stereo PCM cases at 44.1, 48 and 96 kHz. They cover both standard and
extensible WAV headers. It also matched all 24 native-rate stereo windows
across the six music fixtures, including reads near file end.

All 144 resident and streamed recall pairs matched sample for sample.
The pad and settled return matched the archived cache at the GenErik read
positions. The largest relative stereo RMS difference was 0.0000368%.
All six source hashes stayed the same. The native 24-bit regression failed
before the change and passed after it. Thirteen focused Swift cases and
the iOS ARM64 syntax check passed.

Evidence is in `TestBuilds/r994-wav-precision/`. The native reader accepted
the 32-bit headers in this probe and left their sample buffers untouched.
The loader trace below resolves how TDJ1 handles those headers.

### R994 32-bit WAV decoder dispatch

The supplied TDJ1 1.6.8.67 executable sends `.wav` files to its native
decoder. That reader handles two or three bytes per channel. The file
loader zero-fills its read buffer before reading and passes those zeros
to analysis when the native reader leaves a 32-bit buffer untouched.

The replay tested 32-bit signed PCM and IEEE float with standard and
extensible WAV headers at 44.1, 48 and 96 kHz. All 12 files contained
nonzero samples. The archived loader reported success and passed 8,192
silent frames to analysis for each one. The 12 packed 16- and 24-bit
controls passed their signed samples through the same loader.

GenErik preserves audible, full-precision playback and preparation for
these formats under the audio continuity requirement. All 144 resident
and streamed recall pairs matched sample for sample. Every measured
block contained audio, and both lift orders parked at the saved cue.
Six music file hashes stayed the same. The 12 focused Swift cases also
pass across packed 16-bit, packed 24-bit, signed 32-bit and float WAV input.

Evidence is in `TestBuilds/r994-wav-decoder-dispatch/`. Physical iPad
acceptance stays deferred.

### R994 PCM CAF input for prepared recall

Local PCM CAF now uses the idle worker's 44.1 kHz signed 16-bit stereo input for saved-loop Key Lock. Before the fix, a 44.1 kHz float CAF produced a different cache. At 48 and 96 kHz, the app used live Key Lock because it could not prepare a saved-loop cache. The worker keeps the native deck clock and the same cue and loop positions. [Apple CAF format specification](https://developer.apple.com/library/archive/documentation/MusicAudio/Reference/CAFSpec/CAF_spec/CAF_spec.html)

Six fixtures used two music excerpts in 24-bit integer and 32-bit float CAF at 44.1, 48 and 96 kHz. All 144 resident and streamed playback pairs matched sample for sample. All measured blocks contained audio through pad recall, scratch and both lift orders. The pad and settled return matched the archived TDJ1 cache at the GenErik DJ read positions. The largest relative RMS error was 0.0000297%. The six input file digests stayed the same.

The new regression reproduced the gap at all three rates and passed with the fix. All 12 focused Swift cases passed, including the existing audio format controls. The iOS ARM64 Swift parse passed. Logs, source hashes and the comparison receipt are in `TestBuilds/r994-caf-recall/`. The comparison covers the tested prepared PCM cases. Cold-cache audio differences, the raw scratch mix comparison and physical iPad acceptance remain open.

### R994 ALAC input for prepared recall

Local ALAC in M4A now uses the saved-loop reader's 44.1 kHz signed stereo input. The archived
decoder configured that format for both tested ALAC file descriptors. GenErik checks the codec
and packet table before reading. The deck keeps its native source frames and beat grid.

All 50 read windows matched sequential Core Audio byte for byte. These checks used five mono and
stereo fixtures at 48 and 96 kHz and included the end of the file. All 100 AIFF and MP3 control
windows still matched. The source digests stayed the same and the iOS ARM64 reader type check passed.

The host recall check used two stereo excerpts at each rate. All 96 resident and streamed pairs
matched byte for byte through both lift orders. Pad and settled return samples matched the archived
cache at the app's read positions within 0.000025% relative RMS error.

The first AAC trial differed by up to 142 signed 16-bit sample steps in the tested excerpts,
even with four packets of decoder history. The next section follows up on that result.
ALAC evidence is in `TestBuilds/r994-m4a-saved-loop.W39NBg/`.

### R994 ALAC input at 44.1 kHz

The TDJ1 ARM decoder requests signed 16-bit stereo at 44.1 kHz for both
tested ALAC bit depths. At this rate, GenErik previously prepared ALAC
loops and Freeze pads from the float playback asset. It now includes
ALAC in the existing reference reader for local M4A files. The worker
keeps the native deck clock and uses playback PCM if the reference read
fails.

Forty bounded read windows matched sequential signed PCM byte for byte,
including seeks near the file end. The fixtures cover two stereo excerpts
at each of 16 and 24 bits. The cache comparison uses the TDJ1 ARM stretch
worker with PCM decoded by current Core Audio.

All 96 resident and streamed recall pairs match sample for sample and
keep their previous cue, scratch, lift and return positions. The 48
24-bit pairs improve at both pad onset and settled return. The worst
settled return error falls from 0.377% to 0.0000273% relative stereo RMS.
The 48 16-bit pairs keep their previous PCM. All input digests stay the
same.

The focused ALAC cache test failed before the fix and passed after it.
Five focused Swift tests, the separate precision capture and the iOS
ARM64 reader type check passed.

Physical iPad acceptance stays deferred. Evidence is in
`TestBuilds/r994-alac-44100-recall/`.

### R994 AAC input for prepared recall

The native-rate AAC float windows matched before sample-rate conversion. One fixture had decoded
samples above full scale. Using signed 16-bit AAC input for the separate resampler applies the
same clipping order as the combined Core Audio path. Keeping the codec padding available to
the resampler preserves the file end. The reader still exposes only the valid source frames.

Local AAC-LC in M4A now uses this path for preparation at 24, 32 and 48 kHz. All 147 checked
windows were within one signed 16-bit sample step of the sequential reference. Two repeated
long reads differed by up to two steps. Given identical PCM, 96 archived and native stretch
records matched within 0.000021% relative RMS error. All 150 previous AIFF, MP3 and ALAC read
windows still matched byte for byte. The source digests stayed the same.

All 144 resident and streamed recall pairs matched their positions and produced identical pad
and settled return PCM. The largest difference through scratch and the return fade was
0.00000024 of full scale. The largest prepared return error against the sequential TDJ1
reference was 0.0162% relative RMS. The iOS ARM64 reader type check passed.

Evidence is in `TestBuilds/r994-aac-seek-history.JBkkuu/`.

### R994 AAC input at 44.1 kHz

The prior 44.1 kHz AAC preparation used the native float playback asset. A trial with a
separate same-rate converter still changed some signed 16-bit samples by one step. The reader
now seeks and reads signed stereo directly at 44.1 kHz. It keeps bounded decoder history and
uses the same deck clock. M4A codecs without a reference reader use the existing playback PCM path.
The worker also uses that PCM if the reference read fails at this rate.

All 100 bounded windows from two AAC-LC music excerpts matched sequential Core Audio byte
for byte. All 48 resident and streamed recall pairs matched sample for sample. The largest
settled return error against the archived TDJ1 cache fell from 0.0925% to 0.0000271% relative
RMS. At that revision, the focused cache test checked 44.1 kHz ALAC against its float path. The
source digests stayed the same and the iOS ARM64 reader type check passed.

Evidence is in `TestBuilds/r994-aac-44100-recall.z48eZd/`. Other Core Audio formats and
physical iPad acceptance remain open.

### R994 FLAC input for prepared recall

Local FLAC now uses signed stereo at 44.1 kHz for prepared saved loops and pads. The reader
seeks in the source, keeps bounded history and normalises to the reference rate. The deck
keeps its native source frames, beat grid and cue positions.

All 400 read windows matched sequential Core Audio byte for byte. The checks covered 24-bit
stereo at 44.1, 48 and 96 kHz, 24-bit mono at 48 and 96 kHz, and reads at the end of the file.
The iOS ARM64 reader type check passed.

All 144 resident and streamed recall pairs matched sample for sample across both lift orders.
The largest settled return error against the archived TDJ1 worker was 0.0000288% relative RMS.
The archive comparison uses sequential FLAC PCM from current Core Audio. All source digests
stayed the same. Evidence is in `TestBuilds/r994-flac-recall.iFHLh0/`.

One signed 16-bit AAC decoder step produced a larger difference in the synthetic stretch
output. The AAC regression now checks the one-step tolerance at the decoder input. The
48 paired AAC recalls also stayed identical between resident and streamed playback. Their
largest settled return error against sequential PCM was 0.0778% relative RMS in this run.

The previous and current readers produced the same AAC PCM when tested with the same worker
read sizes. Fixed reads of 2,048 frames matched the sequential decode across both 45,056-frame
probe windows. Both probe logs are in `TestBuilds/r994-flac-recall.iFHLh0/`.

### R994 Fixed decoder blocks for 44.1 kHz AAC

The saved-loop worker now reads 2,048 signed PCM frames at a time for local 44.1 kHz AAC-LC.
It reuses the output buffer across Key Lock requests. The final block stops at the valid file
end. A cancelled refill invalidates the buffered position so a retry seeks to the requested
frame.

All 150 seek windows matched sequential Core Audio byte for byte. These windows cover two
stereo excerpts and one mono excerpt, including backward seeks and the file end. Both stereo
excerpts also matched in the 45,056-frame worker read. Some mixed-file runs differed by one
signed 16-bit step in the longer mono probe.

All 48 stereo AAC recall pairs matched sample for sample between resident and streamed playback.
The largest settled return error against the archived TDJ1 cache fell from 0.0778% to 0.0000271%
relative RMS. All 144 FLAC control pairs still matched sample for sample. The iOS ARM64 reader
type check and both stereo retry probes passed. The source digests stayed the same. Evidence is
in `TestBuilds/r994-aac-fixed-read.ziLx7R/`.

### R994 Mono AAC prepared recall

The recall harness now uses the source channel count. The host run loads two 44.1 kHz mono AAC-LC
excerpts, prepares the saved pad, and checks both lift orders with resident and streamed playback.
All 48 recall pairs matched sample for sample. The largest settled return error against the
archived TDJ1 cache was 0.00401% relative RMS.

A second run alternated the mono clips with two stereo controls. All 96 mono captures reproduced
byte for byte. All 48 stereo pairs also matched between resident and streamed playback. The app
checks confirmed continuous output, the scheduled return, and parking at the cue.

Twelve mixed-file decoder runs per excerpt checked the 45,056-frame worker input. The two stereo
controls matched sequential Core Audio every time. The mono clips differed by one signed 16-bit
step in up to 168 of 90,112 channel samples per read. The source digests stayed the same.
Evidence is in `TestBuilds/r994-mono-aac-recall.ZQyZKw/`.

### R994 Native WAV scratch entry and advance

The archive starts the raw scratch read 255 file frames before the pad report. With a continuous
scratch clock, it advances by the deck speed in file frames per output frame. The 96 renderer cases
verified this at 44.1, 48, 96 and 192 kHz, at 0.8× and 1.25×, and through both lift orders.

All 32 callback replays at 44.1 and 48 kHz matched the renderer's entry and lift cursor when given
the same continuous scratch clock. TDJ1 splits the callback into segments of at most 128 frames.
With a zero reference clock, the longer drag tests slowed from the 22nd segment. The lift cursor
was 287 frames earlier at 0.8× and 448 frames earlier at 1.25×. The tested callback uses a fixture
clock provider. The next section traces the original clock provider.

GenErik converts the 255-frame lead to the file rate and advances at deck speed multiplied by the
ratio of file rate to output rate. The 192 host captures used two excerpts at 44.1 and 48 kHz. All
96 resident and streamed pairs matched byte for byte. At 44.1 kHz the scratch entries matched the
archive and the largest lift cursor difference was 0.6 file frames. At 48 kHz GenErik started
22.38–22.86 frames earlier and advanced 36.82–396.19 frames farther. At lift it was 14.44–373.33
frames ahead. The archive's separate lift projection still uses the 44.1 kHz divisor.

The transport is unchanged in this comparison. Evidence is in
`TestBuilds/r994-wav-scratch-clock.6gn3hw/`.

### R994 TDJ1 touch clock and scratch silence

The archived start-up path registers the ControlBridge provider at `0x39710`. The hardware
callback reads the provider through `0x148548`. The replay uses that provider with the
archived saved-pad and waveform commands. In all 96 touch-only cases the provider reported
zero jog rate and no override. A separate jog control enabled the override and advanced the
scratch cursor in the first segment.

During the first half of both tested hold lengths, the TDJ1 scratch cursor stayed at the
255-frame entry until the next move. This held at 44.1, 48, 96 and 192 kHz with callbacks of
64, 128 and 256 frames. The continuous-clock fixture above measures the override path.

The 96 stereo music comparisons used two excerpts at 44.1 and 48 kHz, with the raw and
Key Lock caches already prepared. All lift deadlines matched. The pad matched within
0.000025% relative RMS error. In every longer hold the TDJ1 scratch had about 35 ms of silence.
GenErik stayed audible in the same windows. The two apps read different source positions on
return even though they reached the lift beat together.

Keep GenErik's continuous scratch path for these holds. The fidelity difference stays open for
Erik's acceptance. The replay uses scripted touch timing and does not establish how often the
gap occurs during physical use. Evidence is in `TestBuilds/r994-wav-original-clock.D0WZt8/`.

### R994 Freeze drag return at file end

The replay sends the saved-loop Freeze drag and lift through the archived scratch handler at `0x17FEE0`. It reads the
outgoing scratch and incoming replacement separately through the mixer at `0x194C40`. For each file length it runs
with and without a deck position poll at `0x17F3FC` after each callback. Both runs supply tagged PCM only within the
file. The executable used by the replay has the same armv7 bytes as the supplied TDJ1 1.6.8.67 executable.
[Scratch return disassembly](../../TestBuilds/ipad/r597-tdj1-superslicer-scratch-return.asm) ·
[Boundary replay](../../tools/fidelity/arm_freeze_drag_boundaries.py)

At 0.8× with Key Lock off, a 132,650-frame file gives the replacement 148 audible frames when there is no poll.
With a poll after each callback, the reported position exceeds the file length when the replacement starts. The
replacement contributes nine samples per channel at output offsets 252 to 260 after lift. The outgoing scratch
continues through offset 511. Both 64- and 128-frame callbacks give the same audible limits. Three clipped lengths
with Key Lock off and three with Key Lock on produce this pattern at both callback sizes. Shorter unity-rate cases
have no audible replacement, even though TDJ1 schedules one. The longer 0.8× controls can play the replacement past
the fade before they reach EOF.

GenErik schedules no return in those six clipped lengths. In the 132,650-frame case at 0.8× with Key Lock off, its
host render has 347 audible frames after lift. The host probe gave identical results for resident and prepared
streamed sources across the 50 cases. The decoder checked each read against the file bounds and the streamed runs
reported zero missing output frames. The 30 prior boundary controls reproduced their archived stereo PCM.

The replay uses ready caches with tagged stereo samples and polls after each callback. The outgoing scratch loses
most of its energy shortly after the last readable frame. A one-bit filter residual accounts for the final frames
in the 132,650-frame case. Evidence is in `TestBuilds/r994-freeze-end.xCzJIQ/`.

### R994 GenErik Freeze return at file end

When the projected return is past EOF and the lead-in has readable audio, GenErik starts the return fade. At the
first mixer segment with a source report beyond EOF, the incoming voice fades down from its current gain. The
outgoing scratch completes its fade and the scratch filter continues to run after its input reaches zero. GenErik
ends the deck at the file length. Stream preparation and decoder reads stay within the source.

The 44.1 kHz native test reproduces the nine incoming samples and their gain at 0.8× with 64- and 128-frame callbacks.
The peer deck stays audible in both cases. Across 50 end-of-file cases, resident and streamed audio gave the same
positions and silence counts. GenErik scheduled and retired all 14 clipped returns with audible lead-in, with Key
Lock off and on. The 36 other host records matched the previous source. All 96 middle-of-track app music captures
matched byte for byte.

The file-end comparison uses tagged PCM. It leaves the EOF fade on music, prepared Key Lock PCM at EOF, other source
rates and device polling cadence open. Physical acceptance stays deferred. Evidence is in
`TestBuilds/r994-freeze-eof-transport.Rsr6fC/`. [Native render test](../../Replica/Scripts/keylock-render-check.cpp)

### R994 Freeze scratch at EOF on music

The comparison uses two stereo excerpts at 0.8× and five file lengths. It runs the archived deck position poll
after each 64- or 128-frame callback. It compares 1,024 output frames after lift in each case. The prepared Key Lock
records come from each app's cache worker. The host publishes the native records before it starts the gesture.
All 40 resident and streamed host pairs matched byte for byte and the decoder stayed within the file.

GenErik now uses zero for Freeze scratch interpolation taps past EOF. When the scratch reaches EOF before its return,
the filter decays from zero input. The deck reports Ended at the file length. Before this change, the short prepared
Key Lock case on the first excerpt repeated its final scratch level as it faded. At 64 frames per callback, the full
capture's stereo RMS error fell from 92.10% to 0.0034%. The shortest varispeed case improved from 7.82% to 0.0042%.
Across 26 clipped cases whose return behaviour agrees, the largest error is 0.0125%. Four native regression cases
check both callback sizes with and without a readable return. The peer stays audible in all four.

The initial comparison left two shorter prepared cases and two longer return behaviours open. The PCM, comparison
scripts and case reports are in `TestBuilds/r994-freeze-eof-music.sasZdc/`.

### R994 Prepared Freeze return across the EOF poll

For the shortest prepared file, TDJ1 sees the scratch cursor past EOF before the return starts at 64 frames per
callback. It cancels the return. At 128 frames per callback, the prepared return starts within the block that reaches
EOF. The position poll then retires the incoming voice from its current gain. Omitting the early EOF poll at 64
frames gives the same nine-frame contribution as the 128-frame replay on both excerpts.

GenErik now admits the prepared return when the cache covers the lead-in, even if the decoded file has already
ended within the current segment. A segment boundary before the fade can still cancel the return. The renderer reads
the existing stretch cache and the decoder stays within the file. Both short 128-frame music cases now end on TDJ1's
last audible sample. Their stereo RMS error fell from 0.184% and 0.101% to 0.0061% and 0.0059%, respectively.

Across 28 clipped cases, the last audible sample matches and the stereo RMS error is below 0.013%. Resident and
streamed renders agree. All 40 cold and raw controls reproduce their prior PCM, and 96 middle-of-track app captures
match byte for byte. The app gesture check uses the normal cache worker and verifies both callback sizes, the
peer deck and the final park at the saved cue. [App gesture check](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

The longer returns needed a separate comparison after the handoff. Evidence is in
`TestBuilds/r994-freeze-prepared-eof.xrtrnp/`.

### R994 Settled Freeze return at EOF

The two stereo excerpts run for 2,048 output frames after lift. The 24 cases cover three file lengths at 0.8×,
Key Lock off and on, and 64- and 128-frame callbacks at 44.1 kHz. In the settled varispeed cases, TDJ1 interpolates
the last source sample towards zero. The old GenErik path held the last sample for a short transport fade.
GenErik now uses the same file boundary for the settled Freeze return.

With prepared Key Lock, both apps play the stretch cache beyond the raw file length. GenErik keeps the public
cursor at EOF and uses the existing cache retirement fade once the next mixer segment reports a position past EOF.
The last audible sample changes with the callback size if the file crosses EOF in different segments.

All 24 pairs end on the same audible sample at a −90 dBFS threshold. The largest stereo RMS error over the full
capture is 0.11%. The 12 cold Key Lock controls reproduce their previous PCM and positions. Resident and streamed
outputs agree, and source decoder reads stay within the file. Four app gesture cases verify the clipped and settled
paths at both callback sizes, and 96 middle-of-track app captures reproduce byte for byte.

The file-start comparison on music, additional source rates and physical device behaviour remain open.
Evidence is in `TestBuilds/r994-freeze-settled-eof.8vdanI/`.

### R994 Settled Freeze return phase at higher output rates

TDJ1 reads the returning voice from its 44.1 kHz fade start. GenErik
used the rounded hardware fade start to calculate the settled read.
That moved the source read even when the return deadline stayed fixed.
The fixed-grid varispeed and prepared Key Lock returns now use the
reference fade start for their source read. The correction applies above
44.1 kHz when the settled return fits within the available audio.

The supplied ARM executable reproduced all 24 stereo captures and their
command traces. GenErik replayed each case at six output rates. Every
one of the 80 affected captures moved closer to the linearly resampled
TDJ1 audio. All 144 pairs kept their return deadlines and final deck
state. The other 64 kept their PCM. The 72 cold Key Lock controls also
reproduced their prior audio and state. Resident and streamed output
matched, with no missing reads.

After the prepared fade, the worst stereo RMS error fell from 13.30%
to 0.177% at 48 kHz. At 96 kHz it fell from 43.50% to 0.180%. In the
affected prepared cases, the last audible frame differs by at most two
output samples. The scratch and varispeed interpolation differences
remain open. Evidence is in `TestBuilds/r994-freeze-eof-output-clock/`.

The native stereo regression failed before the phase correction and
passed after it. All 48 focused Swift gesture cases and the iOS ARM64
syntax check passed. Physical acceptance stays deferred.

### R994 Stop fade after a settled Freeze return

Once a prepared Freeze return settles, TDJ1 counts the stop fade on its
44.1 kHz clock. GenErik now uses that gain above 44.1 kHz when the output
sample aligns with the reference poll. The render keeps the last partial
gain step when the output fade starts early.

The host replay covers 24 TDJ1 captures, five source rates from 44.1 to
192 kHz, and seven output rates from 22.05 to 192 kHz. It keeps the same
44.1 kHz prepared cache for each source-rate variant and resamples the raw
PCM before supplying it to the engine. The probe checks each command result.
Its first 192 kHz stream test used too little prepared history and the
engine rejected Key Lock. A quarter second of source history let both
render paths run the same commands.

All 840 resident and streamed pairs match byte for byte with no missing
output frames. The 160 affected cases end on the same audible sample as
the resampled TDJ1 reference at −90 dBFS. Before the change, their last
audible sample differed by up to two output frames. The other 680 cases
retain their PCM. All cases retain their scheduled return, callback of
retirement and final source position.

The supplied ARMv7 executable reproduced all 24 captures. The native
gain regression failed before the correction and passed after it. All
48 focused Swift gesture cases and the iOS ARM64 syntax check passed.

Clipped prepared returns still differ by up to four output samples at
192 kHz. Raw scratch interpolation, native decoder coverage for these
rate variants and physical acceptance remain open. Evidence is in
`TestBuilds/r994-freeze-eof-source-clock/`.

### R994 Clipped Freeze return on the reference clock

A prepared Freeze return can start just before the EOF poll retires it.
TDJ1 counts the incoming gain on its 44.1 kHz clock. GenErik used the
rounded output fade and callback lengths. At 48 kHz, the last output
sample in some 128-frame reference callbacks created a second poll and
retired the return early.

Above 44.1 kHz, fixed-grid prepared returns now read and fade the incoming
voice on the reference clock. EOF polls follow the reference segment
boundaries. The outgoing scratch filter runs at the output rate.

All 80 isolated replacement comparisons improved across the five source
rates and four output rates from 48 to 192 kHz. The worst stereo RMS error
fell from 42.71% to 4.76%. At 48 kHz it fell from 35.02% to 3.60%. The two
short-file controls still cancel the return for 64-frame reference callbacks
and admit it for 128-frame callbacks. Their admitted returns also improved
at every tested rate above 44.1 kHz.

All 840 resident and streamed renders agree, and 760 retain their PCM.
The scheduled deadlines, retirement callbacks and final positions agree in
every case. The native regression covers the full gain ramp, including the
48 kHz callback boundary. All 48 focused Swift gesture cases and the iOS
ARM64 syntax check passed.

The outgoing scratch tail still differs by up to four output samples in
the combined mix at 192 kHz. Physical acceptance remains open. Evidence
is in `TestBuilds/r994-freeze-clipped-clock/`.

### R994 Clipped Freeze return below 44.1 kHz

Two reference frames can round to the same output sample at lower rates.
The EOF poll uses the reference segment grid from the lift when both ends
of the callback map to the actual output boundaries. Otherwise, it uses
the nearest reference frame. The incoming fade still reads the source at
the exact output phase.

All 80 isolated clipped returns improved at 16, 22.05, 24 and 32 kHz.
The worst relative stereo RMS error at 22.05 kHz fell from 101.57% to
0.21%. At 24 kHz it fell from 41.92% to 2.09%. Across nine output rates,
all 1,080 resident and streamed pairs match byte for byte. The other
1,000 renders retain their PCM. The scheduled deadlines, retirement
callbacks and final positions agree in all cases.

Additional TDJ1 replays use 32- and 256-frame callbacks. The 256-frame
replay splits earlier callbacks at touch commands to preserve elapsed
time before lift. All 32 lower-rate comparisons agree on the audible
frame count, including eight returns that cancel at EOF. The native gain
regression, 48 Swift gesture cases and iOS ARM64 syntax check passed.

The replays use a prepared 44.1 kHz cache and controlled source PCM.
Evidence is in `TestBuilds/r994-freeze-clipped-low-clock/`.

### R994 File-backed Freeze returns at EOF

The app gesture test now opens generated WAV, PCM CAF and 24-bit ALAC
files through the normal loader. One deck streams the original file in
the first run and reads a mapped playback cache in the second. Both runs
use the normal saved-pad cache worker. Files above 44.1 kHz include a
13-frame tail to exercise a file end between reference-clock frames.

All 32 pairs play matching stereo samples from the Freeze lift until the
deck ends. They cover clipped and settled returns, 64- and 128-frame
reference callbacks, source rates up to 192 kHz and output rates from
22.05 to 96 kHz. The deck reaches its native file end, the peer deck keeps
playing and lifting the pad restores the saved cue. The source files keep
their SHA-256 digests.

The saved-loop reader also matches sequential signed stereo Core Audio
in all 18 bounded ALAC reads ending at EOF. Those files use 48, 96 and
192 kHz. All 76 focused app gesture cases passed in the debug test build.
A standalone probe linked to the Release libraries also passed all 32
file-backed cases. These checks use generated media and host playback.
Physical iPad acceptance stays deferred. Evidence is in
`TestBuilds/r994-file-backed-freeze-eof/`.

### R994 Freeze scratch contact phase

On higher-rate output, the contact can fall between two 44.1 kHz samples.
For an immediate scratch on a fixed grid, the renderer now accounts for that
fraction when it selects the first source read. It checks the adjusted read
against the file bounds before it validates the stream request.

The replay measures the outgoing scratch voice with the prepared return held
constant. Across the 36 higher-rate comparisons with a 44.1 kHz source, all
improved. The largest relative stereo RMS error at 48 kHz fell from 4.08%
to 2.24%. At 96 kHz it fell from 3.89% to 2.50%. All 12 controls at
44.1 kHz retain their PCM. The return deadlines and retirement callbacks
match. The last audible scratch sample can still differ.

All 480 resident and streamed pairs match across four source rates and five
output rates. The return deadlines, retirement callbacks and final positions
match the baseline. The 192 controls at 44.1 and 88.2 kHz output retain their
PCM. The first probe supplied too little source history and the 192 kHz
stream rejected Key Lock. The corrected probe prepares a quarter second of
history and verifies the result of each command and the Key Lock state.

The native position test reproduced the previous read error and passed with
the fix. All 76 app gesture cases and the iOS ARM64 syntax check passed.
Replay inputs, logs and comparison receipts are in
`TestBuilds/r994-freeze-scratch-tail/`. Physical acceptance stays deferred.

### R994 Freeze scratch decay through the mixer segment

TDJ1 continues to run the outgoing scratch filter with zero input after the
prepared return takes over. It retires the filter at the end of that mixer
segment. The ARMv7 replay kept six decay samples at 44.1 kHz with 32-, 128-
and 256-frame callbacks. Splitting the last callback after two decay samples
retired the old voice there and produced the same replacement audio.

GenErik now keeps the filter for the remainder of that segment. The four
callback replays match the archived decay to within one 24-bit mixer step.
Across the 44.1 kHz source replays, the last audible scratch sample at
−90 dBFS now agrees at 44.1 kHz output. The largest difference at 192 kHz
fell from 22 to four output samples.

All 576 resident and streamed pairs agree. The return deadlines, deck
retirement callbacks and final positions reproduce their previous results.
All 288 cases with Key Lock disabled and 288 isolated replacement renders
retain their PCM. The native regression, 40
focused Swift tests and the iOS ARM64 syntax check passed. The full scratch
waveform still differs, especially at lower output rates. Physical
acceptance stays deferred. Evidence is in
`TestBuilds/r994-freeze-scratch-retirement/`.

### R994 Freeze scratch filter delay below 44.1 kHz

The TDJ1 ramp replay measures the delay of the outgoing scratch filter at
44.1 kHz. At 16 kHz, GenErik's filter advanced the ramp by 0.85 reference
frames. GenErik now adjusts the filter coefficients at lower output rates
to preserve the reference delay at low frequencies. This applies during a
held Freeze pad scratch with Key Lock on or off. The measured delay matches
within 0.005 reference frames at 0.625×, 0.8× and 1.25× tempo.

All 160 music comparisons before the return fade improved when the two
scratch contacts were placed at the same point in the captured waveform.
The largest stereo RMS error at 16 kHz fell from 9.63% to 6.11% in this
comparison. In the original lifts, the largest 16 kHz scratch error fell
from 18.96% to 9.68%. Across five contact placements at 22.05 kHz, the
largest error rose from 8.40% to 11.05% when the comparison included
command rounding. The complete scratch waveform still differs from TDJ1.

All 384 lower-rate music replays improved. The 480 controls from 44.1 to
192 kHz and the 192 isolated lower-rate replacements retain their PCM.
All 864 resident and streamed pairs agree. The return deadlines, deck
retirement callbacks and final positions reproduce
their previous results. The native regression, 40 focused Swift tests and
the iOS ARM64 syntax check passed. Physical acceptance stays deferred.
Evidence is in `TestBuilds/r994-freeze-scratch-low-phase/`.

### R994 Initial Freeze pad admission

The offline app plays 1,024 frames from a held Freeze waveform before the saved-loop pad takes over. The TDJ1 replay sends the corresponding packets through the original dispatcher, then mixes both voice requests with ready Key Lock caches. Both request waveform frame 22,050 and saved cue frame 132,300. The test compares Key Lock at 0.8× and 1.25×, with two stereo excerpts at 44.1 kHz and 64-, 128- and 256-frame callbacks. [Onset replay](../../tools/fidelity/compare_freeze_pad_onset.py)

TDJ1 reads the pad from about 255 source frames before the cue. The incoming pad first contributes at output offset 1. The waveform remains audible through offset 254. GenErik starts the pad read at the cue and applies the two-millisecond transport fade from the last waveform sample. The app also starts the first waveform preview at the requested frame, ahead of TDJ1's read.

The settled pad audio matches within 0.000023% stereo RMS after an offset of 318 output frames at 0.8× or 204 frames at 1.25×. The replay maps TDJ1's sampled pad tick to the app's render boundary. The audio comparison uses a separate offset to measure the difference in the read.

The app source is `f2eddb8f`. The 96 app captures and the 12 paired comparisons are in `TestBuilds/r994-freeze-onset.M9d45k/`. All 96 prior app captures and 96 transport controls reproduce their previous results. The onset test covers a warm pad takeover on a stopped deck. Initial waveform lead-in, the pad start and its outgoing fade, cold admission and physical acceptance remain open.

### R994 Prepared Freeze pad lead-in

When a saved-loop pad takes over a rendered Freeze waveform preview, GenErik uses the TDJ1 lead-in if the matching Key Lock cache covers it. The lead-in starts in the pad's next render callback. Release still parks at the exact saved cue. A pad that takes over before the waveform renders keeps its existing start.

The host test failed on both saved pads before the change. It also caught a stale playback flag on an immediate second gesture. The final transport uses the start frame of the current waveform preview before it selects the lead-in. All eight focused host tests and the native Key Lock check passed. The iOS ARM64 syntax check passed with the existing recorder warning.

All 12 paired music cases matched the first pad read. The settled pad audio matched at zero sample lag and within 0.000022% stereo RMS. The final build reproduced the 96 warm captures and the 96 controls that press the pad before the waveform renders. Evidence is in `TestBuilds/r994-freeze-pad-lead.Fi1pde/`. The initial waveform read, outgoing waveform fade, cold cache match and physical acceptance remain open. [Lead-in and audio check](../../tools/fidelity/compare_freeze_pad_onset.py)

### R994 Prepared Freeze waveform-to-pad fade

Six archived replays separate the old and new voices with stereo markers. At each of the first 256 output frames, the gain is `(255 - frame) / 256` for the waveform and `frame / 256` for the pad. The gains agree at both speeds and all three callback sizes. [Archived envelope](../../tools/fidelity/compare_freeze_pad_onset.py)

When the pad cache and the full outgoing Key Lock tail are ready, GenErik copies the bounded tail before it resets the voice. It applies the archived gains at the existing pad lead-in. Cold or incomplete tails use the transport edge fade.

Twelve host controls compare the fade to a continuing stereo waveform with a silent pad region. They cover a pad press at the end of a Key Lock block and partway through the next block. The largest error in each case stays below 0.001 of full scale. All 11 focused host tests and the native Key Lock check passed. The iOS ARM64 syntax check passed with the existing recorder warning. Evidence is in `TestBuilds/r994-freeze-pad-fade.WPOW9W/`.

All 12 music comparisons retain the exact first pad read and zero sample lag after the fade. The waveform audio before pad press differs from TDJ1 by the same amount as in the prior build. With that waveform in the fade, the mixed RMS error falls from 80.95% to 38.33% for Dune at 0.8×. It rises in the other three excerpt and speed combinations. Matching the initial waveform audio and the complete mixed fade remains open.

### R994 Immediate Freeze waveform lead-in

The first unqueued, fixed-grid Freeze preview with non-unity Key Lock uses the archived lead-in for 44.1 kHz sources. It keeps the selected frame as the touch anchor. Stream preparation covers the lead-in as well as the requested frame because Sync can queue the preview. The queued case keeps its existing launch timing and read position.

The host tests reproduced the first-read difference before the change. All 14 focused tests then passed, including the queued, retarget and lift controls. The native Key Lock check and iOS ARM64 syntax check passed. The syntax check reports the existing recorder warning.

The music replay compares the waveform and pad requests independently at 0.8× and 1.25×. Both first reads match exactly across all 12 cases. The waveform position at pad press differs by less than one source frame, and the settled pad audio has zero sample lag. The mixed fade error falls in three excerpt and speed combinations and rises in one. The live waveform PCM still differs. The native Key Lock cache worker reproduces the reference waveform spans within 0.005% stereo RMS in this fixture. Evidence is in `TestBuilds/r994-freeze-waveform-read.QcU5Dd/`. [Paired replay](../../tools/fidelity/compare_freeze_pad_onset.py)

### R994 Prepared Freeze waveform audio

The app prepares Key Lock audio for the eight visible columns of ordinary Freeze while the decks are idle. The waveform slots are separate from the saved pads and armed loop. The worker cancels obsolete preparation. Each deck can retain up to 1.63 MiB of waveform PCM.

The renderer takes a matching waveform cache at an immediate preview start. It plays the archived 256-frame entry ramp and uses the same PCM for the outgoing tail when a saved pad takes over. If the waveform cache is cold, the current live Key Lock path carries the preview. [Paired replay](../../tools/fidelity/compare_freeze_pad_onset.py)

All 12 warm music comparisons match the first waveform and pad reads. The largest stereo RMS error is 0.000013% in the settled waveform, 0.000093% in the waveform-to-pad fade and 0.000022% in the settled pad. The entry error reaches 0.370% where TDJ1 attenuates an overlapping cache record by one gain step. Resident and streamed captures agree.

The cold waveform control reproduces all 96 baseline captures byte for byte. All 14 focused host tests, the native Key Lock check and the iOS ARM64 syntax check passed. Evidence is in `TestBuilds/r994-freeze-waveform-pcm.ohXYTx/`. Queued and cold fidelity, the remaining cache overlap and physical A10X acceptance remain open.

### R994 Early prepared Freeze pad handoff

If the pad takes over during the waveform entry fade, TDJ1 turns down the waveform from its current gain. A pad press after 64 frames gives the outgoing waveform 64 frames to fade out. The pad still fades in over 256 frames.

GenErik now copies only the remaining audible waveform tail when both prepared caches cover the handoff. The waveform gain falls by one step per output frame. The first pad read and the saved cue used on release follow the existing clock.

All 16 paired music cases match the first reads and settle at zero sample lag. The largest fade error is 0.390% stereo RMS where the archive attenuates overlapping cache samples. The native tests check both stereo gains after 64, 128, 192 and 256 frames. All eight focused host tests and the iOS ARM64 syntax check passed. The settled-waveform replay reproduces all 96 previous app captures byte for byte. [Paired replay](../../tools/fidelity/compare_freeze_pad_onset.py)

The archive's mixer position report leads the read cursor by 191, 127 and 63 source frames at the three early boundaries. The replay compares the actual read cursor for audio timing. The display position during entry and physical acceptance remain open. Evidence is in `TestBuilds/r994-freeze-early-pad.Ys44Ej/`.

### R994 Prepared queued Freeze waveform

The archived Sync controller requests a future waveform deadline. The original clock conversion puts the captured deadline 2,411 frames after the press. With ready audio, the mixer starts the fade 255 output frames before the deadline and first contributes audio 254 frames before it.

When the press arrives inside that lead-in, the next render starts from the first prepared sample and gain step. The archive replay covers 36 marker cases at 0.8× and 1.25× with 64-, 128- and 256-frame callbacks. The ramp stays within one gain step across cache and callback boundaries. [Queued waveform replay](../../tools/fidelity/arm_queued_freeze_waveform.py)

GenErik uses the matching waveform cache through the queued lead-in. It rounds the audio deadline down and keeps the existing logical beat transition. A saved pad can take over the audible lead-in while the reference deck continues. The native stereo controls cover both rates and four waits, including presses inside the lead-in.

Eight native marker cases and eight focused Swift tests passed. The app tests cover lifting before the fade and pressing a pad during the fade with either ready or cold source pages. The ready pad starts from its prepared read. The cold pad starts at its saved cue when its source is ready. The final runs and source hashes are in `TestBuilds/r994-queued-freeze.LBm1Rz/`. An earlier run saw one intermittent late grid-reset failure. The case passed on the final run.

### R994 Queued Freeze with late Key Lock audio

TDJ1 advances the queued read after the lead-in starts, even when the stretch cache is empty and the raw PCM is available. The preview stays silent until the stretch cache has audio at the current read position. The first audible sample follows the first callback with ready audio by one sample. TDJ1 starts the 256-frame fade at that callback.

The 24 cold cases use 64-, 128- and 256-frame callbacks at 0.8× and 1.25×. The 18 late publications add 84 to 660 frames of silence compared with the ready entry. The latest onset is 406 frames after the beat. The six cases without a publication stay silent for the full capture. The ARMv7 slice in the replay's universal binary matches the supplied executable byte for byte. [Cold replay](../../tools/fidelity/arm_queued_freeze_waveform.py)

The app capture drives the Freeze waveform gesture with a playing Sync reference. It records the preview on the headphone bus and accounts for the fixed cue gain. Across 48 captures, resident and streamed playback agree for two stereo excerpts, two rates and three callback sizes. The prepared path matches the first audible sample and the settled cursor within 0.00002 source frames. The maximum stereo RMS error is 0.390% during entry and 0.118% after it.

The first comparison measured GenErik's live Key Lock fallback two samples after the audio deadline. Its settled cursor was 49.8 source frames ahead at 0.8× and 65 frames behind at 1.25×. The focused app tests and replay logs are in `TestBuilds/r994-cold-queued-freeze.6mx5tO/`. [Paired music replay](../../tools/fidelity/compare_queued_freeze_music.py)

### R994 Cold queued Freeze source clock

The cold preview starts live Key Lock at the queued beat. Its first read includes the part of TDJ1's lead-in that elapsed after the press. The preview keeps the selected cue while it waits. The renderer uses the selected cue if the projected read falls outside the file or requires unavailable stream pages.

Sixteen native cases check four press times at both rates with and without prepared audio. The reference deck stays audible throughout. Eight cases also check Play taking ownership before the finger lifts. Eight focused Swift tests passed, including 48 music captures. The settled cold cursor differs from TDJ1 by less than 0.00002 source frames in those captures. The cold PCM still differs from TDJ1's prepared stretch output. The logs are in `TestBuilds/r994-cold-freeze-clock.QHoL54/`. [Paired music replay](../../tools/fidelity/compare_queued_freeze_music.py)

### R994 Prepared Freeze cache overlap gain

At 44.1 kHz, TDJ1 blends the shared 255 samples of adjacent Key Lock records. The gains sum to 255/256, then hold at that level through the last mixer segment that intersects the overlap. A queued entry starts its first segment at the first active frame. The archive passed 72 tagged waveform cases and 20 tagged pad transitions. [Waveform replay](../../tools/fidelity/arm_queued_freeze_waveform.py) · [Pad replay](../../tools/fidelity/compare_freeze_pad_onset.py)

GenErik now applies the same gain to prepared unlooped audio and the outgoing tail during pad takeover. Across 48 queued app captures, maximum prepared stereo RMS error fell from 0.389% to 0.000052% during entry and from 0.1175% to 0.000012% after entry. All 24 cold PCM captures matched the preceding run byte for byte. Across 64 early pad captures, the largest fade error was 0.000126%. Eight native pad cases, 16 native queue cases and seven focused Swift tests passed. Evidence is in `TestBuilds/r994-freeze-overlap.axCiFp/`.

### R994 Last prepared Freeze gain step

TDJ1 holds 255/256 gain from the last step of the prepared entry through the end of its current mixer segment. GenErik now holds that gain at 44.1 kHz. The next segment returns to full gain. The source cursor advances throughout.

The new music comparison includes the samples after the ramp. The preceding source failed that check. On the new source, the largest stereo RMS error in that interval was 0.000056% across the 24 prepared captures. The 24 cold queued captures and the 64 early pad captures matched the preceding run byte for byte. The native checks and eight focused Swift tests passed. A concurrent host timing run recorded two wall-clock overruns. An isolated repeat recorded zero. The logs are in `TestBuilds/r994-freeze-entry-hold.qxsGIt/`. [Paired replay](../../tools/fidelity/compare_queued_freeze_music.py)

The ARMv7 mixer gave 2,454 active position reports across 72 prepared cases. It converts the stretched read cursor to source frames and rounds it to a whole frame. During entry, it adds one source frame for each remaining gain step, up to 255. The mixer report and the audible cursor can therefore differ. [Archive replay](../../tools/fidelity/arm_queued_freeze_waveform.py)

### R994 Prepared Freeze playhead report

An additional archive probe matched 856 reports across four rates and six callback sizes, including 183 half-frame ties. TDJ1 rounds those positive ties up. GenErik now uses the report for its overview and waveform playheads while the 44.1 kHz prepared entry has gain steps remaining. The renderer, gesture positions and viewport retain the transport cursor.

Four app cases check the marker through the normal track load, with resident or streamed audio and with either a held preview or Play taking ownership. The slow-rate marker moves from source frame 352,788 to 352,775 while the actual cursor advances. With Play owning the entry, the scrolling waveform reader observes the same report. On lift or completion, the marker follows the transport cursor again. Two native cases check the scrolling report and its rate at 0.8× and 1.25×.

All 48 queued music captures match the preceding source byte for byte, with the same cursors and deadlines. Five focused Swift tests passed on repeat. The streamed stripe-cancellation test returned `.stale` on the first run and passed on repeat. The evidence is in `TestBuilds/r994-freeze-playhead.GmkcJp/`. Physical display acceptance and cold Key Lock audio remain open.

### R994 Prepared audio that arrives after a Freeze press

The loop-release disassembly calls the TDJ1 preview scheduler at `0x1791e0`. A replay of that scheduler and its mixer checks 36 cases with the supplied ARMv7 executable. In six cases the prepared audio arrives before the lead-in. Each starts the normal fade and becomes audible 254 frames before the queued beat. Audio that arrives after the lead-in starts can delay the fade to a later render block. [Loop-release disassembly](../../TestBuilds/ipad/r599-tdj1-loop-release.asm#L106) · [Archive replay](../../tools/fidelity/arm_queued_freeze_waveform.py)

GenErik checks again for prepared audio at the start of the render block that contains the queued lead-in. It uses a matching cache if the worker has already published it. The check keeps the prepared source clock and scheduled beat. It starts no worker and allocates no memory in the renderer. If the cache remains unavailable, live Key Lock continues to start on the scheduled beat. Matching the cold audio and qualifying the available preparation time remain open.

The 48 native queue cases cover ready audio, arrival after the press, cancelled tickets, arrival after the lead-in and a new press after a cancelled preview. They keep the reference deck audible. The 48 app music captures preserve the PCM, source cursor and deadline from the preceding source. The logs and source hashes are in `TestBuilds/r994-freeze-ready-arrival.QUKC5H/`.

### R994 Prepared audio that arrives during the Freeze lead-in

The 36-case ARMv7 replay reproduced the earlier result byte for byte. In 12 cases the cache arrived 20 to 148 frames into the lead-in. TDJ1 read from the position the source clock had already reached and started the fade at zero gain. The first audible sample followed one frame later. [Archive replay](../../tools/fidelity/arm_queued_freeze_waveform.py)

GenErik now accepts matching prepared audio through the first render of the queued beat. It uses the elapsed lead-in to select the first sample. If live Key Lock already started, it continues to supply the preview. The render callback checks the existing cache slots and starts no preparation work.

All 64 native queue cases passed. The stereo markers verify the sample index and fade independently. The cases that publish after live playback starts match the cold control in both channels. All 48 app music captures match the preceding source byte for byte with the same cursors and deadlines. The focused host tests also cover retargeting, zoom and cancellation.

A separate Mac probe measured the existing worker on two resident stereo excerpts at 0.8× and 1.25×. Across 124 runs, the first two records took 8 or 12 worker steps, with median times from 0.64 to 0.96 ms. The twelve records used for each existing Freeze slot took 25 or 39 steps, with medians from 1.70 to 2.88 ms. The probe includes worker creation and resident reads. It does not measure stream I/O, publication, scheduling or contention on the A10X. The preparation gate still stops this worker during active playback. The logs and source hashes are in `TestBuilds/r994-freeze-mid-lead.Rb9EbE/`. [Preparation gate](../../Replica/Sources/TDJCore/SampleTransport.swift)

### R994 session clip lookup

The TDJ1 ARMv7 replay adds 72 saved-session cases (B04). The original decoder reads the saved clip and requests a local-library lookup with its full 64-bit ID. The fixture supplies the lookup result. All 36 resolved clips reached the load request for the specified deck. All 36 missing clips skipped the load. The original 96 snapshot cases reproduced byte-for-byte. [Archive replay](../../tools/fidelity/arm_session_snapshot.py)

The decoder defaults `contplay` to on and honours explicit on and off values. The three tested `mixerpos` values produced identical decoded clip records. The snapshot application kept the parked beat marker and saved loop bounds, cleared the active loop and loop indicator, and left Play clear. The replay stops at the clip load request and tests snapshot application separately. Later playback and playhead changes remain open.

GenErik's host recall keeps an active loop armed and starts both decks stopped. The two-deck test checks silence before Play and wrapping after Play. This confirms an active-loop state difference within B04. The new missing-track test passed with either deck missing. The available deck loaded at file start and stayed silent. All seven focused Xcode SwiftPM tests passed on the `a910af69` app source. The frozen benchmark still records the result from the original run. Physical acceptance stays deferred.

The replay outputs, host test log and input digests are in `TestBuilds/r994-session-recall.FDnduR/`. [Host recall tests](../../Replica/Tests/TDJInterfaceTests/InstantTrackLoadTests.swift)

### R994 First Play after session recall

The archived controller now runs from clip load return to snapshot application, then supplies its restored deck state to the original Play scheduler and mixer. The fixture supplies the resolved media and a parked beat just before Loop Out. All 48 restores retained the saved bounds and parked beat. They cleared the active loop and its indicator, and applied Sync, Key Lock and Flux for the selected deck. The three `contplay` values gave the same first-Play result. [Session and Play replay](../../tools/fidelity/arm_session_play.py)

At 44.1 kHz and unity rate, both callback sizes stayed silent before Play. All 96 ordinary starts scheduled source frame 66,107 and played past Loop Out at 66,150. In the 96 controls with the active-loop flag set, the same first Play installed bounds 44,100 to 66,150 and wrapped once. The tested settings cover both deck slots, both Sync, Key Lock and Flux settings, and 64- and 128-frame callbacks.

On GenErik source `26aebee8`, all five focused recall tests passed, including both missing-deck cases. The streamed session still wraps at the saved Loop Out after first Play. B04 has a confirmed difference at the first wrap. The original media loader's initial position, persisted session files and A10X acceptance remain open. The frozen score stays tied to its earlier run. [Host recall tests](../../Replica/Tests/TDJInterfaceTests/InstantTrackLoadTests.swift)

The supplied ARMv7 slice matched byte for byte. The previous 96 snapshot and 72 clip results reproduced byte for byte. The current replay outputs, host log and input hashes are in `TestBuilds/r994-session-after-load/`.

### R994 Parked position through the session media loader

The TDJ1 1.6.8.67 replay passes each decoded session request into the original media loader. Across 12 fresh loads, the deck constructor set the parked beat and time to zero. The loader returned with both fields still at zero. Across 24 same-track reloads, it reused the existing deck and kept both parked fields exactly. The replay checks both deck slots and three saved `mixerpos` values. [Media loader replay](../../tools/fidelity/arm_session_media_loader.py)

The fixture supplies the media voice at file attachment, an offset 120 BPM grid and one prepared cue. The original cue routine installs the cue without moving the parked marker. A separate run of the original snapshot application takes the measured marker for each case and keeps it. The original file decoder, any later position change when audio becomes ready and scene relaunch from a saved file remain open. The zero result applies to the parked fields at loader return.

GenErik still restores the saved fractional frame for a matching track on a fresh session launch. All five focused host tests passed on `6dd084ed`. The B04 comparison still requires the later media-ready path and physical acceptance. Logs and source hashes are in `TestBuilds/r994-session-load-position/`. [Host recall tests](../../Replica/Tests/TDJInterfaceTests/InstantTrackLoadTests.swift)

### R994 First Play after media attachment

The TDJ1 replay uses the positions measured at the original session loader's return. It then runs the original pending position conversion, Play scheduler and mixer. The fixture supplies a decoded voice and prepared PCM. Both deck slots, three `mixerpos` values and both Sync and Key Lock settings give the same result for each grid origin.

All 48 fresh loads kept their parked source time at zero. The Play scheduler selected source frame 0 with a zero grid origin and frame 5 with the first beat 31.25 ms into the file. Each launch produced PCM with the saved loop off. All 48 reused deck controls kept their existing parked state and started more than 44,000 frames into the file. [Media-ready replay](../../tools/fidelity/arm_session_media_ready.py)

GenErik build 363 source restored deck A at exactly 44,075.25 in both resident and streamed cases. Deck B also recovered its exact saved frame. The stopped decks stayed silent, and the unsynced first Play on A started at the saved frame and went past Loop Out. Legacy state and both missing-track cases passed. The launch position differs under B04. R579 still requires the saved frame. The original iOS file decoder and physical relaunch still need device acceptance. The five Mac cases, reference outputs and reviewed score are in `TestBuilds/r994-session-media-ready/`. [Host recall tests](../../Replica/Tests/TDJInterfaceTests/InstantTrackLoadTests.swift)

### R994 Session save and recall

The TDJ1 1.6.8.67 save routine at `0x44370` collects the live deck and clip state. It passes that state to the `session.xml` writer at `0x2185e0`. The replay supplies the local media and runtime services and records the attributes at the XML output boundary. [Session writer replay](../../tools/fidelity/arm_session_writer.py)

All 64 two-deck saves reached the writer. Every snapshot stored the loop bounds and wrote `looping=0`, including all 64 deck snapshots with a live loop armed. The writer retained Sync, Key Lock, Flux and both full 64-bit clip IDs. It stored the clip's `contplay` value. Changing each deck's parked marker and voice position produced the same saved attributes. The writer emitted no playhead or `mixerpos` field in these cases.

The launch decoder applied 64 distinct deck records. It retained the loop bounds and left the loop inactive. With the fresh loader's zero marker supplied at attachment, the decoder kept that marker. The 96 snapshot, 72 clip, 36 loader and 192 first-Play results reproduced byte for byte. This replay captures XML fields and uses a supplied media loader result. A full launch with the original file decoder and a physical iPad remain open.

GenErik's R579 request explicitly restores the last deck positions and active loops. The GenErik app and test sources match the revision used for the preceding five host recall tests. B04 is a confirmed difference. Release acceptance requires a decision on the R579 behaviour. Evidence and input hashes are in `TestBuilds/r994-session-writer/`. [R579 build record](../testing/builds/284.json)

## Signed build baseline

The build 311 audit confirmed 14 of 87 checks across 15 categories. It recorded 47 partial checks, five differences and 21 open comparisons. Build 312 is the latest signed archive. It uses the recovered SuperSlicer Pitch rates and keeps one pending audio read per fixed-rate gesture. The focused host run covered that change. The install attempt could not reach the A10X iPad. Build 301 has the last recorded successful installation and launch. [Build 311 audit](fidelity-audit-r632.md) · [Build 312 receipt](../testing/builds/312.json) · [Build 301 receipt](../testing/builds/301.json)

## Offline fidelity follow-up

### Two-deck iPad and original Z1 priorities

1. Check audio continuity and timing first. Start with a cold load on the inactive deck while its peer plays. Compare the peer's PCM and source position with a no-load control. Capture source requests, load acknowledgement and callback cost. Then cover cold transport reads, Sync, queued Play and Stop, loop edges, Key Lock transitions and recording under load. Treat Z1 output loss or headphone cue leakage as audio defects in this group.
2. Check touch and display behaviour next. Trace waveform and overview gestures, cues, loops, overlapping contacts, cancelling a gesture and loading. Compare contact ownership and the display state before and after the audio engine accepts the command.
3. Check the original Kontrol Z1 controls and routing. Cover master and headphones, Cue Mix, EQ, filter, channel faders and crossfader. Combine quick moves with simultaneous screen input and check interruption recovery.

R858 covers the load guard. R937 verified the active deck's rendered audio during a cold peer load and measured the load stages on the Mac. Decoder setup took longer than the source preparation or renderer acceptance. R867–R871 cover mixer gain, output buses, recording and headphone cue in separate fixtures. The original Z1 workflow needs the input and route changes combined with those audio checks. Use the same source and clock in both engines when the archive permits it. Record any archive boundary or deliberate product choice with the case it affects.

### Saved-loop Flux lift during silent file pre-roll

R856 compares lift after a file-start preview renders a callback but before it produces audio. TDJ1 reports a source position during the silent segment. GenErik now uses that report for the release and stream preparation. If the outgoing voice's first readable segment overlaps its retirement, it leaves that segment silent. A replacement that starts before the file advances its signed cursor and fades in from the first readable segment.

All 540 paired cases with a playable TDJ1 destination matched its source request, deadline and first audible sample. The baseline matched 52 source requests and 280 onsets. The replay covers half-beat and one-beat loops, four speeds, Sync and Key Lock off and on, and 64-, 96- and 128-frame callbacks at 44.1 kHz.

In the other 396 cases TDJ1 requested a position before the file. GenErik keeps its playable Loop In fallback and matches the deadline. Resident and prepared streamed GenErik output matched, and the peer stayed sample-exact in all 936 cases.

All 37 focused Mac tests passed, including the silent report and release with Key Lock off and on. The 48 prior-report, 171 cache timing and 192 file-start regressions kept their matches. The iOS ARM64 syntax check passed with the existing recorder warning. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r856/`. Paired A10X playback and touch verification remain open. [Silent lift replay](../../tools/fidelity/compare_saved_loop_silent_flux.py).

### Unsynced saved-loop Flux lift before the first callback

R855 plays and stops the same deck, then presses a saved-loop pad, Play and Flux lift before the preview renders. TDJ1 projects the previous stopped playback report to the release deadline. GenErik now retains that report for the loaded track and shares the projected destination with stream preparation.

The 48 paired cases cover four speeds, both Key Lock settings, two loop lengths and 64-, 96- and 128-frame callbacks. All 48 matched the TDJ1 source request and deadline. The baseline always selected Loop In and missed all 48 source requests. The resident and prepared streamed renders agreed, and the peer stayed sample-exact.

The playable fallback remains for missing reports and destinations outside the file. Both Key Lock settings passed the past-end fallback check. Synced playback keeps its existing fallback. The archived synced cases with no fresh report could request frames before the start of the track.

All 36 focused Mac tests passed. The new file-backed test verifies the projected source and the prepared audio with Key Lock off and on. The 171 cache and 192 file-start regressions reproduced R854. The iOS ARM64 syntax check retained the existing recorder warning. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r855/`. Physical input timing and paired A10X checks remain open. [Early lift replay](../../tools/fidelity/compare_saved_loop_early_flux.py).

### Key Lock level during a saved-loop Flux fade

R854 tests two ways to recover level when the old and new Key Lock voices have different phase. GenErik uses a shared stereo gain based on the difference between the two signals. Aligned samples keep the linear fade. The gain stays at or below the equal-power value, and added gain stops at full scale. This applies when the full outgoing Key Lock tail is ready.

Across the 48 paired lifts on music, the median dip in the third 64-frame slice fell from 3.95 to 1.54 dB. TDJ1 measured 0.03 dB in that slice. The mean absolute level error across the four slices fell from 3.31 to 2.72 dB. Fixed equal-power gain measured 2.92 dB in the same comparison.

The 48-case headroom sweep includes two source offsets per excerpt. The final candidate kept the baseline count of 41 samples above full scale and the same maximum amplitude. Fixed equal-power gain produced 118 above-full-scale samples. The largest sample-to-sample step in the paired music handoffs rose from 0.260 to 0.367 of full scale. Listening is still open for these transients and for the remaining differences in the stretch output.

All 48 paired lifts matched the TDJ1 source request and deadline again. All 35 focused Mac tests, the 171 cache timing cases and the 192 file-start cases passed. The 128-frame varispeed seam replay was byte-exact with R852. The gain check covers aligned and opposing channels, fade endpoints and full scale. The iOS ARM64 syntax check retained the existing recorder warning. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r854/final/`. A10X listening and callback headroom remain open.

### Stereo music through a saved-loop Flux handoff

R853 plays the “...In The End” and “I Like It” excerpts from R837 through the original stretch cache and deck mixer. GenErik uses the same 44.1 kHz, signed 16-bit stereo input in the production transport. The replay covers 0.8×, 1.25× and 1.5×, Sync off and on, and 64- and 128-frame callbacks. Each lift has a Flux-off control at the same output frames.

All 48 Flux lifts matched the original source request and deadline. The 48 controls kept their loop. GenErik's resident and prepared streamed PCM matched sample for sample. The peer deck kept an exact cue signal. Neither engine produced a silent frame in the measured windows.

The level during the handoff differs. In the third 64-frame slice of the fade, GenErik's median level was 3.95 dB below its held-loop control. The TDJ1 median was 0.03 dB below its control. The short windows also show stereo and level differences before lift. The largest settled side-to-mid difference after a Flux lift was 3.40 dB. This establishes a difference in the stereo output in addition to the matching transport timing.

R853 adds the paired replay and leaves the app's mixer and stretch engine as they were. The 171 tagged cache cases and earlier audition and timing fixtures reproduced byte for byte. The measurement uses prepared, local audio. Listening acceptance and callback headroom on the A10X remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r853/`. [Stereo music replay](../../tools/fidelity/compare_saved_loop_stereo.py).

### Varispeed loop wrap during a Flux handoff

R852 traces the outgoing voice as it crosses Loop Out during the fade. TDJ1 advances its source cursor in 19-bit fixed-point steps. At 0.8×, the difference accumulated over a loop and changed the interpolation across Loop Out. A shorter callback also exposed a beatgrid rounding change that moved one unsynced return by five source frames.

GenErik uses the fixed-point step for the prepared varispeed loop and keeps that step in the outgoing fade. The Flux report now reads the same playback cursor. A promoted Flux release rounds fractional output deadlines down, as the archived renderer does.

The 180 paired cases cover half-beat and one-beat loops, three rates and 64-, 96- and 128-frame callbacks. All source requests and deadlines matched, with continuous audio in the constant-signal replays. The largest overlap difference fell from 359.8 to 0.574 blended source-frame equivalents in the 128-frame replay. All three callback sizes stayed below one frame-equivalent, and the largest settled difference was 0.061 source frame.

All 35 focused Mac tests passed. The first varispeed test expected the nominal 0.8× increment. Its fixture now uses the measured fixed-point step. All 171 Key Lock and 192 file-start regression cases kept their timing matches. The iOS ARM64 syntax check passed with the existing loop recorder warning.

Stereo music comparisons and paired A10X acceptance remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r852/whole-voice/`. [Paired seam replay](../../tools/fidelity/compare_saved_loop_release.py).

### R994 Varispeed report at Loop Out

At 0.5× with Sync on, TDJ1 reported source frame 44,101 as the final interpolation tap crossed Loop Out. GenErik still reported the end of the loop. The prepared Flux release landed one beat late in the source, at frame 66,150 instead of 44,100. Both engines used the same output deadline.

The renderer and stream planner now wrap the varispeed read report before they select the destination. All nine checks around the exact Loop Out boundary matched the TDJ1 destination and deadline. They include cases where the raw read report reaches Loop Out exactly. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Stream planner](../../Replica/Sources/TDJCore/SourceControlPlanning.swift)

All 240 additional seam cases matched their destination and deadline at 0.5×, 0.625×, 1.125× and 1.375×. The largest settled difference was 0.062 source frame. The largest overlap difference was 0.332 blended source-frame equivalents. Resident and streamed PCM matched with no silent frames in the measured handoffs. The 180 earlier seam reports reproduced byte for byte. [Paired replay](../../tools/fidelity/compare_saved_loop_release.py)

The Swift regression failed before the fix in both stream planning and the renderer. All five focused Swift tests and the iOS ARM64 syntax check then passed. Logs and source hashes are in `TestBuilds/r994-varispeed-seam-rates/`. The replay uses PCM tags at 44.1 kHz. See the [stereo follow-up](#r994-stereo-music-at-varispeed-loop-out) for the music comparison.

### R994 Stereo music at varispeed Loop Out

The replay used app source `1148f8bd` and the original TDJ1 ARMv7 renderer. It compared 504 lifts around Loop Out on two 44.1 kHz stereo excerpts. It covered seven speeds from 0.5× to 1.5×, half-beat and one-beat loops, both Sync settings and three callback sizes.

All 504 lifts matched the destination and deadline. Resident and streamed PCM matched with zero missing output frames. There were no silent stereo frames in the measured windows. The largest relative stereo RMS difference was 0.00824% during the handoff fade and 0.0350% after it.

At the first loop wrap, the largest difference was 93.08% in a 256-frame window. A diagnostic repeat of 168 cases bypassed GenErik's seam smoothing. The largest wrap difference fell to 6.62%. The largest increase in a sample jump was from 3.84% to 36.63% of full scale. In 56 cases the jump rose by more than one percentage point of full scale.

At the synced half-speed wrap with 64-frame callbacks, TDJ1 interpolated between the sample before Loop In and the sample at Loop In. GenErik used the last sample inside the loop and the sample at Loop In. This affected one output frame. With smoothing bypassed, the difference reached 7.42% of full scale on one excerpt. GenErik uses seam smoothing to limit sample jumps. Physical acceptance still needs a listening check for the wrap.

The same comparison command accepts `--varispeed-seams --callback 64`, `96` or `128`. The existing Key Lock stereo results and the selected tagged timing results reproduced byte for byte. The audio and timing measurements, source hashes and diagnostic are in `TestBuilds/r994-varispeed-seam-music/`. Cold Key Lock and A10X acceptance remain open. [Stereo replay](../../tools/fidelity/compare_saved_loop_stereo.py)

### Saved-loop audition at the file start

R851 compares prepared saved-loop auditions with Loop In between frame zero and frame 517. The archive advances a signed cursor while the current mixer segment starts before the file. The next segment with a valid read starts the fade. GenErik now keeps that signed cursor for the fixed-grid preview. The display shows Loop In, and the stream planner requests only playable frames.

The baseline started up to 512 output frames early and chose 26 different Flux source frames. The 192 paired renders matched the first audible frame. All 96 Flux lifts after the preview became audible matched the source request and deadline. The cases cover Sync and Key Lock on and off, 0.8× and 1.25×, and 64- and 128-frame callbacks at 44.1 kHz. Resident and streamed GenErik PCM matched, and the peer stayed sample-exact.

All 35 focused Mac tests passed, including pad lift and Stop before the first read. All 171 Key Lock regression pairs reproduced R850. The iOS ARM64 syntax check passed with the existing loop recorder warning.

The original's full mixer and stretch output on music still need paired checks. The lift from a preview with no playable read keeps GenErik's playable-position fallback. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r851/`. [Paired file-start replay](../../tools/fidelity/compare_saved_loop_file_start.py).

### Saved-loop Flux handoff with Key Lock

R850 runs the archived prepared-loop preview and the promoted pad lift through the native cache router and mixer. At 0.8×, 1.25× and 1.5×, TDJ1 reads the stretched cache for both voices when Key Lock is on. With Key Lock off, it reads the unity cache. Distinct PCM tags confirm each route. With Flux off, lift keeps the preview voice.

The archived voice converts the stretched cursor to a track frame and adds any pre-roll frames still to play. GenErik now uses that report when Flux schedules a return, including while the preview is audible before the queued beat. Stream preparation and playback use the same source entry and report.

The 171 paired cases include Sync on and off and 64-, 96- and 128-frame callbacks. All 99 Flux lifts matched the source frame and output deadline. The baseline had 22 source differences with Key Lock on, up to one beat during pre-roll. GenErik's resident and streamed PCM matched each other. The constant signal stayed audible through the captures, and the peer matched its control sample for sample on the cue bus in the Key Lock cases.

All 34 focused Mac tests passed. The file-backed tests cover audition, parking and Flux lift with Key Lock at 0.8×, 1× and 1.5×. The audition, timing and varispeed loop-seam regressions reproduced R849 byte for byte. The iOS ARM64 syntax check passed with the existing loop recorder warning.

Tagged PCM verifies cache selection and timing. Music and stereo stretch comparisons, file-start behaviour, the slow varispeed loop seam and paired A10X checks remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r850/`. [Archive cache replay](../../tools/fidelity/arm_saved_loop_keylock.py).

### Saved-loop Flux handoff at unequal playback rates

R849 measures prepared-loop audition and promoted Flux lift at 0.8×, 1.25× and 1.5× with Key Lock off. The archived renderer divides the 255-frame pre-roll by the registered speed and truncates the result for its source read. The output fade retains its reference duration. GenErik uses the same source lead and prepares that range before playback.

The released source follows the renderer report, which can reach past Loop In while the deck still shows Queued. Stream preparation receives the audio cursor in the snapshot. The report starts at a rate-dependent floor during pre-roll and then follows the last interpolation read. The queued beat still governs the transport state.

The 108 paired cases cover 64-, 96- and 128-frame callbacks with Sync on and off. All 54 Flux requests matched the archived source frame and output deadline exactly. The largest settled source-tag difference was 0.776 frame. Resident and streamed GenErik PCM agreed, and the peer deck stayed sample-exact.

The 60 extra releases around half-beat and one-beat seams kept the same request agreement. Some slow seams still differ during the overlap. The largest difference occurs where the outgoing voice wraps. This is a difference between blended source tags. The replacement settled within one frame.

All 34 focused Mac tests and the unity-rate audition, timing and seam regressions passed. The first Mac fixture kept its default Key Lock setting. It now explicitly selects varispeed, and the unity-rate queued test checks the existing cue fallback. The iOS ARM64 syntax check retained the existing recorder warning.

Non-unity Key Lock, the remaining overlap shape, file-start cases and paired A10X checks stay open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r849/`. [Varispeed release replay](../../tools/fidelity/compare_saved_loop_release.py)

### Promoted Flux release across Loop Out

R848 compares promoted Flux lift around Loop Out in half-beat and one-beat loops at 44.1 kHz. The 60 paired cases use 64-, 96- and 128-frame callbacks with Sync on and off. All release requests matched the archived output deadline and replacement source frame. Resident and streamed GenErik audio agreed, and the peer deck stayed sample-exact.

The earlier build kept the correct request when the outgoing loop wrapped before the handoff. The seam smoother cleared the pending pre-roll, so the renderer executed an ordinary jump. The smoother now preserves the pending replacement through Loop Out. The transition still starts from the prepared source range and clears the loop at the deadline. GenErik keeps its existing loop-seam smoothing.

The largest source-tag difference was 0.151 frame during the overlap and 0.062 frame after it. All 33 focused Mac tests and the paired audition, timing and ordinary release regressions passed. The first host test used fixed amplitude thresholds. The final test compares the overlap with the measured level before lift. The iOS ARM64 syntax check retained the existing recorder warning.

The paired evidence and baseline replay are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r848/`. Other playback rates and paired A10X checks remain open. [Loop seam replay](../../tools/fidelity/compare_saved_loop_release.py)

### Unsynced clock for a promoted Flux lift

R847 recovered the clock conversion in the original ordinary loop release. TDJ1 adds 512 frames on its 44.1 kHz clock, converts the result to whole ticks, and converts the tick back to an output frame. The replacement source projects the last renderer report to that deadline and rounds it on the source grid. GenErik applies the same conversion and shares the clock anchor with stream preparation.

All 1,296 scalar deadline comparisons matched across 18 tempos, four clock origins and 18 release offsets. The 56-case audio replay covers 64-, 96- and 128-frame callbacks. All 12 unsynced Flux cases matched the registered deadline and source frame exactly. After the fade, the largest paired source error was 0.045 frame. The synced results stayed within 0.012 frame. Resident and streamed GenErik PCM matched, and the peer deck stayed sample-exact.

The paired fixture aligns the reference clock phase at preview launch. All 32 focused Mac tests, 16 stopped audition pairs and 18 paired timing checks passed. The first archive regression run found that a release before the clock anchor can round later. The corrected check allows either direction and all archived Hotcue cases passed. The iOS ARM64 syntax check retained the existing recorder warning.

The benchmark keeps T05 open for other playback rates, loop seams and remaining recall paths. The scalar clock matrix and paired audio are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r847/`. [Archived clock probe](../../tools/fidelity/arm_promoted_flux_clock.py)

### Replacement pre-roll after a promoted Flux lift

R846 starts the replacement from 255 reference frames before its exit cue. The replacement starts before the deadline when enough time remains, or at lift when the pad stays down until the deadline. The outgoing loop keeps its source cursor through the overlap. The deck clears the loop at the scheduled beat. The stream planner covers both cursors before playback needs them.

The comparison covered 42 cases at 44.1 kHz with 64-, 96- and 128-frame callbacks. Thirty-eight had playable reference PCM. The 12 synced Flux cases with playable reference audio settled within 0.012 source frame of TDJ1. R845 measured a difference of up to 255 frames. The lowest signal across those cases stayed above 0.060 of full scale on a 0.125 constant source. Resident and streamed output agreed, and the peer deck stayed sample-exact.

All 32 focused Mac tests, 16 paired stopped auditions and 18 paired timing cases passed. The iOS ARM64 syntax check retained the existing recorder conversion warning. The largest settled unsynced difference was 2.971 frames. GenErik keeps its playable fallback when the archive's early-release request precedes the file. Other playback rates, lift near a loop seam, and paired A10X checks remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r846/`. [Paired release probe](../../tools/fidelity/compare_saved_loop_release.py)

### Flux lift during an audible queued preview

R845 compared 22 saved-loop lifts after Play took over the preview at 44.1 kHz. The fixture used 128-frame callbacks with both Flux settings. It lifted before the first report, during pre-roll, at the queued beat and after it. Resident and streamed GenErik output matched, and the peer deck stayed sample-exact. For Flux off, the archived voice kept the loop and the largest paired constant-signal difference was 0.000484 of full scale.

With Flux on, lifting 128 frames before the queued beat cut GenErik's audible preview to zero in both baseline cases. TDJ1 overlapped the preview with the replacement voice. GenErik now keeps the audible preview running through the scheduled handoff. The minimum signal in those paired brackets rose from zero to 0.062012 of full scale on a source with amplitude 0.125. TDJ1's minimum was 0.062010. The streaming plan covers the old preview range and the replacement destination.

TDJ1's replacement fade can begin before its registered deadline. When lift lands at the deadline, the replacement starts its pre-roll from the lift instead. GenErik's settled source position still differs by up to 255 frames in those cases. The unsynced release deadlines in this comparison differ by two to three frames. In two early lifts with no position report, TDJ1 requested a negative source frame. The fixture records the request and excludes those cases from the paired PCM result. GenErik keeps its playable Loop In fallback. The benchmark keeps promoted Flux lift under T05.

The first probe run exposed a Flux flag error in the native fixture. The corrected fixture verified both settings and reproduced all 16 stopped audition matches from R844. All 32 focused Mac tests, the archive Hotcue replay and the 18 paired timing cases passed. The iOS ARM64 syntax check retained the existing recorder conversion warning. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r845/`. [Paired release probe](../../tools/fidelity/compare_saved_loop_release.py)

### Prepared-loop preview pre-roll in GenErik

R844 starts the prepared-loop preview fade from 255 reference frames before Loop In. The source read begins early when time remains before the queued beat. For a short wait, it starts at the pad press and completes the pre-roll after the beat. Play takeover retains the selected beat and the same voice. Pad lift or a second Play during the queue parks the saved cue. The waveform shows Loop In while the audio is still before it.

All 16 paired cases matched the first audible output sample. The first audible source position was within 0.883 frame, and the largest settled difference was 0.021 frame. The resident and streamed outputs matched, and the peer deck stayed sample-exact. The paired timing regression also passed 18 Hotcue onsets and ten Stop cases. The playing Hotcue source tags still agree.

All 32 focused Mac tests passed. They cover early audio during a queued preview, subsequent Play cancellation, Flux release and streamed preparation with Loop In on a cache block boundary. The iOS ARM64 syntax check passed with the existing recorder conversion warning. The first host build encountered edits to its inputs. The final build and test logs are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r844/`.

The prepared-loop audition part of T05 now matches at unity rate in the paired fixture. T05 still needs promoted-release PCM, paired non-unity rates and file-edge cases. The full weighted benchmark and the A10X checks remain open for this source.

### Prepared saved-loop audition audio

R843 compared 16 stopped saved-loop auditions at 44.1 kHz with 128-frame callbacks. The reference cue came from the TDJ1 cue creation and restore handlers. The fixtures cover a cue inside and outside the prepared loop, both Flux settings, and Sync waits of 64, 255 and 431 frames. The no-Sync cases start immediately. GenErik matched its resident and streamed PCM in every case. Both engines parked at the saved cue within one source frame and kept the same loop bounds after lift.

TDJ1 starts its 255-frame pre-roll as early as the pad press. With enough time before the queued beat, it reaches Loop In at that beat. When the wait is shorter, part of the pre-roll plays after the beat. GenErik waits for the queued beat, then fades in from Loop In. At the same audibility threshold, GenErik's first audible source frame was about 258 frames later in each case. For the 431-frame wait, TDJ1 became audible 252 output frames before the beat and GenErik became audible five frames after it.

The comparison changes T05 to a confirmed difference based on prepared-loop audition. The playing Hotcue result from R842 still matches. The frozen rubric now records **38.60 match points**, **14.20 difference points** and **47.20 unverified points**. R843 used the same application binary and Mac test results as R842. All ten archive probe groups completed, and the existing archive Hotcue and release replay passed.

The render work needs to account for the earlier voice without losing the selected beat, cue parking or a pending Play handoff. Promoted lift audio, other source rates and A10X behaviour still need paired checks. The score and per-case results are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r843/score/`. [Paired audition probe](../../tools/fidelity/compare_saved_loop_audition.py)

### Weighted benchmark after the Hotcue and scratch changes

R842 reran the frozen 40-case rubric on local `main` at `d23dc2532f3a0116f1d82010d2ca4409bbf9a4fb` against TDJ1 1.6.8.67. All nine archive probe groups completed. The saved collection matched the R783 input hash. The reader retained all 5,999 entries and matched all ten sampled metadata records.

The rubric confirms **38.60 match points**, **11.00 difference points** and **50.40 unverified points**. It records 16 matches, four differences and 20 open cases. The supported range is 38.60% to 89.00%. The four remaining scored differences are exact-frame Stop, band-shaped waveforms, direct A/B edge taps and the audible overlap rule. GenErik keeps those product choices.

Playing Hotcue recall (T05) is the only case that changed status. At output frame 384, both voices read source frame 55,255 in the unity-rate probe. R783 measured a 254-frame difference. T05 moves from different to unverified, since the rubric also requires paired stored-loop recall and release. Paired PCM at other rates remains open. The largest error across 18 Hotcue onsets stayed at 5.828 ms after subtracting the scheduled wait.

The 30-test Mac run passed 29 tests. Both variants of the streamed loop exit test exceeded the time limit in the concurrent run and passed in the isolated retry on the same executable. The score and raw evidence, including the initial timeout, are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r842/`. The score with the saved collection is in `with-collection/result.json`. Paired physical touch, audio output and A10X frame pacing remain open.

### Weighted benchmark after Beat Fix

R783 compared local main at `33b1bb108cef52236b722d0e03a90ea32eee936a` with the archived TDJ1 1.6.8.67 executable. All 30 selected Mac tests passed, and all nine archive probe groups completed. The saved collection matched the input hash from the earlier run. The import retained all 5,999 entries and matched all ten sampled metadata records.

The frozen 40-case rubric confirms **38.60 match points**, **14.20 difference points** and **47.20 unverified points**. It found 16 matches and five differences. Nineteen cases remain open. All case classifications agree with R742, and the supported range remains 38.60% to 85.80%. The recent Beat Fix gesture replays provide additional evidence outside this rubric. [Rubric and previous results](fidelity-benchmark-r742.md)

Eighteen paired Hotcue onsets stayed within 5.828 ms after subtracting the scheduled wait. The settled unity-rate playing Hotcue remained 254 source frames ahead of the archived voice, about 5.76 ms at 44.1 kHz. The original renderer uses pre-roll. The playing Hotcue transition remains an open implementation comparison, including loop edges and non-unity rates. Exact-frame Stop, band-shaped waveforms, direct A/B edge taps and overlap measured from audible playback remain project choices.

The score, input hashes, test log and paired measurements are in the `current-main` directory under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r783/`. Paired physical touch, output latency and sustained A10X load remain open.

### Earlier benchmark

R656 reran the frozen R645 benchmark on app source `d355cde07`. It confirmed **34.60 match points**, **6.40 difference points** and **59.00 unverified points**. Fidelity under this rubric is between 34.60% and 93.60%. The original 72.95% estimate remains inside that interval. The new WAV companion moves 1.40 points from difference to match. The rubric scores waveform shaping and the instant A/B edge taps as differences. The project retains both behaviours. The host build and 29 benchmark tests passed. Local evidence is in `TestBuilds/r653/benchmark/`. [Frozen rubric and baseline](fidelity-benchmark-r645.md)

Eleven focused tests passed on `154a2693c`, which contains the same application source. They cover recommendation history and restart, the centre boundaries, the queued loader warning and related streamed audio controls. The first attempt identified a fixture that started playback before the crossfader finished its ramp. The corrected fixture verifies silence before assessing history. Both results are in `TestBuilds/r653/`. Human and device testing remain open.

## Consolidated implementation after build 312

R634–R643 are merged into local `main`. The implementation preceded testing. Focused host results appear below. These changes follow signed build 312 and await physical verification. The table follows the audit categories.

| Category | Source changes and open comparisons |
| --- | --- |
| Continuous audio | R634 keeps live controls eligible for retry when the command queue fills. R643 gives stream preparation the renderer's exact pending loop destination. Paired audio capture, sustained performance and route recovery remain open. |
| Physical touch and frame pacing | R634 releases held waveform actions when a surface cancels or the app goes inactive. Paired input latency, simultaneous contact and frame pacing remain open. |
| Workspace and waveform rendering | The existing three-layer workspace and stem-aware waveform shaping follow the product direction. Paired waveform readability remains open. |
| Transport, Sync and quantisation | R634 retries time-sensitive commands using the latest requested value. R640 uses the existing quantise boundary for a playing stored-loop recall. Paired Play, Stop and queue timing remain open. |
| Stripe and waveform navigation | R641 restores the original zoom when the app cancels the stripe pinch. R947 uses the lift path for UIKit cancellation of individual stripe contacts. Paired handoff, edge behaviour and follow timing remain open. |
| Beatgrid editing and synced propagation | Earlier source covers the recovered bar and loop-edge planners. The original magnetic fit and audible grid edit transitions remain open. |
| Hotcues and ordinary loops | R643 keeps preparation on the requested frame during concurrent controls. R670, R673 and R674 match ordinary Hotcue preview, seek and Play handoff. R676 matches the playable entry for an ordinary Hotcue during an active loop. R678 uses that entry for a saved-loop pad press during ordinary playback. R679 and R681 match ordinary stopped preview and lift with and without a prepared loop. R683 matches the rendered Flux lift after Play takeover and uses Loop In for a queued start before any new source report. Early renderer reports, slicing, paired audio and overlapping holds remain open. |
| Freeze, Flux and SuperSlicer | Build 312 carries the recovered Pitch constants. R634 covers interrupted waveform holds. Paired slice release, parent-loop return and audio with mixer contacts held remain open. |
| Mixer, filter, FX and Key Lock | R636 preserves effect and filter locks through cancellation. R712 and R713 match tested channel filter response and transitions. R715 preserves Delay repeats on lift. R717 matches the measured Dotted eighth response. R718 matches the Reverb and Iceverb release limits. R864 and R865 match the measured deck EQ response and transitions. R866 and R867 match the channel volume curve and the manual master fader transitions. Paired audio, tempo-change transitions, reverb sound and non-unity Key Lock sound remain open. |
| Browser, loading and startup | R635 applies the archived iPad loader contact gate and release threshold. The app also supports direct A/B edge taps. Paired startup and loader operation remain open. |
| Automatic music analysis | R637 requires phase evidence before the first pass adopts a tempo octave correction. It then estimates the bar origin on that grid. The labelled reference corpus for tempo, key, downbeat and energy remains open. |
| Next-track suggestions | R638 applies the performer order and tracks audible overlap. The original candidate order, indicators, history and timbre remain open. |
| Monitoring, routes and controllers | R636 adds S4 Mk2 MODE recall and Shift+MODE save for one FX group. Paired master and cue routing, controller feedback and reconnect behaviour remain open. |
| Recording, tracklists and export | R639 adds 44.1 kHz, 16-bit stereo WAV export. R650 adds the original XML companion for new recordings. Live capture uses the requested AIFF master. Paired track eligibility and long-run recovery remain open. |
| Preparation, settings, help and lifecycle | R642 makes automatic collection refresh yield to protected playback and resume after it. Original backup conflict rules and the paired lifecycle workflow remain open. |

The 14 of 87 figure describes build 311. R645 measured newer source with a separate 40-case rubric. It confirmed 33.20 weighted points and left 59.00 open. [Offline benchmark](fidelity-benchmark-r645.md) · [Paired capture sequence](fidelity-capture-r630.md)

## Same-track grid edits

R629 covers explicit fixed-grid phase, downbeat and tempo edits. The render command validates every matching load before it applies the edit. It keeps a stopped copy at its exact cue. The next synced Play reads the edited grid. The different-track R626 and R627 cases remain regression checks. [Archive and app behaviour](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#the-same-track-on-both-decks--7-december-2026).

The archived replay checked six matching-ID cases and six different-ID controls. The focused Mac run passed 17 transport cases and 10 interface cases. The native probe passed 12 cases across both edit directions. A streamed fixture exercised cold-source preparation. Local evidence is in `TestBuilds/r629/`. Signed iPad build 311 comes from `7c9c26fa3`. Its log retains two compiler diagnostics. Runtime framework and signing checks passed. No installation or launch ran. Physical timing and sound remain open. [Build record](../testing/builds/311.json).

## Magnetic beatgrid fit

R756 runs the original guide BPM calculation at `0x340BFC`. It enters the fit at `0x5AC28` with supplied event times and captures the arguments to the grid writer. Both pinch release and large phase drags reach this fit.

With at least three events, TDJ1 searches 501 tempos within 25 BPM of the guide. It searches 101 tempos in each of two smaller passes around the preceding winner. Their radii are 1.25 BPM and 0.05 BPM. The score is the sample variance of the differences between sorted event phases and evenly spaced ranks. An independent calculation matched all three passes on 57 scored fixtures.

The guide-to-fit BPM ratio must be strictly between 0.9 and 1.1 to use the scored tempo. With a 120 BPM guide, the archive accepted 109.25 and 133.10 BPM. It chose the guide tempo when the candidates were 108.75 and 133.60 BPM. In those two cases, it used the first guide mark's phase within the beat.

The uneven-event fixture committed 122.449 BPM in TDJ1. GenErik's fitter kept 120 BPM when it received the same events in 44-frame waveform bins. With an empty event list and a guide shifted by 40 ms, TDJ1 wrote anchor zero in the supplied saved-grid state. GenErik kept the guide's 40 ms shift. The archive replay verified 11 commit cases. Two full runs produced identical output.

GenErik source `51c5bdfa5` supplies the comparison fitter. The off-device probe exercises the fitter with synthetic bins. The archive replay supplies events after detection. Original event extraction, independent phase calculation, live edit behaviour and physical touch and sound remain open. Logs and hashes are under `fidelity-reruns/2026-12-08-r756` on the iTunes evidence volume. [ARM replay](../../tools/fidelity/arm_magnetic_grid_fit.py)

### Magnetic phase and bar alignment

R757 independently reproduces the phase calculation at `0x33D06C` and the writer arguments at `0x5BE8C`. The archive folds event times into 128 phase bins. Each event supplies a weight. The event spreads its contribution across neighbouring bins with a triangular window. The guide reduces a bin's score by a squared weight that reaches zero one quarter beat away. The first positive maximum wins. When no bin qualifies, the fit uses a seed from the sorted event phases.

The archive refines the selected phase with event times within one sixty-fourth of a beat. The writer can adjust the resulting anchor by whole beats until its bar phase is within half a beat of the first guide mark. It uses the fitted beat length for this adjustment.

The weighted offbeat fixture uses the same events and the same 120 BPM tempo for both guide positions. The stronger offbeats peak at bin 74. With the first guide near the beat, bin 10 wins and the writer receives 1,763 ticks at 44.1 kHz. Move the guide toward the offbeat and bin 74 wins. The writer then receives 12,788 ticks. A guide that crosses the bar edge moves the fitted anchor forward one beat at commit. The half-beat boundary fixture keeps an anchor exactly half a beat from the guide.

The independent calculation matched the original bins, winning bin, phase result and grid writer arguments across 88 scored cases. Two sparse cases also matched the original writer. Original event extraction and the live GenErik fit remain open. Paired touch and audio checks remain open. Logs and hashes are under `fidelity-reruns/2026-12-08-r757` on the iTunes evidence volume. [ARM replay](../../tools/fidelity/arm_magnetic_grid_fit.py)

### Prepared transient cache

R758 traces the magnetic fit to a per-track `tnst` file. The handler formats the track identifier at `0x5AB6A`, adds the extension through `0x216F9C` and opens the file for the Boost text reader at `0x26F90`. The background analysis path finalises events through `0x35F6F0` and saves the vector through `0x344644`. The grid edit reads that prepared vector.

The archive loader at `0x6B380` reaches the vector reader at `0x2840E` and the event reader at `0x286C8`. Each 16-byte event contains a double-precision time in seconds, a single-precision weight and a second single-precision value. The magnetic fit uses the time and weight. The replay supplies typed input values and the Boost object registry. The archived code controls vector sizing, field reads, saved-version routing and the fit.

Three populated cases reproduced every event field byte for byte and returned 120 BPM with an anchor of 1,763 ticks. They cover the legacy vector with two Boost library versions and the wrapped vector with a separate payload. Two empty cases returned zero events. Changing the auxiliary values preserved the fit for this fixture. The audio-to-event calculation, real cache files and live GenErik integration remain open. Evidence is under `fidelity-reruns/2026-12-08-r758` on the iTunes evidence volume. [Cache replay](../../tools/fidelity/arm_magnetic_grid_cache.py)

### PCM transient detection

R759 starts with decoded PCM. The archive averages each 44.1 kHz stereo pair at `0x3443CE` and filters it to 22.05 kHz through `0x347FD6`. The detector at `0x35F424` advances a 512-sample window by 64 samples. It calculates spectral features through `0x360A6A` and `0x360B18`. The finaliser returns the records that the cache writer saves. The replay runs the archived detector with macOS Accelerate for imported vector and FFT operations.

The synthetic kick train produced seven events with weights above 0.01 and one weaker event. The maximum onset error was 10.82 ms. The strongest event had weight 1. Every event in this fixture fell on a 128-sample boundary at 22.05 kHz. A single-sample impulse train at the same times produced zero events. Equal and opposite stereo channels also produced zero events. The left-only input matched a half-amplitude signal on both channels byte for byte.

The mono detector returned identical records with input blocks of 997 and 4,096 frames. With identical stereo PCM and block sizes from 998 to 8,192 frames, the preprocessed samples and some event weights differed. All five stereo cases returned the same event times. The mono case and all five stereo cases committed 120.465 BPM and an anchor of 33,072 ticks at 44.1 kHz. Two full runs returned identical results.

The replay starts after file decoding. A native detector comparison, real music and cache files, and integration with the live beatgrid editor remain open. Logs and hashes are under `fidelity-reruns/2026-12-08-r759` on the iTunes evidence volume. [PCM replay](../../tools/fidelity/arm_transient_detector.py)

### Transient spectral features

R760 computes the features independently from 22.05 kHz mono PCM. TDJ1 begins with 448 zero samples and appends 64 samples before each 512-point FFT. It uses a half-amplitude symmetric Hann window and doubled real FFT magnitudes. It keeps 256 bins from DC through bin 255. R761 verifies that the input path processes eight hops per complete 512-sample block. It discards an incomplete final input block.

The detector at `0x35F5A8` compresses each magnitude with a polynomial approximation of `log10(1 + magnitude)`. It sums positive changes over bins 0 through 79. At `0x360B18`, it measures the change from the preceding window and, every eighth window, from the preceding long-interval window. The previous spectra start at zero.

The independent FFT and feature calculation matched 432 windows across silence, tones and shaped noise. It covered the first archive feature-buffer flush. Maximum absolute errors were 0.00000763 in the FFT magnitudes, 0.00000213 after compression and 0.00000205 in the summed changes. Transient selection, timing and weighting after this stage still need an independent implementation. Logs and hashes are under `fidelity-reruns/2026-12-08-r760` on the iTunes evidence volume. [Spectral replay](../../tools/fidelity/arm_transient_spectrum.py)

### Transient event selection and weighting

R761 reproduces the event records from 22.05 kHz mono PCM. TDJ1 averages consecutive long-interval changes. For each block of 43 averaged values, it subtracts 1.25 times the block mean and clips the result at zero. At `0x361100`, a peak must exceed its three neighbours on each side. The archive moves the event back toward the steepest of the three rises leading into the peak. The adjusted peak supplies the weight.

For a full block, `0x361338` refines the time using the strongest short-interval change in the local window. It takes the first when two changes have the same strength. The final partial envelope block keeps its coarse event times. At `0x35F6F0`, the archive records the positive difference between low-frequency energy after and before the event. It divides all weights by their largest value before removing events with exactly equal timestamps.

From identical spectral signals, the independent calculation matched every event field in nine cases. From independently calculated spectra, it matched all 22 event times in four PCM cases. Maximum errors were 0.000000142 in normalised weights and 0.00000763 in the auxiliary field. All four cases produced the same grid writer arguments as the archive. A duplicate-time fixture kept the first candidate. A separate 42-record sort retained the later candidate, so equal-time ordering in larger vectors remains open.

The replay covers synthetic input. Independent stereo preparation, real music and cache files, and integration with the live editor remain open. Logs and hashes are under `fidelity-reruns/2026-12-08-r761` on the iTunes evidence volume. [Event replay](../../tools/fidelity/arm_transient_events.py)

### Stereo transient preparation and music excerpts

R762 compares the full detector path from decoded stereo PCM. At `0x173B2A`, TDJ1 converts signed 16-bit samples to float and averages the channels. The half-rate filter at `0x348080` combines eight delayed samples from one phase with 16 weighted contributions from the other. It retains those histories between blocks. It starts each call without the pending contribution from the preceding call. This explains the first-sample differences in R759.

The independent filter matched all 4,148 samples across 136 partition cases. It also matched all 705,489 mono samples passed to the detector in six stereo runs. The reader path at `0x22271C` uses 8,192-frame blocks before the final remainder. The 8,192-, 4,096- and 998-frame synthetic runs committed the same grid. Repeated 997-frame calls produced 111 fewer mono samples and changed the committed grid in both implementations.

The complete independent pipeline matched all 75 event times and all six grid commits. The cases include six-second house and funk excerpts with 47 events in total. Maximum absolute errors were 0.000000209 in normalised weights and 0.0000153 in the auxiliary field. The test uses the same decoded PCM in both implementations. The archive's file decoder, real cache files and live edit path remain open. Logs and hashes are under `fidelity-reruns/2026-12-08-r762` on the iTunes evidence volume. [Stereo replay](../../tools/fidelity/arm_transient_stereo.py)

### Native magnetic fit

R763 adds the Swift fitter to TDJCore. It accepts prepared events, guide marks and the saved grid. It reproduces TDJ1's three tempo searches, weighted phase selection and whole-beat anchor adjustment. Its result carries the anchor in 44.1 kHz ticks. It reuses one phase buffer and checks for cancellation during the search.

The compiled fitter matched all 131 archive results, including tempo limits, pickup marks, sparse events, the saved-grid fallback, weighted events and stereo analysis records. It handled tracks with up to 2,048 prepared events. The iOS ARM64 type check and the cancellation check passed. The benchmark measured medians of 1.98 ms, 10.96 ms and 55.82 ms for 128, 512 and 2,048 events on the Mac. A remainder shortcut increased the largest median to 57.90 ms, so the Swift fitter uses the standard remainder operation.

The current editor still uses the waveform-based fit. Connecting the prepared-event cache and applying the fitted grid without delaying audio or touch remain open. The Mac benchmark measures the standalone fit and gives no A10X timing. Logs are under `fidelity-reruns/2026-12-08-r763` on the iTunes evidence volume. [Native fitter](../../Replica/Sources/TDJCore/MagneticGridFit.swift) · [Archive comparison](../../tools/fidelity/compare_native_magnetic_grid.py)

### Native transient preparation

R764 adds a streaming Swift detector to TDJCore. It consumes signed 16-bit stereo PCM at 44.1 kHz, uses the original half-rate filter and runs the short and long spectral-change stages with Accelerate. It keeps the PCM and spectral buffers bounded. The result retains the event times and weights used by the magnetic fitter.

Eight cases matched the archived detector and grid writer. The four synthetic runs cover the standard reader block and three alternate block sizes. Two music selections ran as six-second and 24-second excerpts. All 279 event times and eight grid commits matched. The maximum absolute weight error was 0.000000417. The two 24-second excerpts each took 33–35 ms on the Mac in the final run. The iOS ARM64 type check passed. Host tests covered cancellation, malformed input, an incomplete tail and repeated finalisation.

The app still needs to connect the detector to background audio preparation, persist its events and use them in the live editor. Duplicate-time ordering with the archive's large-vector sort and A10X timing remain open. Logs and hashes are under `fidelity-reruns/2026-12-08-r764` on the iTunes evidence volume. [Native detector](../../Replica/Sources/TDJCore/MagneticTransientDetector.swift) · [Archive comparison](../../tools/fidelity/compare_native_transient_detector.py)

### Prepared magnetic grid cache

R765 schedules transient preparation once the deck reports audio ready. A cache hit loads just the event list. A cache miss verifies the audio's content hash and converts decoded audio to 44.1 kHz stereo PCM in 8,192-frame blocks. It writes the complete event list atomically to a versioned, local cache. Native Music loads wait for verified analysis before using their content hash.

Cold preparation yields while the performance gate or a deck touch protects playback. Replacing a deck cancels its outstanding request. The result must still belong to the same load and preparation request before the model retains it. R765 retained the waveform fit in the editor. [Cache](../../Replica/Sources/TDJCore/MagneticGridEventCache.swift) · [Deck preparation](../../Replica/Sources/TDJInterface/MagneticGridPreparation.swift)

The host build passed for TDJCore and TDJInterface. The 44.1 kHz stereo fixture matched all seven events from direct PCM analysis. Its cache worked with the source absent and rejected unverified Music identities. A separate 48 kHz mono check produced two events. In the offline load check, the deck reported Ready while the performance gate held cold work. The cache finished when the gate opened. The full package test build did not finish. Source hashes and logs are under `fidelity-reruns/2026-12-08-r765` on the iTunes evidence volume. Live editing and A10X timing remain open.

### Magnetic fit on grid release

R766 connects the prepared events to the fixed-grid editor. A pinch or a phase drag longer than 15% of a beat can start the fit on release. The waveform keeps the preview while the fit runs off the touch thread. The model accepts one result for the matching load and grid. A newer downbeat or reload cancels the pending result. A continuing drag can take over the preview and replace the pending request.

The guide uses a bar on the GenErik inspection grid. TDJ1's engine takes guide endpoints in 100 ns ticks and writes the final anchor in 44.1 kHz ticks. Pinch rounds the guide period to single precision before it builds the marks. Phase keeps double precision until it writes each mark. GenErik converts the result to source frames and keeps the existing bar numbering.

The Mac comparison matched 204 archived guide vectors at 44.1 and 48 kHz. The fitter regression matched all 131 archive cases. The release fixture gives both apps the same guide and four irregular events. TDJ1 commits 122.449028 BPM and an anchor of 5,292 ticks. GenErik's fallback before R766 kept the 120 BPM grid with the raw phase shift. The editor still uses the waveform fallback while prepared events are unavailable. Paired guide placement, audio timing, a rapid Play after release and A10X touch response remain open. Replay scripts and logs are under `fidelity-reruns/2026-12-08-r766` on the iTunes evidence volume. [Host release cases](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

All 29 focused host tests passed. They include the matching release fixture, both orders of surviving contact and fit completion, invalidation after an explicit edit, and the same-track reload. The transport checks cover Sync, loop edges, Flux and cancelled Play. [Host transport cases](../../Replica/Tests/TDJCoreTests/SyncRestorationTests.swift)

R936 passes the archived fitter's BPM and origin from `0x5AC28` to its grid writer at `0x5BE8C`. The replay checks a prepared fit, an empty event list and an anchor change at the same BPM. With one eligible synced deck, the writer scales the shared clock and keeps its phase within one grid tick. Playing source positions and loop edges stay within half a grid tick. A parked deck keeps its cue. With two synced decks playing, the writer keeps the shared BPM and uses the paired tempo path. All 72 writer cases passed.

The Mac baseline held the shared BPM at 128. All four playing release cases moved the source. In the prepared phase case the playhead moved from frame 12,251.13 to 40,230.11. GenErik now uses the Beat Fix tempo writer for completed magnetic fits from prepared events or the empty-event calculation. Short drags still use the direct phase path. [Writer replay](../../tools/fidelity/arm_magnetic_grid_writer.py)

All eight waveform cases passed after the change, including both gestures on parked and playing decks. The focused run covered 61 distinct Mac cases. Eleven streamed setup cases exhausted stream capacity under parallel testing. All 22 queued and immediate Play cases passed in a serial rerun. The iOS ARM64 Swift parse passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r936/`.

### Synced Play after magnetic grid release

R767 follows the fitted grid through the archive's voice grid update at `0x17E948`. The stopped deck rebases its musical position from the selected source timestamp at `0x17FE44`. Play then enters the scheduler at `0x181338` with the updated position. The replay supplies the clock and voice state. It checks the instruction path from grid installation through Play scheduling.

The archive ran eight cue and clock combinations on the original 120 BPM grid and the 122.449028 BPM fit. The fitted grid changed four immediate or queued decisions. At reference beat 1.375, the queued fixture starts from frame 48,509.98236 after fitting. The old grid starts it at frame 44,100. The R766 Mac test reproduced that old-grid start and a rejected fit.

GenErik accepts the Play request while the fit runs. If the start uses a grid that is changing, it waits until the renderer accepts that grid before it runs the existing scheduler. This applies to the stopped deck's own grid, both loaded copies of a track, and the playing deck that supplies Beat Lock's bar phase. Press Play again to cancel the request before or after the scheduler queues it. Stop on the playing deck can still take effect while the fit runs.

All 37 focused host tests passed. The new tests cover 24 resident and streamed cases, including both directions across the one-beat cutoff, a same-track reload and two Play presses on separate decks. With both decks waiting on one fit, the first press starts its deck first. The existing Sync, Flux, loop and cold-start regressions also passed.

The host fixture advances the reference in 500-frame blocks. The first streamed test used one oversized render call, which left the reference parked. The archived immediate start differs from the Mac by 0.00148 source frames, less than one archive clock tick. The queued launch occurs 15,000 output frames after the request in the 48 kHz fixture. The same-track reload regression now checks the gesture draft while the contact is down. Logs, source hashes and the archive replay are under `fidelity-reruns/2026-12-08-r767` on the iTunes evidence volume. Paired touch-to-audio latency and A10X timing remain open. [Host release and Play cases](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

### Magnetic grid release before the cache is ready

R768 traces a failed cache open to `0x2706A`. The caller's exception path at `0x5AF38` clears the event vector, seeds phase at zero and uses the guide tempo. It rejoins the normal grid writer at `0x5AC88`. A valid vector skips the transient search when it contains fewer than three events. The replay supplies the file stream state, the file open result and the C++ exception runtime.

All nine guides gave the same writer result with a missing file, an unreadable archive header, and zero, one or two events. The guides cover pinch, phase, the tempo limits and missing saved tempo. In the cold drag fixture, TDJ1 writes 120.000038 BPM and a bar-equivalent anchor of 88,199 ticks. The previous GenErik release kept the raw 100 ms shift for both missing and corrupt caches. The cold pinch fixture writes 160 BPM and a bar-equivalent anchor of 16,537 ticks.

GenErik now uses the empty-event calculation when prepared events are unavailable at release. It uses the same guide and source-frame conversion as a prepared fit. This path runs without a cache read or audio decode during the gesture. If the fit keeps the saved grid at a tempo limit, GenErik retains the exact saved anchor and downbeat. When background preparation finishes later, those events are available for the next edit. Archives, replay logs and host results are under `fidelity-reruns/2026-12-08-r768` on the iTunes evidence volume. [Cold release cases](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

The Mac comparison matched 18 archive decisions at 44.1 and 48 kHz. All 39 focused host tests passed. The new interface cases cover both release gestures with a missing or corrupt cache and verify that later preparation leaves the saved grid in place. The transport regressions cover queued Play, cancellation, Sync, loop edges and Flux. Paired guide placement and A10X response remain open.

### Four-beat guide coordinates and phase release

R769 runs the original guide coordinate map at `0xE50C8`. TDJ1 subtracts the waveform's display origin and pivot from each guide position. It truncates the resulting column index, then converts the column to a source timestamp. The replay supplies the layout and waveform state and checks 216 coordinates. The archive uses both guide endpoints for a pinch at `0xF59C4–0xF5A02`. For a phase release it takes the left guide and adds four beat periods at `0xF5A30–0xF5A66`.

The single-finger release path at `0xF5BA6` truncates the signed horizontal difference to whole points before it converts the shift to 100 ns ticks. The engine at `0x58174–0x581A4` uses the magnetic fit only above 15% of a beat. The archive replay checked 171 phase releases. On an 800-point surface with two seconds visible, a 30.9-point drag applies a 75 ms direct edit. A 31-point drag uses magnetic fitting. The previous GenErik release used magnetic fitting in both cases.

GenErik uses its captured touch width for the fixed-grid phase release. The preview follows the finger during the drag. On release the rounded distance controls both the saved phase and the magnetic cutoff. Logs and the archive replay are under `fidelity-reruns/2026-12-08-r769` on the iTunes evidence volume. Paired on-screen guide placement, pinch routing at the file edges and A10X response remain open. [Phase release tests](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

The Mac matched 114 settled-scale archive cases at 44.1 and 48 kHz. All 44 focused host tests passed. The new tests cover both drag directions, the cutoff, pane resize during contact and the surviving finger's captured width. The iOS ARM64 Swift parse passed.

The original tap path in four-beat guide mode accepts source positions from the first guide timestamp through the last, including both endpoints. It divides the full waveform into six equal sections and subtracts one from the section index. The archive replay covers 21 source gate cases and 45 coordinate conversions.

### Waveform tap and numbered downbeat commands

R770 traces the waveform release message `0x94` through the translator at `0x3324C` and through grid command `0x37` at `0x58044`. The translator forwards the signed beat interval and the deck ID. It drops the absolute touch timestamp. The engine skips a zero interval. For other intervals it adds the interval to the saved bar origin in the direct grid writer at `0x5B154–0x5B1AC`. The writer adds half a sample and truncates.

The 72 waveform cases cover negative one through positive four beats, three tempos and two sample rates. For a 120 BPM grid with a two-second origin at 44.1 kHz, negative one beat writes frame 66,150 and positive four beats writes frame 176,400. Two touch timestamps per interval give the same writer result. The replay supplies the saved grid lookup and stops at the origin write before playback updates.

The numbered control `0xA9` takes a separate route through `0x335B0` and `0x586FA`. It accepts four indices, skips index zero and dispatches indices one through three to `0x5B5F0`. Index four is out of range for this control. Both commands are gated when the deck's grid lock is set. The replay covers five numbered selections and two locked controls. [ARM replay](../../tools/fidelity/arm_grid_tap_write.py)

At R770, only GenErik's numbered beat buttons edited the downbeat. R772 adds the waveform tap path below. Archive traces and logs are under `fidelity-reruns/2026-12-08-r770` on the iTunes evidence volume.

### Four-beat guide when the editor opens

R771 replays the editor entry at `0xF1800` through the guide placement call at `0xF1AD4`. The archive selects the bar containing the current waveform position. The next bar starts at its first beat, including when the waveform position lands exactly on that beat. A guide endpoint can lie before the first audio frame. TDJ1 places the four beats across two thirds of the waveform, with room to see the adjoining beats. The replay passed 1,008 placements across three tempos, three waveform widths and four bar origins. It supplies the renderer's position and bounds and stops before drawing.

GenErik now fits the current fixed-grid bar when the editor opens. The editor has its own zoom and restores the performance zoom on close. The magnetic fit starts from the bar at the left guide position. Flex Grid retains its own inspection behavior. Physical iPad placement remains open. [Guide entry and zoom tests](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

The original GenErik host run failed the entry, file-edge and zoom checks. All 75 focused host tests passed serially on the final source, and the iOS ARM64 Swift parse passed. The parallel run exhausted playback memory in streamed fixtures. A separate baseline run reproduced an old test expectation that applied an A/B track edit to empty decks C and D. The corrected test checks both loaded and empty decks. Archive and host evidence is under `fidelity-reruns/2026-12-08-r771` on the iTunes evidence volume.

### Signed grid edit on waveform tap release

R772 connects the settled guide's coordinate map at `0xE50C8`, the single-contact release at `0xF5A30–0xF5B68`, and the signed origin writer. The replay supplies the layout and the contact source timestamp from the archived coordinate map. It checks the emitted message before the existing grid translator processes it. At 936 points wide, x = 780 falls outside the source-time gate. At 624 points wide, x = 520 passes the gate and sends four beats. The archive suppresses the tap message when its movement flag is set. [ARM release replay](../../tools/fidelity/arm_grid_tap_release.py)

GenErik now commits a fixed-grid waveform tap at lift. It checks the guide's source-time bounds before it selects the signed beat interval. A zero interval skips the write. The numbered buttons keep their separate selection path. If a magnetic fit is pending, waveform taps apply in order to its result, including taps on a second loaded copy of the track. The existing grid update passes the resolved edit to playback and preparation storage.

The Mac matched all 1,068 comparisons with 44.1 and 48 kHz supplied to the isolated writer, including 708 nonzero origin writes. R775 replays the full record conversion below. All 78 focused host tests passed, and the iOS ARM64 Swift parse passed. The first host run reproduced missing origin writes on tap release. A separate test reproduced a tap on Deck B cancelling Deck A's pending fit for the same track.

Paired iPad checks remain open for contact routing at the guide edges and audible timing. Archive and host evidence is under `fidelity-reruns/2026-12-08-r772` on the iTunes evidence volume. [Waveform contact tests](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

### Viewport after an accepted fixed-grid edit

R773 traces the archived grid writer's notification at `0x61058`. It sends the BPM, downbeat and animation flag to the deck view. The receiver at `0xEED08–0xEED24` refits only when the editor is fully open. It fits the bar containing the current waveform centre. At an exact bar boundary, it uses the previous guide's position to choose between the two adjacent bars.

The animator at `0xF7560` sets the target. Its display tick at `0xF6D90` interpolates the waveform position and scale linearly for 150 ms. The replay supplies the loaded grid, layout and display time. It checks 486 placements, 3,888 display samples and eight editor mode and animation-flag combinations. GenErik's placement and interpolation matched all 7,776 comparisons at 44.1 and 48 kHz. The maximum position difference was 1.22 ticks on the archive's 100 ns clock.

GenErik uses the same display clock for this transition and the scrolling performance waveform. A held waveform contact finishes before the view refits. A new waveform or overview contact takes over from the last displayed position. Reduce Motion applies the destination immediately. The stopped deck retains its selected audio position. Physical timing and frame pacing remain open. Archive and host evidence is under `fidelity-reruns/2026-12-08-r773` on the iTunes evidence volume. [Viewport tests](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

The baseline host test reproduced six taps that saved a new grid and left the old bar on screen. All 80 focused host tests passed on the final source. The new cases checked the bar boundary, halfway position and zoom, a held contact, and interruption by a new touch. The iOS ARM64 Swift parse passed.

### Numbered downbeat selection writes the bar origin

R774 replays the numbered grid worker at `0x5B5F0`. It reads the manual BPM when one exists and uses the saved BPM otherwise. It rounds one beat to an output sample before multiplying by the selected beat index. The worker converts that interval to 100 ns ticks and passes it to the direct grid writer. The writer stores the new origin in 44.1 kHz samples even when the output rate differs.

The replay checked 315 origin writes across 44.1, 48 and 96 kHz output, with seven BPM inputs and positive and negative origins. In the 123.45 BPM fixture, a three-beat interval moves origin 88,201 to sample 152,503 at 44.1 kHz output and sample 152,502 at 48 kHz output. The previous GenErik button changed the beat index. With a starting offset of three, selecting the next beat could leave the saved origin in the preceding bar.

GenErik's fixed-grid buttons now write the absolute bar origin. They pass the result through the existing cue, playback and viewport update. When a magnetic fit is pending, numbered selections and waveform taps apply in input order, including edits on another deck loaded with the same track. Archive and host evidence is under `fidelity-reruns/2026-12-08-r774` on the iTunes evidence volume. [Numbered selection tests](../../Replica/Tests/TDJInterfaceTests/GridContactTests.swift)

GenErik matched all 1,890 origin comparisons across three source rates and two starting beat indices. All 81 focused host tests passed, and the iOS ARM64 Swift parse passed. The tests check the stopped cue, the saved grid, the no-op selection and mixed edits during a pending fit. Paired iPad touch and audio checks remain open.

### Waveform tap record conversion

R775 replays the waveform beat period at `0xE4818`, the release message, and the grid writer from `0x5B030` to its record storage call at `0x5B33A`. The renderer divides 60 by the BPM in single precision before it converts the period to 100 ns ticks. The writer reads 44.1 kHz from its own constants. The replay supplies the saved record and captures the new record before storage. Both detected and manually corrected origins follow this conversion.

GenErik now uses the renderer's beat period for the guide boundary and the signed tap interval. Waveform taps and numbered selections share the record conversion. The app projects the saved origin back into the source track's frame units. For a 48 kHz track with a 120 BPM grid and origin 1 in record units, a one-beat tap saves record frame 22,051. The baseline host test saved source frame 24,001, which projects to record frame 22,050.91875.

The archive replay checked 2,492 releases. It ran both stored origin routes for each of the 1,652 writes. GenErik matched all 14,952 comparisons across three source rates and two starting beat indices. All 1,890 numbered-selection comparisons also passed after the shared conversion change.

All 83 focused host tests passed, and the iOS ARM64 Swift parse passed. The 48 kHz WAV test covers release, the stopped cue, persistence and reload. Paired iPad touch and audio checks remain open. Archive and host evidence is under `fidelity-reruns/2026-12-08-r775` on the iTunes evidence volume. [Full archive record replay](../../tools/fidelity/arm_grid_tap_record.py)

### Short phase drag record conversion

R776 replays the short phase release packet at `0xF5B84`, its translation to grid command `0x37`, and the cutoff decision at `0x58174–0x581A4`. The fixture supplies the touch and guide timestamps. TDJ1 uses both guides to choose the route. At `0x587F0` the short route clears the guide values before it passes the signed drag interval to the 44.1 kHz record writer. A zero interval skips the write. The translator suppresses the release when the grid is locked.

GenErik sends the signed interval to the same writer it uses for a waveform tap. The live preview still follows the contact. The stopped cue stays at the selected frame and the tempo stays at its previous value. Before the fix, a 30.9-point drag to the right on the 800-point fixture saved frame 349,492.5. TDJ1 saves frame 349,493. A drag the same distance to the left now saves frame 356,107.

The archive replay checked 936 release packets, including 430 direct writes. The Mac matched 5,616 drag intervals and 2,580 direct writes across three source rates and two downbeat indices. The fixtures cover both drag directions and both sources of the saved origin. All 84 focused host tests passed. The iOS ARM64 Swift parse passed. Logs and fixtures are under `fidelity-reruns/2026-12-08-r776` on the iTunes evidence volume. [Archive release replay](../../tools/fidelity/arm_grid_phase_release.py)

R776 found two cases where the archive takes the magnetic branch and GenErik used the direct write. They have a one-frame saved origin and a 30.9-point drag. R777 traces and matches the cutoff computation with displayed guide timestamps. Paired iPad touch and audio checks remain open.

R935 corrects a stopped waveform test that expected a seek with Beat Fix open. The archived release emits a grid phase command in Beat Fix. The updated Mac test checks two modes with waveform snapping on and off. A performance drag sets the exact source frame and keeps the grid. A short Beat Fix drag changes the anchor and keeps the BPM and parked cue. The test starts from a nonzero cue and checks the next Play. There is no app code change.

All four drag cases and six related Mac cases passed. The related cases cover the magnetic cutoff, a parked cue after Tap Apply and a queued launch. The archive rerun passed 936 phase releases and 15 grid update cases. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r935/`.

### Magnetic cutoff from the displayed guide

R777 runs the phase release at `0xF5A30–0xF5A6E` with the displayed position, scale and layout. The release maps the left guide to a source timestamp. It adds four waveform beat periods to get the right timestamp. The engine at `0x58162–0x581A4` converts both timestamps to seconds before it subtracts them and compares the drag with 15% of the resulting beat period.

GenErik reads the current viewport before it applies the release movement. The cutoff and waveform tap share the point-to-column conversion. At 120 BPM, an exact 75 ms drag saves the interval directly when the left guide is tick 0. With the left guide at tick 226, it starts the magnetic fit. The stopped cue stays at the selected frame in both cases.

The Mac matched all 23,328 comparisons across 7,776 archive releases and three source rates. These comparisons cover both guide timestamps, the signed interval and the choice of route. The saved-period calculation chose a different route in 16 of the archive cases. All 14,952 waveform tap comparisons also passed with the shared conversion. Logs and fixtures are under `fidelity-reruns/2026-12-08-r777` on the iTunes evidence volume.

All 85 focused host tests passed, including all four exact-cutoff cases. The iOS ARM64 Swift parse passed. The archive replay supplies the waveform state and layout. Physical iPad testing still needs to check how closely both displays agree at release. R778 checks the marks that reach the fit after the decision. [Guide and cutoff replay](../../tools/fidelity/arm_grid_phase_guides.py)

### Magnetic fit marks from the displayed guide

R778 runs both display routes and captures the four marks that reach the fit at `0x5AA10`. The phase route uses its left guide and four renderer beat periods. At `0xF59C4–0xF5A02`, the pinch route maps both guides to whole waveform columns. It rounds the guide period to single precision before it constructs the marks. The phase route rounds each completed mark. The replay supplies the waveform state, layout and event vector.

GenErik captures the guide at lift and uses it for the prepared fit and the empty-event fit. A phase drag uses the same guide for the cutoff and the fit. A pinch uses the guide drawn at its last scale before lift. The host release fixture checks a stopped cue and the saved grid for both gestures with and without prepared transients. In the 800-point pinch fixture, the archive commits 144.360870 BPM. The earlier GenErik fit used 144 BPM, which came from the preview grid's continuous scale.

The Mac matched 2,304 four-mark vectors exactly across 768 archive cases and three source rates. The Mac also matched all four fitted tempos and origins. All 23,328 cutoff comparisons, 86 focused host tests and the iOS ARM64 Swift parse passed. Logs and fixtures are under `fidelity-reruns/2026-12-08-r778` on the iTunes evidence volume.

Paired checks of the displayed waveform, touch and audio remain open. [Archive guide and fit replay](../../tools/fidelity/arm_grid_fit_release.py)

### Beat Fix pinch scale and limits

R779 runs the scale limits at `0xE5148`, the pinch placement at `0xF7560` and the waveform scale writer at `0xE1988`. The fixture supplies the two source timestamps at contact, the current contact positions and the layout. TDJ1 stores the time per waveform column in whole 100 ns ticks. It clamps the guide interval to 0.96–6 seconds and computes the viewport centre from the original source midpoint and the current screen midpoint. The tempo preview at `0xF698E` reads the stored column scale.

GenErik now uses this placement for a fixed-grid pinch with captured contact geometry. On first lift, it uses the last displayed centre and scale for the fit. With an 800-point surface, the archive shows 9 seconds and 40 BPM when the fingers move together from a 1.5-second view. They show 1.44 seconds and 250 BPM when the fingers spread from a 6-second view. The two host fixtures also exercise lift and the retained stopped cue.

The Mac matched the centre, scale and preview tempo in all 2,160 comparisons across 720 archive cases and three source rates. The 2,304 fit-mark comparisons and four saved-fit comparisons passed again. All 87 focused host tests and the iOS ARM64 Swift parse passed. Logs and fixtures are under `fidelity-reruns/2026-12-08-r779` on the iTunes evidence volume.

Paired iPad display, touch and audio checks remain open. [Archive pinch preview replay](../../tools/fidelity/arm_grid_pinch_preview.py)

### Second contact during a Beat Fix drag

R780 runs the join path at `0xF51B6–0xF5360` with a held contact and a supplied viewport. It stores the incoming contact's source position and leaves the original contact's touch-down timestamp in place. The preview at `0xF7560` uses those two timestamps. The replay supplies the displayed position after the one-finger motion.

GenErik keeps the displayed viewport when the second finger lands. It uses the first contact's touch-down timestamp and maps the new contact against the visible waveform. The earlier GenErik viewport jumped to the first finger's starting centre. The host fixtures cover both pinch directions and either finger lifting. They check the saved grid and stopped cue through the final lift.

The Mac matched all 432 contact and preview comparisons across 72 archive joins, both contact orders and three source rates. The 2,160 pinch-scale comparisons passed again. All 88 focused host tests and the iOS ARM64 Swift parse passed. Logs and fixtures are under `fidelity-reruns/2026-12-08-r780` on the iTunes evidence volume.

The first-lift handler at `0xF5C50` promotes the second contact when the first lifts. The promoted contact's start and current point both come from its current point. If the second contact lifts, TDJ1 retains the first contact's stored start and current points. R781 follows both routes through the next release. Paired iPad touch, display and audio checks remain open. [Archive join and first lift replay](../../tools/fidelity/arm_grid_pinch_handoff.py)

### Final release of the surviving Beat Fix contact

R781 runs `0xF5720` for the first lift. It runs the optional move from `0xF54EE`, the final lift and the grid command that follows. The fixture supplies the Beat Fix layout, waveform state and the held contact records. The archived movement and phase-release packets both use the stored start and latest move. A short interval uses the direct grid writer. A longer interval uses the magnetic fit.

When the original first contact survives, lifting it can save a phase edit even without another move. The 800-point reference case holds its last position 20 points left of its original start. With a 25,000-tick column step, TDJ1 writes a 50 ms phase change. When the second contact survives, the same lift with no movement produces a zero interval.

GenErik keeps that original or promoted start for the final phase edit. The on-screen drag continues from the last pinch viewport. A short edit waits for a prepared pinch fit when the fit is still pending, then applies to the fitted grid. R782 checks the ordering when the next release also calls for a magnetic fit. Paired iPad audio and touch remain open. [Archive move and final release replay](../../tools/fidelity/arm_grid_pinch_continue.py)

The Mac matched all 192 intervals and routes, including 113 direct writes, 51 magnetic fit routes and 28 zero intervals. The writer matched all 339 direct record frames across three source rates. All 23,328 guide and cutoff comparisons passed again. All 90 focused host tests and the iOS ARM64 Swift parse passed. Logs and fixtures are under `fidelity-reruns/2026-12-08-r781` on the iTunes evidence volume.

### Consecutive magnetic releases

R782 traces both calls to the magnetic fitter at `0x5828A` and `0x586F2`. Each call returns before its command rejoins the dispatcher. In the replay, the first fit sets 144 BPM. The 70 ms release then takes the magnetic route and writes record frame 36,750. With the earlier 120 BPM grid, that release takes the direct route. The fixture supplies the guides and empty event vectors.

GenErik queues the surviving finger's release behind the first fit. It evaluates the cutoff with the fitted tempo and applies later origin edits in order. The app publishes the resulting grid once the queue settles. Paired audio and touch checks remain open. [Archive sequence replay](../../tools/fidelity/arm_grid_fit_sequence.py)

All 91 focused host tests and the iOS ARM64 Swift parse passed. The host fixture checks the saved phase after a later beat tap. Logs are under `fidelity-reruns/2026-12-08-r782` on the iTunes evidence volume.

## Ordinary Synced Play

R652 matched 1,460 source and clock target pairs against the TDJ1 deck scheduler. The cases cover the one-beat cutoff, fractional cues and positions before the downbeat. The comparison identifies source and clock targets with a fixed beat map. Fourteen host cases also passed, including exact restoration on queued cancellation. Both runs used app source `7fcf960f8`. The benchmark keeps the paired Stop and queue cancellation check open. Local evidence is in `TestBuilds/r652/`. [ARM replay](../../tools/fidelity/arm_synced_play.py)

R654 replayed 120 Stop cases with Sync on and off. The original uses the last rendered source position for an active voice. It parks that position at a resolution of `1/4096` beat and clears the deck and voice transport flags. An inactive voice retains its parked position. The largest shift in these fixed-grid cases was 1.955 samples at 44.1 kHz. GenErik follows the documented exact-frame Stop rule. Its six focused host cases passed on app source `7fcf960f8`. The original queued-start restoration still needs a paired check. Local evidence is in `TestBuilds/r654/`. [ARM replay](../../tools/fidelity/arm_play_stop.py)

R660 replayed 128 Play button states at `0x4ced8`. The original calls Stop at `0x1806ec` when the deck's Play flag is set. With that flag clear, the ordinary route calls the scheduler at `0x181338` even when the voice reports an armed start. A separate internal state routes to `0x1818f8`. The replay supplies mixer and clock values. It isolates the button decision from the audio callback, so the point at which a real queued start changes routes still needs a paired capture. [Play button replay](../../tools/fidelity/arm_play_button.py)

The two offset-grid fixtures extend the original scheduler comparison to 1,462 matching targets. Four host tests passed on app source `3d347d447`. They cover immediate alignment, the Key Lock boundary, the legacy queue and the Beat Lock second press. The revised cancellation test queues frame 500 for beat 3, then confirms the exact selected frame of 345.25 returns and the incoming deck stays silent beyond the original target. Earlier test logs show the legacy timing policy and the expected frame while queued. Evidence is in `TestBuilds/r660/`. [Scheduler replay](../../tools/fidelity/arm_synced_play.py)

### Master tempo during a full mixer command queue

R982 sends master tempo targets of 132 and 144 BPM with all 127 standard render slots in use. Deck A plays on master, and Deck B is selected for headphone Cue. The two Mac cases cover a playing follower and a queued follower. The baseline rejects both requests, keeps 120 BPM and misses the reference's output at 144 BPM.

The absolute tempo control now uses the existing retry path. The later request replaces the earlier target before admission. The renderer keeps both source positions and the current beat as it changes tempo. A queued follower keeps its target beat and reaches it at the output frame calculated from the new rate. Master and Cue match the reference sample for sample. All 24 focused Mac cases and the iOS ARM64 Swift parse passed.

The archive shared tempo setter at `0x416E8` updates both synced decks. Eight master and eight local tempo cases passed using the archived fader fixture. All 1,462 ordinary Synced Play scheduler comparisons passed. These replays cover the tempo and scheduling paths. The Mac fixture supplies the queue pressure. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r982`. [Tempo replay](../../tools/fidelity/arm_hotcue_tempo_fader.py) · [Synced Play replay](../../tools/fidelity/arm_synced_play.py)

### Key Lock on a master tempo change from native speed

R988 replays 16 tempo changes through the archived fader, including eight shared tempo writes at `0x416E8`. The separate archived stretch-worker fixture at `0x1888B4` proves that TDJ1 prepares exact-rate PCM on its worker and reuses a prepared range. It does not run both archive voices through the same live tempo edge. [Tempo replay](../../tools/fidelity/arm_hotcue_tempo_fader.py) · [Stretch worker replay](../../tools/fidelity/arm_key_lock_worker.py)

Both GenErik decks start synced at 120 BPM with Key Lock enabled. At native speed both processors bypass. The baseline starts two processors in the first callback when a master tempo change takes the decks off native speed. The tempo setter now routes that transition through the existing short-callback Key Lock budget. Both decks adopt the new speed immediately. In a 64- or 128-frame callback, the second deck stays on its audible bypass for one callback. The 512-frame cases still start both processors in the first callback.

The nine host cases cover a slowdown to 96 BPM, a speedup to 150 BPM and prepared file-backed audio. The six short baseline cases measured 0.79–0.91 ms of combined Mac thread CPU for the two starts in one callback. The fix spreads that work across two callbacks. Both output buses match a control with the same stagger, and both source positions advance by the new rate.

All 34 focused Mac cases passed. The iOS ARM64 C syntax check passed with the existing loop recorder warning. A10X callback cost and a paired render across the TDJ1 tempo edge remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r988`.

### Key Lock when two playing decks engage Sync

R989 traces the archived Sync setter at `0x181A40` into the voice flag write at `0x177C7E`. The live calls forward the same clock time to both voices at `0x177C98`. The setter also reports each deck's own tempo ratio. Sixteen archive cases cover both decks, Sync on and off, and requests with and without live dispatch. The fixture supplies clock and track metadata and stops at the voice dispatch boundary. [Archive Sync replay](../../tools/fidelity/arm_live_sync_dispatch.py)

GenErik's live Sync button can align a playing deck and reset its Key Lock processor. Direct Sync and a local tempo move can also bring the processor out of bypass. All 18 short baseline cases for the three commands started both processors in one callback. The commands now share the existing Key Lock start budget. Sync alignment and both source clocks take effect on command acceptance. The second deck stays audible through one short callback before its processor starts.

The host fixture compares both buses with a staggered control, including file-backed playback. It checks the accepted source positions and both decks' advance from those positions. All 64 focused Mac cases passed. The archive tempo and Synced Play regressions passed 16 and 1,462 cases. The iOS ARM64 C parse retained the existing loop recorder warning. Paired transition audio and physical A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r989`.

#### Rendered live Sync handoff

R997 starts both TDJ1 setters at beat four on the same output clock. The replay runs the old source lookup at `0x176450` and the replacement planner and installer. The two source grids are 120 and 128 BPM. The mix clock runs at 96 or 150 BPM.

The original retires each old voice at the start of the replacement fade, 781–782 output frames after the setter input. The replacement starts its fade at frames 780–782 and reaches its entry at frames 1,035–1,037. The small spread comes from the native tick and frame conversions. All 16 deck splices stayed audible with Key Lock on and off and with 64- and 128-frame callbacks. The fixture renders each archive deck's outgoing and incoming voices with prepared tagged PCM.

GenErik's live `TDJ_SYNC` command keeps both source positions and changes the rendered signal within one frame. The R997 baseline aligned Deck A from frame 52,920 to 64,192, using the unsynced Deck B as a reference. Deck B held at 60,180 on acceptance. The first sample changed on both buses. Master and headphone cue stayed audible in all 16 host runs. The cue level differed from its held control by at most 0.31%. The 16 earlier archive setter cases also passed.

The archive setter establishes the splice timing for its input. R998 follows the controller branch below. Music splices, cold cache and physical callback cost remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r997`. [Paired replay](../../tools/fidelity/arm_rendered_live_sync.py) · [Host probe](../../tools/fidelity/live_sync_render_probe.c)

#### Live Sync reference selection

R998 replays `0x5D6CA` through the TDJ1 controller at `0x498BC`, the setter and the voice planner. With an eligible synced deck playing, Sync enable or re-align dispatches the selected deck again through `0x181BA0`. That branch requests old-voice retirement about 512 output frames after input. With no eligible synced peer, TDJ1 requests the selected deck as the reference through `0x40B68`. That path requests its tempo and sets the clock from its position.

GenErik used any playing deck with a grid for live bar alignment. In the baseline, both the preparation target and the renderer landed 5,200 source frames from the existing shared-clock target when the peer had Sync off. The Sync button display, source preparation and renderer now require the peer to have Sync enabled. With no eligible peer, GenErik uses its existing shared clock. Synced Play keeps its separate reference rule.

The 384 archive cases cover enable, re-align and disable, both deck orders, Key Lock and two tempos. They exercise the running clock and the stored beat tick. The replay supplies track metadata and records the requested clock update. The paired render regression kept both GenErik buses audible in 16 host runs. All 13 focused Mac cases passed, including the button, resident preparation and streamed restores. The iOS ARM64 syntax check retained the existing loop recorder warning.

Exact clock adoption, cold cache and physical timing remain open. R999 renders the button splice below. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r998`. [Controller replay](../../tools/fidelity/arm_live_sync_button.py) · [Host reference test](../../Replica/Tests/TDJCoreTests/SyncRestorationTests.swift)

#### Rendered Sync button fade

R999 starts at the archived `Press Sync Button` message `0x22` in the dispatcher at `0x51290`. It runs both controller requests through the original installer at `0x18F24A`. The second request retires the voices scheduled by the first. Across 48 tagged renders, the first replacement became audible at frames 253 to 257. The old voice remained audible through frames 507 to 510 at 44.1 kHz. Each selected deck and its peer stayed audible.

GenErik previously held the last outgoing sample during its live bar-alignment fade. It now uses the existing two-voice fade and advances the outgoing voice at its pre-press rate. The accepted playhead still moves immediately. In 16 paired renders from two stereo music excerpts with Key Lock off, the peak sample step across the first 255 frames fell by 1.8% to 45.6%. The first mixed sample matched uninterrupted playback in every run. The isolated GenErik headphone cue stayed sample-exact against its held control.

All 48 focused Mac cases passed, including 36 live rate and Key Lock budget cases. The original button starts its audible fade after about 5.8 ms. GenErik starts at acceptance. A paired music render with Key Lock on, an original clock takeover, a cold replacement read and A10X listening remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r999`. [Button render](../../tools/fidelity/arm_rendered_sync_button.py) · [Host probe](../../tools/fidelity/live_sync_render_probe.c)

#### Live Sync button on stereo music with Key Lock

R1035 uses the same two stereo excerpts, 44.1 kHz output and a command at master beat four. It tests both deck orders, 96 and 150 BPM and 64- and 128-frame callbacks. The archive button reaches the reschedule call at `0x181ba0`. Its voice planner at `0x177c98` queries the selected deck's source at the press frame plus 512. The fixture supplies PCM from the native stretch worker at the selected source's new rate. The outgoing voice and the peer use the original PCM. The Mac prepares its already-synced peer before the press so the selected deck is the only new Key Lock work at the event.

All 16 paired music cases stayed audible and kept the peer sample-exact against its held control in each engine. TDJ1 starts changing the mix at frames 253–256 and reaches the entry deadline at frames 507–511. The replacement lands within 135 source frames of projected uninterrupted playback in this fixture. GenErik's live bar alignment changes the mix one frame after acceptance and seeks 10,568–11,272 source frames. Its rate-only Sync path leaves the source position in place. The largest adjacent sample steps were 0.053 in the archive fade and 0.366 in GenErik's first 255 frames with bar alignment. These steps include different passages of the music because the source landings differ.

Both settings of the archive peer phase flag and both initial Sync states give the same selected-deck destination in the 16 scheduler probes. The remaining comparison needs normal playing voices with independent beat phases and a settled synced peer before the press. Verify the archive landing policy there before changing the GenErik button. All 48 tagged archive regressions and eight unlocked music pairs match their previous results. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1035/`. [Archive music replay](../../tools/fidelity/arm_rendered_sync_button.py) · [Mac probe](../../tools/fidelity/live_sync_render_probe.c)

#### First live Sync press with a playing synced peer

R1036 uses native Play at `0x1791e0` for both decks. Each renderer writes its own position and clock report before the Sync button reads them. Across 16 prepared stereo replays, shifting the synced peer's phase by 2.5 source beats leaves the selected deck's replacement position identical. The first enable advances the selected source by 374 to 642 frames at the replacement deadline. The peer matches its control sample for sample. The replay uses Key Lock off. R1035 covers the staged Key Lock music transition.

GenErik's first Sync press on a playing deck now keeps its source frame if another playing deck has Sync and a timing grid. The button uses the existing rate-only command and source preparation. When no playing peer owns Sync, the existing clock takeover applies. An already synced deck still offers the explicit bar-alignment press. The protected paths for active touch and Brake still use the existing transport guards.

All four Mac baseline cases moved the selected source. All 12 focused Mac cases passed after the change. They cover both deck orders, 96 and 150 BPM, the separate alignment press, the cold-read fade and queued Play cancellation. The 384 archived controller regressions match their saved output. Physical timing and the archived gesture that requests a deliberate re-align remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1036/`. [Native Play replay](../../tools/fidelity/arm_live_sync_playing_phases.py) · [Mac button checks](../../Replica/Tests/TDJInterfaceTests/WorkflowTests.swift)

#### Tablet Sync tap in Half-Sync

R1037 follows the tablet emitter at `0x148250` through message `0x23` in the dispatcher at `0x51290`. This packet carries a deck identity. The dispatcher reads the playing state and phase flag before it calls the setter. All 16 cases agree on the rule. A playing deck with the phase flag clear sends Sync on. In the other cases the tap inverts the saved Sync state. [Tablet toggle replay](../../tools/fidelity/arm_live_sync_toggle_gesture.py) · [NI Half-Sync manual, section 5.2.3](../../Analysis/Traktor-DJ-1x/sources/traktor-kontrol-s4-mk2-manual-en.txt)

The eight paired voice replays start both decks through ordinary Play and run the native phase reporter at `0x1810f0` on the selected deck. That clears the phase flag and queues a notification. The tablet tap keeps Sync on and reschedules the selected voice. The replacement advances 721 to 836 source frames from its reported position. Changing the aligned peer's source phase by 2.5 beats leaves the landing identical. The peer audio matches its held control sample for sample.

This replay checks the initial tablet command and the first 2,048 output frames. The display transition after an actual scratch or Hot Cue remains open. GenErik keeps the explicit bar-alignment press. All six focused Mac cases passed. The 16 archived native Play cases match the R1036 results. The replay and executable checksum are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1037/`.

#### Sync report after a playing Hot Cue

R1038 starts two native Play voices, then sends an occupied off-grid Hot Cue to the pad handler at `0x34780`. The playing branch takes `0x36ed0` into the seek at `0x1806f4`. The renderer accepts the cue at source frame 96,469. The display at `0x17f468` reads the new position. The ordinary pad release leaves the phase flag as it was at contact. The replay supplies the two starting phase states and the deck-level Play latch. [Archive replay](../../tools/fidelity/arm_hotcue_sync_report.py)

In 16 paired cases, the phase getter at `0x1865f6` reports the same state before the cue, while held and after release. The cases vary the deck, master tempo, Flux setting and starting phase state. The cue path never calls the phase reporter or the reference adoption function in these cases. An aligned state makes the next native tablet tap turn Sync off. Half-Sync keeps Sync on. The peer PCM matches the control that has no Sync tap across all 4,096 frames.

GenErik sends an ordinary playing pad through `jumpToPlayingHotcue` and the renderer's `TDJ_JUMP_HOTCUE` command. The display and the next tap both read `syncButtonNeedsAlignment`, which calculates the current bar-phase error. The Mac fixture confirms the cue reaches the renderer on either deck. It records an expected failure for the archive's indicator and next-tap result. The next comparison is a tablet waveform scratch release that changes the archive phase flag. Use it to identify when an accepted transport action changes the indicator and the purpose of the next tap. [Host replay](../../Replica/Tests/TDJInterfaceTests/WorkflowTests.swift) · [Renderer command](../../Replica/Sources/CTDJTransport/TDJTransport.c)

The previous 16 tablet toggle cases, eight paired Half-Sync mixer cases and 16 native Play cases reproduce their saved results. Six focused Mac Sync regressions pass. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1038/`.

#### Tablet Sync after a waveform drop

R1039 sends native waveform touch, motion and lift packets `0x8f`, `0x90` and `0x93` through the handler at `0x2c268`. The replay varies the deck, direction, master tempo and Flux setting. TDJ1 keeps its phase flag during motion. Lift calls the phase reporter from `0x18184a` with Flux off and from `0x1806d4` with Flux on. The fixture supplies the initial phase flags and waveform anchor. [Waveform replay](../../tools/fidelity/arm_waveform_sync_report.py)

All 16 tap and control pairs keep Sync on and retain Half-Sync after lift and after the tap. A playing, aligned peer holds the reference clock. Its mixed PCM matches the control sample for sample for 2,048 frames. The selected deck reports the same source time with and without the tap. Its mixer cursor differs by −1 to 0 frames with Flux off and advances by 193 to 323 frames with Flux on. The archive also reschedules the selected voice.

GenErik's first tablet Sync tap after the drop moved the selected deck back 8,268.75 source frames in all four Mac baseline cases. A second tap turned Sync off. The renderer now marks an accepted, unlooped live waveform drop with Sync on and waveform snapping off. With an aligned peer playing and the selected deck in Half-Sync, the tablet tap keeps the exact source and leaves Sync on. A later accepted jump returns to the existing explicit alignment path. [Transport](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Tablet action](../../Replica/Sources/TDJInterface/PerformanceControls.swift) · [Host fixture](../../Replica/Tests/TDJInterfaceTests/WorkflowTests.swift)

All four Mac drop cases now retain the exact frame through two Sync taps. Twelve Mac regressions pass across the snap option, live Sync, explicit alignment and queued Play cancellation. The two Hot Cue cases retain their known indicator and tap differences. The iOS arm64 syntax check passes with the existing loop recorder warning. The held-drag indicator and the archive's small Flux-on mixer correction remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1039/`.

#### Sync indicator during waveform motion and Hot Cue recall

R1040 checks both deck indicators in the R1038 Hot Cue and R1039 waveform replays. The peer keeps its phase flag during contact, motion and release. The selected deck keeps its starting phase through the Hot Cue. A waveform lift can change the selected flag. [Hot Cue replay](../../tools/fidelity/arm_hotcue_sync_report.py) · [Waveform replay](../../tools/fidelity/arm_waveform_sync_report.py)

For an ordinary playing Hot Cue or a live unlooped waveform drag, GenErik captures the phase indicators before the accepted transport action moves the source. Each deck publishes the saved indicator through its existing snapshot. A waveform drop returns the selected indicator to its existing phase calculation. Subsequent accepted transport actions can refresh it. The indicator remains stable while a source command waits for PCM or fails validation.

The next tablet tap turns Sync off after an aligned Hot Cue. After a Hot Cue that starts in Half-Sync, it leaves Sync on and holds the source if the peer is aligned. This follows the archive's indicator and tap outcome. GenErik keeps the R1039 choice to avoid the archive's short reschedule. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Host tests](../../Replica/Tests/TDJInterfaceTests/WorkflowTests.swift)

#### Cold replacement read during live Sync

R1000 holds TDJ1 replacement PCM while the original Sync button runs through the dispatcher, voice installer and mixer. The replay uses Deck A, a synced peer, Key Lock, 96 and 150 BPM, and 64- or 128-frame callbacks. It withholds cache chunks outside both live voices. The archived mixer kept the peer steady in all 20 cases. The 48 warm replay results match R999 byte for byte.

TDJ1 retires the outgoing voice on the original clock. When replacement PCM arrived 384 frames after input, the level fell to 48% of its starting level. At 512 frames, silence lasted 2 to 5 frames. At 640 and 1,024 frames, the gaps lasted 130 to 133 and 514 to 517 frames. The longest gap was 11.7 ms at 44.1 kHz.

GenErik's renderer validates source coverage before it accepts the new playhead. A cold result sends the request to the source preparation worker while the old voice keeps playing. The host fixture stalls that worker's replacement read. In four cases, the master and isolated headphone cue matched uninterrupted controls sample for sample across 1,152 frames. After release, the accepted position, clock and both buses matched the resident reference. The cases include Key Lock at 1.25× and a full 127-command mixer queue before retry.

All ten focused Mac cases passed. Keep GenErik's continuity policy. The original clock takeover, paired Key Lock music splices and physical A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1000`. [Cold button replay](../../tools/fidelity/arm_cold_sync_button.py) · [Gated host fixture](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

#### Live Sync clock takeover with a parked follower

R1001 runs the TDJ1 Sync button at `0x51290` with the other deck stopped and Sync enabled. The first setter schedules a voice update. The reference branch at `0x40B68` requests the selected deck's tempo through `0x416E8`. The phase setter at `0x181CA8` uses the installed voice offset to rebase the clock. The stopped follower keeps its cue through the offset update at `0x181F90`. Its next Play reads the new clock in the scheduler at `0x181338`.

All 48 replay cases cover both deck orders, both Key Lock settings, two starting tempos, two archive clock input paths and three parked cues. At a parked cue of beat 2.197, the new clock phase within the bar was between beats 2.388 and 2.924. The TDJ1 scheduler selected a same-press start at that phase in every case for this cue. The earlier and later cues took the scheduler's rounded-beat path.

The paired GenErik probe runs `TDJ_SYNC_RESTORE` at the same initial beat, source positions and tempos. It keeps the clock at beat 4 and the selected deck takes the nearest bar phase. For example, at 96 BPM Deck A moved from source frame 52,920 to 88,200. The follower stayed parked until Play, then queued source beat 2 for clock beat 6. The two products disagree on which clock the next Play uses.

All five focused Mac cases passed. The 384 controller replays and 24 existing host probe runs matched their prior results.

The replay observes the tempo request at the setter boundary. Native application of the tempo and the two-bus render through the takeover remain open. A renderer change also needs to account for an already queued start and active loop or Flux before changing the shared clock. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1001`. [Clock replay](../../tools/fidelity/arm_live_sync_clock.py) · [GenErik probe](../../tools/fidelity/live_sync_render_probe.c)

#### Tempo application during live Sync takeover

R1002 follows the tempo request from `0x416E8` through the native writer at `0x17398A`. TDJ1 stores the selected deck's tempo with the button's output frame. The active mixer clock keeps its previous tempo until the control pass at `0x4C084`. That pass consumes the request, calculates the clock at its frame plus 512, and reschedules the playing voice through the native voice installer.

All 64 tagged renders stayed audible across both deck orders, Key Lock on and off, and 64- and 128-frame blocks. The starting master tempos were 96 and 150 BPM. The selected sources were 120 and 128 BPM. With the control pass held, replacement audio began at frames 781 to 783. When the pass ran with the press, replacement audio began at frame 257. When it ran 512 frames later, replacement audio began at frame 770. Running the pass at frame 1,024 preserved the earlier onset. Four or five further voice descriptors passed through the installer when the tempo request was consumed.

After consumption, the sampled source advanced at unity with either Key Lock setting. Without consumption, the unlocked source kept the old master-to-source ratio. The locked fixture used prepared tagged cache data. It measures the voice handoff and cache reads. The control-pass times are explicit fixture inputs. The original application's normal control-pass cadence and the rendered response with a loop or another live contact remain open.

GenErik's live bar Sync still aligns to the existing shared clock in this workflow. R1001 records the paired gap at the next Play. A production takeover must coordinate eligible reference selection, source preparation, shared clock acceptance and the audio transition at the renderer boundary. All 48 paired phase cases and 48 warm synced-peer replays matched their earlier results. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1002`. [Tempo and voice replay](../../tools/fidelity/arm_live_sync_tempo.py)

#### GenErik clock takeover during live Sync

R1003 applies the TDJ1 takeover rule to a playing deck with a fixed grid when no other synced deck is playing. The renderer checks the destination rate before it accepts the command. It keeps the playhead in place, adds the forward bar-phase correction and adopts the grid tempo. If the source rate changes, the existing crossfade carries the outgoing voice through the change. The source worker prepares the new rate around the live position.

The archive clock projection at the press confirms that the phase correction adds to the running clock. In the paired Deck A case at 96 BPM, GenErik now keeps source frame 52,920 and adopts 120 BPM. The parked follower at beat 2.197 starts immediately in all 16 cases for that cue. It previously queued for beat 6. All 48 paired cases agree on whether Play starts immediately. The tested phase differs by at most 0.013 beats. TDJ1 measures its scheduled voice while GenErik uses the live source position.

R1003 retains the shared clock for an already queued start and for active loop or adaptive-grid playback. R1004 extends takeover to ordinary loops below. A playing synced peer still supplies the bar reference. The active clock also stays in place during a waveform contact or when the Loop Recorder or patterns use it. The renderer makes this decision at acceptance. The same eligibility check guides preparation from the published snapshot.

All 49 focused Mac cases passed. Streamed and resident renders matched sample for sample on master and cue through a 1.25× to 1× change with both Key Lock settings. The queued-start test retained the deadline and restored the cue on cancellation. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Physical A10X timing and the archive comparison for takeover inside an active loop remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1003`. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c) · [Paired probe](../../tools/fidelity/live_sync_render_probe.c)

#### Live Sync takeover inside an ordinary loop

R1004 uses TDJ1's native loop setup at `0x1799B0` before replaying the Sync button and the tempo consumer. The executable initializes its own loop-type table. All 16 cases adopt the selected track's tempo and retain the one-beat loop and its Flux setting. The eight Flux-off and Flux-on pairs produce the same voice schedule through takeover.

GenErik previously required an existing shared-clock phase inside the loop. All four baseline cases returned no source preparation target because the phase fell outside their one-beat loop. Ordinary fixed-grid loops can now use the takeover path. The renderer prepares the rate at the live cursor and keeps the loop bounds and Flux continuation. Loop rolls, Hotcue tails, queued actions and active contacts still protect their existing clock.

All 18 focused Mac cases passed. Both Key Lock settings kept master and headphone cue audible through an ordinary wrap. The streamed and resident renders matched sample for sample. Flux off exits at the audible position. Flux on exits at the continuing position in the one-beat fixture. All 64 non-loop archive regressions matched. The iOS ARM64 syntax check retained the existing Loop Recorder warning.

The archive setup activates the loop immediately before the press. A separate attempt to warm the loop earlier left gaps in the replay. The controller evidence establishes tempo, bounds and scheduled voices. Exact original wrap audio and the Flux dismissal after takeover remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1004`. [Archive loop replay](../../tools/fidelity/arm_live_sync_loop.py) · [Renderer checks](../../Replica/Tests/TDJCoreTests/SyncRestorationTests.swift)

#### Flux clock and Loop Out after live Sync takeover

R1005 seeds TDJ1's continuing Flux clock before a live Sync press. The takeover at `0x181CA8` uses that clock for the shared bar phase. With Flux off, the replay uses the reported voice position. The 128 archive cases vary deck order, prior master tempo, Key Lock, Flux, the time of Loop Out and the continuing position. Half the cases clear the renderer loop flag as a separate diagnostic.

With Flux on, Loop Out at `0x183100` reads the continuing beat from `0x20C160` and passes it to the release voice at `0x1790E8`. All 32 Flux cases with the loop flag retained installed a voice within 1.33 source frames of that request. The first descriptor carried a deadline 523 to 527 output frames after the input at 44.1 kHz. The replay does not render that transition. The Flux-off setup did not supply a valid local clock for the same path, so the exact original Flux-off destination remains open.

GenErik previously used the audible loop position as the new shared phase. All four Flux cases reproduced the phase error. The renderer now uses the continuing position during Flux takeover, and the Sync indicator reads the same position. GenErik still exits to the current continuing position with Flux on and to the audible position with Flux off. Its Loop Out command timing is unchanged.

All 22 focused Mac cases passed. They cover half- and one-beat loops, both Key Lock settings, master and cue continuity, streamed preparation and a queued Play deadline. All 16 prior archive loop cases matched their saved output. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Physical timing and rendered TDJ1 fade onset remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1005`. [Archive replay](../../tools/fidelity/arm_live_sync_loop_out.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/SyncRestorationTests.swift)

#### Key Lock when both ordinary loops exit

R1015 reruns 128 TDJ1 Loop Out cases through the native handler at `0x183100`. They match the R1005 results. In the 32 Flux-on cases with the renderer loop flag set, the handler reads the continuing clock at `0x20C160`. Its first replacement descriptor requests unity-cache audio at the projected position. The nominal deadline is 523 to 527 frames after Loop Out at 44.1 kHz. With Flux off and the loop flag set, the supplied local clock is invalid. The replay leaves the exact original landing and audible handoff open.

GenErik previously rebuilt both Key Lock processors in the callback after the two ordinary Loop Out commands. This took 0.77 to 0.87 ms of Mac thread CPU across the eight short-callback cases. The transport now uses its existing rebuild limit for an ordinary loop release. At 64 and 128 frames it uses varispeed on the second deck for one callback as Key Lock rebuilds on the first deck. At 512 frames both rebuild in the same callback.

The Mac fixture confirms both loops exit at command acceptance. Flux off resumes from the audible cursor. Flux on resumes from the continuing cursor in the phase-aligned fixture. Both output buses stay audible and match a staged control sample for sample. The first short callback now uses 0.38 to 0.46 ms of thread CPU on the rebuild. All 12 simultaneous exit cases and 36 focused Mac regressions passed. All eight TDJ1 loop Key Lock regressions also matched. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Native two-deck audio and physical A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1015`. [Archive Loop Out replay](../../tools/fidelity/arm_live_sync_loop_out.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Native ordinary Loop Out with Flux off

R1016 runs TDJ1's native Loop On at `0x183100` before the Sync press. It retains the ordinary loop flags at `voice+0x58` and `voice+0x59`. The earlier replay set `voice+0x144`, which selects the slice voice. That replay reached the local clock query without a valid clock. The ordinary Flux-off path bypasses that query.

The controller rounds the current shared clock up to a whole beat. It queries the deck position at that future beat through the player vtable at `0x183362`. In the tested cases, it rounds the projected source beat down for loops through 2,456 ticks and up for longer loops. One beat is 4,096 ticks. The half-beat case selects Loop In. The one-beat case selects Loop Out. The two-beat case selects either Loop Out or the preceding source beat. The controller clears its loop indicator at the press. The separate voice descriptor carries the future replacement time.

All 240 archive cases passed. They cover both decks, two prior master tempos, both Key Lock settings and six release times. The tested loop lengths include 2,456 and 2,457 ticks. The replay renders the first replacement voice with tagged unity-cache PCM. The new voice becomes audible 254 frames before its nominal deadline. This measures the incoming voice. Verify the outgoing mix and replay the specific tablet dismissal event before changing its timing.

GenErik's waveform dismissal and Loop Out both send `TDJ_LOOP` with the enable flag clear. The immediate release retains the audible source position when Flux is off. All 29 focused Mac cases passed for the existing behavior. The new archive result establishes a difference in the synced controller path. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1016`. [Ordinary loop replay](../../tools/fidelity/arm_ordinary_loop_out.py) · [Transport cases](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Synced release from the Loop button

R1017 sends Loop Off message `0x96` through TDJ1's dispatcher at `0x2A710` with the ordinary loop state active. The call at `0x2CBBA` reaches the same transport routine as R1016. All 240 tablet cases match the direct replay for the cut beat, source landing and incoming audio onset. The replay stops after the native transport call returns.

GenErik's performance dock Loop button now schedules an ordinary fixed-grid exit on the next whole beat when Sync is on and Flux is off. The renderer projects the existing loop cursor to that beat and applies the measured source rounding rule. Source preparation uses the same calculation. The existing loop stays audible until the cut. The release uses the short-callback Key Lock rebuild limit when both decks qualify.

The resident test reproduces the early release on the previous transport. After the change, the loop plays sample for sample against a held control through the deadline. The Mac check covers half-, one- and two-beat loops with Key Lock on and off. The streamed case uses the actual button action and reports no source preparation failures. All 33 focused Mac cases passed. The iOS ARM64 syntax check retained the existing Loop Recorder warning. The waveform dismissal still follows its existing release rule. The loop highlight follows the audible state. TDJ1's outgoing fade, tablet touch producer and physical A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1017`. [Tablet message replay](../../tools/fidelity/arm_ordinary_loop_out.py) · [Renderer checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Outgoing audio at synced Loop Off

R1018 replays the tablet Loop Off message and renders old and new voices separately through `0x194C40`. The original release retires the old group through `0x18E3B0` at the nominal deadline. The incoming voice starts 254 samples early at 44.1 kHz. The old voice ends one or two samples before the deadline. Both use linear gains. The combined tagged signal remained audible in all 96 cases. The fixture covers half-, one- and two-beat loops on both decks with Key Lock on and off after takeover. Both voices use unity-rate audio in this fixture.

GenErik previously kept only the outgoing voice through the deadline. All six baseline cases show the missing pre-roll in the tagged master signal. The renderer now reads the incoming unlooped PCM during the 255-frame lead. It uses the observed gains and changes the playhead at the deadline. The existing smoothing applies when the pre-roll cannot complete. Source planning reserves the incoming lead before admitting the release. Combined master output stays audible and the other deck's isolated headphone signal stays stable.

The host check covers 64-, 128- and 512-frame callbacks, both Key Lock settings at unity and a press 32 frames before the deadline. All 87 focused Mac cases passed. They include the streamed button case and 48 grid reset regressions. All 240 archived release deadlines matched the prior result. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Exact one-sample retirement variation, time-stretched Key Lock, the tablet waveform dismissal and physical listening remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1018`. [Archive mix](../../tools/fidelity/arm_ordinary_loop_out_audio.py) · [Transport checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Time-stretched Key Lock at synced Loop Off

R1019 changes the shared tempo at `0x416E8` and consumes the change at `0x4C084` before sending tablet Loop Off. Both voice requests use the stretched cache at the selected rate. The 48 archive mixes cover 0.75×, 0.8×, 1.171875× and 1.25× on both decks, three loop lengths, two press times and 64- and 128-frame callbacks. The outgoing voice and the incoming pre-roll overlap without silent frames. First incoming audio remains 254 samples before the deadline at 44.1 kHz. Gain deviates from the unity envelope by about one gain step in the tagged replay. All 96 unity cases matched the prior output.

GenErik previously omitted the incoming pre-roll when Key Lock stretched the track. All four resident baseline cases lacked the prepared voice and the early incoming signal. The accepted Loop Off command now starts preparation on the same worker that prepares a scheduled grid reset. The worker uses the unlooped destination for the incoming voice. The renderer mixes the lead then adopts the prepared processor at the chosen source frame. If the worker misses the lead, the existing release smoothing still applies.

The Mac fixture covers resident and streamed sources at 0.8× and 1.25×. It checks the incoming pre-roll, the source landing and the isolated headphone signal. No Key Lock rebuild begins for the exiting deck in the callback that cuts or in the following callback. All 87 focused Mac cases passed after a retry. One streamed grid reset first reported a cold source. Its isolated suite passed all 48 cases. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Paired music, waveform dismissal and physical A10X acceptance remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1019`. [Archive replay](../../tools/fidelity/arm_ordinary_loop_out_audio.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Two-finger tap to end a waveform loop

R1020 runs TDJ1's second-contact setup at `0xF51B6`, motion check at `0xF6590`, timer check at `0xEDD00` and release handler at `0xF5720`. A second finger that joins while the first timer is active starts a 108 ms tap window. Horizontal motion over 16 points on either finger clears the tap. The archive has 60 ms and 90 ms first-contact timer values. The replay supplies each timer before it runs the second-contact handler.

Across 480 archive cases, 96 first lifts send Loop Off message `0x96`. The dispatcher passes it to the same ordinary Loop Off handler as the button. The surviving finger's release clears its contact record in the normal playback state. It issues no further Loop Off. The replay covers both lift orders, unrelated contact release, both timers and travel on either side of 16 points.

GenErik now recognises a quick tap over an active ordinary waveform loop. It uses the 90 ms first-contact window and the measured second-contact limits. The first owned lift sends the same scheduled release as the Loop button. The existing downward swipe still waits for both contacts to lift. The baseline Mac test reproduces the missing queued exit on both lift orders.

All 16 focused Mac cases passed. They cover the quick tap, downward swipe, Flux exit with streamed audio, loop motion and cancellation, and streamed release from the Loop button. The iOS ARM64 Swift parse passed. The physical first-contact timer selection and audio during simultaneous mixer use remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1020`. [Touch and dispatch replay](../../tools/fidelity/arm_waveform_loop_tap.py) · [GenErik gesture checks](../../Replica/Tests/TDJInterfaceTests/GestureWorkflowTests.swift)

### Synced Play against an ordinary synced loop

R1006 runs TDJ1's Play handler at `0x4CED8` after live Sync takeover inside an ordinary loop. The handler projects the shared mixer clock at the input frame through `0x1737C8`. It passes that clock tick to the deck scheduler at `0x181338`. Independent changes to the audible and continuing positions leave the planned entry the same.

The 192 native cases cover both deck orders, both Key Lock settings, Flux on and off and two input times after takeover. Prior master tempo is 96 BPM. The replay records 64 immediate entries and 128 queued entries. The 24 archived second-press cases and 1,462 ordinary scheduler comparisons also passed.

GenErik previously used the wrapped audible playhead to plan and time the entry. In both baseline deck orders, a cue at beat 0.25 queued for shared beat 6. A cue at beat 0.95 queued for beat 7. With the shared clock at beat 4.5, the first cue now enters immediately at source beat 0.5. The second cue rounds to source beat 1 and queues for shared beat 5.

Source preparation and render acceptance use the shared clock when Play references an ordinary synced loop. All 59 focused Mac cases passed. The new fixture checks both start paths and cancellation at the queued deadline. The iOS ARM64 syntax check passed with the existing Loop Recorder warning. R1007 measures the [playback fade](#audible-start-and-late-cancellation-against-a-loop). Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1006`. [Archive replay](../../tools/fidelity/arm_synced_play_flux.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/SyncRestorationTests.swift)

#### Audible start and late cancellation against a loop

R1007 runs the TDJ1 Play handler through the voice installer at `0x18F24A` and the mixer at `0x194C40`. The 64 tagged renders cover both deck orders, Flux and Key Lock on and off, and 64- and 128-frame callbacks at 44.1 kHz. The reference loop stayed audible throughout. The Play command preserved its existing voice schedule.

In all 32 queued cases the first nonzero sample arrived 254 frames before the installed deadline. In all 32 immediate cases it arrived one frame after the input. The gain checkpoints match a linear fade of about 256 samples.

GenErik keeps ordinary queued Play silent through the wait. A second press can cancel at the deadline and restore the exact selected frame with no incoming audio. The normal start begins its existing short fade at the deadline. Keep this difference so late cancellation can remain silent. GenErik verifies the reference signal on the master and the isolated headphone cue during both paths.

All 35 focused Mac cases passed. The 192 scheduler regression cases matched R1006. The archive fixture warms the cache with tagged PCM. R1008 checks [cold entry](#cold-synced-play-against-a-running-loop). Paired music and physical listening remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1007`. [Archive mixer replay](../../tools/fidelity/arm_rendered_synced_play_flux.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/SyncRestorationTests.swift)

#### Cold Synced Play against a running loop

R1008 withholds the incoming source cache and runs the TDJ1 mixer at `0x194C40`. The original voice keeps its planned source and deadline and advances silently during the missing read. It first becomes audible one sample after the fade can render from the ready cache. All 96 reference-loop renders stay audible. The cases include both deck orders, Flux, Key Lock and deliveries more than a beat after the deadline.

Replanning at beat 5.25 queues a fresh Play for beat 8 in both warm controls. The renderer now sends the original source frame and deadline back with the cold response. Source preparation and the renderer retry use that plan. A cold Play scheduled for beat 4 still starts there if its cache arrives at beat 3.75. If the cache arrives at beat 5.25, the deck joins 1.25 beats into the original entry.

The change covers a fixed-grid incoming deck without its own loop when Synced Play references an ordinary synced loop. All 38 focused Mac cases and 64 warm archive regressions passed. Both reference buses match the uninterrupted control while the incoming cache is cold. The iOS ARM64 syntax checks passed with the existing Loop Recorder warning. R1009 checks a [synced reference running without a loop](#cold-synced-play-against-an-unlooped-deck). Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1008`. [Archive mixer replay](../../tools/fidelity/arm_cold_synced_play_flux.py) · [GenErik checks](../../Replica/Tests/TDJInterfaceTests/ColdPlayCancellationTests.swift)

#### Cold Synced Play against an unlooped deck

R1009 runs the TDJ1 Play handler and mixer with a synced reference running without a loop. The 96 archive renders cover immediate and queued entries, both deck orders, Key Lock and two callback sizes. The incoming voice keeps its scheduled entry and advances silently during the cold read. The reference stays audible, including when the cache arrives more than one beat late.

GenErik previously discarded the incoming plan when the reference had no active loop. A late source could therefore choose a later bar. The renderer now preserves the selected source frame and deadline with a steady, fixed-grid synced reference. For an unlooped reference, it converts the wait to the shared clock using the reference deck's playback rate. The host tests compare the cold retry with the source frame and deadline captured from a warm twin.

All 45 focused Mac cases and 96 loop-reference archive regressions passed. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Paired music and physical timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1009`. [Archive mixer replay](../../tools/fidelity/arm_cold_synced_play_unlooped.py) · [GenErik checks](../../Replica/Tests/TDJInterfaceTests/ColdPlayCancellationTests.swift)

### Second Play during an ordinary queued start

R859 runs both presses through the archived button handler at `0x4ced8`, scheduler at `0x181338` and voice setup at `0x1791e0`. The mixer renders cached PCM between presses and after the second press. The display report at `0x17f468` runs before the second press. The fixture supplies a running reference clock, eligible reference deck, fixed grid and prepared source. [Archive sequence replay](../../tools/fidelity/arm_queued_play_sequence.py)

All 24 cases requested source beat 1 at reference beat 1 on both presses. The second press repeated the schedule while the deck Play flag was clear and its voice was armed. The voice became audible in every case, with its fade starting 254 or 255 output frames before the deadline. The cases cover two fractional cues, three callback sizes and second presses from the same callback to near the deadline.

GenErik keeps the documented second-press cancellation. Its paired host inputs check the exact cue, cleared deadline, continuous reference output and silence from the cancelled deck past the original start. All 24 host cases and all 15 focused tests passed. The archive replay covers ordinary Play in the supplied reference context. A paired iPad capture still needs to establish any additional startup state changes between real contacts. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r859/final/`.

### Queued Play cancellation with a full command queue

R940 fills the existing 127 command slots immediately before a queued start. It sends the second Play press through `PlaybackController.play`. The baseline deferred the cancellation to control maintenance. In all four resident and streamed cases, the renderer started the deck and delivered sound to its isolated headphone cue. The cases cover a press at the start frame and one frame earlier.

GenErik now admits a queued cancellation through reserved space in the same command queue. The renderer keeps the order of accepted commands. A cancellation at the start frame runs before playback and restores the selected fractional cue. A repeated cancellation leaves a stopped deck parked. The 24 archived two-press cases and 120 Stop cases replayed again. TDJ1 repeats the schedule in the archived two-press cases. GenErik retains the documented cancellation rule.

All four pressure cases passed after the change. The reference deck continued to play and the cancelled deck stayed silent on the headphone cue. A native render test admitted two cancellations into the full queue and kept the deck parked. All 40 focused Mac cases passed, including cold launch cancellation, launch timing across callback sizes, pending slice contacts and Freeze. The archive also passed 192 slice and saved-loop checks. Both iOS ARM64 syntax checks passed with the existing C loop recorder warning. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r940/`.

### Ordinary Stop audio tail

R941 follows an ordinary Stop from `0x4CED8` through `0x1806EC`, the deck update at `0x181928` and the renderer retirement command at `0x18E3B0`. A source ramp distinguishes advancing audio from a held last sample. All ten archived cases matched the uninterrupted source multiplied by a linear ramp with 255 audible frames at 44.1 kHz. They cover two cues and 32-, 64-, 96-, 127- and 128-frame callbacks. The exploratory larger callbacks showed different gain at some segment boundaries. GenErik keeps a continuous ramp across its supported callback sizes. [Archive mixer replay](../../tools/fidelity/arm_ordinary_stop_mix.py)

The GenErik baseline settles the last dry sample over two milliseconds. Ordinary Stop now uses a separate cursor for a retiring source, with its playback rate captured at Stop. It can use the prepared Key Lock tail when the stretcher supplies the fade. The deck parks at the selected source frame while the outgoing fade plays. Existing transition and starvation fallbacks still cover other transport states.

All 12 initial Mac cases reproduced the baseline difference. After the change, all 20 Stop cases and 15 related Mac cases passed. The Stop cases cover resident and streamed audio, Key Lock, 44.1 and 48 kHz, and a fade that crosses Loop Out. The parked cue, peer source progression and isolated peer headphone samples matched their controls exactly. The prepared Key Lock fade at 48 kHz differed from uninterrupted playback by at most 0.000029 of full scale in the boundary probe. All 154 archive cases and the iOS ARM64 syntax checks passed. A10X audio and callback measurements remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r941`.

### Ordinary Stop with a full command queue

R967 replayed the TDJ1 Stop path from the deck press at `0x4CED8` through the voice retirement at `0x18E3B0`. All 10 mixer cases reproduced the 255 audible frames at 44.1 kHz. The replay also passed 120 Stop position checks and 24 queued Play checks. The archive fixture has no GenErik command queue.

The Mac fixture fills all 127 standard command slots with mixer updates and presses Stop through the playback controller used by the touchscreen and original Z1. Before the change, Deck B played past the press and did not park on the selected frame in any of the four cases. The controller now sends an explicit Stop for a confirmed playing deck. That command uses the same reserve as queued Play cancellation. The renderer keeps the order of accepted commands and treats Stop on an already stopped deck as a no-op.

All four cases matched the unloaded queue sample for sample from the first callback through the end of the fade. The cases cover resident and streamed audio at 64 and 128 frames per callback. The deck parked at the same source frame, and the peer deck and isolated headphones matched their controls. All 36 focused Mac cases passed, including queued Play cancellation and the original Z1 chord during a held slice. The iOS ARM64 syntax checks passed with the existing C recorder warning. Physical input delivery and A10X callback timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r967/`.

### Ordinary Hotcue lift with a full command queue

R968 follows TDJ1's ordinary Hotcue lift at `0x373EC`. The handler checks the held slot and preview state. The archived dispatch replay requests a park at the exact cue in all 1,536 preview lifts. The other 10,752 press and lift sequences cover playing recalls, mismatched slots and Flux routes. All 512 Play handoff cases retain the existing source and launch when the pad lifts. These archive replays measure the command and source position. [Hotcue replay](../../tools/fidelity/arm_hotcue_recall.py) · [Play handoff replay](../../tools/fidelity/arm_hotcue_handoff.py)

The Mac fixture fills all 127 standard mixer slots before submitting the preview park through `PlaybackController.finishCueContact`. Four variants also leave a pending rate change for the peer deck. All eight baseline cases played past lift, including queued previews that became audible. The controller now submits the park through the contact release reserve. Stop and queued Play cancellation retain their own reserve. The renderer still applies accepted commands in order and checks preview ownership before parking.

All eight cases matched the unloaded queue on master and isolated headphones from the first callback. Each preview parked at the exact fractional cue, and the peer advanced by 128 frames. All 35 focused Mac cases passed, including Play handoff, queued cancellation, Stop and SuperSlicer lift. Both iOS ARM64 syntax checks passed with the existing C recorder warning. The saved-loop pad in Freeze uses a separate park command. Queue pressure on that path, an archive PCM comparison for ordinary lift and physical touch timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r968/`.

### Freeze saved-loop lift with a full command queue

R969 replays short saved-loop recall from TDJ1's slicing state through lift at `0x373EC`. With the prior voice's loop flag clear, all 64 targeted cases install the short loop and request a park at the saved cue. They cover Sync, Flux, four Quantize Size settings, two slots and two source positions. The broader replay passed 8,720 dispatch and handoff cases and 334 renderer cases. [Saved-loop replay](../../tools/fidelity/arm_stored_loop_recall.py) · [Renderer replay](../../tools/fidelity/arm_playing_hotcue_render.py)

GenErik routes this lift through `PlaybackController.parkSlicingHotcue`. The baseline deferred it behind a full mixer queue in all 16 Freeze cases. A queued voice could launch, and an audible voice could keep playing after lift. The controller and renderer now use the existing contact release reserve for this park, including when a peer rate change is still pending.

All 16 Freeze and eight ordinary Hotcue pressure cases matched both output buses from the first callback. Freeze parked at the exact fractional cue and retained both snapped loop edges. The peer played without interruption. All 71 focused Mac cases and both iOS ARM64 syntax checks passed, with the existing C recorder warning. The archive comparison uses a supplied voice flag. A capture of the first mixed callback after lift, and the live path with the prior voice's loop flag set, remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r969/`.

### Saved-loop pad replaces a held waveform slice

R970 starts with prepared deck bounds and a clear voice loop flag. TDJ1's waveform scheduler at `0x1799B0` sets the flag as it registers the stopped-deck slice. Pressing the saved pad calls voice Stop at `0x17A906`. The store at `0x17A95A` clears the flag before the pad preview starts. The standard lift at `0x373EC` stops that preview and parks the raw cue while retaining the new loop bounds.

All 32 archive cases passed across Flux, four Quantize Size settings and aligned or fractional cues. Half replace the old slice before its deadline. In the other half the archived scheduler issues a voice command before replacement. This fixture checks that command and the state through lift. It does not mix the outgoing PCM. The 256 existing archive checks also passed. [Waveform-to-pad replay](../../tools/fidelity/arm_slice_to_saved_pad.py)

GenErik transfers ownership in `ReplicaModel.pressHotcuePad` and uses `PlaybackController.parkSlicingHotcue` on lift. The 16 new Mac pressure cases cover queued synced slices and audible unsynced slices, with resident and streamed sources and Flux on and off. Lifting the old waveform finger leaves the pad in control. Lifting the pad parks the exact cue and preserves both loop edges. Master and isolated headphones match the unloaded control from the first callback, and the peer keeps playing. All 92 focused Mac cases and the iOS ARM64 Swift parse passed. The first mixed TDJ1 callback after lift and physical input timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r970/`.

### Audio tail on Freeze saved-loop lift

R971 starts the archived preview at `0x180D28`, lifts the pad at `0x373EC` and renders the outgoing voice through `0x194C40`. The held control uses the same source ramp and clock. In all 12 cases the released PCM matches the advancing control multiplied by a linear ramp with 255 audible frames at 44.1 kHz. The cases cover Flux on and off, two launch delays, and 64-, 96- and 128-frame callbacks. [Archive mixer replay](../../tools/fidelity/arm_saved_pad_lift_mix.py)

GenErik previously settled from the last dry sample over two milliseconds. All 12 focused baseline cases failed the fade comparison. A settled Freeze saved-loop preview now uses the ordinary Stop voice tail. The renderer captures the outgoing source position before it moves the cue and retains both loop edges. Queued and unsettled previews use the existing transition.

All 12 resident and streamed fade cases passed. The peak error against the advancing host control with the archived envelope was below 0.000001 of full scale. The peer advanced through all 384 frames, and its isolated headphones matched the control. All 107 focused Mac cases, 54 archive cases and both iOS ARM64 syntax checks passed. The C check retained the existing recorder warning. The measured lift uses a settled unity-rate voice and occurs away from Loop Out. Paired Key Lock and physical timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r971/`.

### Saved-loop lift at Loop Out and with Key Lock

R972 adds 36 archived fade cases to the 12 R971 controls. All 12 unity-rate Loop Out cases keep the wrap inside the 255 audible frames. All 24 settled Key Lock cases also follow the held preview through the fade, at 0.8× and 1.25×. These cases use tagged PCM in the prepared stretch cache. Each fade is sample-exact against its held archive control with the linear gain applied. [Archive mixer replay](../../tools/fidelity/arm_saved_pad_lift_mix.py)

The extended Mac fixture checks both master channels against a peer-only control and the held preview. It compares the isolated headphone PCM exactly. GenErik passed all 18 new Loop Out and settled Key Lock cases, including resident and streamed audio. All 90 focused Mac cases and the iOS ARM64 Swift parse passed.

The separate archive probe combines Key Lock with a lift just before Loop Out. At 1.25× and a 128-frame callback, the held voice wraps while the retiring voice reads past Loop Out. At 0.8× the released render is silent while its held control is audible. Both results reproduce with the retirement request aligned to the callback. Trace the cache reads before applying either result to GenErik. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r972/`.

### Key Lock cache reads when lift reaches Loop Out

R973 traces the retiring voice and cache router at a 128-frame callback boundary. At 1.25× the held voice changes its read from cache frame 52,867 to 35,280 at wrap. The retiring voice reads 128 frames at 52,867 and another 128 at 52,995. Both reads hit the stretch cache and the fade has 255 audible frames.

At 0.8× the first callback makes no source read. The instruction at `0x19692C` sets the cache cursor to 44,100. The second callback reads there instead of the held loop's cache start at 55,125. Supplying the missing stretch block makes 127 frames audible in the second callback. The first callback stays silent. All three traces align the retirement request to the callback. These replays supply prepared PCM and do not model physical audio output or cache-worker timing. [Archive cache replay](../../tools/fidelity/arm_saved_pad_lift_cache.py)

GenErik keeps the prepared Key Lock tail through the selected loop, consistent with the continuous-audio priority and the existing callback budget. Reading outside the loop would require a second stretch path with a different source history. The new Mac cases check the continuous 255-frame fade when a lift crosses Loop Out at 0.8× and 1.25×. Both buses and the parked cue pass. The greatest measured difference from the held control with linear gain was 0.00000481 of full scale. All 102 focused Mac cases, 83 archive cases and the iOS ARM64 Swift parse passed. Paired listening and A10X callback timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r973/`.

### Live Key Lock on both decks

R942 follows TDJ1 Key Lock command `0x84` from dispatcher case `0x55042` to the deck toggle at `0x186728` and voice update at `0x17C668`. The voice schedules retirement and requests a replacement cache entry. In the replayed archive profile, the deadline is 27,170 output frames after enable and 1,024 after disable. The 255-frame mixer transition ends at that deadline. Both caches contain prepared samples in this fixture. It does not measure cache-worker latency or the alternate enable profile in the disassembly. [Archive mixer replay](../../tools/fidelity/arm_key_lock_handoff.py)

GenErik's Key control submits a source change through the playback controller. The accepted renderer snapshot supplies the displayed Key Lock state. The DSP blends the pitch-preserving processor with normal playback at the current source position. The baseline let both live enables start a processor in one 64- or 128-frame callback. The two primes used 0.81–0.84 ms of host thread CPU in the failing cases.

Live enables now share the short-callback budget with scratch returns. An enable that needs a processor waits for a free callback while the source keeps advancing. The change preserves GenErik's existing immediate control response and local blend. With two simultaneous enables, the second processor starts one short callback later. The 512-frame case still starts both in the first callback. Cancelling a pending enable keeps its processor idle.

The nine Mac cases compare master and isolated headphones sample for sample with a control, and check Sync and exact source advance. They cover resident and prepared file-backed audio. All 36 focused core cases, six interface cases, 48 archive cases and iOS ARM64 syntax checks passed. A parallel regression run exhausted the shared test stream pool. All Stop cases passed in the serial run. A10X callback cost, matched stretch audio and Key Lock changes at Loop Out remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r942`.

#### Key Lock when both decks start together

R1010 starts two TDJ1 voices at `0x1791E0` on the same mixer clock. Both request their stretch-cache entries before the first callback. With prepared entries, both first become audible one sample after the callback begins. All 12 native cases cover 96 and 150 BPM, 64-, 128- and 512-frame callbacks and both command orders. The archive fixture does not time the cache worker.

GenErik's ordinary Play path bypassed the short-callback limit for Key Lock starts. In four 64- and 128-frame baseline cases, the two primes used a combined 0.75 to 0.87 ms of Mac thread CPU in one callback. Recording was active in half of those cases. Play now marks the processor as pending after it accepts the start. That sends the rebuild through the existing limit.

Both decks still start and advance together. With 64- or 128-frame callbacks, the second deck uses varispeed at the requested tempo for the first callback. Its Key Lock processor starts in the next callback. At 512 frames both processors can start together. The Mac fixture compares master and isolated headphone output with a control that enables the second processor on that same callback. It also checks the recording frame count.

The single primes used 0.37 to 0.42 ms of Mac thread CPU per short callback. The nine start cases cover resident and streamed sources and active recording. All 95 focused Mac cases passed. The 16 archive handoff regressions matched their prior results, and 12 archive recording checks passed. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Physical callback timing and paired music remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1010`. [Archive voice replay](../../tools/fidelity/arm_dual_key_lock_play.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Key Lock after simultaneous waveform drops

R1011 runs two ordinary TDJ1 seeks through `0x1806F4` and the voice mixer at `0x194C40`. With both decks playing from prepared Key Lock caches, each seek requests unity-cache PCM at the destination and 255 frames before it. Both replacements become audible one sample after the callback starts. Both outgoing voices remain audible through sample 254. All 12 tagged cases stay continuous across both command orders, two tempos and three callback sizes. The replay supplies the resolved source positions.

GenErik's waveform release sends a source drop through `PlaybackController.dropWaveform`. Both render commands preserve their exact fractional landing positions. In four short-callback baseline cases the two processor rebuilds consumed 0.77 to 0.85 ms of Mac thread CPU in one callback.

Live waveform drops now use the existing Key Lock rebuild limit. Both decks land at their requested frame on acceptance. At 64 and 128 frames, the second deck keeps playing at the requested tempo through one bypass callback. Its processor starts in the next callback. The test compares master and isolated Cue sample for sample with a control that stages the second rebuild.

All 79 distinct Mac cases and 346 archive regressions passed. In the focused rerun, the short callbacks each spent 0.41 to 0.44 ms of Mac thread CPU on one rebuild. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Physical touch timing, A10X callback cost and paired music remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1011`. [Archive seek replay](../../tools/fidelity/arm_dual_key_lock_seek.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Key Lock at simultaneous scheduled jumps

R1012 runs TDJ1's Overview source and clock selection at `0x1808FE` and `0x4D8F0`, then passes both results through the deck scheduler at `0x181338`. Both replacements are installed for the same bar. They request the prepared stretch cache for their own tempo ratios. All 12 native cases begin replacement audio 254 samples before the scheduled beat. The outgoing voices remain audible through the sample before the beat. The cases cover both command orders, two tempos and three callback sizes.

GenErik's normal quantized jumps and Overview jumps used both Key Lock rebuilds in the callback containing the cut. The four short baseline cases used 0.76 to 0.81 ms of Mac thread CPU for the two rebuilds. The renderer now applies the existing rebuild limit when an ordinary queued jump reaches its deadline.

Both decks enter the requested source position at the original beat and keep advancing at the requested tempo. The second deck uses varispeed through the rest of a 64- or 128-frame callback. Its Key Lock processor starts in the next callback. The host fixture compares master and isolated Cue with a control that enables the second processor on the same callback.

All 48 distinct Mac cases and 39 archive regressions passed. The focused run places the cut at callback start or 17 samples inside it. Both buses match the staged control sample for sample. Each short callback spent 0.36 to 0.42 ms of thread CPU on one rebuild. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Paired music and physical timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1012`. [Archive jump replay](../../tools/fidelity/arm_dual_key_lock_stripe_jump.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

### Key Lock during a full mixer command queue

R981 fills the 127 standard render slots while both decks play. Deck A is synced at 1.25× on master. Deck B is isolated in the headphones. The fixture sends one or two Key Lock presses through the controller and checks the requested state, the renderer and the displayed control. All four resident baseline cases reject each press when the queue is full.

Key Lock now uses the existing transport retry queue. A second press before delivery replaces the first request for that deck. The display follows the renderer's accepted state. All eight resident and file-backed cases pass. Both decks advance by the expected source frames. Deck B's isolated headphone PCM stays sample-exact and Deck A stays audible on master. All 28 focused Mac cases and the iOS ARM64 Swift parse passed.

The TDJ1 replay follows the deck toggle at `0x186728` and the voice update at `0x17C668`. The selected archive profile schedules the handoff 27,170 frames after enable and 1,024 after disable at 44.1 kHz. All 16 tagged archive renders passed, including eight with a loop. GenErik keeps its existing blend timing and short-callback budget. The archive supplies prepared audio. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r981`. [Archive replay](../../tools/fidelity/arm_key_lock_handoff.py)

### Live Key Lock transition on stereo music

R994 feeds identical stereo PCM into the archived Key Lock cache and GenErik's production transport. TDJ1 runs its own stretch cache, toggle and voice mixer at `0x194C40`. GenErik renders the master and an independent headphone cue through the existing mixer. Each engine has a separate control that continues playback without the toggle. At the command, the two source cursors agree within 0.6 source frames. The fixture uses prepared archive PCM and resident GenErik PCM.

All 16 pairs use two music excerpts, 128-frame callbacks, 0.8× and 1.25×, Key Lock on and off, and either ordinary playback or a one-beat loop. In the first 256 samples after the command, the TDJ1 renders match their held controls. GenErik changes the audio in that first window. Its level change ranges from −2.41 to +0.51 dB against the held controls. In the 255-frame archive mixer fade, TDJ1's level change ranges from −6.01 to +0.50 dB. These ranges use different response times and program material at each window.

TDJ1's first sample change occurs 26,915 output frames after enable and 769 after disable. GenErik's first sample changes at the command frame. Both renders stayed audible from the toggle through the end of the capture. The GenErik headphone cue stayed sample-exact throughout. All 16 tagged archive regressions also passed. GenErik keeps its immediate blend. Paired listening, physical timing and the analogous live Sync and Stutter mixes remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r994`. [Paired replay](../../tools/fidelity/compare_key_lock_toggle.py)

### Live Key Lock changes at Loop Out

R943 starts a loop through TDJ1's voice entry at `0x179638` and toggles Key Lock through `0x17C668`. The replacement keeps the source loop bounds and converts them to the destination cache rate. It requests both its projected entry and Loop In. In some cases the projected entry lies past Loop Out. The replacement resets its cursor to Loop In, and the outgoing voice covers the wait. All eight tagged loop renders stayed audible. The cases use 64- and 128-frame callbacks at 44.1 kHz and playback rates of 0.8× and 1.25×. [Archive replay](../../tools/fidelity/arm_key_lock_handoff.py)

The GenErik baseline disabled loop seam smoothing as soon as the stretch processor contributed any audio. A loop wrap during the Key Lock blend could still contain a large step from the raw source. GenErik now applies its existing two-millisecond smoothing during the blend. Fully stretched playback keeps its own seam handling. The Key Lock command keeps its existing timing.

The eight Mac cases use a source with a sharp edge to expose the gap. The baseline jump at the wrap measured 0.118–0.177 of full scale. After the fix the boundary samples matched exactly, and the largest step during smoothing was 0.0056 of full scale. The loop and Sync stayed active, both source positions advanced as expected, and the isolated peer cue matched its control sample for sample. Prepared file-backed audio matched the measured steps of resident audio and reported no continuity failure.

All 59 focused Mac cases and the iOS ARM64 syntax checks passed. The eight unlooped Key Lock, ten Stop mixer and 1,536 prepared-loop archive regressions also passed. The archive mixer fixture uses tagged cache samples. Matched music output and physical A10X evidence remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r943`.

### Recording when the writer falls behind

R944 runs the TDJ1 output mixer at `0x16EA80`, the pre-speaker capture entry at `0x1901BE` and the cache copy at `0x18BE58`. The fixture withholds the next writer chunk. TDJ1 copies the prefix that fits and queues the completed chunk. The missing chunk leaves the recorder's callback position unchanged. Master and headphone PCM match the control in all six cases. [Archive backpressure replay](../../tools/fidelity/arm_recording_backpressure.py)

GenErik previously discarded the entire overflow callback, even when part of it fit. It could accept later audio after the writer freed space. The renderer now captures the available prefix and closes capture at the first lost frame. The writer joins any accepted copy, drains the ring and keeps the incomplete AIFF as a contiguous take. The existing controller reports overflow and leaves both decks playing.

The native host probe ran 2,048 two-deck renders per mode with Key Lock active and 128-frame callbacks at 44.1 kHz. Master and isolated headphone samples matched across all three modes. Median thread CPU time was 34.85 µs with recording off, 35.00 µs with recording on and 34.88 µs during overflow. This measures the renderer on the Mac. Sustained file I/O, physical Z1 output and A10X callback headroom remain open.

All 53 core cases and four focused recording workflow cases passed. The FX-tail test now compares the file against the pre-speaker mix. The supplementary interface run was stopped during saved-set analysis. The archive also passed 132 output and clipping settings and 54,986 PCM16 comparisons. The iOS ARM64 syntax checks and native stop, wrap and overflow probe passed. The native probe used address and undefined behaviour sanitizers. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r944`.

### Recording Stop while the writer waits

R984 calls the TDJ1 recorder Stop entry at `0x18EB84`. The setter at `0x18DAF0` sets a stop flag. The capture path at `0x18D946` writes the next callback, then clears the capture gate at `0x18DAB4`. The following callback adds no samples. The three cases use 64, 128 and 512 output frames at 44.1 kHz. Master and isolated headphones match the uninterrupted mix throughout. [Archive replay](../../tools/fidelity/arm_recording_backpressure.py)

The GenErik fixture fills the 127 standard mixer slots and suspends the AIFF writer. It stops capture after a partial block, then renders three further callbacks while the writer remains held. GenErik closes the gate when Stop requests finalisation. The stereo AIFF retains the exact captured prefix. Master, isolated Cue and both deck positions match the uninterrupted control from the first callback after Stop. This check starts with active capture. All 12 focused Mac cases, 153 archive cases and the iOS ARM64 Swift parse passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r984`.

### Stop during recording startup

R985 holds file startup after the recording ring has opened but before the interface publishes the recorder. The Mac fixture records 128 frames and requests Stop, then renders three callbacks from both decks while startup remains held. The baseline adds those callbacks to the take and saves 512 frames.

GenErik now arms capture before it starts the file worker. The worker can open capture only while the arm is present. Stop clears either an open gate or an arm for a pending start. It leaves an accepted copy for the writer to join. The change keeps file creation and capture storage preparation on the worker. A cancelled start with no audio leaves no empty take.

The Mac take contains exactly 128 stereo frames. Both deck playheads advance, and master and isolated Cue remain sample-exact against the output before Stop. A native probe passes 2,000 concurrent start and Stop cases with AddressSanitizer and UndefinedBehaviorSanitizer, then opens a new take. All 14 focused Mac cases and both iOS ARM64 syntax checks passed.

The TDJ1 Stop replay at `0x18EB84` includes one final callback during active capture. GenErik keeps the immediate cutoff from R984, including during startup. The archive replay covers active capture and does not stage the file worker during startup. All 153 archive capture and routing cases and 54,986 PCM16 sample comparisons passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r985`. [Archive replay](../../tools/fidelity/arm_recording_backpressure.py)

### Original Z1 output identity during recovery

R945 compares TDJ1's route listener at `0x2978F0`, the interruption handler at `0x29AEBA` and the output mixer at `0x16EA80`. The route listener forwards the system event. The mixer keeps stereo master and stereo headphones on four buffers. Its two-buffer path supplies separate mono feeds. Its one-buffer path carries mono master and excludes the cue. Twelve archive sequences switch among these paths and restore the same four-channel output. This replay covers the software mixer and interruption decision. Physical USB route changes remain open. [Archive output replay](../../tools/fidelity/arm_output_buses.py)

GenErik's baseline tried to restart on a replacement four-channel interface in all four host cases. This included another Z1 with the same name and a different port ID. GenErik now tracks the active original Z1 port. A replacement keeps transport parked until Play authorises output. The interruption-end path checks the visible output before requesting a restart. The prepared graph checks the port again immediately before start so source preparation can finish without opening a stale route.

The host fixture sends the replacement during a route event or on interruption end. It checks both source positions, the master clock and playback state. An offline render from the held transport matches the master and isolated headphone control sample for sample. The layout check maps the original Z1's rear pair to channels 1–2 and its headphones to 3–4.

All 54 focused Mac cases, 214 archive cases and the iOS ARM64 Swift parse passed. The archive PCM16 conversion also passed 54,986 sample comparisons. Physical reconnect, audio and timing checks remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r945`.

### Original Z1 mixer calibration

R949 replays the original TDJ1 Z1 accessory handler at `0x16AC24`. It reads calibration replies D0 through D2 at `0x16ADA4` and normalises each input at `0x16BD74`. The 14 controls reach their limits 16 counts inside the calibrated endpoints. Detented knobs return the centre value within 32 counts on either side of the calibrated centre. TDJ1 suppresses repeat updates inside these ranges. [ARM replay](../../tools/fidelity/arm_z1_mixer_calibration.py)

GenErik previously used full-range conversion for every control except the crossfader. The host baseline reported a nonzero channel volume inside the lower stop and sent updates within the EQ detent. It also rejected a missing crossfader calibration. The native accessory mapper now reads all three calibration replies. Missing words use the default range or centre observed in TDJ1. The Mac HID and bridge paths keep their existing mapping.

Both mappers agreed on all 8,192 reports, 114,688 exact analogue positions and 95,196 updates. All 20 focused Mac cases and the iOS ARM64 Swift parse passed. The two-deck render muted Deck A at the channel stop. Deck A stayed audible in isolation in the headphones through a crossfader move that silenced the master.

The replay covers calibration, report parsing and analogue dispatch. The mixer still uses GenErik's current gain and filter curves. Physical control feel, audio device timing and the archive's downstream mixer mappings remain separate checks. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r949`.

### Original Z1 Cue Mix and filter modes

R950 follows the original Z1 Cue Mix callback at `0x15BA42` into the output blend. The calibrated value reaches the renderer unchanged. At centre, the headphones receive both feeds at full gain. At either end, only the selected feed remains. The separate master output keeps its level in all five archive renders. [ARM replay](../../tools/fidelity/arm_z1_filter_and_cue.py)

The filter knob callback at `0x15B21A` sends the cutoff without changing filter enable. In FX mode it sends the amount to the selected effect instead. The button handler at `0x15B074` toggles the active mode and bypasses the other mode. A MODE press with the ON button bypasses the mode it leaves and applies the current knob position to both controls. The archive fixture supplies the deck's selected effect and mode state.

The GenErik baseline left the old filter or effect active and kept the old cutoff through a mode switch. Both deck cases failed. The native Z1 path now applies the current knob value, bypasses the old mode and preserves touch resonance and effect Y. The regular ON button disables the other mode. The test also checks rapid ON presses with a full command queue and the unaffected companion deck.

The Cue Mix render uses independent master and cue signals. The first host fixture assumed unity monitor gain. The final fixture sets both output gains and checks the headphone blend against the isolated feed levels. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r950`.

All 25 focused Mac cases and the iOS ARM64 Swift parse passed. The archive passed 16,384 knob positions, eight ON press and release sequences, four mode switches and five stereo Cue Mix renders. The 8,192 paired calibration reports and 141 archive output regressions also passed. Physical Z1 and touchscreen timing, paired effect audio and A10X callback cost remain open.

### Original Z1 trim, EQ and faders

R951 follows the original Z1 trim callbacks into the command builder at `0x15C752`. It sends twice the calibrated position, from zero to 2× gain. The archive's deck stage applies that gain to both channels before the effects. The volume and crossfader callbacks retain the existing mixer mappings. [ARM replay](../../tools/fidelity/arm_z1_eq_and_faders.py)

GenErik's baseline sent 0.25× gain at the lower trim stop and 4× at the upper stop. The native path now uses the archive's linear trim range. The Mac HID and bridge mappings retain their existing range.

The archive EQ builder at `0x15CAA4` sends Low, High and Mid together. GenErik's baseline used two queue entries for two bands from one report. It now submits one update per deck. The update keeps a touchscreen value if its hardware knob did not move. The Mac fixture reserves one command slot and checks both decks and a touched Mid band.

The archive replay passed 45,056 mixer messages and ten stereo trim renders. The paired calibration replay retained all 114,688 exact positions across 8,192 reports. The related archive deck checks passed 63 trim sweeps and 27 EQ renders. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r951`.

All 43 focused Mac cases and the iOS ARM64 Swift parse passed. Both trim stops produced exact silence in master and isolated cue when each deck reached zero. The master gain matched at all five positions. The cue gain matched within 0.000000060 of full scale after allowance for float rounding. Physical control response and A10X timing remain open.

### Original Z1 headphone Cue under load

R952 runs both original Z1 Cue callbacks into their message builder at `0x15C262`. An unshifted press sends the deck ID and a Cue toggle. Release sends no message. MODE plus Cue sends a separate transport command. The toggle handler reads the current deck selection at `0x5DA62`, then inverts it through the existing cue setter. The replay supplies the resolved deck and stops before the UI update. [ARM replay](../../tools/fidelity/arm_z1_headphone_cue.py)

The archive replay passed 96 sequences across both decks, both starting states and three callback sizes. It checks consecutive presses, interleaved absolute selections and the isolated cue signal. The master remained steady and the companion deck's cue stayed selected.

GenErik's baseline used the last displayed cue state to choose an absolute value. With the acknowledgement queue full, it lost a toggle in all four host cases. The renderer now resolves the toggle against the current cue target. Both touchscreen buttons and the Z1 submit this command. If the input queue fills, pending toggles compose in order with explicit selections for the same deck. Two pending toggles cancel each other.

The Mac fixture starts both decks with distinct stereo signals. It checks two Z1 presses and an explicit cue selection followed by a Z1 press. A second fixture varies the starting selection and the order of pending commands. The fixed master and isolated headphone PCM matched the control sample for sample in all four cases.

All 45 focused Mac cases and the iOS ARM64 Swift and C syntax checks passed. The 48 archive regressions confirmed the existing cue ramp. Physical Z1 delivery, paired audio and A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r952`.

### Original Z1 input bursts

R953 runs 28 complete reports through the archived Z1 stream entry at `0x16ABAC`. The legacy reader preserves all crossfader positions and six button edges when the reports arrive together. The length-prefixed reader preserves them on separate reads but repeats the first packet on a combined read. GenErik keeps its decoder that retains and separates both frame formats. [ARM replay](../../tools/fidelity/arm_z1_input_batch.py)

GenErik decodes and submits each report in order. It publishes the resulting playback and display state at the end of a read. A transport action or filter button that reads existing mixer state can publish earlier. The read remains bounded at 1,024 bytes.

The baseline ran 28 full refreshes for mixer changes in one read. The fixture moves the crossfader, channel volume and Low EQ while it presses both Cue buttons. A prior touchscreen Mid EQ adjustment remains in the mix. The decoder and the mixer fixture check both wire formats, then compare master and headphone audio with serial delivery. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r953`.

The stopped waveform test sends a Z1 Play chord in a batch. Its earlier 4,096-frame render ended inside a silent part of the fixture. A single larger offline render also stayed silent. The final fixture renders 128-frame callbacks through the next click. It verifies audible output and the exact parked start with Sync on and off.

The mixer fixture passed with one refresh per read in both wire formats. Master and headphones matched serial delivery sample for sample. All 48 focused Mac cases, the archive burst replay and the iOS ARM64 Swift parse passed. Physical input timing and A10X callback cost remain open.

### Original Z1 output callback capacity

R954 traces the silent large render from R953 to the prepared stream bound. The file decoder reserves for a 4,096-frame host callback when no larger route limit has been set. A request for 8,192 frames at that bound returns silence without advancing either deck or the master clock. Preparing for the new route limit is part of normal audio graph setup.

The native callback previously reported that rejected buffer as audible. The direct Mac probe reproduces this with two and four output channels. GenErik now marks the rejected buffer silent. Calls within the prepared limit still use the same render path.

Two archived setup paths pass 4,096 to `AudioUnitSetProperty` for the maximum frames per slice. The archive also passed 141 software output checks across the four-buffer master and headphone mixer and its two- and one-buffer modes. These checks cover setup and the software mixer. Physical route timing and the archive's silence flag remain open. [Archive setup replay](../../tools/fidelity/arm_output_callback_bound.py)

The Mac fixture resizes the prepared limit while both streamed decks are active. The first 8,192-frame rejection leaves both decks parked. The same request after preparation advances them by exactly 8,192 frames. Master and isolated headphone PCM match the resident reference sample for sample, with the same stream pool size and no continuity failures. All 14 Mac cases and the iOS ARM64 syntax checks passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r954`.

### Original Z1 recovery after an empty route report

R955 replays the TDJ1 interruption listener at `0x297BAC` and its RemoteIO handler at `0x29AEBA`. All 64 states matched the earlier replay. TDJ1 activates and starts a stopped output unit on interruption end when the engine is active and session activation succeeds. The 141 output mixer checks include the return from mono fallback to separate stereo master and headphones. The archive fixtures supply session results and output buffers. They cannot establish when iPadOS reports an empty route. [Archive interruption replay](../../tools/fidelity/arm_output_interruption.py) · [Archive mixer replay](../../tools/fidelity/arm_output_buses.py)

In two Mac baseline cases, an empty route report during an interruption cancelled automatic recovery. Both cases ended with the same Z1 and permission to resume. The controller now keeps the Z1 port ID when a configuration change or a route event without a disconnect reports an empty output list during the interruption. On interruption end, it checks the current route before it requests a restart. A replacement port, speaker fallback, missing output, denied resume or explicit disconnect still requires Play.

All 65 focused Mac cases passed, including the 12 interruption cases. Both decks stayed at their saved source frames and kept the same master beat until the interruption ended. On the two paths that resumed, the first 128 frames of master and isolated headphones matched the uninterrupted host control sample for sample. The iOS ARM64 Swift parse passed. Physical notification order and the first audible frame on a Z1 remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r955`.

### Original Z1 disconnect while its port is still listed

R980 sends an explicit disconnect to the GenErik controller while the output list still contains the same original Z1 port. One Mac case sends it during playback. The other sends it during an interruption, then grants permission to resume. Both baseline cases request a restart without Play. A further configuration event can repeat the request.

The controller now requires Play after an explicit disconnect if the previous output was the original Z1. Both cases hold the exact deck positions and master beat. A later configuration event leaves them parked. A direct render from that saved state matches the uninterrupted master and isolated headphone buses sample for sample. The host supplies the event order and port list.

The archive comparison covers the route listener at `0x2978F0` and interruption recovery at `0x29AEBA`. All 64 interruption states, 141 output mixer cases, 30 focused Mac cases and the iOS ARM64 Swift parse passed. The GenErik hold follows the project's existing output consent rule. The order of physical USB notifications remains open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r980`. [Archive interruption replay](../../tools/fidelity/arm_output_interruption.py) · [Archive mixer replay](../../tools/fidelity/arm_output_buses.py)

### Original Z1 replacement first reported at interruption end

R987 follows the TDJ1 route listener at `0x2978F0` and interruption handler at `0x29AEBA`. The route listener forwards the route event. In the interruption replay, an end event leaves a running output unit alone and can restart a stopped unit. The replay provides the session state and does not model a USB port replacement. GenErik keeps its Play consent rule for a changed Z1 port.

The host baseline detects both replacement ports but leaves output recovery inactive if interruption end is the first notification. The handler now uses the existing suspend and graph disposal path when that notification reports a changed Z1. A same-port end leaves normal recovery in place.

The host cases cover another Z1, another split interface, speaker fallback and a disconnect with the old port still listed. The held decks retain both source positions and the master beat. A subsequent configuration event cannot restart output. The next offline master and isolated headphone samples match the uninterrupted control.

All 40 focused Mac cases, 64 archive interruption cases, 141 archive mixer checks and the iOS ARM64 Swift parse passed. Physical route delivery and output timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r987`.

### Master and recording continuity across a Z1 output rebuild

R956 pairs the archived interruption decision at `0x297BAC` and `0x29AEBA` with the mixer at `0x16EA80`, the recording tap at `0x1901BE` and the cache copy at `0x18BE58`. In three checks at 64, 128 and 512 frames, the second tagged block followed the first in the same capture buffer. Master attenuation did not affect the recording, and independent cue audio stayed in the headphones. The interruption decision runs in a separate fixture. The replay supplies the next callback and does not model the operating system's route change. [Archive recording replay](../../tools/fidelity/arm_recording_backpressure.py)

The GenErik baseline kept the take and cue intact, but its output node reset the speaker compressor on rebuild. Peak error against uninterrupted master output was 0.0745–0.0773 of full scale across four Mac cases. The compressor envelope now belongs to the transport and runs under its existing render guard. It still processes only the speaker master after recording and monitoring use their samples.

The final native callback tests at 44.1 and 48 kHz compare the first 512 resumed frames. Master, cue and the finished AIFF match the uninterrupted control sample for sample, with either an enabled compressor or bypass selected at recovery. A callback on the closed source writes no samples and advances neither deck. The steady-state callback probe kept the same four-channel output hash across 2,048 blocks per revision while recording. Median Mac thread CPU time was 38.25 µs before and 38.13 µs after.

All 36 focused Mac cases, 214 archive interruption and mixer checks, and 54,986 archived PCM16 comparisons passed. The standalone compressor checks passed at 44.1, 48 and 96 kHz. The iOS ARM64 syntax checks passed with the existing loop-recorder conversion warning. Physical route timing and A10X callback cost remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r956`.

### UIKit cancellation of waveform contacts

R946 runs the archived `EAGLView` cancellation entry at `0x3C7820` and the touch-end handler at `0x3C7534`. Cancellation forwards the same contact set to the end handler. The handler accepts both ended and cancelled UIKit phases. It sends one release per supplied contact and calls its final cleanup only when the event has no surviving contacts. The replay passed all twelve cases with one to three contacts. [Archive touch replay](../../tools/fidelity/arm_waveform_cancelled_contacts.py)

GenErik previously cancelled the full waveform surface when UIKit cancelled one or more owned touches. The host baseline dropped the surviving SuperSlicer contact on both resident and streamed tracks. The waveform now sends only the supplied cancellations through its existing lift path. A surviving slice can take over, and a moved loop can finish on lift. App-driven cancellation still uses its existing cleanup when the layout, input gate or scene changes.

The six new Mac cases cover resident and file-backed playback, a crossfader kept under the other hand, both loop touch-ending variants and a surviving SuperSlicer finger. The peer headphone audio matched an uninterrupted control sample for sample. Thirteen related Mac cases and the iOS ARM64 Swift parse passed. The archive also passed 48 Slice ownership cases, 288 SuperSlicer row cases, 72 grid joins and two first-lift checks. Physical UIKit delivery and A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r946`.

### Overview stripe release after UIKit cancellation

R947 applies the archived `EAGLView` release rule to the overview stripe. The archive's cancellation entry forwards the affected touch set to its touch-end handler. The stripe and Freeze replays verify the downstream release and pinch handoff separately. [Touch dispatch replay](../../tools/fidelity/arm_waveform_cancelled_contacts.py) · [Stripe pinch replay](../../tools/fidelity/arm_frozen_stripe_pinch.py)

The GenErik baseline rolled back the stripe on UIKit cancellation. Play then used the old cue on a stopped deck. On a playing deck the pinch zoom reverted and the surviving contact lost its pan. GenErik now routes only the affected UIKit contacts through the stripe's existing lift path. App-driven cancellation still restores the saved viewport and zoom.

The stopped case sends Play immediately after the contact ends. It checks that the final touch coordinate becomes the playback cue, including when the file still needs preparation. The playing cases check either pinch finger lifting, a pan with the survivor, a detailed-waveform tap at the retained preview and follow when the queued jump lands. Both use resident and file-backed tracks. Physical UIKit delivery remains open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r947`.

All 608 archive and paired cases passed, including 560 stripe jump timing comparisons. All 29 focused Mac cases passed, including the six new cases. The iOS ARM64 Swift parse passed.

### EQ drawer release after UIKit cancellation

R957 follows the archived cancellation entry at `0x3C7820` to touch release at `0x3C7534`. The EQ pane at `0x94F9C` looks up the ending contact and calls its fader at `0x3B7920`. The fader removes the contact and recomputes the value from the surviving finger. Twelve archived EQ pane and fader cases passed with either lift order and another band held or free. The fixture supplies fader geometry at the coordinate conversion call and observes the outgoing value. [Archive EQ contact replay](../../tools/fidelity/arm_eq_contact_release.py) · [Archive touch dispatch replay](../../tools/fidelity/arm_waveform_cancelled_contacts.py)

The GenErik baseline cleared both fingers on the same vertical fader when UIKit cancelled one. The surviving finger's next move was lost in both host cases. Cancelling the primary finger also restored the wrong value at release. Vertical EQ and channel Volume faders now use the same per-contact release policy as the waveform and filter surfaces. A drawer closure or input gate still cancels the complete gesture.

The two Mac cases run the EQ gesture on Deck A while both decks play. They move a loop on A and supply original Z1 crossfader and Deck B Cue reports. The surviving finger keeps control in both lift orders. The renderer and display agree at the end. The loop bounds and both output buses match the ordinary lift control, and the isolated cue stays audible. Physical UIKit delivery and A10X touch timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r957`.

All 42 focused Mac cases, 585 archive checks and the iOS ARM64 Swift parse passed. The archive regressions cover touch dispatch, the EQ renderer, Cue and crossfader gain.

### EQ drawer handoff after an original Z1 knob move

R986 replays the EQ pane release at `0x94F9C` and the fader update at `0x3B7920`. TDJ1 sends the surviving finger's target even when both fingers have the same position. The replay supplies touch geometry and captures the outgoing value. The separate Z1 replay runs both decks' original EQ message builders at `0x15BC6C` through `0x15BF46`. These fixtures do not run UIKit and the USB accessory together. [Archive EQ contact replay](../../tools/fidelity/arm_eq_contact_release.py) · [Archive Z1 mixer replay](../../tools/fidelity/arm_z1_eq_and_faders.py)

The Mac fixture sends an original Z1 mid and low EQ report while two fingers hold the mid band at unity. The baseline leaves mid EQ at the hardware value on either lift order, with room in the renderer queue or with all 127 standard slots full. When the touch targets match, the vertical fader now compares the survivor's target with the latest accepted mixer value before it skips the update. It uses the existing mixer submission path. The survivor restores mid EQ, the Z1 low EQ stays applied, and the other deck's EQ stays unchanged. A new Z1 move before the final lift stays applied.

All 54 focused Mac cases, 24 archived EQ releases, 45,056 archived Z1 mixer messages and ten archived stereo trim renders passed. The iOS ARM64 Swift parse passed. Physical contact and accessory delivery remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r986`.

### iPad crossfader contact handoff and final lift

R958 replays TDJ1 crossfader movement at `0xFA980` and release at `0xFAAF8`. An older contact's move updates its stored coordinate. The newest contact sends the mixer target. Release removes the named contact and uses `0xFA640` to map the last surviving coordinate. The final lift sends no target, regardless of its coordinate. All 12 cases passed in both orientations with admitted contacts and supplied strip geometry. Initial hit testing, the close-contact gesture and exact motion gain remain outside this replay. [Archive crossfader contacts](../../tools/fidelity/arm_crossfader_contacts.py)

The GenErik baseline kept the first contact in control. Ordinary final lift could also overwrite an original Z1 change with the ending finger's coordinate. The iPad session now tracks each contact's travel and position, gives control to the newest contact, and returns to the last survivor on lift. UIKit cancellation uses the same release path. The final lift leaves the last mixer setting in place. The iPad keeps its existing touch travel and fader response.

The host fixture covers either lift order with ordinary or cancelled touches. It checks the renderer and display after each contact update. The final lift follows a newer original Z1 report while Deck B plays in the isolated headphone cue. The master and headphones match the hardware-only control at that callback. Physical touch and controller delivery timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r958`.

All 22 focused Mac cases, 558 archive checks and the iOS ARM64 Swift parse passed. The archive checks cover touch dispatch, crossfader contact movement and release, crossfader gains and Cue.

### iPad crossfader motion after a Z1 adjustment

R959 runs the TDJ1 drag routine at `0xFA980` with two strip lengths and both directions. It adds the latest coordinate change to the fader setting. The signed centre band is ±0.08. Inside it, the routine keeps the fader centred and accumulates movement. At an endpoint, reversal takes effect on the next step. The replay feeds the displayed fader value back into the routine and supplies the controller change at that boundary. It covers 88 drag steps. [Archive crossfader replay](../../tools/fidelity/arm_crossfader_contacts.py)

The GenErik baseline sent the finger's absolute position on every move. In both host cases, it moved before the centre detent released and replaced a newer Z1 setting with the touch coordinate. The corrected iPad session adds the movement to the latest accepted fader target. It keeps the same visible travel and uses the archive's centre band. If a new controller setting arrives, the next drag step starts from that setting. Touch-down geometry and hit testing retain the app's existing behavior.

The new host test covers an idle and a full native command queue. The first three points stay centred and the fourth leaves the detent. With a Z1 report awaiting the renderer, the next two-point drag advances from that report. The renderer and display agree after processing the queue, and the final lift leaves the new setting in place. Physical touch feel, initial TDJ1 hit testing and the close-contact gesture remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r959`.

All 44 focused Mac cases, 646 archive checks and the iOS ARM64 Swift parse passed. The related checks cover contact handoff, output gain, isolated cue, waveform cancellation and EQ input under queue pressure.

### iPad crossfader thumb grab and close recontact

R960 runs the archived touch-down entry at `0xFA768` with supplied thumb geometry and time. The first contact arms movement only when its distance along the strip is less than 22 points from the thumb. That contact sends no target until it moves. A missed contact stays available for the next touch after lift. A second touch less than 22 points away and less than 245 ms after the miss sends a direct target through `0xFA640`. The replay verifies both boundaries and the direct target. [Archive crossfader replay](../../tools/fidelity/arm_crossfader_contacts.py)

The GenErik baseline treated touch-down anywhere as an immediate fader move. It failed all ten focused host cases. The iPad now uses the displayed thumb to admit a drag and the newest accepted mixer setting as the drag baseline. A missed contact stays silent on motion and lift. The close recontact and surviving-contact handoff use the archive's direct position curve over GenErik's existing travel. Physical delivery and touch feel remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r960`.

All 32 focused Mac cases, 663 archive checks and the iOS ARM64 Swift parse passed. The Mac run covers both admission boundaries, contact handoff, the Z1 change during drag, and headphone isolation. The streamed waveform and loop regressions also passed.

### Original Z1 Stop during a held waveform slice

R961 extends the archived Play and lift replay. The Play decision at `0x4CED8` can promote a held slice to playback. Stop at `0x1806EC` and its update at `0x181928` clear the voice and leave the waveform contact registered. A move in the same column sends no request. Moving into another column sends a fresh audition for the next quarter beat. Lift before that deadline clears the request. All eight new archive cases passed with Flux on and off and with Stop before and after the original slice enters. [Archive slice replay](../../tools/fidelity/arm_waveform_slice_play_handoff.py)

The new Mac fixture sends decoded original Z1 MODE and Cue reports through `ReplicaModel.receiveZ1Reports`. `PlaybackController.play` sends the transport decision to the renderer. `WaveformGestureSession` keeps the selected column until the move or lift. The eight cases match the archive's requests and deadlines with the existing GenErik source. After Stop, and after lift cancels the new request, Deck B continues advancing. Its master samples match the settled control block and Deck A's isolated headphone cue stays silent. Physical timing and a changed-column audition with a cold source remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r961`.

All 27 focused Mac cases, 192 archive slice and Cue checks, and the iOS ARM64 Swift parse passed. The streamed regression covers Play takeover and release. The Z1 framing replay also passed its established checks.

### Cold slice re-entry after original Z1 Stop

R962 runs the archived re-entry through the slice dispatcher at `0x17B118`. Four new replay cases hold across the next quarter beat. Each sends no voice read before the deadline and sends one read at the changed column on the boundary. Both Flux settings and both original Stop timings pass. The archived fixture establishes the voice request and deadline with supplied source data. [Archive slice replay](../../tools/fidelity/arm_waveform_slice_play_handoff.py)

The Mac fixture uses a file-backed track and moves the held finger from the first column to the slice at 12 seconds after original Z1 Stop. It verifies an outstanding preparation request and no pending renderer jump before the worker runs. A held contact arms the same quarter-beat deadline and produces headphone audio on entry. Lift during preparation cancels the pending jump and keeps the cue silent through the deadline. Deck B master samples match the settled control throughout both cases. The file-backed renderer reports no preparation or continuity failure.

The checks use the existing production paths. The hold fixture lets preparation finish before the deadline. Archive cache-worker timing after a missed deadline and paired physical A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r962`.

All 19 focused Mac cases, 196 archive slice and Cue checks, and the iOS ARM64 Swift parse passed. Both established Z1 framing checks also ran. The related Mac cases cover resident Stop re-entry, streamed Play promotion and queued cancellation under pressure.

### Cold slice re-entry after the quarter beat

R963 captures the TDJ1 slice command after Play, Stop and a move into another column. The dispatcher at `0x17B118` sends it to the voice setup at `0x18F24A`. The command carries output frame 322,411 and source frame 55,125 at 44.1 kHz. Setup requests the first source read at 54,870 and schedules the voice 255 frames before the output deadline.

The standalone mixer probe at `0x194C40` did not reproduce audible output with the supplied cache. It needed a supplied voice state flag before the source cursor advanced. The replay needs the live slice voice state and a working ready-cache control before it can establish the late onset or compare sample output. The separate scratch-return control produced tagged PCM. Its timing applies to scratch return.

GenErik's `PlaybackController` prepares the selected slice before sending its touch command. The renderer calculates the quarter beat when it accepts that command. The Mac fixture crosses the first deadline by 256 frames before it lets preparation submit. A held contact starts at the following quarter beat from the selected slice. Lift before admission cancels the audition. Both cases keep Deck B master sample-exact, with Deck A isolated on headphones. The same fixture covers on-time preparation and early lift.

All 23 focused Mac cases and the iOS ARM64 Swift parse passed. The established archive regressions passed 100 slice comparisons and five mixed scratch returns. The check uses the existing production code. The host source, logs and archive probe are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r963`.

### Retain slice phase through a cold read after Stop

R964 restores unity deck gain before the archived dispatcher at `0x17B118` creates the slice voice. The mixer at `0x194C40` now produces audible PCM in the ready-cache control. When the cache comes 257 output frames after the deadline, the cursor has advanced by 258 source frames at 44.1 kHz. PCM enters one frame after the cache arrives. An expired voice stays silent. With the contact held, the dispatcher sends another read at the original repeat boundary. The first-voice comparisons pass for both Flux settings and both Stop timings at 64, 128 and 256 frames per callback. The repeat voice passes at 128 frames. [Archive mixer replay](../../tools/fidelity/arm_cold_waveform_slice_render.py)

The GenErik baseline stayed parked after a file read missed its first deadline. The native renderer now returns that deadline with the cold-source response after Stop leaves a held Loop Slicer contact parked. `PlaybackController` carries the deadline through file preparation. At admission, the fixed-grid unity-ratio Slice resumes from the phase of the original repetition. The worker can prepare a source range at the current phase if the first slice range is too far away. The renderer still checks coverage before it reads PCM.

The host fixture uses original Z1 MODE and Cue reports while Deck B plays. It compares on-time admission, lift, late admission inside the first slice and late admission after a wrap. The source and audible onset follow the retained phase. Lift during preparation cancels the audition. Deck B master remains sample-exact and Deck A stays isolated on headphones. The timing correction covers the fixed-grid Slice row. Paired music output, switched rows, adaptive grids and physical A10X timing remain open.

All 25 focused Mac cases and 332 archive cases passed. The iOS ARM64 Swift parse passed. The C syntax check passed with the existing loop recorder conversion warning. The first combined Mac run stopped before it returned results. The rerun passed the two queued Play checks under command pressure. Logs and the failing baseline are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r964`.

### Retain Reverse and Pitch phase through a cold read

R965 captures each changed-column command after TDJ1 Play and Stop. It registers the original effect source bank at `0x174FA0` before installing the voice at `0x18F24A`. The mixer at `0x194C40` then reads the correct signed row rate. The fixture supplies a source-frame tag on the left and a steady gain reference on the right. Each of 36 paired renders compares a ready cache with the same cache supplied 257 frames after the deadline. Once audible, the largest tag difference at the same output frame is 0.014 source frames. Both Flux settings and both Stop timings pass at 64, 128 and 256 frames per callback. [Archive mixer replay](../../tools/fidelity/arm_cold_waveform_slice_render.py)

The GenErik baseline held Reverse, Pitch Up and Pitch Down until the following quarter beat. The waveform gesture now marks these as fixed-rate rows. The worker and renderer share the same signed source calculation. It advances the slice by the elapsed beats at the row rate and wraps it within the selected region. The existing source coverage check still gates admission.

The archived ready-cache Reverse was 511 frames behind its command position at the deadline. The two Pitch rows had smaller offsets that varied with callback size. This change matches late-read phase relative to GenErik's warm entry. It preserves GenErik's existing warm positions and slice bounds. Absolute pre-roll, Brake, Scratch, adaptive grids and physical timing remain open. All 30 focused Mac cases passed in the serial rerun. The held rows entered at the signed source phase. Lift cancelled the delayed Reverse and Deck B master matched its control sample for sample. The 36 paired row comparisons, 40 Slice regressions and 288 mixed-row archive checks passed. The iOS ARM64 Swift parse and C syntax check passed with the existing C loop recorder warning. Logs and the failing baseline are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r965`.

### SuperSlicer pre-roll and lift at the deadline

R966 runs the archived slice voice through the deck callback at `0x16E662`. A prepared voice first becomes audible 254 frames before the command deadline at 44.1 kHz. The fixed-rate rows reproduce the source positions from the inner mixer, including the Reverse and Pitch offsets. The callback probe installs the descriptor before rendering. It measures the deck mix before final hardware routing. GenErik retains its quarter-beat onset, with no warm audio before the scheduled slice. [Archive callback replay](../../tools/fidelity/arm_cold_waveform_slice_render.py)

The Mac fixture moves into a prepared Slice or Reverse after original Z1 Stop. It submits the waveform lift 32 frames before the quarter beat with 127 mixer commands waiting. The baseline rejects both lifts. The Slice reaches the headphones, and both cases leave the stopped cue. The ordinary lift passes when the queue has room.

GenErik now admits the SuperSlicer release in reserved space in the same native FIFO. The Play cancellation reserve has separate capacity. Both busy cases retain the stopped cue and produce zero headphone samples across the deadline. Deck B master matches its control sample for sample. The 26 focused Mac cases and 368 archive comparisons passed. The iOS ARM64 Swift parse passed. The C syntax check passed with the existing recorder conversion warning. Physical delivery and the original's live dispatch-to-callback gap remain open. Logs and the failing baseline are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r966`.

### SuperSlicer lift with a deferred peer command

R976 checks the path from a waveform lift through the Swift controller to the native render queue. The Mac fixture stops Deck A with an original Z1 report. It then submits a prepared slice lift 32 frames before the quarter beat. The native queue holds 127 mixer commands, and the controller has a deferred rate change for Deck B. In the baseline, Slice reaches the headphones and both Slice and Reverse leave the stopped cue.

GenErik now lets the lift use its reserved render slot when all deferred commands belong to the other deck. Commands for the same deck or a shared clock keep their order. Both release cases preserve the exact stopped cue and produce silence in the headphones across the deadline. Deck B master matches its control sample for sample. Its rate change takes effect after maintenance.

The archive dispatch replay confirms that a stopped lift clears the queued slice. The 368 archive comparisons also cover Play handoff, Stop and the deck callback at `0x16E662`. GenErik keeps its quarter-beat onset. The archive fixture supplies the voice before rendering, so the original live dispatch-to-callback interval remains open. All 83 focused Mac cases and the iOS ARM64 Swift parse passed. The failing baseline and replay logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r976`. [Archive dispatch replay](../../tools/fidelity/arm_queued_slice_pad_overlap.py) · [Archive deck callback replay](../../tools/fidelity/arm_cold_waveform_slice_render.py)

### SuperSlicer lift with a deferred rate on the stopped deck

R977 adds a deferred Deck A free-rate command to the stopped-slice fixture. The renderer still has 127 mixer commands. The lift arrives 32 frames before the quarter beat. The baseline sends part of Slice to the headphones, and both Slice and Reverse move the stopped cue. This test injects the rate through the playback controller while the slice still has its synced deadline.

The controller now lets the lift pass a free-rate update on the same deck if the renderer still shows a paused audition with a queued slice. A Play command that can take over the audition keeps its order. Both cases preserve the stopped cue and keep the headphones silent across the deadline. The peer master output matches sample for sample. Maintenance accepts the saved rate after the lift.

The archive replay checks the lift before it dispatches the scheduled voice at `0x17B118`. Early lift clears the read. The Play handoff replay confirms that Play can take over a preview before lift. These replays cover 292 cases and compare slice ownership and timing. All 85 focused Mac cases and the iOS ARM64 Swift parse passed. Cancellation after Play has taken ownership under queue pressure still needs a first-callback comparison. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r977`. [Archive dispatch replay](../../tools/fidelity/arm_queued_slice_pad_overlap.py) · [Play handoff replay](../../tools/fidelity/arm_waveform_slice_play_handoff.py)

### Stop at the deadline after Play takes over a slice

R978 fills the 127 standard render slots after an original Z1 Play report takes over a stopped waveform slice. It sends Stop through the production controller one or 32 frames before the slice deadline. The first render crosses that deadline before the interface can flush deferred commands. All eight new baseline cases send slice audio to the headphones and move the stopped cue.

The controller now sends explicit Stop while Play owns a pending slice. Stop uses the existing reserve in the render FIFO. The renderer clears the read and keeps the contact ready for movement into another column. All eight cases keep the exact cue and silent headphones across the deadline with Flux on and off. Deck B matches the reference output sample for sample. The Play button returns to Play after refresh.

The archive replay follows the Play button at `0x4CED8`, the Stop update at `0x181928` and the voice dispatch at `0x17B118`. A separate probe presses one, six and 32 archive clock ticks before the deadline with both values of the supplied playing indicator. All six reported-playing cases request Stop and clear the voice. All six reported-stopped cases leave Play ownership active and change the voice time field. The fixture supplies the renderer report. The original's live indicator transition remains open. GenErik uses its published Play ownership to apply the project's second-press cancellation rule.

All 69 focused Mac cases, 100 archive regressions and 12 archive report probes passed. The iOS ARM64 Swift and C syntax checks passed with the existing C loop recorder warning. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r978`. [Archive replay](../../tools/fidelity/arm_waveform_slice_play_handoff.py)

### TDJ1 playing indicator during slice promotion

R979 watches writes to the playing indicator at deck offset `0xBC`. The archived Play path sets the ownership bytes at `0x1818F8`. With Flux on or off, those bytes change while the playing indicator stays clear. The native display update at `0x17F468` leaves it clear before, at and after the scheduled voice dispatch. The lift variants also leave it clear.

The replay then calls TDJ1's separate start helper at `0x37498`. The native store at `0x17FF3E` sets the playing indicator. The same Play button now requests Stop. The Stop update at `0x181990` clears the indicator and removes the voice events. The replay captures dispatch at the mixer boundary and calls the start helper as a control. It leaves the live trigger and timing of that helper open.

GenErik highlights Stop as soon as the renderer publishes Play ownership. The second press cancels the pending start even before the slice becomes audible. This preserves the product rule for cancelling a queued start. [Archive report replay](../../tools/fidelity/arm_waveform_slice_play_report.py)

All 28 focused Mac cases, eight report cases and 100 archive Play and lift regressions passed. The 40 separate archive deck callback cases also passed. A prepared voice still becomes audible 254 frames before its deadline at 44.1 kHz. That callback probe installs its voice descriptor before rendering and does not run the tablet display path. Logs and disassembly are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r979`. [Archive callback replay](../../tools/fidelity/arm_cold_waveform_slice_render.py)

## Continuous audio and physical touch

Use the [ordered capture sequence](fidelity-capture-r630.md) for the final paired checks.

R633 starts with streamed SuperSlicer touches. A fixed-rate gesture sends a new command when it enters another slice or action. Movement within the current slice and action keeps the pending audio read. In the reproduction, 24 small moves within Pitch Down caused 24 extra preparation requests. Each request could cancel the previous read. The fix keeps the request active until the audio is ready, the action changes or the contact lifts.

Nineteen focused host tests passed across 29 cases. In the streamed case, those 24 moves now cause zero extra requests. The streamed and resident GenErik renderers agree sample for sample while the slice loads and after the row takes effect. The test also checks release before the read completes. Signed build 312 includes the fix and the R630 Pitch rates. The paired A10X iPad was unreachable during installation. Physical audio and touch remain open. [Build record and logs](../testing/builds/312.json)

R646 passed four file-backed cases across ordinary and stored loops with Flux on and off. A Key Lock change prepared the correct upcoming source frame while the loop was queued. The renderer entered each loop at the beat boundary without a streaming continuity error. Three cases failed with the earlier preparation planner. Nine related cases also passed. The app code came from `c0a467c52`. Local logs are in `TestBuilds/r646/`.

R647 passed nine interface cases. A manual release with snap off retained the exact playhead frame under queue pressure on resident and streamed decks. The queued Play test moved the reference clock past one beat before Play and exercised both commit and cancellation. Effect cancellation preserved a locked effect. The app code came from `c0a467c52`. Local logs are in `TestBuilds/r647/`.

Verified all six reference WAV hashes and their PCM metadata against the fixture manifest. The beat clocks include two distinguishable tracks, one tempo mismatch and one pickup. Keep touch visible in the capture and record master output separately. Use the same tracks, settings and output route for the two apps. Measure the wait from input to audible output separately from the musical wait for a quantised command.

On a separately authorised 2017 A10X iPad Pro, exercise two playing decks, moving waveforms, simultaneous touches, browser load and a sustained set with recording. Check for missed inputs, frame stalls, dropout, thermal pressure and recording loss. Preserve the existing workload limits. [Fixtures](../../Analysis/Traktor-DJ-1x/fixtures/manifest.json) · [A10X gates](release-gates.md).

### Key Lock return after Stop

R746 replayed two decks that return from scratch together. At 128 frames, the live return rebuilt Deck A on the first callback and Deck B on the second. At 512 frames, both rebuilt on the first callback. Both channels stayed audible and both source positions advanced by the expected frame count.

The Stop path left a scratch-return marker on each parked deck. When both decks started again, Deck B waited a callback for Key Lock. This also happened when the scratch rate returned to normal just before Stop. GenErik source `2d609207e` clears the marker on Stop and Panic. A parked rate change or touch release does not schedule a rebuild for the next Play.

Five native cases passed with AddressSanitizer and UndefinedBehaviorSanitizer. These cover the live return, Stop during scratch, Stop after a pending return, Panic, and a parked rate change. The ARM64 syntax check retained the existing loop recorder warning. In a separate probe, repeated Deck A returns could still defer Deck B. Paired TDJ1 audio and physical A10X timing remain open. Logs are in `TestBuilds/r746/`.

### Key Lock rebuild order during repeated returns

R747 replayed a second Deck A return before Deck B could rebuild. The previous scheduler always gave Deck A the first slot. Four repeated returns kept Deck B on the bypass path for four extra callbacks.

GenErik source `1e4726637` records the output frame of each request. A waiting deck gets priority over returns received in the new callback. Decks that return at the same frame keep their existing order. The short callback still budgets one rebuild.

The two-deck test rebuilt A, then B, then A after the retrigger. A four-deck diagnostic traced A, B, C, D and then A while Deck A kept retriggering. The parked touch probe rebuilt both decks on the first callback after Play. The native transition suite passed under AddressSanitizer and UndefinedBehaviorSanitizer.

The 45-second host replay had the same PCM checksum as the staggered baseline. The paced repeat met all 16,875 deadlines. Its longest callback took 1.983 ms of the 2.667 ms budget. It handled 42,704 commands without queue or clock errors. The ARM64 syntax check retained the existing loop recorder warning. Paired TDJ1 scratch-return audio and A10X timing remain open. Logs are in `TestBuilds/r747/`.

### Key Lock on quantised slice switches

R755 queues two decks to switch from a reverse slice to normal playback on the same quarter beat. Both decks enter the new slice at output frame 4,800. The previous renderer rebuilt both Key Lock processors in the same 128-frame callback because the queued switch bypassed the rate-change handler.

The switch now uses the same rebuild scheduler as a direct touch. At 128 frames, Deck A rebuilds at source frame 90,000 when both decks enter the new slice. Deck B keeps advancing and rebuilds at frame 90,080 during the next callback. At 512 frames, both decks rebuild in the callback that starts the slice.

The native regression and the existing live release, parked touch and retrigger checks passed. The four-deck diagnostic uses a trace that includes Decks C and D. The full mixer comparison matched 8,640,000 master and cue samples across 42,704 commands. The iOS ARM64 compile retained the existing loop recorder warning.

The Swift run passed on source `7ae2129a9`. It covered both buffer sizes and the two existing trace tests. The initial fixture queued the second deck at Play. The final fixture starts both decks before the slice touches and leaves slice quantisation active.

Both 45-second paced runs reproduced PCM checksum `a4aed79ae0716287`. Each had one wall-time deadline miss and zero thread CPU deadline misses. The longest callbacks took 3.405 ms and 3.469 ms of wall time. They used 0.149 ms and 0.293 ms of thread CPU. Paired TDJ1 audio and physical A10X timing remain open.

Logs and the tested source hashes are under `fidelity-reruns/2026-12-08-r755` on the iTunes evidence volume.

### Key Lock pitch and first-block audio

R749 runs the archived TDJ1 deck stretch setup at `0x18C4EC`, pre-roll at `0x18C5AE` and stereo output at `0x18CB0E`. It supplies the decoded source and uses macOS Accelerate for the DSP imports. The original uses a 4,096-frame FFT window at 44.1 kHz. With the wrapper's override flag clear, the measured lookahead is 2,048 frames at 0.8× and 1.25×, and 1,024 frames at 0.6× and 1.4×.

The replay feeds the original and GenErik PCM from the same source frames. The left channel carries 440 Hz and the right carries 997 Hz. Across both channels and all four rates, settled pitch stays within 0.2% of the source pitch. Settled RMS differs between apps by less than 1%. The GenErik Key Lock off control follows each requested speed.

The first 512 frames differ. At 1.4×, the original's right channel starts at 44% of its settled RMS. GenErik starts at approximately 100%. An initial audibility assertion failed on the original at 1.25×. The final probe checks for silent output and retains the measured difference. It establishes fresh-start behaviour for the two processors. The full live scratch-release path, a matched music transient and A10X timing remain open.

The GenErik probe uses application source `36aa4757c`. No product code changed. Logs and the initial assertion failure are in `TestBuilds/r749/`. [Paired Key Lock probe](../../tools/fidelity/compare_key_lock.py)

To repeat the comparison, use the extracted ARMv7 executable and a Python environment with Unicorn installed. Run these commands from the repository root.

```sh
mkdir -p TestBuilds/r749
xcrun clang++ -std=c++17 -O3 -dynamiclib \
  -I Replica/Sources/CTDJTransport/include -I Replica/Sources/CTDJTransport/Vendor \
  Replica/Sources/CTDJTransport/TDJKeylock.cpp -framework Accelerate \
  -o TestBuilds/r749/gen-keylock.dylib
python3 -B tools/fidelity/compare_key_lock.py "$TDJ1_EXE" TestBuilds/r749/gen-keylock.dylib
```

### Key Lock transient timing and stereo balance

R836 compares the archive stretch wrapper and GenErik's standalone renderer at 0.6×, 0.8×, 1.25× and 1.4×. Both receive the same signed 16-bit stereo source at 44.1 kHz. Each measurement covers 25,600 output frames. The replay uses a fresh start and a start with 4,400 output frames of warm-up. The inputs are synthetic attacks and two excerpts from the local library, from “...In The End” at 76.25 seconds and “I Like It” at 29.5 seconds.

Across the two excerpts, the largest side-to-mid difference was 0.42 dB. The largest left-to-right balance difference was 0.23 dB. Per-channel RMS could differ by 1.38 dB. The strongest match to the source amplitude envelope differed between engines by up to 512 frames, about 11.6 ms. The GenErik envelope followed the source more closely in 14 of 16 music comparisons. Device and touch latency still require paired capture.

Across 32 synthetic attacks, the median width containing 90% of attack energy ranged from 218 to 586 frames in the warm archive cases. GenErik's medians ranged from 85 to 128 frames. The fresh cases showed the same pattern. Both engines passed the established stereo pitch and settled level checks.

A separate GenErik build used a 4,096-sample window and 1,024-sample hop at 44.1 kHz. That build reduced the largest fresh music envelope offset between the engines from 512 to 448 frames. Its other results were mixed. At 1.4× the synthetic attack envelope correlation with the source fell from 0.987 to 0.935. The experiment stays out of the app. Paired listening, live tempo edits on stereo music and A10X timing remain open.

The evidence, excerpt hashes and experiment source are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r836/`. [Stereo stretch replay](../../tools/fidelity/compare_key_lock_stereo.py).

### TDJ1 stretch cache and overlap

R750 runs the archived chunk request at `0x18B0CE` with the repository stereo tone fixture. The replay uses the original cache lookup, two stretch processors, the unity renderer and the non-unity renderer. It supplies the cache capacity, requests and decoded PCM.

A unity request for the same chunk leaves the non-unity entry available. Retrieving the old entry returns identical stereo PCM and makes no source read. A new request one chunk ahead continues the stretch processor. The replay also continued it across a gap of 22 chunks and rendered each intervening chunk. A gap of 23 chunks in the tested state used the second processor and pre-rolled. A rate change for the same chunk used a separate entry.

The non-unity records include an extra 255 frames after the 2,200-frame chunk. Three adjacent pairs have identical PCM in the preceding tail and the next prefix. This lets successive chunks reuse audio that the processor already rendered. The unity records contain 2,200 frames.

These are source-cache results. The live scratch-release dispatcher and its audio handoff still need a paired test. No application code changed. Run the [cache replay](../../tools/fidelity/arm_key_lock_cache.py) with the TDJ1 executable as its first argument. Logs are in `TestBuilds/r750/`.

### TDJ1 stretch preparation worker

R751 runs the archived cache initializer at `0x18893A`. It captures the start routine that the initializer passes to `pthread_create` and runs that routine at `0x1888B4`. The replay supplies decoded stereo PCM and replaces OS thread, mutex and wait calls. The archive processes the request queue and increments its completion counter.

The first supplied request at 1.25× prepares chunks 8 through 30. These 23 chunks cover 50,600 output frames at 44.1 kHz, plus the overlap in each cache record. A second request for the same range makes no source reads and advances the completion counter. The counter stays unchanged after the first request. Both requests drain before the worker waits for more work. All four shared chunks from the direct R750 replay match the worker output byte for byte. [Worker replay](../../tools/fidelity/arm_key_lock_worker.py)

This confirms that the original can prepare pitch-corrected PCM on a source worker. The fixture supplies the request and leaves its live scratch-release origin and the renderer's behaviour on a cache miss open. No application code changed. Logs are in `TestBuilds/r751/`.

### TDJ1 scratch-release preparation and cold voice

R752 runs scratch-lift message `0x93` through the archived handler at `0x2C268` on an active, unlooped deck. The fixture supplies the contact fields, fixed beat map, track metadata and active scratch voice. It runs the scratch release, ordinary Play scheduling, replacement voice setup and source request enqueue. An unchanged contact ID sends no request.

The changed contact ID sends two requests. The scratch exit requests unity PCM at frame 35,280. The replacement voice then requests its own read position at the deck's locked rate. That request uses stretch-cache frame 28,021 at 1.25×, and 43,784 at 0.8×. With Key Lock off at 1.25× it requests unity PCM at frame 35,078. These are positions in the respective PCM streams.

The replay holds the worker and supplies tagged PCM at chosen callback boundaries. With only the unity cache ready, the new Key Lock voice returns silence. Its read position advances by all 128 frames in each callback. After two cold callbacks it begins reading from 256 frames ahead when exact-rate PCM becomes available in the alternate cache. With the cache ready before the first callback it reads immediately. Both ready paths start the same approximately 255-frame gain rise when a complete read succeeds.

This measures the replacement voice before mixing. The outgoing scratch voice's contribution and real worker latency still need a paired measurement. GenErik retains its audible short-callback fallback under the project's continuous-audio requirement. No app code changed. The replay, raw probes and earlier fixture diagnostics are in `tools/fidelity/arm_scratch_release_cache.py` and `TestBuilds/r752/`.

### TDJ1 mixed scratch return and readiness delay

R753 registers the outgoing scratch voice through `0x17B980` and sends the R752 lift message. It renders both slots through the archived callback at `0x194C40` into the same stereo buffer. The fixture supplies distinct PCM tags for unity and 1.25×. It runs at 44.1 kHz with 128-frame callbacks. The test changes the callback that receives the prepared 1.25× PCM.

The outgoing voice contributes across both of the first two callbacks after the transition begins, then stops. Its fade follows the same timing in all five cases. When replacement audio is ready at the transition, the incoming and outgoing fades overlap. When exact-rate PCM arrives one callback later, the level dips and each sample still has a contribution. With two, three and four callbacks of delay, the longest zero runs are 1, 129 and 257 frames. The replacement clock advances during those waits.

Physical worker latency, audible transitions on music, Flux and simultaneous two-deck releases remain open. Logs are in `TestBuilds/r753/`. [Mixed release replay](../../tools/fidelity/arm_scratch_release_mix.py)

### GenErik Key Lock spectral calculation cost

R754 reuses the short spectral interpolation from the preceding bin during the same processing step. It checks that both bins select the same stereo channel. Random-phase processing still uses both original interpolations. The change uses local values and adds no audio-thread allocation.

Two interleaved runs each compared 1,344 cold starts and 258,048 stereo frames at six output rates. All compared samples matched exactly. Median first-sample CPU time at 48 kHz fell from 491.9 to 473.5 microseconds in the first run and from 524.6 to 504.2 in the second. The full callback comparison matched 8,640,000 master and cue samples across 42,704 commands. It includes 117 scratch-return callbacks.

On source `26d1ed1f5`, the 45-second paced repeat met all 16,875 deadlines. Its longest callback took 2.504 ms of the 2.667 ms budget. The first run had one wall-time miss at 3.596 ms. That callback used 0.222 ms of thread CPU. Both runs reproduced PCM checksum `a4aed79ae0716287` with zero rejected commands, queue exhaustion, invalid samples and clock errors. The Key Lock source compiled for iOS ARM64. These checks retain the short-callback rebuild budget. Physical A10X timing remains open.

Removing the temporary PCM copy gave a small timing change. The longer spectral cache first failed the PCM check and matched after its index was corrected. It gave no consistent improvement beyond the short cache. The final change uses the short cache alone. Evidence is under `fidelity-reruns/2026-12-08-r754` on the iTunes evidence volume.

## Effects and overlapping gestures

Host checks passed for filter attenuation, a recorded FX tail and the Key Lock unity-rate bypass. The verified tone and beat fixtures can seed paired measurements of filter movement, FX release tails and Key Lock pitch. Use the original and GenErik at the same source position, tempo ratio and effect setting. Include real transients for Key Lock and SuperSlicer Scratch, Brake and Pitch. Capture the contact order and audible release during Freeze, Loop Slicer, Loop Stutter and Flux with the mixer held. The established Stutter rows are one third, one half and one full slice. [Capture sessions C08–C10](../../Analysis/Traktor-DJ-1x/05-reference-capture-and-open-questions.md#capture-sessions) · [December gesture evidence](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#loop-stutter-touch-release-and-feedback--6-december-2026).

The archived Brake slice uses a source-rate coefficient of `512/4096`. The mode table replay covers one scheduler path. It leaves the audible envelope and release open. GenErik retains the performer-approved reachable Brake stop pending paired listening. [Brake gesture](../../Replica/Gestures.md#superslicer-scratch-and-brake-correction--2-november-2026)

### Crossfader response

R661 traced the original crossfader setter at `0x2183bc`, the gain calculation at `0x218414` and the mixer forwarding path at `0x3dce8`. The default curve gives both decks unity gain at the centre. Each deck fades linearly from the centre towards the opposite end. This agrees with GenErik's default. The original also has an optional Sharp XFade mode. It forwards zero when the standard gain falls below 0.02 and unity otherwise. The archived initializer sets the mode off. [ARM replay](../../tools/fidelity/arm_crossfader.py)

All 438 original target checks passed. They include positions on both sides of the cutoff and the direct-through route. Four host tests passed on app source `e69cf774e`. They cover the standard curve, independent assignments, transport and cue isolation. Logs are in `TestBuilds/r661/`.

R662 adds Sharp Crossfader to Playback settings on app source `9e36daa23`. It defaults to off and uses GenErik's 5 ms gain ramp. Recording eligibility uses the same crossfader gain as the master. Headphone cue uses its separate gain, and automatic recovery uses the standard blend.

An optimised host probe matched all 426 original gain targets within the supported fader travel. Six core and three interface tests passed. They include both cut points, the gain ramp, cue isolation, preference restore and automatic recovery with both curve choices. The iOS arm64 transport syntax check passed with the existing loop recorder warning. Paired audio is still required to compare transition timing. Logs are in `TestBuilds/r662/`.

#### S4 MK2 fader calibration

R878 traced the original linear fader setup at `0x169C6A` and the calibration reader at `0x169FBE`. The crossfader and channel faders discard 16 counts at each calibrated end. The remaining range maps linearly to the mixer position. The crossfader sends a signed value, and the channel faders send a value from 0 to 1. The replay used all six calibration blocks and verified 12,288 raw positions and 9,039 mixer messages. [ARM replay](../../tools/fidelity/arm_s4mk2_faders.py)

GenErik uses the same endpoint margins and suppresses repeat values at each stop. The physical C and D channel faders use the same calibration as A and B. The existing mixer curve and pickup policy still apply. The baseline failed three endpoint checks. All 29 selected Mac tests and the iOS ARM64 syntax check passed. Physical fader feel and A10X timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r878/`.

### Filter contact handoff

R665 replayed touch, movement and release in the archived XY pad at `0x3c5876`, `0x3c5c38` and `0x3c5d5c`. The newest finger drives both axes. Motion from an older finger updates its stored position. When the newest finger lifts, the survivor takes over at its updated position. Lifting the older finger leaves the newer finger in control. The last lift sends the final update. The replay isolates contact and coordinate handling from sound. [ARM replay](../../tools/fidelity/arm_filter_contacts.py)

GenErik now follows that contact order on app source `ac27d29b4`. It skips mixer writes when only an older finger moves and keeps the existing protection for controller cutoff during a vertical sweep. The previous source failed three handoff assertions. Six focused interface tests passed on the new source, including cancellation, the locked-filter path and the shared effect pad. Logs are in `TestBuilds/r665/`. Physical contact timing and the cutoff and resonance sound still need paired checks.

#### Filter pad release after UIKit cancellation

R948 reruns the archive's UIKit bridge and filter pad handlers. The bridge forwards the affected contacts to the normal lift handler. The filter pad restores the surviving contact's stored coordinates. The last lift uses the last stored position even when UIKit supplies different lift coordinates. [Touch dispatch replay](../../tools/fidelity/arm_waveform_cancelled_contacts.py) · [Filter pad replay](../../tools/fidelity/arm_filter_contacts.py)

GenErik now delivers UIKit cancellation as lift for the affected filter contacts. The survivor keeps the filter active. The last lift follows the existing Lock setting. A vertical move by the survivor still preserves a controller cutoff change. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r948`.

The baseline lost the survivor in all four cases and bypassed the filter in both unlocked cases. With the fix, all 26 focused Mac cases passed. These include the new handoff cases, filter audio, panel input and Z1 crossfader recovery under queue pressure. The 12 archive dispatch cases, two filter sequences and iOS ARM64 Swift parse passed. Physical UIKit delivery and paired audio remain open.

### Channel filter response

#### S4 MK2 filter knob

R875 traced the archived S4 report parser at `0x169D68` and the A and B filter mappings at `0x156E1C` and `0x156ED8`. The calibrated knob reaches full travel 16 counts inside each endpoint and reports the midpoint within 32 counts of its calibrated centre. TDJ1 sends bypass inside a second band, about 6% of full travel on each side of centre. Each changed position sends both the enable state and the cutoff. All 8,192 raw positions and 10 bypass boundary cases passed in the archived replay. [ARM replay](../../tools/fidelity/arm_s4mk2_filter.py)

GenErik submits cutoff and bypass in one audio command. The knob keeps its existing pickup policy and leaves resonance under its existing control. The additional C and D channels use the same MK2 mapping. Other controllers keep their earlier relative gain and filter behavior. The original Mac test run failed all four calibration assertions. All 48 selected Mac tests passed after the change. The iOS ARM64 syntax check passed. Physical knob pickup, A10X response and paired listening remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r875/`.

#### Filter audio

R712 traced the deck filter's mixer slot 4 to effect type 25 and the original renderer at `0x1AAE10`. Its centre leaves the middle 10% of the pad dry. Each side blends into the filter over the next 3.6% of pad width. From centre to the outer edge, the low-pass cutoff falls from about 15.8 kHz to 98 Hz. The high-pass cutoff rises from about 46 Hz to 5.27 kHz. The Y parameter shapes the feedback around four poles. [ARM replay](../../tools/fidelity/arm_channel_filter.py)

The replay runs the original parameter setter and renderer at 44.1 kHz. It supplies the system `exp2f` operation and synthetic stereo PCM. Across 45 renders, 316 points at or above −60 dB matched the compiled GenErik mixer within 0.12 dB. The largest difference against the retained two-decimal reference was 0.092 dB. The silent channel stayed silent in the archived runs.

GenErik source `49a2957ee` applies these curves to the channel filter. It keeps the app's 5 ms ramp and fades through dry when the filter changes sides. Separate histories serve the stereo channels and the clean stem path. The separate Filter effect keeps its existing renderer.

The new transport test reported 40 gain differences on the baseline and passed on the new source. Seventeen core and eight interface tests passed, along with the archived pad and crossfader regressions. Three queue-pressure interface cases reported the same six assertions on both sources. The iOS ARM64 syntax check retained the existing loop recorder conversion warning. Logs are in `TestBuilds/r712/`.

The Mac mixer benchmark measured 13.3 to 19.0 ns per frame for two active filters. With both filters crossing centre and the clean stem paths enabled, it measured 22.7 to 49.1 ns per frame. The original sweep timing, paired listening and A10X cost remain open.

### Channel filter sweeps and release

R713 replayed 18 centre crossings and six engage and release sequences through the archived renderer. At 44.1 kHz it retains 99% of the previous cutoff position, resonance and enable values per sample. A symmetric jump between X 0.2 and X 0.8 switches filter side at sample 69 in both directions. Releasing the effect fades its contribution towards dry. A second release keeps the same fade. [ARM replay](../../tools/fidelity/arm_channel_filter_motion.py)

GenErik source `0a3283d44` follows the same control positions and preserves their timing at other sample rates. It selects one filter side from the smoothed position. The pole history follows the archived low-pass and high-pass response during cutoff changes. The mixer builds the cutoff table at engine creation and interpolates it during playback.

The baseline host test reported 59 waveform sample differences. The final compiled mixer matched the 12,544-sample reference sequence with a peak difference of 0.0000163 on a ±1 scale. The 316 steady gain comparisons still passed. Nineteen core and eight interface tests passed, including release timing checks at 44.1, 48 and 96 kHz. The iOS ARM64 syntax check retained the existing loop recorder conversion warning. Logs are in `TestBuilds/r713/`.

Against R712, the Mac mixer benchmark measured 46.6 to 32.7 ns per frame with two filters crossing centre and the clean stem paths enabled. With two filters held and the same paths enabled, it measured 29.0 to 27.0 ns per frame. Paired physical touch, audible timing and A10X cost remain open.

### Filter delivery under queue pressure

R714 replayed 48 filter-pane messages through the archived handler at `0x9414C`. Each output contains both axes, enable and hold in one message for filter slot 4. The fixture varies pad and fader contact, lock and position. [ARM replay](../../tools/fidelity/arm_filter_pad_packet.py)

GenErik source `fda9f4a60` sends one render command per pad event. A vertical move preserves the hardware cutoff. While the command queue is full, each deck keeps its latest requested filter fields. A release replaces enable while retaining pending axes. The renderer validates the full command before it applies those fields.

The revised tests reproduced a partial update with one free slot and five retry commands for two decks on the baseline. On the final source, one free slot carried the complete gesture. The two-deck retry delivered two commands with the latest axes and release. Cancellation preserved lock settings and saved resonance. Twelve interface and 12 core tests passed, including the channel filter motion, crossfader and stem regressions. The archived contact and motion checks and iOS ARM64 syntax checks passed. Physical touch and timing under load remain open. Logs are in `TestBuilds/r714/`.

### Channel volume response

R866 traced the volume field to the archived mixer command handler at `0x171C32`. The channel applies `v × (0.25 + 0.75 × v)` to fader position `v`, then applies the crossfader gain. A halfway fader gives 31.25% of full gain. The bottom position gives silence. The archive reports the raw position and uses it for the audible-history threshold.

GenErik applies that curve to the master path. The published fader positions, recording eligibility and headphone cue keep their existing inputs. The replay checked 198 archived master renders. All 903 steady comparisons against the compiled GenErik gain agreed within 0.000000055. All 73 selected Mac tests passed, including six volume settings combined with crossfader and cue, recording qualification and AutoMix. The iOS ARM64 syntax check reported the existing loop recorder conversion warning. [ARM replay](../../tools/fidelity/arm_channel_volume.py)

The archive replay also verified 16 volume moves at 64, 128, 256 and 512 frames per callback. TDJ1 interpolates the combined master gain in decibels for one callback. GenErik keeps its 5 ms fader ramp in this change. Transition matching, paired listening and A10X timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r866/`.

### Manual master fader transitions

R867 applies TDJ1's decibel ramp to the combined channel volume and crossfader gain. It uses one callback for a manual move, including Sharp XFade cuts. The ramp uses a −64 dB floor during a transition to or from mute. The held mute is exactly silent. Headphone cue uses its separate gain. AutoMix retains its frame-by-frame crossfader and the manual path resumes from its last audio gain.

The archived replay passed 32 transitions. The compiled mixer agreed within 0.000093 of normalized gain across 90,840 paired samples. The comparison covered 32, 64, 128, 255, 256, 512 and 1,024 frames per callback, both decks, rapid moves, simultaneous faders and Sharp cuts. The baseline failed 28 assertions in the new callback test. All 59 selected Mac tests passed on the final source, including four-deck routing, AutoMix, recording, Z1 queue pressure and streamed playback. The iOS ARM64 syntax check reported the existing loop recorder conversion warning.

The Mac two-deck fader benchmark measured 1.92 to 2.14 ns per frame during manual moves. Paired listening and A10X timing remain open. Logs and fixtures are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r867/`.

#### S4 four-channel input fader

R874 checked the retained S4 line input route against the archived one-callback fader ramp. The native probe loaded a silent track on deck C and supplied distinct stereo signals on both line pairs. Deck D was the only source on the master bus, and the cue bus stayed silent. The last sample of the first callback still had ramp gain. The next callback held exactly 0.375 on the left and 0.5 on the right. After accounting for GenErik's input fade, all 1,024 stereo samples agreed with the archived fader within 0.00000048 of normalized gain.

The test now checks the transition and the settled buffer. All 18 selected Mac tests and 32 archived fader transitions passed. The audio source is unchanged. The comparison covers the shared fader behavior. Physical input routing and timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r874/`.

### Main and headphone output gains

R868 traced the archived software output stage at `0x16EA80`. The Cue/Master knob gives both feeds full gain at centre. Each end fades out the opposite feed. The headphone master feed splits off before the speaker-level control. Monitor volume applies after the two headphone feeds combine. Speaker volume, monitor volume and the two blend gains each use a one-callback decibel ramp.

GenErik now uses that software routing and timing. Its monitor preview and external input paths remain separate. The archive passed 125 steady settings and four combined moves. All 58 selected Mac tests passed, including the four archived transition fixtures, cue isolation, preview, auxiliary inputs and audio routing. The iOS ARM64 syntax check reported the existing loop recorder conversion warning. [ARM replay](../../tools/fidelity/arm_output_buses.py)

The recorder call in the same archived stage received the complete stereo mix before the speaker and headphone gains in every case. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r868/`.

#### S4 MK2 Cue Mix and microphone knobs

R880 ran the original analogue initializer at `0x16C272`. It sets the default lower, centre and upper counts to 16, 2,048 and 4,080. Both front-panel controls use the centred mapping. The Cue Mix callback at `0x1575BC` forwards the position to the software headphone blend. The microphone callback at `0x1599C8` forwards the position to the input gain. Its setter stores a 15-bit gain value.

All 8,192 raw positions and 7,938 front-panel messages passed. Five archived audio renders covered cue alone, master alone, centre and the intermediate positions. They kept the main mix at the same level. GenErik now uses the measured default bounds for the verified S4 mixer controls and tempo faders. The microphone keeps GenErik's existing gain ramp. The baseline Cue Mix test failed eight assertions. All 54 selected Mac tests passed, including raw reports through to stereo output. The iOS ARM64 syntax check passed. Physical routing, microphone audio comparison and A10X timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r880/`. [ARM replay](../../tools/fidelity/arm_s4mk2_cue_mix.py)

### Recording before speaker gain

R869 moves GenErik's recording tap to the mixed stereo bus before speaker gain. A speaker mute leaves the recording and its track events intact. Channel faders, crossfader, effects and the mixed auxiliary inputs still affect the captured signal. The headphone cue stays separate.

The audio callback reserves space for the full block and writes directly into the ring. It publishes PCM and track events after the last frame. Stop prevents further reservations and the file worker waits for any accepted block. An overflow rejects the full block and reports the number of dropped frames.

The archived replay passed 125 settings and four moves. The new Mac regression reproduced missed audio and a late track event on the baseline. All 28 selected Mac tests passed, including the recording and WAV tracklist exports, rollover, cue isolation and auxiliary input. The native fixture passed 1,000 stop races and 1,000 overflow and restart checks with address and undefined behaviour sanitizers. The iOS ARM64 syntax check reported the existing loop recorder conversion warning. Paired recording and A10X timing remain open. Logs and the native fixture are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r869/`.

### Recording peaks above full scale

R870 traced the archived WAV writer at `0x18A9D8` through the stereo PCM16 conversion at `0x2922A2`. The writer saturates positive overflow to 32,767. It saturates negative overflow to −32,768 in groups of four frames and to −32,767 for leftover frames. The fixture matched 54,986 samples at and beyond full scale. The output stage passed the same overloaded PCM to the recorder at zero, half and full speaker gain. [ARM replay](../../tools/fidelity/arm_recording_pcm.py)

GenErik's 24-bit AIFF export passed with two overlapping decks at ±1.5. It saturated the peaks at the 24-bit limits, kept the polarity and preserved the quieter samples that followed. The speaker output remained within full scale at half gain. All three focused Mac tests passed. Paired recording and A10X timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r870/`.

### Deck headphone cue switch

R871 traced the cue setter at `0x1716B4` and the separate deck send at `0x171DD8`. The headphone cue uses the processed deck signal at 85% gain when selected. TDJ1 applies neither channel volume nor crossfader gain to this send. Cue fades in or out over one callback. A held deselection is silent. [ARM replay](../../tools/fidelity/arm_deck_pfl.py)

GenErik uses the same deck cue gain and ramp. The beatgrid click follows the selected state and stops at deselection. The shared decibel ramp now divides each fixed-point endpoint before it subtracts them. The compiled code matched 18,168 cue samples and 90,840 manual fader samples within 0.00000048 of normalized gain. The EQ transition comparison stayed within 0.000054 on a ±1 scale.

All 55 selected Mac tests passed, including combined EQ, filter and Delay in the cue, grid clicks, Z1 routing, recording isolation and AutoMix. The iOS ARM64 syntax check reported the existing loop recorder conversion warning. Paired listening and A10X timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r871/`.

### Deck trim gain

R872 traced the archived trim command at `0x171C5E` and its renderer at `0x171CA8`. The command supplies a linear gain. Reset supplies unity. The renderer applies the gain to stereo deck audio before the effect slots. It sweeps in decibels over one callback. A held zero is silent. [ARM replay](../../tools/fidelity/arm_deck_trim.py)

GenErik uses the same ramp and keeps the published trim value in its existing range. Its clean stem path uses the same gain as the main stem path. The archive passed 63 ramps across seven callback sizes. The compiled mixer agreed within 0.000000060 of full scale across 45,420 stereo samples. The new trim test reported 49 baseline differences. All 51 selected Mac tests passed on the final source, including cue, split stem sends, recording and AutoMix. The iOS ARM64 syntax check reported the existing loop recorder conversion warning.

Paired listening and A10X timing remain open. Logs and fixtures are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r872/`.

#### S4 MK2 gain encoder

R873 replayed the archived S4 MK2 report parser at `0x169D68`, its A and B gain callbacks, and the trim command at `0x5FC30`. Each changed report applies one linear step of 0.1 in the reported direction. The range is 0 to 4. A change of eight counts uses the clockwise direction. A press sends unity before any turn in the same report. Holding or releasing the encoder sends no reset. All 1,280 paired report and trim cases passed. [ARM replay](../../tools/fidelity/arm_s4mk2_gain.py)

GenErik uses the last accepted trim target for each step. It applies the same control behavior to its additional C and D decks. The S4 MK1 gain mapping keeps its previous behavior. The 12 selected interface tests and the core trim test passed. The four-channel input test failed in the unchanged core. Physical controller response and A10X timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r873/`.

### Deck EQ audio response

R863 traced EQ slot 3 to TDJ1 effect type 18. The archive applies a quadratic curve over the travel from centre. The targets reach −20 dB at full cut and +12 dB at full boost. The raw X, Y and Z fields control Low, High and Mid, respectively. The renderer uses second-order crossovers at 300 Hz and 4 kHz. The Mid path passes through both crossovers. Exact centre on all three faders passes samples through unchanged.

The archived renderer passed 27 stereo cases at 44.1 kHz. An independent crossover model agreed within 0.011 dB across the active settings and eight test frequencies. The host comparison used the same 216 points. The largest difference was 6.920 dB at 2.5 kHz with Mid fully boosted. TDJ1 measured +10.914 dB and GenErik measured +3.994 dB. [ARM replay](../../tools/fidelity/arm_deck_eq.py)

The R863 archive and baseline logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r863/final/`.

R864 applies the measured curve and crossovers. Fader positions keep their existing range through the mixer controls and MIDI. The clean stem path and the main path have separate histories. All three faders at full cut leave a quiet signal. At centre the mixer passes the dry samples through exactly and skips the crossover work.

At 44.1 kHz, the compiled mixer matched 432 archive points across 54 settings within 0.025 dB. The settings include single-band moves, mixed settings, all-band cuts and positions close to centre. The six endpoint cases and the all-band cut assertion failed on the baseline. All 69 selected Mac tests passed on the final source. The iOS ARM64 syntax check reported the existing loop recorder conversion warning.

The R864 Mac benchmark measured 4.17 to 6.68 ns per frame for active EQ on one deck. With the clean stem path it measured 5.45 to 9.72 ns per frame. At neutral with the clean stem path it measured 5.45 to 4.41 ns per frame. Logs and fixtures are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r864/`.

#### S4 MK2 EQ knobs

R876 replayed all 4,096 raw positions on each of the six EQ knobs across decks A and B. The archived parser reaches the ends of the range 16 counts inside the calibration limits and reports unity within 32 counts of centre. Each changed knob sends all three band positions for its deck. The archived fields carry Low, High and Mid in that order. All 24,576 positions and 21,765 EQ messages passed. [ARM replay](../../tools/fidelity/arm_s4mk2_eq.py)

GenErik applies the same calibration to Low, Mid and High. It skips duplicate values inside the centre detent and at the endpoints. The S4 MK2's additional C and D channels use the same calibration. The baseline failed four assertions for centre, endpoints and band routing. All 55 selected Mac tests and the iOS ARM64 syntax check passed. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r876/`.

R877 sends the bands accepted from one S4 MK2 report in one render command per deck. The earlier separate commands produced a partial update with one slot free. During a full queue, the latest target per band survives, whether it comes from the hardware or the screen. Bands that have yet to pass pickup keep their prior values. An invalid band rejects the complete command.

The archived 21,765 messages reproduced R876. The native comparison matched 27,252 stereo samples exactly against separate writes delivered in the same callback, across seven callback sizes. All 59 selected Mac tests passed. The iOS ARM64 syntax checks passed with the existing loop recorder conversion warning. Physical knob pickup, combined touch and hardware timing, and paired A10X checks remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r877/`.

### Deck EQ transitions

R865 traced the dry and wet weights to the archived renderer's ramp at `0x291A92`. At 44.1 kHz, each weight changes by 1/256 per frame and uses 255/256 as its upper bound during the transition callback. A fully centred callback takes the dry path. When a band changes, TDJ1 interpolates its gain over one callback. Low and High interpolate in decibels. Mid interpolates in linear gain. GenErik now follows both clocks and scales the blend speed with the output sample rate.

At 44.1 kHz, 116,640 samples across 15 sequences matched the archive within 0.000054 on a ±1 scale. The fixture used DC, three tones and impulses at 64, 128, 255, 256 and 512 frames per callback. It covered full cuts, boosts, fast reversals and repeated returns to centre. The clean stem path matched its scaled main input and silent channels stayed silent. The new Mac callback test reported 16 failed assertions on the baseline. All 70 selected Mac tests passed on the final source, including the steady EQ checks. The iOS ARM64 syntax check reported the existing loop recorder conversion warning.

The Mac mixer benchmark measured 5.26 to 4.02 ns per frame at neutral with a split stem path. Moving EQ with split stems measured 11.10 to 10.19 ns per frame. Held EQ with split stems measured 9.51 to 9.74 ns per frame. Paired listening and A10X timing remain open. Logs and fixtures are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r865/`.

### S4 MK2 effects knobs and FX Assign buttons

R881 replayed all 4,096 positions on each of the eight S4 effects knobs. All 32,768 positions and 28,772 effect messages passed. The knobs use the same calibrated endpoint margins and centre detent as EQ. Turning a slot knob sends its X value with the unit's depth as Y. The depth knob sends X and Y for one selected slot on its deck. The replay supplied the selected slot. The original selection lifecycle remains open. [ARM replay](../../tools/fidelity/arm_s4mk2_fx_pots.py)

The four primary FX Assign buttons sent panel commands on press. Release sent no toggle. All 16 archived button cases passed across both deck panels and open and closed states. The S4 manual identifies FX Assign 2 as the EQ drawer shortcut.

GenErik applies the archived knob calibration. The baseline host test failed three calibration assertions. All 29 selected Mac tests and the iOS ARM64 syntax check passed. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r881/`.

R882 replayed 36 hardware slot knob and button transitions through the original selection handler at `0x5C578`. The selected slot followed the command on the addressed deck. The other deck kept its selection. The next depth command used the updated selection. The fixture supplies the deck effect views and skips UI notifications after the engine writes. [ARM replay](../../tools/fidelity/arm_s4mk2_fx_selection.py)

GenErik now applies the depth knob to one selected slot on each deck assigned to the unit. Hardware slot moves and button presses select their slot. The other slots keep their depth values, and recalling an FX group restores its saved settings. The app keeps its existing assignment workflow. All 30 selected Mac tests and the iOS ARM64 syntax check passed. Hardware panel shortcuts, paired sound and physical A10X response remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r882/`.

R883 replayed the original dispatcher write to `panel_is_fx` for all 16 button cases. FX Assign 1 toggles Effects and FX Assign 2 toggles EQ on the addressed deck. A held button or release sends no new toggle.

GenErik uses these shortcuts on an unshifted press. Hold Shift on the same side to assign an FX unit. If the Filter tab is open, FX Assign 2 cancels its active touches and changes to EQ. The next press closes the EQ drawer.

The baseline host check found two FX-unit assignments on unshifted presses. All 38 focused Mac tests passed, including the shortcut, Shift routing and Filter cancellation checks. The iOS ARM64 syntax check passed. Physical button response, paired sound and A10X timing remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r883/`.

### S4 MK2 transport lights

R884 replayed the transport light mapper at `0x154950` and the report writer at `0x16A0A4`. All 128 steady and held cases passed across both sides. The archive uses report `0x83` with 174 payload bytes. A repeat sends no new report unless the caller requests a forced send. The replay supplies deck state and captures the bytes before the accessory write. [ARM replay](../../tools/fidelity/arm_s4mk2_transport_lights.py) · [S4 MK2 light addresses](https://raw.githubusercontent.com/mixxxdj/mixxx/main/res/controllers/Traktor-Kontrol-S4-MK2-hid-scripts.js).

GenErik now sends the archived steady light levels. Inactive transport lamps use level 6. Cue ready uses 54 and a held Cue button uses 127. Sync lights both Sync and Shift. Hold Shift to see Key Lock on the Play lamp. The USB indicator uses 127.

All 72 focused Mac tests and the iOS ARM64 syntax check passed. The baseline failed all five transport light checks. Ten archived cases also reproduced a separate Cue phase ramp. The engine state that activates the ramp and the mapping of queued transport feedback remain open. The Shift+Play input action still needs a separate comparison. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r884/`. Physical light output and A10X response remain open.

R885 replayed 22 digital input reports through the archived button decoder and the two Play callbacks. Play sends `0x17`. With Shift held on the same side, Play sends `0x84` for Key Lock. The original processes Play before Shift when both change in one report, so Play uses the previous Shift state. A held Play button and release send no further command. All eight engine checks toggled Key Lock on the addressed deck and kept the peer setting. [ARM replay](../../tools/fidelity/arm_s4mk2_shift_play.py)

GenErik uses the same press order on both sides. The shortcut also follows the selected C or D layer. It takes priority over the held-Cue latch. The unshifted Play press still takes over a held Cue. Physical button timing, queued light feedback and the Cue phase ramp remain open. Logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r885/`.

All 29 focused Mac tests and the iOS ARM64 syntax check passed. The loaded-track test checked the stopped position, playhead advance during playback and Sync after a Key Lock toggle.

R886 traced the Cue pulse to a shifted platter press on a playing deck. The press selects controller mode 5. Cue uses level 54 through tick 2048 of the 4096-tick beat and level 6 for the rest. The archive passed 36 checks across both sides, including the threshold and beat wrap. [ARM replay](../../tools/fidelity/arm_s4mk2_transport_lights.py).

GenErik samples same-side Shift when the platter goes down. The pulse ends on platter lift, a deck layer change, or when another touch takes over the jog. The held Cue button still takes priority at level 127.

The archive passed 16 Play lamp checks against the armed voice predicate. The ordinary queued starts in R859 already armed the voice. GenErik shows the Play lamp during the wait and after playback starts. The queued-start cancellation policy remains the one recorded in R859.

The R886 baseline missed the bright Cue level during the first half of the beat. The 42 focused Mac tests passed. A final two-test run confirmed the Cue pulse and the new queued Play lamp check. The iOS ARM64 syntax check passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r886/`.

R887 replayed the clock selector at `0x4A35C`. It calls the voice predicate and compares the stored Loop Out and Loop In in beat ticks. A playing deck uses its own reported phase when it has no loop or its loop spans at least one beat. A shorter loop uses the master clock. This corrects the unlooped clock choice in R886.

The archive passed 320 cases across both lamp banks. The replay uses separate deck and master phases, both master clock sources, and loop lengths on either side of one beat. It also checks signed bar phase, the half-beat threshold and the actual accessory report byte. GenErik uses its reported deck frame and beat timing for the local phase. If the deck has no grid, it uses the master clock.

The host baseline failed four lamp checks across the no-loop, half-beat and one-beat fixtures. All 43 focused Mac tests and the iOS ARM64 syntax check passed on the updated source. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r887/`. Physical release timing and A10X light delivery remain open.

### S4 MK2 stripe navigation after platter lift

R888 identifies mode 5 as stripe navigation. A shifted platter press on a playing deck copies the active voice's reported position into the stripe cursor. The S4 MK2 callbacks send `0xB2` on lift and send `0x26` as well at platter speeds up to 3 in either direction. The mode 5 dispatcher leaves stripe navigation active after both messages. Cue keeps pulsing after lift, including when Shift has been released.

The archive passed 20 lift sequences and 40 wheel turns after lift. The wheel moves the stripe cursor in increments of 100,000 source time units per step. The fast flag multiplies the increment by five. Both paths supply a four-beat span to the stripe position calculation. An ordinary Play press returned to the prior mode in the tested sequences, sent reply `0xB5` and cleared the Cue pulse. The fixture supplies the initial voice position and captures the position requests and accessory report bytes. [ARM replay](../../tools/fidelity/arm_s4mk2_transport_lights.py).

GenErik's R888 host fixtures still routed the shifted hold to scratch and dimmed Cue after lift. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r888/`.

R889 replays the wheel provider at `0x148344`. The contact bit selects 50 ms per wheel step during a hold and 10 ms per step after lift. The master and deck audio clocks continue while the stripe cursor moves. An ordinary Play press sends `0xB5` through the engine's Stop dispatcher at `0x57C0A`. It clears the active voice and parks at the current playback report. The archive passed 20 sequences, 40 held and released turns and 20 Stop replies. The probe supplies the voice position and checks the Stop state before the output callbacks.

GenErik routes Shift and platter touch on a playing deck to its existing stripe preview. Wheel turns move the detached viewport, and lifting the platter keeps the preview and Cue pulse active. The detailed waveform uses the existing tap-to-jump path. An ordinary Play press clears the preview and uses GenErik's standard Stop path. The preview belongs to the loaded track generation. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r889/`. Physical controller response, end-to-end audio and A10X timing remain open.

All 44 focused Mac tests and the iOS ARM64 syntax check passed. The controller fixture uses prepared PCM to verify continuous output during preview and a stop at the moving playhead. The waveform test confirms a single queued jump and resumed following with resident and streamed audio. Earlier host logs retain the disk-space failure and the file-backed fixture failures.

R890 sends the complete 98-byte input report through TDJ1's S4 MK2 reader at `0x169D68`. It reads each wheel before the digital button edges. A turn on the report that starts stripe preview belongs to the previous mode. A turn on the lift report still uses the held-platter step. The next report uses the released step. A wheel message also precedes the Play edge when both change in one report. At exactly 512 counts of movement, the decoder keeps the sign of the raw difference.

GenErik now uses the same order for stripe movement and keeps the half-turn direction when it decodes the wheel. The archive passed 28 counter cases and 10 contact and motion reports on both sides. The host baseline failed four checks per side. All 45 focused Mac tests and the iOS ARM64 syntax check passed after the change. [Raw report replay](../../tools/fidelity/arm_s4mk2_stripe_reports.py).

Both R890 native high-speed lift replays also suppressed the wheel step that ended coasting. The R890 host baseline still applied that step. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r890/`.

R891 traces the five-sample wheel rate used by the stripe preview. A lift above an absolute rate of 3 retains coasting. The first released turn at a filtered rate of 1 or less in either direction ends the coast and sends a resume message without moving the stripe. The next turn can move it again. The archive clears the filter after 30 ms without wheel movement.

GenErik tracks this rate per platter and applies the same tick admission to stripe navigation. It clears stale motion history before handling the next report. The archive passed 24 coast sequences across both sides, both directions, both wheel clocks and the 29 and 30 ms idle boundary. The host baseline moved the stripe on all four tested coast-end ticks. [Raw report replay](../../tools/fidelity/arm_s4mk2_stripe_reports.py).

All 46 focused Mac tests, the iOS ARM64 syntax check and the archived transport lamp regression passed. Physical S4 MK2 response and paired A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r891/`.

R899 replays Sync and Shift through TDJ1's S4 MK2 decoder at `0x16BC64`. In eight raw report sequences, the Sync press uses the preceding report's Shift state. With Shift already down, the controller sends `0x9E`. The stripe dispatcher switches to grid mode and replies with `0x45`. Without prior Shift, normal Sync sends `0x23` and leaves stripe mode active. The fixture starts with the accessory's grid feedback flag clear. It checks the press, repeat and release in that fixture state. [ARM replay](../../tools/fidelity/arm_s4mk2_shift_sync.py)

GenErik now uses the same Shift sampling for Play and Sync. The baseline chose the wrong action on four reports where Shift changed with Sync. All five focused Mac tests, the iOS ARM64 syntax check and the archived Play and wheel regressions passed. The first Mac link failed when the system volume ran out of space. The retry passed after moving generated caches to the external analysis volume. Physical controller response and behavior with grid feedback already active remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r899/`.

R900 replays Sync after entering beatgrid mode from stripe preview. A release at or below 400 ms leaves grid mode active. A release after 400 ms sends the exit message. A second Sync press exits active grid mode with or without Shift. The archived dispatcher restores mode 5 and the previous stripe cursor, then sends feedback that clears the grid flag. All 16 archive gestures passed across both sides and on both sides of the hold threshold. [ARM replay](../../tools/fidelity/arm_s4mk2_shift_sync.py)

GenErik now applies the same tap and hold rules. Opening grid mode suspends the S4 stripe preview and keeps its cursor available when grid mode ends. All six selected Mac tests and the iOS ARM64 syntax checks passed. The tests cover eight host grid gestures. The baseline failed to close on a long release or a second unshifted tap. Mixed wheel and Sync reports during grid editing and physical controller response remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r900/`.

R901 replays full reports that contain both a platter turn and a Sync edge. TDJ1 sends the wheel message first. Opening grid mode leaves that turn in stripe preview. A turn on the closing press or long release goes to the grid handler before the stripe returns. The next turn goes to the stripe. Eight archive sequences passed across both platter sides, both directions and both exit gestures. The probe checks dispatch order and stops before the native wheel handlers apply their position changes. [ARM replay](../../tools/fidelity/arm_s4mk2_shift_sync.py)

GenErik now routes a grid turn before processing the same report's Sync edge. It also uses the existing wheel filter to suppress the tick that ends coasting. The baseline sent a pitch bend after exiting grid mode in all eight new cases. All six focused Mac tests and the iOS ARM64 syntax check passed on the updated source. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r901/`. Grid adjustment size, live audio effects and physical controller response remain open.

R902 replays the S4 MK2 wheel handler inside grid mode. Each tick adds about 0.333 ms of source time with the platter released, or 0.667 ms with it held. The handler truncates the signed sum to the archive's 10 MHz clock after each report. GenErik applies that calculation to the controller's grid draft. The previous calculation moved by a fixed fraction of a beat, so its sensitivity changed with track BPM. The archive passed 36 wheel cases. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_wheel.py)

The accessory polls for a grid write at intervals greater than two seconds and clears the timer when grid mode ends. Its write query needs an accumulated change greater than 10 ms and clears that change when it issues the command. Twenty accessory polls, 16 write queries and four signed origin writes passed. The wheel fixture supplies an empty voice list. It verifies the adjustment and write path separately. GenErik still saves the stopped deck's draft when grid mode ends. The periodic commit and its effect on playing decks remain open.

All seven focused Mac tests and the iOS ARM64 syntax check passed. The host cases cover both platter sides, both contact states, three BPM values and two sample rates. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r902/`.

R903 replays grid-mode exit after a periodic write and before the next one. The archive sends the remaining signed phase change on exit, including values at or below 10 ms. An exit with zero change sends no interval. Both write variants use the same signed engine worker. Twenty-eight exit cases and six engine routes passed. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_wheel.py)

GenErik now polls for writes through the existing S4 refresh loop. A stopped deck with a fixed grid writes after an interval of more than two seconds when the phase change exceeds 10 ms. Exit writes any residual that changes the saved origin. An accepted periodic write rebases the draft and preserves turns received during the write. The native probe supplies controller and deck state. The Mac tests exercise the poll and draft calculations, while the iOS syntax check covers their controller wiring. Playing-deck behavior, delayed writes with the same track on two decks, and physical response remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r903/`.

Nine focused Mac controller tests, four transport regressions and the iOS ARM64 syntax check passed. The transport cases cover matching tracks on both decks, queued Play and Sync at loop edges.

R904 follows the S4 MK2 write during playback. TDJ1 accepts the wheel offset and periodic write on an unlocked playing deck, including during an ordinary loop. The updated record reaches the voice. A stopped voice receives the grid without a continuation request. A playing voice reads its position and takes the ordinary or loop continuation path. Thirty-two controller polls and 16 deck updates passed with Sync and loop each on and off. The replay supplies the position and clock conversions. It verifies the calls and grid record that reach the voice. [ARM replay](../../tools/fidelity/arm_s4mk2_live_grid.py)

GenErik now allows S4 MK2 fixed-grid edits during playback and ordinary loops. Queued Play, waveform touch and loop roll still protect the active transport from a controller grid write. Periodic writes wait for the renderer to accept the grid before the draft rebases. The archive fixture does not render audio. Paired continuation timing, delayed same-track writes and physical A10X response remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r904/`.

The Mac rendered four live cases with Sync and loop each on and off. All kept playing with the edited grid and retained the loop state. Three matched their unedited PCM control sample for sample after the write. The synced loop case remained audible through the phase correction. The focused Mac tests also checked a queued start, stale grid generations and cold source preparation.

R905 replays two successive S4 phase writes through TDJ1's 44.1 kHz origin writer. In four cases, rounding after the first write changes the final origin by one sample compared with a single combined write. For example, the positive periodic write saves frame 88,670. The small negative exit write then saves frame 88,655. The combined write saves frame 88,656. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_write_order.py)

GenErik now starts the next platter accumulator when it submits a periodic write. If the operator exits before acknowledgement, the final write waits and uses the accepted grid as its base. A rapid re-entry can start another edit while the earlier write settles. Closed drafts retain the deck generation and original grid, so an obsolete draft cannot write to a replacement track. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r905/`.

The host entry test exposed a separate R904 gap. Grid mode still used a shared guard that treated ordinary deck playback as active arrangement work. S4 fixed-grid editing now reaches its dedicated playback checks through the normal controller entry.

Two Mac cases loaded the same streamed track on both decks and forced the first write to wait for source preparation. Both deck grids and the saved preparation matched the archive after exit, including a second edit opened and closed during the wait. Playback stayed active and the stream reported no continuity failure. All 13 focused Mac tests and the iOS ARM64 syntax check passed. Paired continuation timing and physical controller response remain open.

R906 checks the S4 grid editor when playback uses a detected grid and the saved preparation has an older grid or no grid. The baseline rejected two entries and opened two with the older tempo. GenErik now takes the fixed grid from the renderer when opening the editor and checks that the same grid and deck generation still apply before saving. The preparation still supplies the grid lock. This lets a detected bar grid become a manual edit without applying a nudge to an older origin.

The archive writer used the detected origin when it had no manual override. It used the manual origin when supplied. Six origin checks passed. The two signed detected-grid writes saved reference frames 9,290 and 8,805. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r906/`. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_write_order.py)

All four Mac detected-grid cases updated both loaded copies and saved the same manual grid to the library. A separate case confirmed that an open draft cannot overwrite a newer renderer grid. Fourteen focused Mac tests and the iOS ARM64 syntax check passed. Paired continuation timing and physical A10X response remain open.

R907 replays S4 numbered grid pads through the native button decoder and grid dispatcher. An unlocked, unshifted press writes a relative bar-origin change. Pad one leaves the origin in place. Pads two through four add one through three beats. Release writes no grid change. The numbered write leaves any platter phase pending. Sixty-four pad edges and eight simultaneous Shift and pad presses passed across both sides. [ARM replay](../../tools/fidelity/arm_s4mk2_shift_sync.py)

GenErik now writes the numbered edit on press. It waits for an earlier grid write to settle and preserves the platter phase for the next periodic or exit write. The archive worker matched 24 intervals across three tempos and two output rates. A periodic write, pad press and exit wrote reference frames 88,670, 132,770 and 132,755 in both the archive and the delayed Mac case with the same track on both decks. [Origin replay](../../tools/fidelity/arm_s4mk2_grid_write_order.py)

Twelve focused Mac tests and the iOS ARM64 syntax check passed. Shifted pad actions, paired continuation timing and physical controller response remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r907/`.

R908 matches Shift plus pad four in S4 grid mode. TDJ1 toggles the selected controller's lock on press and writes that value into the track record. Release has no lock action. The archive engine replay covers lock and unlock on both sides. The replay stops at the record-write call. The controller's platter accumulator retains its value through each toggle. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_lock.py)

GenErik keeps the current grid session open while locked. It blocks new platter and numbered edits and lets the same pad unlock the grid. The track lock takes effect on both loaded copies when the same track is on both decks. The preparation queue persists the change. The archive also shows that shifted pads one through three send factor requests of 0.5, 2 and −1. Their engine effect and the exit behavior of a pre-lock nudge while the grid stays locked remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r908/`.

The Mac test locked and unlocked both loaded copies without replacing the active draft. The saved lock agreed with the app, and the platter correction remained available after unlock. Fourteen focused Mac tests and the iOS ARM64 syntax check passed. A concurrent run briefly lacked the peer grid in one existing cold-source case. The same test selection passed on retry. Paired audio timing and physical controller response remain open.

R909 follows the first three shifted S4 grid pads into TDJ1’s deck UI. Pads one and two multiply the displayed source BPM by 0.5 or 2 in single precision. The UI sends the result only when it is above 40 and below 250 BPM. Pad three sends packet `0x38`, which the GUI replay also found on an on-screen button path. The replay covers 16 scaling cases and eight reset dispatch cases across both decks. It stops at GUI dispatch. R911 identifies both packets at the engine. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_tempo.py)

GenErik applies half and double on press for fixed grids. The edit queue uses the last accepted tempo and preserves the current grid origin, downbeat and unsaved platter correction. The Mac tests cover press, hold, release, Shift with Sync held, the two exclusive bounds, the parked cue and the saved grid after exiting. Six focused Mac tests with 12 cases and the iOS ARM64 syntax check passed. The first run toggled grid mode off in the input fixture before it reached pad two. The corrected fixture passed. Shifted pad three, exit while still locked, and physical response remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r909/`.

R910 verifies S4 grid exit after a platter nudge and a lock. In TDJ1 the lock blocks the periodic write, but exit sends the pending signed offset to the same worker as an unlocked exit. The archive replay covers 56 exits across both lock states, including offsets above and below the periodic threshold. Three signed offsets produced saved origin frames 44,115, 44,085 and 44,717. The worker replay stops at the saved-record call. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_wheel.py)

GenErik now saves the pending platter offset on exit and retains the lock on both loaded copies and the library track. The previous source lost all three corrections. Six serial Mac tests with 13 cases and the iOS ARM64 syntax check passed. A concurrent run of the existing cold-source test briefly lacked the peer grid. Physical response remains open.

The archive’s engine worker at `0x5B848` collects a deck position and passes the timestamp to `0x340B84`. The estimator at `0x340BFC` returns an estimate from two or more timestamps. R911 maps that worker to packet `0x39`. The final fit and commit path requires its own replay. Evidence and disassembly are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r910/`.

R911 matches Shift plus pad three. The archived GUI sends `0x38` on press. The primary engine switch subtracts one from the packet number before indexing its branch table. Executing the switch routes `0x38` to the reset worker at `0x5C268`. Actual tempo taps use `0x39`. Across both decks and 18 reset cases, the worker clears the manual grid origin and requests the detected tempo and phase when they differ. The replay captures the saved-record call and those requests. Voice continuation and the effect on a pending native platter correction remain open. [ARM replay](../../tools/fidelity/arm_s4mk2_grid_reset.py)

GenErik runs the reset through the S4 fixed-grid edit queue. It uses the existing Reset baseline, which selects an imported Traktor grid when one is available and analysis otherwise. The stopped cue and any pending platter nudge stay in place. GenErik blocks the reset while the grid is locked. Seven serial Mac tests with 15 cases and the iOS ARM64 syntax check passed. Physical controller response and the commit timing of actual Tap tempo remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r911/`.

R912 follows TDJ1’s reset and the next S4 grid write in one archive sequence. Reset restores the detected tempo and origin, keeps grid mode open and preserves the pending platter correction. If a periodic poll consumes an offset above 10 ms, exit writes no second correction. Otherwise exit saves the signed offset against the detected origin. Both banks and both initial tempo states passed all 32 sequences. The other controller’s pending offset stayed intact. The replay records the grid passed to the deck callbacks. Actual audio continuation remains open. [ARM replay](../../tools/fidelity/arm_s4mk2_reset_platter.py)

The current GenErik behavior agrees with the archive. Five serial Mac tests with 11 cases passed on the same executable built and verified in R911. The tests cover reset with a pending nudge, locked exit, a delayed write on both copies, and stale draft rejection. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r912/`.

R913 follows the S4 grid reset into TDJ1’s playing voice. The archive runs both native source-time conversions around the grid replacement. The resulting beat ticks differ after reset, and convert back to the previous source time and loop edges within half a grid tick. Sixteen cases passed across both decks, Sync, an active loop, and with and without a BPM change. The replay stops at the continuation call and supplies the voice position. [ARM replay](../../tools/fidelity/arm_s4mk2_reset_platter.py)

GenErik previously moved the playhead from frame 12,256 to frame 8,124.218 in one synced loop and to frame zero in another. S4 reset now replaces the grid without seeking or realigning playback. The transport retains the loop edges and validates a streamed source before publishing the change. Seven serial Mac tests with 18 cases and the iOS ARM64 Swift and C syntax checks passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r913/`. Paired listening, reset with a second active synced track and physical controller response remain open.

R914 replays reset with two distinct tracks playing in Sync at a 128 BPM shared clock. In all 24 cases TDJ1 keeps the shared clock and other track’s voice unchanged. The reset deck requests a continuation and a separate alignment. The alignment uses the next whole clock beat, or the current beat at an exact boundary. This is independent of the first continuation’s roughly 12 ms lead. The replay checks the source target for both normal and loop continuation, with and without a tempo change. It stops at the scheduled voice calls. [ARM replay](../../tools/fidelity/arm_s4mk2_reset_platter.py)

GenErik preserves the other track and the shared clock for reset on either deck. The current reset path applies the grid without issuing a second alignment. Four focused Mac tests with ten cases and the iOS ARM64 syntax check passed. The initial host fixture left one deck queued for Synced Play. The final fixture starts both decks before enabling Sync. Matching the second native request and checking its order when the request coincides with a beat boundary remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r914/`.

R915 adds the S4 grid-reset alignment that R914 found when two synced decks are audible. GenErik keeps the current source position and shared clock at reset, then schedules the selected deck at the next whole beat. It uses the current beat when the reset lands on its boundary at the archive’s clock resolution. The queued target wraps inside an active loop. An existing jump retains ownership of the queue. The app validates the original and scheduled stream reads before committing the grid.

All four baseline cases reproduced the missing alignment. The host checks compare the scheduled deadline, normal and loop targets, playback before and after the deadline, and the reference deck and clock. They also cover a muted synced reference. Eight serial Mac tests with 24 cases, the 24 dual-voice archive replays, and the iOS ARM64 Swift and C syntax checks passed. The first test rerun hit a floating-point tolerance at the end of the four-sample window. The final test checks the wrapped target and allows numerical roundoff. Paired listening, a cold streamed target on this specific reset path and the archive mixer’s command ordering at an exact boundary remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r915/`.

R916 checks a cold streamed S4 grid reset with two distinct tracks playing in Sync. The baseline worker planned one read using the ordinary grid-edit rule. The reset requires the current source and the scheduled alignment source at the restored rate. GenErik now uses the same beat planner for stream preparation and the renderer. Stream preparation uses a playback snapshot, and the renderer still validates the read against current state before accepting it.

The fixture uses two streamed files with Key Lock off. It checks that the old grid stays live while the worker fills the cache, then checks the scheduled target and both decks after the deadline. The worker accepted the reset with no preparation failure, and the continuity monitor recorded no dropout. Eight serial Mac tests with 23 cases, all 72 archive reset cases and the iOS ARM64 Swift and C syntax checks passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r916/`. Preparation while the clock crosses the deadline, Key Lock listening and physical performance remain open.

R917 adds a second streamed reset case. The host renders both synced decks past the original alignment beat before the worker submits the prepared reset. The old grid stays live through that render. The renderer uses the current clock to schedule the reset at the next eligible beat and leaves the reference deck alone. The selected deck reaches the new target, the library stores the accepted grid and the continuity monitor records no dropout. This case required no change to the scheduler.

The two streamed cases use Key Lock off and have no active loop. The 72 archive cases verify the native reset and alignment rule. The host case verifies GenErik's worker when preparation crosses a beat. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r917/`. Command queue pressure, Key Lock listening and physical performance remain open.

R918 fills GenErik's command queue before a cold streamed reset and after the stream reads finish. The baseline dropped the reset in both cases. GenErik now retries the reset when space is available and keeps its save callback attached to the pending request. It writes the grid after the renderer acknowledges it. The checks render past alignment on both decks and reopen the library file to verify the save. The archive replay covers the reset rule. Queue pressure tests GenErik's command path. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r918/`.

The first retry applied to all reconciled grid writes and changed two track-load cases. The final retry applies to explicit resets. Exact-boundary archive mixer ordering, Key Lock listening and physical response remain open.

R919 passes the archived reset requests through the native voice queue and renders tagged audio from the command frame. One clock tick before the beat and exactly on it, the alignment cancels the scheduled replacement continuation. One tick after the beat, the replacement continuation plays first and alignment uses the next beat. The latter case starts mixing the alignment voice 254 output frames before its nominal deadline at 44.1 kHz. R922 measures the original voice during the short fade. [ARM mixer replay](../../tools/fidelity/arm_s4mk2_reset_mixer.py)

The 72 mixer cases use prepared synthetic audio and the same mixer timing for requests from both decks. They cover unchanged and changed tempo, loops, and 64-, 128- and 256-frame callbacks. GenErik already matches the beat decision in the host tests. The first host fixture was shorter than two requested alignment positions. The final fixture extends both tracks past the alignment. All 32 Mac cases, the 72 existing archive reset cases and the iOS ARM64 syntax check passed. Matching the archive fade and physical listening remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r919/`.

R920 measures the two tagged voices across TDJ1's scheduled alignment fade. In all 24 cases that waited until the next beat, the outgoing gain falls linearly as the incoming gain rises. GenErik's baseline emitted no incoming audio before the beat. The reset now blends the next source ahead of a scheduled alignment and keeps the playhead on the current source until the beat. For a streamed track, preparation includes the lead-in and the alignment position. The mixer reads the lead-in from the pinned cache.

The six host audio cases compare both fade gains at 44.1 and 48 kHz across 64-, 128- and 256-frame callbacks. They keep the alignment on the beat and detect no missed reads in the streamed loop. The first streamed fixture used a loop shorter than a bar. The scheduler wrapped the target away from the tag. The final fixture uses a four-beat loop. All 40 Mac cases, 144 archive cases and the iOS ARM64 syntax checks passed.

The fade applies to playback that can read PCM directly. Resets due too soon to render the full lead-in and transitions with active spectral Key Lock keep their existing audio path. Those cases, phase across a loop seam and physical listening remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r920/`.

R921 tags the source before loop-in, the beginning of the loop and the loop tail. The replay sets the target of the archived reset near loop-in and runs the native voice queue and mixer. The incoming native renderer starts with its loop reader disabled. Its fade reads forward from before loop-in when the target is near the seam. GenErik's baseline used the loop tail at all six host seam cases. The mixer now reads the original file lead-in, and the stream planner prepares that range. The selected deck still aligns at the scheduled beat inside the same loop.

The replay verifies the source region on each side of loop-in. The exact interpolation across the seam remains open, along with immediate fades, spectral Key Lock and physical listening. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r921/`.

R922 renders the original TDJ1 voice before submitting the reset. At 44.1 kHz, resets with 0, 5, 40, 121 or 242 frames of lead start a 256-frame linear crossfade at the command. With 257 frames of lead, the fade starts two frames later. All 144 warmed renders keep the original voice audible through the handoff and contain no silent frames. The archived incoming cursor advances from its prepared pre-roll on the first callback. Its late source phase is a separate comparison.

GenErik now matches the late PCM gain curve and carries the fade across the scheduled jump. The source cursor still reaches the selected grid position on the beat. The resident baseline diverged in all three late-reset cases. The first streamed fixture used an oversized callback and missed the intended command frame. The final fixture advances in callback-sized blocks and checks the lead before it compares both gain curves, the other deck and stream continuity. Spectral Key Lock, exact source phase and physical listening remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r922/`.

R923 measures the audible source position during and after the late PCM fade. The archive replay pairs a flat tag with a source ramp and compares each late reset with a full-lead reset at the same destination. At zero lead, the archived voice is about 272 source frames behind the full-lead control at 128/120 playback speed. This corresponds to 255 output frames, or about 5.8 ms at 44.1 kHz. The offset persists through the last probe, 1,024 output frames after the beat. Short probe buffers distorted samples at a callback edge. Padding the buffers removed that measurement error.

GenErik's six ramp cases verify that audible source samples follow the scheduled beat in resident and streamed PCM. All 58 Mac cases, 324 archive cases and the iOS ARM64 Swift syntax check passed. GenErik keeps its beatgrid phase and the matched gain envelope. The archive's late source lag is a recorded difference under the project's Sync rule. Spectral Key Lock, exact seam interpolation, later clock correction and physical listening remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r923/`.

R924 starts the archived outgoing voice through ordinary Key Lock playback. It tags raw and stretched cache blocks separately. All 168 cases use the stretched cache at 128/120 speed for the replacement. The 24 next-beat cases start the incoming fade 254 frames before the beat. The other cases cover exact and short lead times. The replay measures the cached mixer output.

GenErik's exact-beat reset now uses the outgoing voice's prepared spectral tail when it covers the full fade. The six host cases use the actual Key Lock processor with resident and streamed audio. They check both gain curves, the source position and the reference deck. Each reset adds one spectral prime at the destination on the selected deck. The baseline failed the fade check in all six cases. All 65 Mac cases, 492 archive cases and the iOS ARM64 syntax checks passed. Spectral fades that begin before the beat and physical callback timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r924/`.

R925 prepares the scheduled Key Lock fade after the renderer accepts a grid reset. A utility worker reads an independent source, renders the lead-in and advances a standby stretcher to the destination. The mixer checks the reset identity, speed and loop bounds before it uses the prepared audio. It takes ownership of the same stretcher on the beat and continues the incoming audio from that state. The worker stops when the reset expires. If the fade window passes before preparation completes, playback uses the ordinary beat reset.

The six scheduled host cases exercise the real spectral processor with resident and streamed tracks. They verify the lead-in, the reference deck and the destination. The trace records zero new callback primes in those cases. Each of the three expired-window cases uses the ordinary reset and records one callback prime. The first onset assertion counted the unused channel's spectral residue at about 95 dB below the incoming tag. The final assertion places its threshold below the first fade step. All 74 Mac cases, 348 archive cases and the iOS ARM64 syntax checks passed. Physical A10X callback timing and short-lead spectral fades remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r925/`.

R926 lets the worker prepare a Key Lock reset until the scheduled beat. The mixer starts the fade on the first frame where it can use the prepared audio. It reads the part of the lead-in that aligns with the beat. On the beat, the prepared stretcher takes over at the scheduled source frame. The old stretcher's buffered tail finishes the fade. A reset that misses the beat still uses the ordinary transition on time.

The baseline rejected preparation in all nine short-lead cases. The new cases cover 5, 40 and 121 output frames of lead, resident and streamed audio, and streamed preparation that becomes available after the lead starts. They verify both fade gains, the scheduled source position, the reference deck and zero new callback primes. All 83 Mac cases, 348 archive cases and the iOS ARM64 syntax checks passed. The host controls when preparation completes. Real preparation latency and the rate of missed deadlines on the A10X still need physical measurements. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r926/`.

#### Beat Fix Tap collection and Apply

R927 replays three TDJ1 editor events on both decks. Tap sends `0x39`, Apply sends `0x3A` and Clear sends `0x3B`. Tap reads the deck's reported source time in units of 100 ns and stores it as single-precision seconds. The stopped deck supplies its parked position. The estimator uses the mean interval from the first to the last tap. It starts a new sequence after a backward interval or a gap above 1.5 seconds. The two decks use the same engine accumulator.

Tap records the source time. Apply reaches the fit when the stored count is a positive multiple of four. Clear empties the sequence. The separate interval command `0x3F` replaces the taps with four positions spaced by one quarter of the supplied interval, then applies the fit. With four taps at 120 BPM, the tested writer requests were 120 BPM at frame 0 with no candidates, 118 BPM at frame 7,497 with an accepted fit, and 120 BPM at frame 5,512 with the supplied 90 BPM fit.

All 49 Tap cases and 121 related archive cases passed. The replay supplies the live voice position and the analysis candidates. It verifies the packet dispatch, the native collector and the tempo and origin at the writer call. GenErik starts writing on the third tap, using uptime and a median interval. The current host test confirms when its estimator starts returning a value. GenErik's Apply and Clear behavior, the archive's audio candidate selection, writer acceptance and paired playback remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r927/`. [ARM replay](../../tools/fidelity/arm_grid_tap_tempo.py)


R928 adds Tap, Apply and Clear to GenErik's fixed-grid Tap mode. Tap reads the current source position from the transport. Apply uses the shared accumulator after a positive multiple of four taps. Clear empties it. A repeated parked position cannot produce a finite tempo. Adaptive grids keep their existing tap behavior.

Apply sends the recorded marks to the existing magnetic fitter. The worker uses prepared events when they are ready. Otherwise the fit uses the tap interval and phase. GenErik keeps the existing bar numbering when it converts the fitted origin. The 72 BPM case matches the archived frame 73,500 origin modulo whole bars. With four supplied events, the native and host fits match at 122.448997 BPM and frame 5,292 modulo whole bars.

All 62 focused Mac cases, 170 archive cases and the iOS ARM64 syntax checks passed. An existing streamed Key Lock case returned a cold-source error during the first run of the final executable. The same executable passed on retry. The Tap cases verify the renderer, saved grid and source position on both sides. Audio candidate timing with a cold cache and paired physical playback remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r928/`.


R931 runs the archived Apply file path with a missing transient file and an unreadable transient file. The fixture bridges file access and platform exception unwinding. The native handler reaches the tap-only fit after both errors. All 12 cases passed across both decks, using 72, 120 and 180 BPM tap sequences.

GenErik checks the disk cache when the deck has no prepared events in memory. A dedicated reader lets the lookup proceed while track preparation is paused. Apply uses the existing fit queue and applies the tap-only result if the cache read fails. The parked playhead stays in place. The host tests hold the performance work gate closed while they exercise the same three cache states.

All 20 focused Mac cases, 187 archive cases and the iOS ARM64 syntax checks passed. Physical timing and paired playback remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r931/`. [ARM replay](../../tools/fidelity/arm_grid_tap_cold.py)

R932 runs Beat Fix Apply through the archive's tempo writer at `0x5BE8C`. When the edited deck is the only eligible synced deck, TDJ1 scales the shared BPM by the new source BPM divided by the previous source BPM. A parked or unsynced companion permits this path. The clock retains its phase at the update within one grid tick.

The solo writer converts the previous voice position and the loop edges to the new grid. They stay at their previous source times within half a grid tick. The parked cue supplies the same source timestamp to the voice. With an eligible synced companion playing, the writer keeps the shared BPM and passes the new grid to the paired tempo handler. The replay supplies voice position reports and captures the renderer scheduling call.

All 96 new archive cases, 148 related archive cases and 36 existing Mac cases passed. The new cases cover both decks, parked and playing edits, an active loop, and a stopped, synced or unsynced companion. The GenErik baseline changed a 96 BPM source grid to 120 BPM at a shared 128 BPM. Its solo path kept the clock at 128 BPM and moved the playhead by about 4,133 source frames at 8 kHz. The equivalent archived solo path raises the clock to 160 BPM and preserves the source position. GenErik's solo clock and voice update remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r932/`. [ARM replay](../../tools/fidelity/arm_grid_tap_writer.py)

R933 gives Beat Fix Apply a solo transport path. The renderer validates the edit and the new shared BPM together. At the update, it keeps the shared clock phase, source position, loop edges and Flux continuation. GenErik uses its existing double-precision clock to keep the source playback rate continuous. Another active synced deck uses the paired tempo-edit path. A queued launch or an active pattern or loop recorder also keeps the shared BPM.

All 58 Mac cases, eight native transport comparisons, 244 archive cases and the iOS ARM64 syntax checks passed. The 96 to 120 BPM solo example raised the clock from 128 to 160 BPM and left the source position and playback rate exact in GenErik. The host tests also cover the saved grid, streamed Key Lock and the queued deck's original launch deadline. The first paired test configuration queued its companion. The final test starts both decks before it applies the edit and checks the queued case separately. Physical timing and paired playback remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r933/`.

R934 follows the archive's S4 MK2 half- and double-tempo packets into the same tempo writer. The controls multiply the saved BPM in single precision and accept results strictly between 40 and 250 BPM. They retain the saved origin. In the replay, halving or doubling a 96 BPM source halves or doubles the solo 128 BPM clock. The writer keeps the source position and loop edges within half a grid tick. A playing synced companion keeps the shared clock at 128 BPM.

GenErik's fixed-grid Beat Fix buttons and S4 pads now use this path. Both retain the grid anchor and downbeat. An S4 pad also retains any pending platter adjustment. The adaptive grid keeps its existing edit path. The archived packet replay covers the S4 controls. The Mac tests exercise GenErik's on-screen buttons as well as its S4 pads.

The 49 tempo and grid cases passed on the Mac, including all 10 new cases. Eight native transport comparisons, 334 archive cases and the iOS ARM64 syntax checks also passed. The wider filter picked up four stopped waveform drag cases. The two cases with Beat Fix open failed their seek expectations. Review those expectations against the archived gesture routing. Physical timing and paired playback remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r934/`. [ARM replay](../../tools/fidelity/arm_grid_tempo_scale_writer.py)

### R994 Cold stripe jumps at the requested bar

GenErik captures the reference beat for a synced bar-quantised stripe jump when the user taps. The seek uses that bar if the destination is ready in time. If the bar has passed, the deck starts at the prepared destination as soon as it can play. The outgoing track continues during preparation.

The 12 paired cases use constant PCM at separate levels on each side of the seek. They cover Sync off and synced bar jumps at 44.1 kHz. In the three late bar cases, the old GenErik renderer moved its target from beat 8 to beat 12. The corrected renderer started the destination within two output frames of the reference once it had the audio. The other nine cases reproduced their previous PCM byte for byte. Resident and streamed PCM matched in all cases. The peer deck matched its uninterrupted control, and no silent frames occurred on the seeking deck.

The TDJ1 mixer still has a different crossfade. Its three late bar cases had gaps of 292 to 356 output frames on the seeking deck. The GenErik replay held the outgoing audio until the prepared destination was available. This comparison covers the tested seek timing and continuity. Physical A10X acceptance remains deferred. The replay inputs and results are in `TestBuilds/r994-streamed-stripe-seek/`. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

All 20 cases across four focused Swift tests passed. They cover bar selection before and after the deadline, track end, loop exit and the existing Sync and quantisation settings. Signed iPad build 349 passed signature, embedded framework and checksum checks. The source and evidence hashes are in `TestBuilds/r994-streamed-stripe-seek/receipt.json`. [Build record](../testing/builds/349.json)

### R994 Stripe jump crossfade before the selected bar

The RC 4 replay isolates the outgoing and incoming PCM gains. The two voices use constant signals at unity rate. In the three ready bar jumps, TDJ1 starts the new voice 256 to 257 output frames before GenErik does. That is about 5.8 ms at 44.1 kHz. TDJ1 advances both voices during the fade. GenErik begins a 2 ms transition from the last outgoing sample at the selected bar.

A host renderer prototype brings the three ready onsets to within two output frames of TDJ1. It keeps the selected bar and final source position. Resident and streamed PCM match, and the peer matches uninterrupted playback in all 12 cases. The nine immediate or late controls retain their original PCM hashes.

Six additional cases deliver the destination during the pre-bar fade. TDJ1 fades the outgoing voice before it can play the destination. The minimum combined gain ranges from 7.5% to 57.5% in the constant-signal fixture. GenErik and the prototype keep the outgoing audio until the existing transition at the bar. The prototype is outside the app source. A mid-window handoff, active loops and spectral Key Lock still need paired checks. The source and replay hashes are in `TestBuilds/r994-stripe-ready-fade/`. [RC 4 build](../testing/builds/349.json)

### R994 Continuous stripe crossfade before the bar

A queued bar jump on a fixed grid can mix the prepared destination during the last 255 reference frames before the bar. The new voice reaches the selected source frame at the bar. With at least 2 ms left to fade, a mid-window delivery uses the remaining time. A later delivery keeps the existing transition at the bar or starts as soon as it is ready after the bar.

In 18 paired replays at 44.1 kHz, the three ready jumps began within two output frames of TDJ1. The two mid-window jumps with time to fade matched the TDJ1 onset. The other 13 PCM captures matched build 349 byte for byte. The seeking deck stayed audible, the peer matched uninterrupted playback, and the final source positions matched. The 12 additional spectral Key Lock controls at 1.25× also matched build 349 byte for byte. [Renderer](../../Replica/Sources/CTDJTransport/TDJTransport.c)

All 26 cases across five serial Swift tests passed. They cover resident and streamed playback, 44.1 and 48 kHz output, cancellation, loop exit, track end and delivery before and after the bar. The concurrent run reported a PCM capacity error. The serial run uses a compact stream pool for the fade fixture. The logs and paired PCM hashes are in `TestBuilds/r994-stripe-prebar-crossfade/`. Physical A10X acceptance stays deferred.

All 52 grid reset and playing Hotcue control cases passed. Signed iPad build 350 passed signature, embedded framework and archive checksum checks. The receipt binds the build and test results to the same app source. [Build record](../testing/builds/350.json)

### R994 Spectral Key Lock stripe crossfade

The build 350 comparison runs TDJ1's spectral voice scheduler and mixer at 0.8× and 1.25×. Each of the 24 cases uses a 44.1 kHz clock and distinct constant PCM markers in the outgoing and incoming caches. The archived requests select the stretched cache at the specified rate. The cases cover 64-, 128- and 256-frame callbacks and four delivery conditions.

In the six ready cases, TDJ1 starts the incoming voice 256 output frames before build 350. If the destination arrives after the bar, the two mixers start it on the same frame. Build 350 keeps the outgoing audio audible during the wait. TDJ1 has 268 to 490 silent frames in these late cases. GenErik keeps the peer audio and matches resident and streamed output in all 24 cases. [Build 350](../testing/builds/350.json)

The archived cache cursor implies that the voice reads about 50 source frames before the selected frame at the bar at 0.8×. At 1.25× it reads 65 source frames ahead. The stripe jump in GenErik keeps the selected source frame at the bar. A tonal comparison of the remaining source phase needs paired audio. [Stripe jump timing](#r994-continuous-stripe-crossfade-before-the-bar)

GenErik now uses the existing off-thread Key Lock preparation for a queued fixed-grid stripe jump. When the prepared voice has time to fade, the renderer mixes it before the bar and hands its state to the deck at the selected frame. The outgoing voice stays audible while the new voice prepares. The existing transition handles a missing voice or a shorter wait.

In the production renderer, all six ready fades start within one output frame of TDJ1. The eight mid-window fades with at least 2 ms available start on the same frame as TDJ1. The other ten paired captures reproduce build 350 byte for byte. All 24 cases keep the peer PCM continuous and the same final source position. Resident and streamed output match.

When the probe withholds the prepared voice, all 24 PCM captures match build 350 byte for byte. All 68 cases across four serial Swift tests passed. The logs and evidence hashes are in `TestBuilds/r994-spectral-stripe-jump/`.

Signed iPad test build 351 passed signature, embedded framework and checksum checks. The receipt binds the replay results to its app source. The source phase comparison on musical PCM and physical A10X acceptance remain open. [Build record](../testing/builds/351.json)

### R994 Spectral stripe phase on musical PCM

The 12 ready-jump replays use two stereo music excerpts at 44.1 kHz, two Key Lock rates and three callback sizes. TDJ1's stretch worker generated the reference cache from the same source PCM used by build 351. The GenErik captures match between resident and streamed playback. The peer matches its separate control sample for sample, and the seeking deck has no silent stereo frames. [Build 351](../testing/builds/351.json)

An archive control changes only the incoming cache cursor. It moves 62 cache frames ahead at 0.8× and 52 back at 1.25× to land on the selected frame at the bar. The control keeps the original fade timing and outgoing PCM. Against this control, build 351 has 151% to 218% relative stereo RMS error in the settled windows. A search of sample offsets up to 128 frames in either direction leaves at least 44% gain-normalised error against the original archive in those windows.

GenErik's reference cache generator matches all 68 incoming and outgoing TDJ1 cache records within 0.000033% relative stereo RMS. An offline incoming-voice replay uses those records at the selected source frame and applies GenErik's fade. Its error against the exact-position archive control is below 0.45% through the incoming fade and below 0.000010% after it. The bounded replay of the incoming span retains one 19,640-byte stereo record after processing three earlier records. The two rates use 11 and 17 worker steps in these fixtures.

The offline result covers the incoming voice. The app still uses the live Key Lock algorithm for that voice. The production handoff from prepared reference PCM to continued playback, the outgoing voice's musical comparison and physical A10X acceptance remain open. Inputs, outputs and hashes are in `TestBuilds/r994-spectral-stripe-music/`.

### R994 Prepared reference audio for spectral stripe jumps

The stripe worker prepares a bounded span of reference PCM at the selected source frame. The renderer uses the span for the entry fade and the first 1,536 reference frames after the bar. It then blends back to live Key Lock over 256 reference frames. The renderer keeps the selected frame and runs the live voice through the transition. Separate buffers let the next jump prepare while the current span plays.

All 12 paired music replays keep the seek position and reproduce the peer deck sample for sample. Resident and streamed playback match. The seeking deck has no silent stereo frames. Relative stereo RMS error against the phase-aligned TDJ1 incoming voice stays below 0.45% through the entry fade. It stays below 0.000011% in the measured windows from 384 to 1,360 frames after the bar.

After the return to live Key Lock, the output matches build 351 byte for byte. The output also matches when the reference read fails or runs past the bar, and when all preparation is withheld. The replays cover two stereo excerpts, 0.8× and 1.25×, and 64-, 128- and 256-frame callbacks at 44.1 kHz. The evidence is in `TestBuilds/r994-stripe-reference-cache/`.

All 78 focused Swift cases passed. The stripe checks cover 44.1 and 48 kHz output, a new jump during the prepared span and Stop from that span. Signed build 352 passed the signature, framework path and checksum checks. [Build record](../testing/builds/352.json)

The comparison covers the incoming voice. The outgoing voice and continued live Key Lock still need a musical comparison against TDJ1. Sustained A10X audio and touch acceptance stay deferred.

### Stripe preview jump out of a loop

R892 replays a detailed waveform tap in stripe navigation mode. The handler calls loop off at `0x2E476` before it reads the tap position and emits the jump reply. The replay follows the native loop flag write and checks the outgoing tap position, four-beat source grid, contact ID and return to the prior mode. All eight cases passed with Sync and the loop each on and off. The fixture stops before the native voice release. [ARM replay](../../tools/fidelity/arm_stripe_loop_commit.py)

GenErik turns off the loop as part of the accepted jump command. A synced jump that waits for the next bar uses the regular loop-exit position while it waits. Streamed playback prepares the exit position and the destination before accepting the command. The baseline failed with an active loop in both resident and streamed playback. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r892/`.

All 37 focused Mac tests and the iOS ARM64 syntax checks passed. The host cases cover immediate jumps with Sync off and a loop active. They also cover queued jumps with Flux on and off, in both resident and streamed playback, through the S4 preview and detail touch path. The archive and GenErik matched all 560 existing stripe timing cases again.

R893 checks what happens if the outgoing audio ends before a stripe jump is due. The archive fixture passes a bar destination and deadline to the native deck scheduler. It supplies position reports one frame before, at and one frame past the file boundary, then renders the scheduled destination. A report past the boundary clears the voice through the normal position query, and the scheduled destination stays silent. At or below the boundary, the destination plays. All nine cases passed across 64-, 128- and 256-frame callbacks. [ARM replay](../../tools/fidelity/arm_stripe_jump_track_end.py)

GenErik clears pending jumps when the source ends in the renderer. This lets the waveform leave preview and show the end of the track. Both host baselines reached the end and left the jump pending. All six focused Mac tests and the iOS ARM64 syntax check passed. The archive fixture supplies the position report, so exact callback ordering when the jump and end of file coincide still needs a paired capture. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r893/`.

R894 runs the native loop-release clock and audio voice before scheduling the stripe destination. The native renderer generates the position report. With the Flux continuation inside the file, the scheduled destination plays. With that continuation past the file, the report ends playback and the later voice stays silent. A jump due immediately takes over before the Flux release. All 12 archive cases passed across 64-, 128- and 256-frame callbacks. [ARM replay](../../tools/fidelity/arm_stripe_flux_file_end.py)

GenErik now ends a next-bar jump at the file boundary when releasing a loop whose Flux continuation has already passed the end. A jump due immediately goes to its destination. Both host baselines replayed from the audible loop position and left the jump queued. The native release fade and delay still need a common-clock capture. GenErik applies its existing transport fade. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r894/`.

All five focused Mac tests and the iOS ARM64 syntax checks passed. The new test covers immediate and next-bar jumps with resident and streamed audio. The initial immediate-jump assertion used the wrong starting bar phase. The final test reads the phase from the master clock.

R895 compares the outgoing audio after a stripe tap cancels a next-bar jump because Flux has passed the end. With the reference clock at 120 BPM and the tap on a whole beat, TDJ1 starts a linear fade at output frame 272 after the tap and falls below 0.1% of the starting level at frame 527. GenErik falls below the same threshold at frame 87. All three comparisons gave the same timings at 64-, 96- and 128-frame callbacks. The fixture uses a constant signal at 44.1 kHz with Key Lock off. [Paired audio replay](../../tools/fidelity/compare_stripe_flux_tail.py)

Across nine reference tempos and three callback sizes, TDJ1's fade start ranged from frame 271 to 276. The archive rounds a 12 ms lookahead to beat ticks, converts the scheduled tick to an output frame and subtracts the 255-frame lead-in. The measured fade follows a 256-frame linear envelope in those cases. The harness isolates the old voice. It does not establish mixed audio behavior for other release paths or A10X callback sizes. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r895/`.

R896 keeps the live loop reader active for the measured lookahead and fade after a terminal Flux stripe tap. The tap clears the loop indicator and cancels the jump. The renderer ends the deck after the last fade sample. The same loop reader advances through the fade, including any wrap. GenErik converts the archived delay and fade to its output sample rate.

All 21 paired PCM envelopes matched the archive within 0.095 percentage points across seven tempos and 64-, 96- and 128-frame callbacks at 44.1 kHz. At 120 BPM both apps fell below 0.1% at frame 527. The three additional host checks crossed Loop Out during the fade. All 27 archive cases and the 12 R894 and nine R893 archive cases passed. The fixtures use prepared PCM and Key Lock off. Music, Key Lock at unequal rates and physical A10X timing still need paired checks. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r896/`.

The 560 stripe timing comparisons and the iOS ARM64 syntax check passed. All five selected interface tests passed, including cursor movement during the tail with resident and streamed audio. The core loop-exit test passed. One streamed queued-loop case returned `sourceCold` in the combined run and passed on isolated retry from the same build.

R897 replays the terminal Flux tail with Key Lock on, using the two stereo excerpts from R836. At 0.75× and 1.25×, the fade starts at frames 276 and 274 after the tap. Each engine is compared with its own uninterrupted loop. This isolates the release gain from the signal produced by its Key Lock processor. The archive fixture fills both channels with its own stretch worker output.

All 12 stereo pairs passed across 64-, 96- and 128-frame callbacks. The largest error against the expected envelope was 0.000000060 of full scale in TDJ1 and 0.000000030 in GenErik. GenErik's resident and streamed captures matched sample for sample, with no missing output frames in the prepared stream fixture. All 27 constant archive cases and 21 paired regressions passed again. This verifies the envelope on moving stereo audio. Phase-aligned stretch output and physical A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r897/`. [Stereo tail replay](../../tools/fidelity/compare_stripe_flux_music.py)

R898 sends the native position query one output frame before the jump deadline and on the deadline itself. In all 18 archive cases, the scheduled voice renders if the outgoing report is at or below the source file boundary. A report one source frame past the boundary cancels it. The fixture supplies the outgoing report before the scheduled renderer runs. [ARM replay](../../tools/fidelity/arm_stripe_jump_track_end.py)

GenErik preserves a due jump when the final outgoing sample reaches the file boundary at the jump deadline. It still cancels a jump if playback ends earlier. The renderer checks the next output frame against its normal clock and allows a small source-cursor rounding error during resampling. The Mac baseline failed the exact-tie case with both resident and streamed audio. Nine native Mac PCM cases at 32, 44.1 and 48 kHz kept the target audio audible at the deadline. The first combined run hit a full system volume. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r898/`.

The external-volume run passed all seven selected Mac tests. The boundary test includes 18 cases across the three rates with resident and streamed audio. All 560 stripe timing cases, 21 terminal Flux PCM comparisons and the iOS ARM64 syntax check passed. The native replay verifies report and render ordering off-device. Physical callback ordering remains open.

### Cold stripe destination after track end

R983 taps the detailed waveform while a playing deck has 64 output frames left. Its stripe destination needs a file-backed read. The fixture renders through the end before the prepared command reaches the renderer. The immediate and next-bar baseline cases move the cue after the track ends. The waveform follows that late destination.

The renderer now applies a stripe preview jump only while the deck is playing. A late arrival leaves the ended deck at the file boundary. The waveform follows that boundary once the request settles. The host cases cover immediate and next-bar jumps with and without a full mixer queue when the worker submits the prepared command. Deck B's master output matches the uninterrupted control sample for sample.

The archive loop dispatch at `0x2E476` and the end-of-file report replay cover the tap and the scheduled voice. TDJ1 cancels the scheduled destination when the outgoing position report is past the file. The GenErik fixture separately controls file-backed preparation. All 35 focused Mac cases, 598 archive cases and the iOS ARM64 syntax checks passed. The C check reported the existing loop recorder conversion warning. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r983`. [Archive loop dispatch](../../tools/fidelity/arm_stripe_loop_commit.py) · [Archive file boundary replay](../../tools/fidelity/arm_stripe_jump_track_end.py)

### Delay release and re-engagement

R715 traced TDJ1's Delay to native effect 22. The enable handler at `0x19F1C4` closes its feed on lift and starts a 882,000-frame countdown at 44.1 kHz. The renderer at `0x19F57C` returns the repeats that were already in the ring. It fades the return at the end of the countdown, then stops advancing the ring. A fresh press clears its history. [ARM replay](../../tools/fidelity/arm_delay_release.py)

The archive replay passed 64 stereo renders across two pad positions per axis, two clock periods and two block sizes. A separate render ran the full 20-second countdown. The lift passed a later impulse through dry and preserved two repeats from the earlier impulse. GenErik source `74ea096b3` uses the same feed, return and reset rules with its existing 5 ms smoothing.

The baseline missed the first two repeats on lift in both Delay timing modes. On the updated source, 15 core tests passed. The new cases cover the playing and stopped deck, both Delay timing modes, re-engagement and tail expiry after a second lift message. The iOS ARM64 syntax check passed with the existing loop-recorder warning. Logs are in `TestBuilds/r715/`.

GenErik keeps its current repeat spacing and feedback settings. Applying the original response, paired audible timing and A10X cost remain open.

### Delay repeat spacing and feedback

R716 replayed the tempo calculation at `0x3E6B8` and the archived Delay setters and renderer. The mixer sends the bar length as `floor(240 / BPM × 44100)` frames. Delay uses three-sixteenths of that bar, or a dotted eighth note, with a limit of 65,536 frames. A new clock value moves the read position in the existing ring. [ARM replay](../../tools/fidelity/arm_delay_response.py)

The X axis sets feedback from 3276 to 26213 on a Q15 scale. The Y axis sets the return gain. The first repeat comes from the ring directly. A 100 Hz high-pass filter at Q 1 shapes the feedback before it returns to the ring. The replay measures the third repeat above the archived filter's small fixed-point idle offset.

All 47 archived response cases passed, including a change to a longer and a shorter repeat interval. All 64 archived release renders and the full countdown replay still passed. Logs are in `TestBuilds/r716/`.

GenErik source `da7d1edfd` uses the shared master clock in Dotted eighth mode, including on a deck with Sync off. It uses the measured pad axes and filters the feedback before it returns to the ring. Fresh Delay slots use Dotted eighth. Saved slots retain their timing. The Delay timing menu offers Dotted eighth, Sync for the existing beat divisions and Free time for the existing millisecond range.

Thirteen core and 15 interface tests passed. Three impulse cases compared the first repeat, the second repeat and the following sample against the archive. Each compared sample was within 0.00005 of the normalised reference. Twelve release cases covered all three timing choices with Stop and re-engagement. App dispatch, saved state and the inactive pane also passed. The older queue test expected rejection and failed on the baseline and candidate. Its replacement checks that one retry delivers the latest complete request.

The iOS ARM64 syntax checks passed. The transport check retained the existing loop-recorder warning. GenErik keeps its 25 ms tap crossfade on tempo changes to protect continuous audio. The original switches the tap on the next render. Paired comparison of that transition, physical touch timing and A10X cost remain open. Logs are in `TestBuilds/r717/`.

### Reverb and Iceverb release limits

R718 replayed the Reverb and Iceverb renderers at `0x1A48CA` and `0x1A1C90`. Each keeps the active tail on lift and closes the feed. A later impulse passes through dry. A fresh press preserves the tail. The Reverb release limit is `min(10, 0.2 + 20 × X)` seconds. The Iceverb limit is `4.5 + 4.603 × Y` seconds. [ARM replay](../../tools/fidelity/arm_reverb_release.py)

GenErik source `a9b5e0c58` applies those limits and keeps its 20 ms fade at the end. The existing reverb networks still shape the audible decay. Both new tests reproduced a tail beyond the original limit on the baseline. On the updated source, all 12 core tests passed, including the reverb quality and Delay regressions. The archive passed 64 stereo renders and two full countdowns. The iOS ARM64 syntax check retained the existing loop-recorder warning. Paired sound, the exit fade and A10X cost remain open. Logs are in `TestBuilds/r718/`.

### R994 Dotted eighth retiming during silence

TDJ1 moves the Delay read tap at the tempo change. GenErik's crossfade
attenuated a repeat arriving 32 frames later by 52.11 dB. Dotted eighth
now moves the tap immediately when both reads are silent in both stereo
channels. Audible tap changes use the existing crossfade.

All 12 paired quiet changes match the TDJ1 stereo samples for the first
256 frames at 44.1 kHz. They cover 120 to 180 BPM and the reverse, 64-,
128- and 256-frame callbacks, and active and released Delay. Both audible
controls retain their previous PCM. All nine focused Swift tests and the
iOS ARM64 syntax check passed. The archive uses an immediate read change
for audible retiming, which still differs from GenErik's crossfade.
Evidence is in `TestBuilds/r994-dotted-delay-retime/`.

### First Reverb reflections

R719 measured four stereo paths in TDJ1's Reverb. At 44.1 kHz the first reflections arrive after 5,333 frames from left to left, 5,653 from left to right, 5,023 from right to right and 5,987 from right to left. The dry signal arrives immediately. The first wet sample has inverted polarity. Its level changes with size and stays constant from X 0.49 to X 1. [ARM replay](../../tools/fidelity/arm_reverb_reflections.py)

GenErik previously returned a reflection after about 11 ms. Source `85d69f57e` uses the four measured arrival times and interpolates the measured first-sample levels during size changes. The diffuse tail follows those reflections. The renderer allocates the longer delay lines when it creates the effect.

All 480 archived paths passed across ten sizes, two amounts, two inputs, three sample offsets and two callback sizes. Thirteen core tests passed. The new test matches the first sample across all four paths at 44.1 and 48 kHz, with a tolerance of 0.00001 of the dry impulse. The baseline failed 48 assertions. All 64 archived release renders and both countdowns still passed. The iOS ARM64 syntax check retained its existing loop-recorder warning. Later reflections, Iceverb response, paired listening and A10X cost remain open. Logs are in `TestBuilds/r719/`.

### Reverb feedback network

R723 recovered the eight feedback delays, the signed input matrix and the stereo return filter. The size control sets the decay and return gains. The renderer reaches its maximum modeled size just below X 0.5. Ten isolated matrix paths and 20 stereo wet renders passed across five sizes, two amounts and both inputs. [ARM replay](../../tools/fidelity/arm_room_response.py)

GenErik source `679201221` uses the measured delay times and feedback network for the whole tail. It preserves the first reflections at 44.1 and 48 kHz. The compiled host renderer matched 1,310,720 archived samples at fixed pad positions within 0.00000230 of the impulse level. The later tail fixtures reproduced 32 differences on the baseline. The measured ordinary Reverb tail has more gaps than the earlier approximation. The updated density check uses that response and keeps the existing stereo and mono energy checks. All 17 focused core tests passed. The iOS ARM64 syntax check retained its existing loop-recorder warning.

The two-deck Mac benchmark fell from 62–69 to 22–33 ns per frame. Delay-line storage for two slots increased by 147,024 bytes. Paired listening and A10X cost remain open. Logs are in `TestBuilds/r723/`.

### Reverb pad movement and lift

R724 measured a feed slew of one gain step per sample on a 256-step grid at 44.1 kHz. The settled feed uses Q15 gain. Changing the amount affects new input and keeps the reflections already in flight. A size change uses the existing feedback history with the new coefficients. Lifting at zero amount keeps the previous tail. [ARM replay](../../tools/fidelity/arm_room_motion.py)

GenErik source `5a9ff9808` applies amount at the feed and retains the 64-frame feedback stage through size changes. The slew and block duration scale with sample rate. The app still fades at tail expiry and supports a separate command to mute a released tail. Fifteen archived slews and six stereo motion renders passed. The compiled host renderer matched 393,216 archived samples within 0.00000115 of the impulse level. The new transport test failed 16 assertions on the baseline. All 18 focused core tests passed. The iOS ARM64 syntax check retained its existing loop-recorder warning. Paired touch, release expiry and A10X cost remain open. Logs are in `TestBuilds/r724/`.

### Iceverb amount ceiling

R720 measured Iceverb at eight Y positions. The wet signal rises linearly to Y 0.5 and stays constant above it. The release countdown still uses the full Y range. All 48 archive cases passed across three X positions and both stereo inputs. [ARM replay](../../tools/fidelity/arm_iceverb_amount.py)

GenErik source `a8b165380` keeps its existing midpoint level and caps the wet amount there. Re-engagement during the tail restores the capped target. The raw Y position still sets the release limit. Both new host cases failed on the baseline and passed with the 12 other core tests. The iOS ARM64 syntax check retained the existing loop-recorder warning. Absolute wet level, spectral response, paired listening and A10X cost remain open. Logs are in `TestBuilds/r720/`.

### Iceverb filter and delay network

R721 recovered the Iceverb wet path from 48 archived stereo renders at 44.1 kHz. X sweeps two successive band-pass filters from MIDI note 39 to 116, about 78 Hz to 6.6 kHz. Six all-pass stages diffuse the result. The right channel uses the return from a separate 2,662-frame delay. The dry signal keeps its original timing. [ARM replay](../../tools/fidelity/arm_iceverb_response.py)

GenErik source `ce59bc73d` uses this filter and delay network. It scales the delays with sample rate and sets the wet level from the measured semitone gains. The amount ceiling and release limit still follow R720 and R718. The compiled host renderer matched 884,736 archived samples across 27 stereo cases. The largest difference was 0.00000132 of the impulse level. The five new transport cases failed 82 assertions on the baseline. All 15 focused core tests passed on the new source. The iOS ARM64 syntax check retained its existing loop-recorder warning.

The two-deck Mac benchmark fell from 57–68 to 15–22 ns per frame. Delay-line storage for two slots increased by 6,976 bytes. Paired listening and A10X cost remain open. Logs are in `TestBuilds/r721/`.

### Iceverb sweep, lift and re-engagement

R722 traced the filter angle, wet level and input feed during simultaneous X and Y changes. Each keeps 99% of its previous value per sample at 44.1 kHz. The renderer updates the filter coefficients from the new angle and keeps the previous input and output samples. Lift fades the feed while the tail continues. Re-engagement opens the feed without clearing that tail. [ARM replay](../../tools/fidelity/arm_iceverb_motion.py)

GenErik source `97ce05012` applies this smoothing, scales it with sample rate and keeps its existing fade at tail expiry. Six archived renders passed across both inputs and three callback sizes. The compiled host path matched 196,608 samples within 0.00000060 of the impulse level. The new transport test reproduced 28 differences on the baseline. All 16 focused core tests passed. The iOS ARM64 syntax check retained its existing loop-recorder warning. Paired touch timing, tail expiry and A10X cost remain open. Logs are in `TestBuilds/r722/`.

### R994 Iceverb fade at expiry

At 44.1 kHz, TDJ1 starts the Iceverb expiry fade in the last callback
of the release countdown. Its return drops by one step per sample on a
256-step grid. The 64-, 128- and 256-frame replays match that gain within
one fixed-point sample step. TDJ1 returns dry on the next callback.

GenErik scales a 256-frame fade from 44.1 kHz and reaches zero at its
existing sample deadline. Across the three paired Iceverb renders, the
worst relative stereo RMS error near expiry fell from 45.66% to 21.52%.
The remaining difference includes the archive's callback-aligned cutoff.
The tested TDJ1 Reverb returns stay at full gain until the final cutoff.
GenErik uses its 20 ms Reverb fade to keep a continuous transition.
All nine Reverb control renders retain their PCM.

The expiry regression failed at 44.1, 48 and 96 kHz before the change.
All 15 focused Swift tests, six native release checks and the iOS ARM64
syntax check passed after it. The native checks recorded zero render-time
allocations.

Evidence is in `TestBuilds/r994-fx-tail-expiry/`. Physical acceptance stays
deferred.

### Native Reverb and Iceverb validation

R725 restored the native validation probe for the current Reverb and Iceverb renderers. The original probe referenced controls and fields from the earlier reverb design. Source `f0cdd55e6` shares the room-feed control between the transport and probe. The probe checks feedback bounds, stage indices, reset, release, re-engagement and explicit tail mute. It also runs the historical comparison build. [Validation command and baseline](../../Replica/Reverb.md#reproducible-checks)

The paired Mac run passed 45 six-slot stress cases, six release cases, constructor checks and four 60-second decay cases. The probe processed 1,257,444 stereo frames with zero non-finite samples, stale output or render-time allocations in the audited code. AddressSanitizer and UndefinedBehaviorSanitizer passed. The Mac run used the platform's disabled leak detection setting. All 18 focused Swift core tests passed. The iOS ARM64 syntax check retained its existing loop-recorder warning.

Across three runs of the host benchmark, the candidate used 29–52% less wall time than the documented historical baseline across 18 workload and block-size combinations. The highest candidate median p99 was 20 µs for an isolated host block. Hardware processing cost and paired listening remain open. Logs and synthetic renders are in `TestBuilds/r725/paired-final/`.

### Flanger sweep periods

R726 ran the archived `EfxFlangerLFO` pad setter at `0x19fc6e` and renderer at `0x19fd2c`. At 120 and 160 BPM, 88 renders passed across eleven X bands and four Y values. Another 31 checks confirmed the X boundaries. From left to right the periods are 64, 32, 16, 8, 4, 2, 1.5, 1, 3/4, 1/2 and 1/4 beats. [ARM replay](../../tools/fidelity/arm_flanger_response.py)

GenErik source `0b50acf39` uses one period table for the audio renderer and the pad label. The compiled C probe passed 44 checks at 44.1 and 48 kHz. The baseline passed four. The Swift baseline reported 42 division differences and three label differences. Six Swift core tests passed. The full interface target ran out of disk space. A focused executable compiled the production pad display and passed all ten label assertions with the candidate core. The iOS ARM64 syntax check retained the existing loop-recorder warning. Logs and probe sources are in `TestBuilds/r726/`.

The archive also showed a triangle sweep, phase scaling when X changes and a phase pause after the release fade. Y sets the direct gain to `1 − Y` and the delayed gain to `0.75 × Y`. A left-only impulse produced matching wet returns. A right-only impulse passed through the direct path. R727 used these findings to match the audio renderer.

### Flanger audio and lift

R727 matched the 16–88-sample delay sweep at 44.1 kHz, with updates at intervals of up to 128 samples. The delayed signal uses 0.90625 feedback and a 150 Hz high-pass filter. The same left-derived wet signal feeds both channels. X and tempo changes preserve the oscillator's position within its cycle. Lift fades the return and pauses the sweep. Re-engagement resumes from that position and retains the delay history.

The archive can return to full dry gain during the last part of the fade when the render callback is short. At full effect depth and 64 samples per callback, the dry gain jumped from about 75% to full scale. GenErik source `ec05be6d1` finishes the dry fade while the wet path and oscillator stay paused. The paired comparison models this dry gain through lift and re-engagement. The raw archive output remains in the evidence.

Forty-four stereo cases compared 562,408 samples at 44.1 kHz. Peak error after applying the expected dry fade was 0.00003323 of the reference impulse level. RMS error was 0.00000446. The dry correction affected 2,816 samples. The two new transport tests reported 13 assertions on the baseline. All ten focused core tests passed on the candidate. AddressSanitizer and UndefinedBehaviorSanitizer passed on 896,000 frames across five sample rates. The iOS ARM64 syntax check retained the existing loop-recorder warning. [Paired comparison](../../tools/fidelity/compare_flanger.py) · [Native probe](../../tools/fidelity/effect_response_probe.c)

In the isolated six-slot Mac workload, median processing time fell from 75–78 ns to 30–31 ns per stereo frame across 64-, 128- and 512-frame callbacks. The renderer reuses the slot buffer and does not allocate during playback. Paired listening, physical touch timing and A10X callback cost remain open. Logs and renders are in `TestBuilds/r727/`.

### Gater pad, rhythm and lift

R728 traced the Gater factory call at `0x16f7c2`, the `EfxGate` pad setter at `0x1a0b7a` and the renderer at `0x1a0cd0`. The four X bands select one, one-half, one-quarter and one-eighth of a beat from left to right. Touch starts a pulse at the current position. Later pulses follow the grid. Each pulse opens for two-thirds of the period, with 256-sample fades at 44.1 kHz. X and tempo changes use the pending period and clock alignment to place the next pulse. Y blends the dry signal with the gated signal. Lift fades back to dry.

GenErik source `591eae6e9` uses these divisions in the renderer and on the pad. It generates a shared noise signal and shapes it with the measured 200 Hz to 16 kHz low-pass sweep. The sampled noise level had a mean within 0.15% and a standard deviation within 1.6% of the archive. The largest measured difference in a band that contributed at least 1% of noise power was 1.59 dB. The mixer’s state-variable filter kept the noise bounded during rapid X changes. The initial direct-form filter produced a peak above full scale in the stress test.

Thirty-three archived pad and clock checks passed. Nineteen paired timing cases covered 1,187,056 frames at 44.1 kHz. The peak gate-envelope difference was 0.00000012 of the fixture level. The previous build reported 28 failed assertions on the timing tests. Twelve focused core tests, ten label assertions and 896,000 frames under AddressSanitizer and UndefinedBehaviorSanitizer passed. All 44 prior Flanger renders matched byte for byte. The iOS ARM64 syntax check retained the existing loop-recorder warning. [ARM replay](../../tools/fidelity/arm_gater_response.py) · [Paired comparison](../../tools/fidelity/compare_gater.py)

The isolated six-slot Mac workload used 21–22 ns per stereo frame, compared with 23–26 ns on the previous build. Paired listening, physical touch mapping and A10X callback cost remain open. Logs and renders are in `TestBuilds/r728/`.

### Beatmasher pad lengths and capture evidence

R729 linked the Beatmasher menu entry to effect 21 and the `EfxBouncy` factory branch at `0x16f9f8`. The archived pad handler at `0x19c6ec` selects four, two, one, one-half, one-quarter and one-eighth beats from left to right. The renderer bounds the period to 1,600–264,600 frames at 44.1 kHz. GenErik source `06c6d51fd` uses the six divisions for the pad label and renderer. It scales the limits to the sample rate.

Ninety-two archive checks passed across four tempos and the pad boundaries. The host C probe passed all 72 period checks across three sample rates. The previous source passed 12. The Swift baseline reported 19 division differences. Ten targeted Swift core tests and eleven focused pad-label checks passed on the candidate. The iOS ARM64 syntax check retained the existing loop-recorder warning. [ARM replay](../../tools/fidelity/arm_beatmasher_response.py)

A 120 BPM replay pressed at frame 1,024 with the eighth-beat band selected. During the settled repeat, output frames 3,328–3,583 read input frames 572–827. Four amount settings confirmed the dry/loop mix and the return to live audio on lift. In the same press case, the first gain change moved from frame 2,752 to frame 2,560 as callbacks increased from 32 to 256 frames. A later press at frame 7,000 began its transition around frame 11,024. R730 uses these captures to check GenErik's renderer. Logs and tagged samples are in `TestBuilds/r729/`.

### Beatmasher capture, repeats and release

R730 traced the archived enable path at `0x19c48a`, the renderer at `0x19cbdc` and the paired loop readers. A press in the first half of a half-beat cell can retain audio from the start of that cell. A late press waits for the next cell and captures from there. After the first repeat, new readers start at grid edges and crossfade with the outgoing reader. X changes update the period during the hold. Y blends the captured and live signals.

GenErik source `65f11e7b2` stores the rolling history and captured loop in the existing effects buffer. A new track clears both. If the rolling history is too short to capture the current cell, the renderer uses the next cell. The start fade keeps live audio available during the archive's silent pre-roll in a long callback. The release fade runs across short callbacks to prevent a gain jump back to live audio.

Thirteen paired cases cover all six divisions, early and late presses, an offset grid, pad motion and lift. They compared 410,280 stereo frames at 44.1 kHz. The peak sample difference was 0.00000082 outside the two intentional continuity adjustments. Fourteen focused Swift core tests passed. The reload case confirmed that the new track cannot play the previous track's held loop. AddressSanitizer and UndefinedBehaviorSanitizer passed on 941,410 frames across five rates. Previously captured Flanger and Gater renders matched byte for byte. The iOS syntax check retained the existing loop-recorder warning. [Paired comparison](../../tools/fidelity/compare_beatmasher.py)

The isolated six-slot Mac workload used 32–34 ns per stereo frame. The previous renderer used 31–33 ns. A10X callback cost, paired listening and touch timing remain open. Logs and flagged comparison windows are in `TestBuilds/r730/`.

### Digital LoFi pad and release

R731 identifies Digital LoFi as type 8 and follows the archived pad, enable and renderer at `0x19ad1c`, `0x19b92c` and `0x19b970`. X controls the sample clock and quantizer. The stereo clocks run half a cycle apart. At the right end, the clocks disengage and the quantizer uses coarse amplitude steps and shared noise. Y blends the effect with the input. Both axes slew per sample.

GenErik source `4c7947d0a` preserves the held samples between touches on the same source. A track change clears them. A touch on exact stereo silence keeps the output silent and clears any held samples. This avoids the small left-channel offset that the archived quantizer can produce on silence.

Ten paired cases compared 63,504 stereo frames at 44.1 kHz and matched within 2.563 Q24 counts per channel. The cases cover the clock extremes, a centre hold, motion across the pad, bypass, lift and retouch. The transport regression failed on the previous renderer and passed with the change. All 16 focused Swift tests passed. AddressSanitizer and UndefinedBehaviorSanitizer passed on the paired cases and 102,400 additional stereo frames across five sample rates. The iOS ARM64 syntax check retained the existing loop recorder warning. [Paired replay](../../tools/fidelity/arm_lofi_response.py)

The isolated six-slot Mac workload took 48–79 ns per stereo frame across the tested callbacks and pad positions. The previous renderer took 19–24 ns. A10X callback cost, paired listening and physical pad timing remain open. Logs and comparison samples are in `TestBuilds/r731/`.

### Dedicated LP Filter and HP Filter

R732 links the LP Filter and HP Filter menu entries to archived effect types 1 and 2. Both use the stereo filter at `0x1a8378` with pad commands at `0x1a8498`. X sweeps LP from 20 kHz down to 60 Hz. On HP, the leftmost 1% holds the cutoff at 10 Hz. The rest of the sweep follows the 100 Hz to 20 kHz curve. Y sets resonance Q from 0.25 to 6. All three curves use logarithmic spacing.

GenErik source `d0bd6e647` uses the archived pad mapping and menu labels. It retains the stable state-variable filter. Cutoff and resonance changes slew over 5 ms, and press and lift use complementary gains over 256 frames at 44.1 kHz. The archived 32-frame example dipped to 38% of the passband level on press and rose to 162% on lift. Abrupt repeated endpoint jumps also overflowed the archived fixed-point renderer. GenErik's fade and filter slew avoid those behaviours.

Eighty archive checks matched the predicted coefficients exactly. Across 42 paired stereo renders, 774 frequency and channel points above −50 dB matched within 0.145 dB and 0.361 degrees. Forty motion and release cases passed with 16- to 512-frame callbacks at four sample rates. All 18 focused Swift tests passed. The press and lift test matched at 16 and 512 frames. AddressSanitizer and UndefinedBehaviorSanitizer passed. The iOS ARM64 syntax check retained the existing loop recorder warning. [Paired replay](../../tools/fidelity/arm_dedicated_filters.py)

The isolated six-slot Mac workload took 37 ns per stereo frame at held settings and 42–47 ns during motion. The previous renderer took 40–41 ns held and 44–50 ns during motion. Physical touch, paired listening and A10X callback cost remain open. Logs and comparison samples are in `TestBuilds/r732/`.

### Transpose Stretch pitch and Reverse Grain capture

R733 follows the installed Transpose and Reverse entries to types 28 and 29. It runs the selected constructors at `0x1a9d24` and `0x1a6b46`. Transpose interpolates two pitch tables and rounds to a quarter semitone. The centre band passes at unity. X = 0.25 lowers the pitch 12 semitones. X = 0.75 raises it six. The nominal window falls from 146 ms through 80 ms to 45 ms.

GenErik source `a39e6840f` uses the same pitch map for the renderer, pad label and Key Match. Key Match uses the inverse map to select the pad position. Unity skips grain reads and keeps the input history ready. Across 547 paired controls, the exact equal-temperament ratios differed from the archive by at most 0.002661 semitones. All 11 focused core tests and three production label checks passed. The isolated six-slot centre workload took 32–33 ns per stereo frame. The previous renderer took 183–185 ns. Complete grain overlap, press and lift still need comparison. A10X timing remains open.

For Reverse Grain, three cold captures stayed dry before the first full bar of whole-beat frames. A 22,050-frame bar primed at frame 22,047 because the renderer truncates the beat length first. The six tagged sweeps read backwards. The settled rate control rises from 0.01 to 1.0 times normal speed. The tested 1,024-frame callbacks returned to dry on the callback after lift. Warm retouch, repeat windows and the matching GenErik renderer remain open.

AddressSanitizer and UndefinedBehaviorSanitizer passed the probe checks. The iOS ARM64 syntax check retained the existing loop recorder warning. The separate Iceverb pause-tail test failed on both the previous source and the candidate. Logs and tagged audio are in `TestBuilds/r733/`. [Paired replay](../../tools/fidelity/arm_grain_effects.py)

### Reverse Grain capture, repeats and lift

R734 traces the selected Reverse renderer at `0x1a6c9c` and its sample path at `0x1a71f4`. A cold press starts a fresh capture and waits for the bar of whole-beat frames. A warm press uses the audio recorded since the previous capture reset. The repeat length uses a power-of-two count of quarter beats derived from the available capture. X sets the backward rate from 0.01× to 1.0×. Y blends the held audio with the live signal.

GenErik source `33e96453f` uses the archived capture gate, window size and rate. It reads the existing slot buffer and crossfades between repeat readers. A complementary fade keeps the source level steady through press and lift. A short retouch passes live audio until enough fresh samples are available. A stopped deck armed with Reverse Grain can start playback while a new capture fills. Loading a track invalidates the previous capture.

Seventeen archived window sizes matched exactly. Twenty paired runs checked the capture boundary, rate, steady mix and lift. Three warm retouch checks and 25 focused Swift tests passed. The previous renderer failed the cold-bar and pad-rate checks. AddressSanitizer and UndefinedBehaviorSanitizer passed the paired runs and 2,052,900 additional frames across five sample rates. The iOS ARM64 syntax check retained the existing loop recorder warning.

The isolated six-slot Mac workload took 36–37 ns per stereo frame. The previous renderer took 199–201 ns. Exact per-sample overlap, paired listening, physical touch and A10X callback cost remain open. Logs and tagged audio are in `TestBuilds/r734/`. [Paired comparison](../../tools/fidelity/compare_reverse_grain.py)

### Transpose Stretch history, overlap and lift

R735 traces the sample path at `0x1aa098`. TDJ1 records history while the slot is bypassed. It holds a cold slot dry for 6,880 samples at 44.1 kHz at both tested tempos. A warm touch starts a 100 ms blend. The two cubic readers run half a window apart. The grain window follows X. Y scales the blend. The tested archive callbacks returned to dry by the callback after lift.

GenErik source `d324e6e55` uses two readers, the measured window curve and the recovered overlap weights. It prepares grain parameters per callback and retains history between touches. It clears that history on load and eject. The dry return completes in 256 samples at 44.1 kHz across callback boundaries. Unity stays dry.

Seven paired replays matched the engagement gain within 0.28% of the input level. Settled mean read delays differed by at most 10.65 samples. Four tone checks measured the overlap modulation. The initial host run failed two assertions that counted crossings as pure pitch. The revised checks use the measured archive counts. All 26 focused Swift tests passed. AddressSanitizer and UndefinedBehaviorSanitizer passed. Four sample rates produced identical output at 31- and 511-frame callback sizes. The iOS ARM64 syntax check retained the existing loop recorder warning.

Exact reader phase during pad motion, paired listening, physical touch and A10X callback cost remain open. Logs, tagged traces and Mac workload timings are in `TestBuilds/r735/`. [Paired replay](../../tools/fidelity/arm_grain_effects.py)

### Iceverb tail after Stop

R736 found that the old test sent equal and opposite impulses. Iceverb sums its input channels before the filter, so that signal passed through dry and excited no tail. In eight archived renderer cases at 128- and 512-frame block sizes, a single-channel impulse and an in-phase split impulse with the same sum produced identical stereo tails. A pad lift during the silent interval preserved that tail. Opposite polarity cancelled it.

GenErik source `0b52f9609` changes the fixture only. The stopped deck matched an uninterrupted silent source at 8, 44.1 and 48 kHz, including a pad lift in the same callback as Stop. Both output channels retained the decay and the deck stayed at the selected frame. Eighteen 44.1 kHz samples matched the archive within 0.000005 of the dry impulse. All 38 focused host tests, 48 archived Iceverb impulse cases and 120 separate archived Stop cases passed.

The archive replay isolates the Stop command and Iceverb renderer. A paired capture of the complete Stop-to-output route remains open. Local evidence is in `TestBuilds/r736/`. [Iceverb replay](../../tools/fidelity/arm_iceverb_response.py) · [Stop replay](../../tools/fidelity/arm_play_stop.py)

### Transpose Stretch pad motion

R738 traced both read heads while the pad crossed the centre. TDJ1 smooths X by 1% per sample at 44.1 kHz. Each callback retargets the pitch ratio and window from that smoothed position over about 100 ms. Each head keeps the read speed it took at launch. One head starts a new grain at each half-window boundary. The old grain can fade ahead of the next one when the window grows.

GenErik source `4f7705e52` follows this motion, including the initial grain clock and the separate read speeds. It keeps initial unity dry and limits both reads to valid history. It also repeats the parameter update within long renders. The first host run with the archive seed exposed two pitch tests that used one large callback. Both passed after the renderer gained those update boundaries.

Seven paired sweeps at 44.1 kHz used 128- and 512-frame callbacks. The peak ratio difference was 0.00130. The largest window difference was 3.03 samples. Mean read-delay error ranged from 2.10 to 2.36 samples. The largest difference in a block's mean read delay was 9.80 samples. Seven settled replays and all 38 focused Swift tests passed. AddressSanitizer and UndefinedBehaviorSanitizer passed 12 stress cases at four sample rates. The iOS ARM64 syntax check retained the existing loop recorder warning.

The six-slot Mac workload took 73–79 ns per stereo frame with active grain reads, compared with 77–86 ns before. The dry centre took 47–50 ns, compared with 33–38 ns before. Exact movement of the Y amount, phase for other callback patterns, paired listening and A10X cost remain open. Local evidence is in `TestBuilds/r738/`. [Paired replay](../../tools/fidelity/arm_grain_effects.py)

### Transpose Stretch amount, lift and retouch

R739 traced the outer mix at `0x19122e` apart from the grain blend. TDJ1 moves its dry and wet gains in parallel by 128 Q15 units per sample at 44.1 kHz. The distance to the new Y setting sets the duration. A retouch starts from the current gains, even within the lift fade.

GenErik source `88aaa1147` uses the shared mixer gain step. It keeps the prepared amount for the first touch and returns to exact dry at the end of bypass, including within a callback. The stem split remains active while the fade can affect the sent audio. A focused test reproduced leakage into the unsent stem when that guard was removed.

Across 32-, 128- and 512-frame callbacks, all 32,523 gain pairs matched the archive with the dry-return correction. The largest stereo output difference from the corrected reference was 0.000128 of full scale. Seven settled checks, seven X sweeps, 12 sanitised stress cases and 40 focused Swift tests passed. The ARM64 syntax check retained the existing loop recorder warning. Two older Gater stem-send tests failed with the same seven assertions on the previous source and the candidate.

The six-slot Mac workload took 62–66 ns per stereo frame with active readers, compared with 67–70 ns before. The dry centre remained in the same range. Exact grain phase in other callback patterns, paired listening and A10X cost remain open. Evidence is in `TestBuilds/r739/`. [Paired replay](../../tools/fidelity/arm_grain_effects.py)

### Gater and stem sends

R740 found that both older stem-send tests stopped during Gater's first open pulse. At 120 BPM and 48 kHz, the one-beat setting first closes at frame 16,000. The archive also adds the same filtered noise to both channels. An absolute level check during the open pulse includes that noise.

The fixtures in `8f614a13c` measure full and half sends during a closed pulse and use the stereo difference after the opening fade. They verify that a track replacement rejects the old generation's send command and that the unsent path remains audible at 0.85× with Key Lock. Removing the bypass path caused both tests to fail. Removing the generation guard caused the stale-command test to fail. Application source stayed the same.

All 42 focused host tests passed. The archive comparison passed 33 control checks, 19 stereo timing cases and four noise comparisons. Across 1,187,056 frames, the largest measured gate-envelope difference was 0.00000012 of the fixture level. Paired listening and A10X performance remain open. Evidence is in `TestBuilds/r740/`. [Gater comparison](../../tools/fidelity/compare_gater.py)

### Reverse Grain overlap and repeat wrap

R741 traced both sample readers at `0x1a8110` in the archived renderer. Each reads backward one frame per sample. The X position changes the distance between grain starts. A linear blend joins the two reads. At the repeat boundary, TDJ1 checks whether a whole grain fits and carries the excess distance into the next repeat. Both readers hold their positions on lift.

GenErik source `96b8c81fe` follows those rules. It uses a fixed per-frame overlap coefficient based on the archived 64-frame ramp. This keeps grain timing stable across callback sizes. It keeps reads within the valid history and uses the existing complementary fade back to live audio.

Seven tagged replays ran for 84,000 samples after capture. Six had mean source-position errors of 3.09 to 14.67 frames. One 512-frame callback case at X = 0.75 had a mean of 283.88 frames and a median of 21.44. The archive changes its overlap ramp with callback size. The earlier GenErik renderer had mean errors of 187.27 to 4,778.98 frames on the same inputs.

All 17 window checks, 20 paired capture and lift runs, three warm retouches and 42 focused Swift tests passed. The first implementation failed the stopped-deck playback check. Correcting the repeat wrap cleared it. The old speed assertion assumed one reader at a fractional rate. The replacement test checks the first grain at reverse unity speed and confirms that X changes the source position after the first overlap.

AddressSanitizer and UndefinedBehaviorSanitizer passed the paired runs and 1,737,710 additional stereo frames at five sample rates. The stress renders produced identical output at 31- and 511-frame callback sizes. The six-slot Mac median rose from 37 ns to 40–41 ns per stereo frame. The iOS ARM64 syntax check retained the existing loop recorder warning.

Exact overlap during pad movement, paired listening and A10X timing remain open. Logs, failed runs, source hashes and tagged audio are in `TestBuilds/r741/`. [Paired replay](../../tools/fidelity/compare_reverse_grain.py)

### Reverse Grain amount during a held touch

R743 measured the outer wet gain while the pad stayed down. TDJ1 moves it by 128 Q15 units per sample at 44.1 kHz. A half-range move takes about 128 samples. The previous GenErik renderer took 256 samples for each move.

GenErik source `1d56466aa` scales the ramp duration by the distance from the current gain to the requested gain. The dry and wet gains remain complementary. Touch and lift retain the existing fades. The three callback sizes produced identical GenErik output. The largest active wet-gain difference from TDJ1 was 0.00786.

All 42 focused Swift tests passed. AddressSanitizer and UndefinedBehaviorSanitizer passed the amount cases, the seven repeat replays and the five-rate stress run. The previous renderer failed the amount arrival check. The ARM64 syntax check retained the existing loop recorder warning.

X still needs a comparison near grain launch. In one 128-frame replay, a late X move left the archive's next start at a distance of 3,852 frames. GenErik used 6,408 frames. TDJ1 samples the smoothed X value at the start of each callback. GenErik currently uses the value at grain launch. Paired listening and A10X timing remain open. Logs, tagged audio and both X traces are in `TestBuilds/r743/`. [Paired replay](../../tools/fidelity/compare_reverse_grain.py)

### Reverse Grain X motion and callback timing

R744 paired the X snapshot with the overlap ramp. The archive starts each callback at the overlap value reached by the previous callback. The ramp advances from the second sample. At grain launch, X uses the smoothed value from the start of the current callback.

GenErik source `c52d00090` follows both rules. It splits callbacks longer than 512 frames at 44.1 kHz into smaller control intervals. Grain timing can vary by callback size, as it does in the archive. The gain remains complementary and lift still fades back to live audio.

Eight X-motion replays used 32-, 128- and 512-frame callbacks. The largest source-position error was 3.04 frames. Seven fixed-pad replays had mean errors of 1.70 to 2.93 frames. The larger 512-frame case from R741 fell from 283.88 to 1.85 frames. A fixed snapshot interval improved the 128-frame cases but worsened one 512-frame case. Another trial advanced the overlap ramp one sample early. Both trials remain in the evidence folder.

All 42 focused Swift tests and the window, retouch, amount and lift replays passed. AddressSanitizer and UndefinedBehaviorSanitizer passed 2,606,565 additional stereo frames at five sample rates. The six-slot Mac medians rose from 44–47 ns to 48–51 ns per stereo frame. The ARM64 syntax check retained the existing loop recorder warning.

Paired listening and A10X callback cost remain open. Logs, source hashes and tagged audio are in `TestBuilds/r744/`. [Paired replay](../../tools/fidelity/compare_reverse_grain.py)

## Browser, preparation and recording

R653 uses the same protected state for the armed loader warning and the load command. Both queued and playing decks show a warning. VoiceOver identifies the queued status. The warning and existing edge taps passed the host checks. Physical touch and VoiceOver remain open.

Use the original's up-for-A and down-for-B gesture as the directional load reference. Check cancellation and playing-deck protection. Compare Hotcue and stored-loop creation, recall and relaunch. Check saved recordings, tracklists, interruption and recovery. Use the existing host fixtures for saved state and recovery preparation. Five host cases passed. They cover the earlier import and grid-save workflow, load-slider cancellation, cue persistence, saved recording loads and retaining audio after an open failure. Capture original touch timing separately. Build 284 feedback covers perceived startup speed. [Workflow evidence](../../Analysis/Traktor-DJ-1x/05-reference-capture-and-open-questions.md#capture-sessions) · [Build 284](../testing/builds/284.json).

### Load protection on an active deck

R858 replays the resolved browser selection at `0x58896` and the deck load worker at `0x418f0`. The fixture supplies the resolved row and prepared source. The replay follows the archived deck lookup, same-track comparison and old-deck stop. [ARM replay](../../tools/fidelity/arm_resolved_library_selection.py)

All 32 cases passed across both deck destinations, with independent Play, start-request and voice flags. The same track takes the reuse path. A different track reaches replacement with every flag combination. The worker sends stop to the old voice and clears its Play and start-request flags. The opposite deck retains its Play flag. Three unresolved-row cases still preserve the deck state.

GenErik keeps its existing warning and refusal for queued or playing decks. The new host case confirms that a refused load keeps the current track, cue frame and scheduled beat. A second Play cancels the queued start. The next load succeeds while the other deck continues playing. All 11 focused Mac tests passed.

The load guard is a deliberate B03 difference under the continuous-audio priority. A paired iPad capture still needs to verify TDJ1's warning and contact timing before the load message. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r858/final/`.

### Cold load while the other deck plays

R937 follows browser selection at `0x58896` into the original load handler at `0x418F0`. The fixture supplies a prepared incoming object. The handler sets that object's state at `0x17E4DE`, configures its Sync flag at `0x181A40` and reaches the deck state publisher at `0x17DC78`. Reusing the same track bypasses this initialisation. The other deck and its voice retained their sampled state bytes in all 32 cases. The archive fixture does not decode the new track or render the mix.

GenErik opens the source in `PCMCache.prepareAsync`. `PlaybackController.submitLoad` reserves a generation and prepares the source range before submitting the load. `TDJ_LOAD` validates the prepared range before replacing the stopped deck. The test renders the callback at submission and compares the playing deck with an independent no-load control. It also checks source position, clock, master PCM and headphone PCM through the decoder and acknowledgement boundaries.

All four streamed cases matched the control sample for sample at 48 kHz with 128-frame callbacks. The cases cover an empty or parked target with Key Lock off and on at 1.1×. Two related host tests also passed. In the staged run, the load callback took 15–37 microseconds, compared with 11–28 microseconds for the control. The host wrapper measurements include output buffer setup. Decoder setup took 54–188 ms, source preparation took 22–29 ms and acknowledgement took less than 0.12 ms. These host timings do not measure A10X performance. The iOS ARM64 Swift parse passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r937/`.

R938 stages a local streamed open while a waveform PCM cache job holds the shared serial queue. The baseline opens only after the held job reaches its five-second timeout. GenErik now sends local streamed opens to a separate serial worker at user-initiated priority. Whole-file cache writes and source identity checks stay on the cache worker. The change leaves source tickets, renderer acceptance and decoder read-ahead on their existing paths.

The held-writer regression passed after the change. Across two fixed runs, decoder setup took 2.6–5.0 ms in the four peer-load cases. The R937 staged baseline took 54–188 ms. Master and headphone PCM stayed sample-exact in both runs. Source preparation still took 22–24 ms. Eight distinct Mac cases passed, including cold playback without building a full PCM cache, cancellation and rejection of load reservations. The 32 archive selection cases and the iOS ARM64 Swift parse passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r938/`.

R939 measures the incoming stream before `TDJ_LOAD` reaches the callback. The baseline read 720,896 bytes in each case. The worker took 21.2–22.0 ms inside a preparation stage of 21.6–22.9 ms. A trial that signalled ticket completion directly produced similar preparation times. The archived stretch worker ran both queued requests before its next wait and served the second from its cache. This replay covers worker scheduling and cache reuse. It supplies the source samples and does not measure TDJ1 file read times.

The local file decoder now reuses its audio buffer across reads. It copies the planar channels into stereo output with two strided moves. The native cache worker validates the resulting samples before it publishes a block. Direct decoder users still validate their samples. The read-ahead reserve and transport rules stay in force.

The final Mac run prepared the same 720,896 bytes in 5.2–5.6 ms across all four peer-load cases. The native worker's longest service call in each case took 0.60–0.70 ms. Master and headphone PCM stayed sample-exact. All 11 focused Mac cases passed, including mono and stereo file seeks, native waveform PCM, a cold jump, reverse cancellation and prepared Key Lock. A native check confirmed that finite data publishes a table and a NaN fails the preparation ticket. The archived worker and 32 selection cases replayed successfully. The iOS ARM64 Swift parse passed. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r939/`.

### Cold peer load during recording

R974 runs the TDJ1 browser replacement at `0x58896` and `0x418F0` between two output callbacks. The archive output stage at `0x16EA80` feeds the pre-speaker recorder at `0x1901BE`. Both deck destinations and 64-, 128- and 512-frame callbacks preserve the capture cursor, master and isolated headphone samples. The recording appends both tagged blocks in order. The load replay receives a prepared object and the mixer receives tagged PCM at its input. This check does not run the original file decoder or measure concurrent writer I/O. [Archive replay](../../tools/fidelity/arm_load_during_recording.py)

The Mac fixture uses the production stream open and load submission paths, the native four-channel source, and the AIFF writer. It starts recording before the open and renders 128-frame callbacks through decode, preparation, submission and acceptance. The incoming deck stays stopped. The playing deck's source position, clock, master and isolated headphones match the uninterrupted control on every callback. The saved takes match sample for sample and contain every rendered frame.

All four cases passed with an empty or parked target and Key Lock off or on at 1.1×. Submission callbacks took 19–37 µs on the Mac, compared with 13–31 µs for the uninterrupted control. All ten focused Mac cases, 47 archive checks and the iOS ARM64 Swift parse passed. Sustained writer load and physical Z1 and A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r974/`.

### Repeated deck replacement across recording buffer wraps

R975 lets the archived capture writer fill three 2,200-frame cache chunks. It runs the TDJ1 deck replacement after each chunk boundary. Both deck destinations and all three callback sizes pass. Each callback supplies a different tag. Master and headphones match the control, and every recorded tag remains in order. The fixture makes the next cache chunk available before each write. [Archive replay](../../tools/fidelity/arm_load_during_recording.py)

The Mac fixture loops the playing stream at 132 BPM with Key Lock on. It alternates 12 file-backed loads into the stopped deck. The native source renders 128-frame callbacks. The test checks the growing AIFF during capture and paces the accelerated render against file progress. It captures more than three times the 480,000-frame ring capacity. Both output buses and the complete take match the uninterrupted control, with zero dropped frames.

Both Mac runs captured 1,583,104 frames. The final run measured 40.7 µs at the 95th percentile for the 12,288 callbacks between loads. This measures native callback wall time on the Mac under the paced workload. The host may already have the source file in its disk cache. All ten focused Mac cases, 53 archive checks and the iOS ARM64 Swift parse passed. Physical storage contention and Z1 timing on the A10X remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r975/`.

### Cold peer load when the mixer queue is full

R991 fills the 127 standard command slots while the next track prepares. With both an empty and an occupied stopped deck, the baseline rejects the prepared load with `queueFull`. The loader now retains the same generation and source preparation while it waits for a standard slot. Stop and touch releases keep their reserved slots. Cancellation releases the prepared load before it can reach the renderer.

The host fixture compares both output buses and the saved AIFF with an uninterrupted control. It checks that the current deck and master clock advance as before, and that the replacement is ready at the start of its file. All nine focused Mac cases passed. The archive load and recording replay passed 12 deck replacement and capture-chunk sequences. It receives a prepared TDJ1 object and does not impose the GenErik queue limit. The iOS ARM64 Swift and C syntax checks passed. Physical callback and source timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r991`.

### Deck state on session recall

R860 executes the archived session field reader, snapshot setter and launch application for both deck slots. The fixture supplies XML field values and a resolved clip. The launch load call uses `deckpos` as the deck slot. This field does not establish persistence of an audio source frame. [Archive replay](../../tools/fidelity/arm_session_snapshot.py)

Across 64 cases, the archive copied Sync, Key Lock and Flux into the deck. The reader converted the stored loop bounds to fixed point and retained them. The snapshot setter cleared the active loop flag in all 32 cases with a saved active loop. The launch path also cleared the loop indicator. The replay did not start a voice.

GenErik retains the requested active loop on launch. Its host test keeps both decks silent through background audio preparation and checks the first Play from a fractional position just before Loop Out. The streamed renderer wraps to the saved Loop In while the other deck stays parked. All five focused Mac tests passed. Paired A10X launch timing and TDJ1's playhead persistence outside this snapshot path remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r860/final/`.

### Flux on session recall

R861 extends the archived replay to 96 cases. The deck restores Flux when the field is on, clears it when the field is off and defaults to off when the field is absent. Each case also checks the deck slot, Sync, Key Lock and loop bounds. [Archive replay](../../tools/fidelity/arm_session_snapshot.py)

The baseline Mac test reproduced a lost Flux setting on relaunch. GenErik now saves Flux per deck and applies it with the stopped deck's load. A saved streamed Flux loop prepares both its loop bounds and its continuing source position before the deck becomes ready. Older recall records default to Flux off.

The host checks cover streamed recall with a loop and native Music recall without one. The resumed streamed deck wraps at Loop Out, then returns to the continuing source frame when the loop is dismissed. The other deck stays parked. All 16 focused Mac tests passed. Paired iPad launch and first touch remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r861/`.

### Ordinary Hotcue recall

R666 replayed 12,288 occupied Hotcue sequences in TDJ1 1.6.8.67. The replay covers all eight slots, both Play flag states, four Quantize Size values, Sync, Flux and matching or mismatched release slots. It supplies the incoming messages and a shared clock, then runs the original dispatcher at `0x34780` and the cue lookup at `0x1821d4`. [ARM replay](../../tools/fidelity/arm_hotcue_recall.py)

With the Play flag set, `0x36ed0` sends the exact saved position to the seek path at `0x1806f4`. The release handler at `0x373ec` ignores release in that state. With Play clear, the press message retains the exact cue position in field `0x19`. Field `0x1b` carries zero with Sync off. With Sync on, it carries the selected beat fraction, with the four-beat input encoded as one. These are values at the handler boundary. The replay does not measure the audible launch time.

With Play clear and a matching slot, release can clear the slot selection, request the Flux release path, or park the deck at the stored cue. The park branch requires the preview flag at `+0xc2` and an idle voice response. The replay sets those inputs independently. The original iPad touch mapping and audio callback still need verification.

At R666, GenErik's on-screen cue buttons recalled a stopped cue as ordinary playback. Four streamed interface tests and two core tests passed on `0b69488da`. They cover cold recall, preparation while playing, cancel before preparation completes, Sync and stored-loop recall. Local evidence is in `TestBuilds/r666/`.

R668 ties tablet layout control `861` to the press message `0xa4` at `0xf34c4` and release message `0xa6` at `0xf384a`. Its alternate release route at `0xf2f9a` sends `0xa8`. All three carry the pad's slot. The stopped press outputs message `0xa3`. The root dispatch at `0x51f8e` forwards it to the decoder at `0x4d490` and the preview setup at `0x180d28`. Preview setup sets the flag at `+0xc2` and leaves the Play flag clear. This connects the press to the preview release path found in R666. [ARM replay](../../tools/fidelity/arm_hotcue_launch.py)

The replay matched 7,680 stopped Hotcue launches at the audio voice boundary. With Sync off or no audible reference deck, the preview starts immediately at the stored cue. With Sync on and an audible reference, quarter-, half- and one-beat settings round the source to the nearest subdivision. They schedule launch at the first corresponding clock boundary at or after the current clock. Four beats rounds the source to the nearest whole beat and schedules the matching phase in the current or next bar. The original `0x40a58` reference check uses playback state and a gain threshold. The replay supplies the grid conversion and mixer state. Audible onset, release during playback and the handoff from preview to Play still need paired checks. Local evidence is in `TestBuilds/r668/`.

R670 adds a held preview to occupied ordinary Hotcue pads on stopped decks. The Play indicator stays off. Release parks at the exact saved frame, even if the quantised preview used a different frame. A release before launch cancels the queued preview or pending audio preparation. The pad's slot and track generation determine which release can park it. A further 160 archive cases establish that pickup ties round toward the later subdivision.

R670 used GenErik's existing controller cue-to-Play handoff for this gesture. Local evidence is in `TestBuilds/r670/`.

Eight core tests and five interface tests passed on app source `71729f218`. The rendered output stays silent before the tested launch boundaries. Releasing a cold or queued preview leaves the deck on the saved cue. The pad test verifies slot replacement, the Play indicator and the handoff to ordinary playback. The changed transport source passed iOS arm64 syntax checks. The initial pad fixture runs and the corrected tests are retained in `TestBuilds/r670/`.

#### Playing Hotcue timing

R673 replayed 4,096 playing Hotcue sequences from the tablet dispatcher at `0x51290` to the renderer command queue at `0x197b6a`. Each press queues the saved source position immediately, rounded to the archive's 44.1 kHz sample grid. The replay varies Quantize Size, Sync, Flux, the cue and the clock phase. Release sends no second renderer command. A further 2,048 cases exercise the same voice path from the deck dispatcher. The replay supplies the voice registration and stops at the command queue. [ARM replay](../../tools/fidelity/arm_hotcue_recall.py)

GenErik now seeks to the saved frame on an ordinary cue drawer press while playing. Its streamed path keeps current audio running until it can admit the exact destination. The deck retains Sync and the shared clock continues from its current position. Paired audio after a seek through an active loop and other held deck contacts remains open. Local evidence is in `TestBuilds/r673/`.

Four focused host tests passed on `1611afb57`. The pad cases verify all four Quantize Size values with Sync on and off. The cold playing cue emits the same audio as the resident cue after the seek. The host run also covers a general jump during playback and a cold stopped cue release. The transport passed iOS arm64 syntax checks.

#### Hotcue preview to Play

R674 replayed 512 cases from the stopped Hotcue preview through Play and pad release. The archived Play handler at `0x4ced8` reads the preview flag and calls `0x1818f8` through `0x36ebc`. For the ordinary controller states tested, it sets Play intent and clears the preview flag. It keeps both source coordinates and the existing launch time. The later pad release at `0x373ec` clears the selected slot. These cases cover Sync, Flux, four Quantize Size values and cached and live clock inputs. The fixture supplies the pending or active voice state. The separate controller state 9 can restore a clock and remains open. [ARM replay](../../tools/fidelity/arm_hotcue_handoff.py)

The previous app moved from source frame 8599.25 to 9536 at Play in the 8 kHz pad fixture. The new handoff leaves admitted previews at their current source frame and keeps any queued deadline. When Play arrives before the stream admits the preview, GenErik prepares playback with the cue and Quantize Size from the initial press. It schedules from the first available reference boundary after preparation. Paired audible transitions and overlapping deck gestures remain open. Local evidence is in `TestBuilds/r674/`.

Seven focused core tests passed across 17 cases on app source `a661e315a`. They cover release before launch, retained deadlines and audible onset at all four Quantize Size settings. The interface checks cover the cue drawer, cold Play and release, exact cold seeks during playback and pending recall cancellation. The first streamed fixture used an oversized render block. The corrected fixture advances the engine in 10 ms blocks and verifies the reference beat before Play. The iOS arm64 syntax check passed with the existing loop recorder warning.

### Stored-loop pad recall

R675 replayed 4,096 press and release sequences from tablet dispatcher `0x51290` through pad recall `0x36ed0` and release `0x373ec`. The fixture supplies a synthetic saved loop record, a fixed 120 BPM grid and voice state. It observes calls to the audio voice and supplies the platform, message and audio adapters. [ARM replay](../../tools/fidelity/arm_stored_loop_recall.py)

With the Play flag set, the dispatcher sends the exact saved Loop In to the seek command for all four Quantize Size values. The deck keeps its existing loop bounds during this dispatch and release sends no further request. Earlier tutorial evidence describes activation of the saved loop. Capture the original's pad contact, loop indicator and master output to determine where the full playing gesture installs the bounds. [Tutorial evidence](../../Analysis/Traktor-DJ-1x/07-ni-tutorial-video-findings.md#newly-documented-touch-workflows)

With Play clear, the dispatcher sends a held preview. In controller states 1 and 2, it emits both saved bounds in a loop notification. The voice preview uses the existing loop state. In states 6 and 9, the loop setter installs a span before the preview. The one-beat fixture selects state 9 and requests eight slices. The longer fixture skips slice setup. A normal release can park at the exact saved cue even with Flux enabled. With an existing voice loop, release takes a Flux branch or leaves the voice alone. The alternate `0xa8` release skips the normal backend request in state 9.

Sixteen state 9 Play handoffs keep the saved source coordinates and preview deadline. A pending voice skips the local clock call. An active voice sets a local clock when there is none and clears its expiry when one exists. R680 confirms that clearing expiry leaves the clock valid. The initial replay supplied the position for a clock snapshot. Audible continuity still needs paired evidence.

Three core tests and two interface tests passed across nine cases on GenErik source `75c9d2524`. On that source, playing recall installed the saved bounds at the next quantize boundary with Sync enabled. Stopped recall started playback and activated the saved loop. Tests also covered file-backed wrapping and Flux on restart. The recorded original dispatch differed from this workflow. Local logs are in `TestBuilds/r675/`.

#### Playing Hotcue inside an active loop

R676 runs the archived `0x1806f4` seek through voice replacement and five callbacks at `0x194c40`. The fixture supplies a 120 BPM grid, unity playback rate, synthetic PCM and platform adapters. All 48 cases passed. They cover Sync and Flux on and off, with and without an existing loop. [ARM replay](../../tools/fidelity/arm_playing_hotcue_render.py)

TDJ1 uses the exact cue sample without a loop. With a loop active, it installs the existing bounds and starts at the cue inside those bounds. A cue before Loop In or beyond Loop Out starts at Loop In. TDJ1 uses Loop Out for pre-roll when the cue lands exactly on that frame. The callback then wraps to Loop In at playback entry. The separate renderer queue retains the requested cue in the unity-rate fixture. The queue read count stayed at zero over the five callbacks.

GenErik uses the same frame rule for stream preparation and the immediate playing Hotcue. A cue at Loop Out starts directly at Loop In. Nine core tests and four interface tests passed on `c26d93f33`. The checks cover the exact playable frame, continued playback after pad release and preserved loop, Sync and Flux state. The iOS ARM64 C syntax check passed with the existing `TDJLoopRecorder.h` conversion warning. Logs and failed boundary probes are in `TestBuilds/r676/`.

#### Playing Hotcue pre-roll at source boundaries

R784 compared 28 unity-rate boundary cases on app source `33b1bb108cef52236b722d0e03a90ea32eee936a`. The archive ran every case with all four Sync and Flux combinations. GenErik ran each case with resident audio and a prepared stream. Both host paths produced identical samples and uninterrupted output in these fixtures.

The original requests the cue, then starts the replacement read 255 source frames earlier. Its position report stays at the cue while that read is behind it. At Loop In, the first read begins before the loop. At exact Loop Out, the new voice pre-rolls into that boundary and wraps to Loop In on the third 128-frame callback. A cue one frame above Loop Out uses Loop In for the pre-roll target. GenErik's existing seek reads directly from its resolved position.

At track start, the archived replacement voice contributes no samples for two callbacks in this fixture. With a cue at frame 254, it contributes no samples for one callback. The replay measures the replacement voice and leaves the outgoing voice's mixed contribution open.

Five additional archive cases supplied settled resampling rates from 0.5× to 2× at an interior cue. All five kept the same 255-source-frame pre-roll. They changed the rate at which the read advanced. The fixture supplies the settled rate and decoded PCM. Key Lock, rate changes during a seek and the original two-voice mix remain open.

The new probe, original replay and paired timing regression ran off-device. Application source stayed at the R783 revision. The retained logs are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r784/`. [Boundary comparison](../../tools/fidelity/compare_playing_hotcue_boundaries.py)

#### Playing Hotcue voice handoff

R785 starts an outgoing voice through the archived seek route and lets its fade settle. A second Hotcue replaces that voice. The replay runs both renderers into the same stereo buffer at 44.1 kHz and records the outgoing signal before the incoming renderer adds to it. The fixture supplies constant decoded PCM, neutral filters and 64-, 96- or 128-frame callbacks.

In all 54 archive cases the outgoing gain falls linearly from 255/256 to zero at output frame 255. At cues with valid pre-roll, the incoming signal begins at frame one. For the interior cue with 128-frame callbacks, the mixed signal dips 1.20 dB before it returns to its steady level. With a cue at the start of the file, the mix contains one silent sample at 64 and 128 frames per callback and 33 at 96 frames per callback. The original can skip an entire callback when the new voice starts before valid PCM.

All 18 corresponding Mac cases held steady gain at 128 frames per callback. Resident and prepared streaming samples agreed. The reference deck continued throughout the capture, and the stream reported no missing output. The existing 18 paired timing cases and the R784 boundary cases passed again. The 256-frame archive attempt had unequal left and right samples in the replay adapter and remains open.

This evidence covers the unity-rate voice handoff. It leaves Key Lock, cold-stream admission, physical output and A10X load open. The app source is the same as R783. The archive's near-start silence conflicts with the project's continuous-audio requirement. Any implementation needs to retain the outgoing signal until playable incoming audio is available. Logs and per-sample data are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r785/`. [Voice-mix comparison](../../tools/fidelity/compare_playing_hotcue_mix.py)

#### Playing Hotcue pre-roll in GenErik

R786 prepares the earlier source position before it admits an ordinary playing Hotcue. The audio cursor starts 254 reference frames before the cue, which matches TDJ1's first audible tag after interpolation. GenErik scales that distance to the source rate. The display holds at the cue until the audio cursor reaches it. A Stop during pre-roll parks the audio cursor.

The reference-length fade uses the outgoing audio where its PCM remains available. Near track start, GenErik clamps the pre-roll to playable audio and uses complementary gains to avoid the silent interval in R785. A repeat press or a processed outgoing source can use the last mixed sample for the fade. Hotcues within a held performance gesture keep the gesture's existing cursor rules.

The settled unity-rate comparison now matches all 128 tested source tags. The largest onset error in 18 paired timing cases remains 5.828 ms. All 18 paired 128-frame mix cases passed the gain and continuity checks. Another 36 comparisons at 64 and 96 frames kept the steady signal continuous near track start. The largest amplitude error for cues with full pre-roll was 0.000489 in the 0.125-level fixture.

The first cold-file test found that the live cache request dropped the outgoing block as soon as the renderer accepted the seek. GenErik now keeps that block in the live request until the fade ends. All six focused Swift tests passed in the final serial run. The cold-file test matched resident PCM during preparation and through the fade. Two queued-loop variants reported capacity and cold-source errors in the initial parallel run and passed in the serial runs. The C syntax check for iOS ARM64 passed with the existing recorder conversion warning.

In the unity-rate boundary replay, the loop-tail cursor still differs by one frame. Full stored-loop release, processed outgoing audio with Key Lock or stems, paired non-unity PCM and A10X acceptance remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r786/`. [Voice-mix comparison](../../tools/fidelity/compare_playing_hotcue_mix.py)

#### First loop wrap after a playing Hotcue

R787 compared the rendered samples as well as the final cursor. The archived voice checks for wrap at the start of a render segment. A read cursor exactly at Loop Out gets another segment of tail audio. In the 128-frame fixture, a Hotcue one source frame before Loop Out wraps at output frame 384. GenErik previously started its seam at frame 255 in that case.

GenErik now uses the archived segment boundary for the first wrap after an ordinary playing Hotcue. It keeps its short seam smoothing at the new boundary. The stream request includes enough PCM to read past Loop Out. When the tail would reach the end of the file, playback wraps into the active loop.

All 30 paired unity-rate cases passed at 64-, 96- and 128-frame callbacks. They compare 12,340 source tags outside the seam smoothing. The final GenErik cursor points to the frame after the last matched sample. The archive replay reports the cursor before that final interpolation tap. The older one-frame cursor comparison therefore did not measure a one-frame error in the settled PCM. [Loop-tail comparison](../../tools/fidelity/compare_playing_hotcue_loop_tail.py)

The 128-frame replay also matched wrap timing and settled PCM in 16 cases from 0.5× to 1.5× with Key Lock off. The initial fixture shared input and output scratch memory during resampling. Separate buffers removed repeated tags at slow rates. The largest remaining difference after smoothing was 0.047 source tag at 0.8×. The fixture supplies the settled rate and an affine input. Processed audio with Key Lock, full stored-loop release and paired A10X checks remain open. Logs and source tags are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r787/`.

Four native cold-cache cases retained the playing deck when admission failed. The retry matched resident PCM with zero missed samples after preparation. Four Swift checks passed for regular loop and Flux, loop Hotcue, Stop, and stopped preview. The first Swift test process stalled. On retry an existing queued-loop variant reported cold source, and both file-backed Hotcue tests exceeded their time limits in separate runs. The file-backed controller comparison remains open. The C syntax check for iOS ARM64 passed with the existing recorder conversion warning.

#### Playing Hotcue from a locked voice

R790 uses the archive's ordinary Play setup at `0x1791E0`, tablet pad handler at `0x34780` and mixer callback at `0x194C40`. All 34 cases passed over 6,144 output frames after each seek. The fixtures vary rate, Key Lock, cache availability and release timing, with additional Sync and Flux cases. They supply tagged PCM and a fixed 44.1 kHz output clock.

Ordinary Play with Key Lock on requests PCM from the stretch cache at the selected rate. A playing Hotcue then requests unity-cache PCM 255 frames before the saved cue and again at the cue. The outgoing voice continues from its stretched cache and contributes 255 samples. The incoming voice uses the unity cache even when the fixture has prepared stretch-cache PCM at the destination. The Key Lock flag stays set. Pad release sends no follow-up cache request in the measured window.

When the unity cache is ready on callback zero or one, the mix remains audible throughout the handoff. Readiness on callback two leaves one silent sample. Callback four leaves 257. These are controlled cache delays. A longer attempt initially hit a division by zero at callback 21. Supplying the fixed clock multiplier in the callback context resolved that fixture error.

Six Mac cases used a 440 Hz source at 0.8×, 1.25× and 1.5× with Key Lock on and off. Resident and streamed output agreed. With Key Lock on, the settled pitch after the cue stayed within 0.002 Hz of 440 Hz. GenErik currently fades from its last mixed sample when the outgoing voice is spectral. The original's later transport updates, paired musical pitch and processed audio on the A10X remain open. Per-case requests, mix measurements and diagnostic attempts are under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r790/`. [Key Lock Hotcue replay](../../tools/fidelity/arm_playing_hotcue_keylock.py)

#### Key Lock when both playing Hotcues fire

R1013 presses both TDJ1 pads through `0x34780` on one mixer clock. Both incoming voices request unity-cache PCM at the cue and 255 source frames before it. With a ready cache, both fade in from the first nonzero sample while the outgoing stretched voices continue through sample 254. Releasing both pads sends no further cache request and leaves Key Lock enabled. All 12 native cases cover two tempos, three callback sizes and both press orders.

GenErik previously rebuilt both incoming Key Lock processors in one callback. Across the eight short-callback baseline cases, the two rebuilds took a combined 0.80 to 0.90 ms of Mac thread CPU. The accepted pad press now uses the same short-callback rebuild limit as an ordinary waveform drop.

Both cues still dispatch on the same frame. The first callback at 64 or 128 frames uses varispeed for the second incoming voice while its outgoing tail fades as before. Key Lock starts on that incoming voice in the next callback. The host fixture checks the saved cue, the pre-roll cursor and both output buses with and without active loops.

All 39 focused Mac cases and 52 archive regressions passed. The short callbacks each used 0.43 to 0.51 ms of thread CPU on one rebuild. Both buses matched the staged control sample for sample. The iOS ARM64 syntax check retained the existing Loop Recorder warning. Paired music and hardware timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1013`. [Archive pad replay](../../tools/fidelity/arm_dual_key_lock_hotcue.py) · [GenErik checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Rate updates after a playing Hotcue

R791 extends the archived pad and mixer replay to 45,056 frames, about 1.02 seconds at 44.1 kHz. The six cases start at 0.8×, 1.25× or 1.5× with Key Lock on. Sync and Flux are either both off or both on. The source worker supplies tagged PCM and the mixer uses a fixed output clock multiplier.

The deck rate handler at `0x17FE18` accepts the initial rate, changes it to 1.125× and restores the initial value. The display reader at `0x17F468` runs every sixth callback. The Key Lock flag stays on and the replacement stays in its direct-render state. It advances 128 unity-cache frames per callback and issues no further cache requests. There are no zero samples with the prepared cache.

An explicit deck Stop at `0x17FEAA` clears the direct-render state. The ordinary voice Play setup at `0x1791E0` then requests the stretch cache at the restored rate in all six cases. The probe calls these transport routines directly. All 34 short cases match the previous replay, including the cold-cache gaps and pad release.

In six Mac comparisons, GenErik produces the same PCM from resident and streamed sources. With Key Lock on, the 440 Hz test tone stays within 0.003 Hz of its original pitch across the scheduled rate changes. With Key Lock off, the tone follows the selected rate. The archive fixture establishes the cache route and cursor under its fixed clock. Paired musical PCM, the original controller's live clock updates and A10X playback remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r791/`. [Archive replay](../../tools/fidelity/arm_playing_hotcue_keylock.py)

#### Pitch after a playing Hotcue under the mixer clock

R792 feeds a 440 Hz tone to the archived mixer with Key Lock and Sync enabled. The native mixer call at `0x190174` gets the immediate rate and reference inputs from separate clock fields. The probe varies both inputs and uses the scale from the clock writer at `0x16E6FC`.

In seven 160-callback replays, the pad still requests the unity-rate cache. The mixer then resamples its audio. When both clock inputs call for the same sustained rate, the tone settles at 352, 440, 550 or 660 Hz for rates of 0.8×, 1×, 1.25× and 1.5×. Source frames advance at the corresponding rate. When only the immediate rate changes and the reference still calls for 1×, pitch bends during the transition and settles at 440 Hz. All seven mixes stay audible.

Eight Mac cases apply a master tempo change after a synced playing Hotcue. GenErik follows the new rate and preserves the pitch within 0.007 Hz of 440 Hz once settled with Key Lock on. With Key Lock off, pitch follows the new rate. Resident and streamed PCM match exactly. All 40 earlier archive cases reproduce their results exactly.

The archive probe controls the mixer inputs directly. The audio callback reads those inputs from the provider attached through `0x16F4F2`. The live TDJ1 controls that drive the provider, paired musical recordings and A10X playback remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r792/`. [Tonal replay](../../tools/fidelity/arm_playing_hotcue_pitch.py)

#### Outgoing Key Lock audio during a playing Hotcue

TDJ1 continues the old stretched voice as it fades. GenErik now copies that voice's queued samples and prepared overlap before it resets the Key Lock processor at the cue. The fade uses fixed stereo buffers that the engine prepares at startup. Copying the tail needs no new source reads, stretch passes or allocations. If the deck has no fully prepared stretched voice, the current fade fallback applies.

R793 compares the actual fade with uninterrupted playback of a stereo test signal. The new tail passed all 63 non-unity cases across 44.1, 48 and 96 kHz. The worst peak error fell from 0.1711 to 0.0000164 on a full-scale float reference. Resident and streamed PCM matched exactly in all 84 cases, including 21 unity-rate cases. The incoming source in this fixture is silent so the capture isolates the outgoing voice.

Fifty-four archived mix comparisons, 18 timing cases, 10 Stop cases and four cold-cache retries passed. The eight R792 pitch checks reproduced their results on the new build. The iOS arm64 syntax check passed. The live TDJ1 clock, paired musical recordings and A10X callback headroom remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r793/`. [Native fade comparison](../../tools/fidelity/compare_playing_hotcue_keylock_tail.py)

#### Controller clock inputs after a playing Hotcue

R794 traces the archived S2 MK2 fader and jog contact handlers through `ControlBridge` to the audio callback's mixer call. Eight cases cover both decks, both jog directions and 64- and 128-frame callbacks. The tempo fader stores its value and queues command `0x1F`. Its immediate path leaves the mixer override off. Jog contact enables the override on the touched deck. Motion supplies a signed rate and a reference advance. The reference advance scales with the callback length. Release disables the override and the other deck's inputs stay fixed.

The probe feeds the captured inputs to three playing Hotcue replays after one neutral callback primes the standalone renderer. The fader and idle inputs produce identical results in this replay. The jog inputs bend the 440 Hz tone to about 311 Hz in the sampled motion window. The tone returns to 440 Hz after release with Key Lock still enabled.

The tempo command's downstream playback effect, physical wheel calibration and paired iPad recordings remain open. The standalone mixer fixture needs the neutral callback to start the incoming renderer. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r794/`. [Controller clock replay](../../tools/fidelity/arm_hotcue_controller_clock.py)

#### Tempo fader dispatch during a playing Hotcue

R795 replays the S2 MK2 mapping's tempo command through the archived queue, command dispatcher and transport after an ordinary playing Hotcue. The first unforced fader report establishes the physical baseline. Later movement adds the change in normalised fader position times the deck's pitch range to the existing setting. An identical report sends no rate update. The deck constructor sets the default range to 8%.

All 16 archive cases passed across both decks, Sync on and off, and 8% and 16% ranges. With Sync off, the command changes the selected voice's rate. With Sync on, it writes the master BPM and updates the other synced deck's ratio. A selected deck at 150 BPM moves to 145.2 BPM for a half-range decrease on the 8% setting. The archive keeps Key Lock enabled and issues no further source-cache request in this fixed-clock Hotcue replay.

GenErik's transport reached the corresponding local and master rates in 16 native Mac cases. With Key Lock enabled, the settled 440 Hz tone stayed within 0.007 Hz of its original pitch. Resident and streamed output matched exactly. GenErik's S2 MK2 path uses pickup and an absolute tempo assignment. The archived path preserves the current tempo as the anchor for physical fader movement. Raw hardware polarity and paired A10X audio remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r795/`. [Tempo command replay](../../tools/fidelity/arm_hotcue_tempo_fader.py)

#### Relative tempo from S2 MK2 input reports

R796 replays the original 66-byte controller reports through the TDJ1 calibration reader, analogue callback and tempo command queue. Both faders trim 16 counts from each calibrated end stop. Higher raw fader counts produce a lower tempo command. The dispatcher uses the first report as the baseline and accumulates motion until the signed change reaches 0.001.

GenErik now interprets native S2 MK2 fader reports as relative changes at the archived default range of ±8%. The playback controller applies the change to the latest requested rate or master tempo target. If the command queue is full, the next movement builds on the queued target. Other controller profiles and the app's on-screen tempo controls retain their existing input behavior.

All 12 archived report pairs passed. The 16 earlier Hotcue tempo replays reproduced their results. All 10 focused Mac tests passed, including full-queue accumulation after an active Hotcue with Sync on and off. The iOS arm64 parse passed. Paired physical S2 MK2 and A10X listening checks remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r796/`. [Raw input replay](../../tools/fidelity/arm_s2mk2_tempo_reports.py)

#### Relative tempo from S4 MK2 input reports

R879 traced the S4 MK2 fader callbacks at `0x157628` and `0x157696`. The original trims 16 counts from each calibrated endpoint and inverts increasing raw counts. The shared dispatcher uses the first report as a baseline and accumulates movement until the signed change reaches 0.001. With Sync off, it updates the selected deck's rate. With Sync on, it updates the master tempo and the other synced deck's ratio. The archive passed 8,192 raw positions, 6,938 signed messages and 24 dispatcher cases after a playing Hotcue. [ARM replay](../../tools/fidelity/arm_s4mk2_tempo_reports.py)

GenErik uses the established relative tempo command at the default 8% range. Changing the selected S4 deck layer gives the physical fader a fresh baseline, which keeps the destination deck's current tempo. The baseline host test failed nine assertions. All 48 selected Mac tests passed, including decoded S4 motion through a full queue with Sync off and on. The 12 S2 report pairs, 16 S2 Hotcue replays and the iOS ARM64 syntax check passed. Physical fader feel and paired A10X timing remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r879/`.

#### Scratch speed from S2 MK2 input reports

R797 sends 66-byte reports through the archived accessory reader and checks the rate, override and reference counts at the mixer. Each platter has a 10-bit position and a 22-bit timer. The report selects an 88.2 or 96 kHz timing clock. The archive measures the interval between moving reports and divides the count rate by 555. It averages up to five movement samples. A stationary report adds no sample.

The archive held its last rate at 29 ms and set it to zero at 30 ms while contact stayed active. It cleared the samples and kept the window size, so the first move after idle contributed one fifth of its calculated rate to a full window. An ordinary release disabled the override immediately. Above an absolute rate of 3, the tested release kept the override active until the first 30 ms idle update.

GenErik now uses the hardware timing scale, five-sample window and 30 ms idle deadline on both S2 MK2 decks. It converts the measured source speed to the transport rate so that Sync and the tempo fader do not scale platter motion. GenErik seeds the timer on touch and uses modular timer rollover. The archive uses signed subtraction at rollover and can contribute a small sample in the opposite direction. GenErik still ends fast scratches on lift. The archived fast-release tail and paired physical captures remain open.

All 68 archive assertions, eight earlier clock traces and three earlier Hotcue audio cases passed. All 12 focused Mac tests passed. The new renderer cases measured forward and reverse source-frame motion with Sync on and off at 1.25× tempo. Both cases also confirmed that idle stopped the source cursor while contact stayed active. The iOS arm64 parse passed. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r797/`. [Raw scratch replay](../../tools/fidelity/arm_s2mk2_scratch_reports.py)

#### Fast platter release

R798 confirms that the native S2 MK2 lift retains the scratch override above an absolute rate of 3. A lifted platter at or below 3 releases immediately. After a fast lift, a sample at or below 1 changes the provider's internal mode. The mixer still receives the active override and the new rate. Further motion extends the deadline by 30 ms from its arrival. Once 30 ms pass without motion, the override ends. Contact before the deadline restores the held state. All 168 archive checks passed across both decks, both directions and both timing clocks.

GenErik now processes the movement in the lift report before deciding whether to keep the scratch active. Post-lift movement updates the rate and the deadline. At expiry, ordinary rim control returns. Play and a new waveform touch can take control during the tail. The renderer retains its existing scratch rate limit. The effect of the original mode change on downstream command handling and paired audio remains open.

All 13 focused Mac tests passed. The renderer cases checked motion during the tail, resumed playback at expiry, recontact, Play and waveform takeover with Sync on and off. The 68 held-platter assertions and 11 Hotcue regressions also passed. The iOS arm64 parse passed. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r798/`. [Scratch release replay](../../tools/fidelity/arm_s2mk2_scratch_release.py)

#### Playback handoff as the lifted platter slows

R799 runs the S2 MK2 release command `0x26` through deck states 1, 2, 6 and 9. When the deck reports active playback, the release handler at `0x33CA0` schedules a replacement voice. It does so for the low-speed transition and the idle release. A stopped deck in the same fixtures produces no replacement request.

In the warm-cache fixture, a report at source frame 50,000 yields a launch target of 50,512. The renderer starts the replacement at output frame 88,456, 56 frames after the command. The outgoing scratch still follows the platter clock during the two-callback fade. The replacement's PCM and source advance agree across the forward and reverse override cases. Key Lock selects the stretch cache at the deck tempo. With Key Lock off, the replacement advances by 160 source frames per 128-frame callback at 1.25× tempo.

GenErik now starts the existing touch-release path at the first post-lift sample at or below an absolute rate of 1 on a playing deck. Later tail samples do not regain control. A scratch audition that began on a stopped deck keeps its idle deadline. Exact launch projection, the archive's outgoing rate during the fade, and the cold Key Lock handoff still need paired comparison.

All 64 archive cases passed, including 32 rendered handoffs. The 241 archive regressions and 13 focused Mac tests also passed. The host renderer confirmed that a post-lift sample at −1 returns a playing deck to nominal speed with Sync on and off. The iOS arm64 parse passed. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r799/`. [Release voice replay](../../tools/fidelity/arm_s2mk2_release_voice.py)

#### Scratch resume position and output boundary

R800 checks 288 source projections and 144 beat-clock cases against the archive. The release request projects the reported source frame forward by 512 frames plus the age of that report in output frames. With Sync off, the replacement boundary is 256 frames beyond the output position from the supplied beat ticks. The replacement reads from an earlier cache frame. The pre-roll and Key Lock cache use different coordinates from the requested source target.

The host probe ran 72 current transport cases. It paired 48 with archive inputs that used the same command time, platter position and master phase. The synced pairs use unity tempo and a 120 BPM grid. At the reference command frame 88,400 and source frame 50,000, TDJ1 requested source frame 50,512 with Key Lock off. The first cache read and output boundary depended on Sync. The GenErik column records the source position when the release command changes the transport state.

| Sync | Flux | TDJ1 first cache frame | TDJ1 output boundary | GenErik release source frame |
| --- | --- | ---: | ---: | ---: |
| Off | Off | 50,257 | 88,655 | 50,000 |
| Off | On | 50,257 | 88,655 | 88,400 |
| On | Off | 54,870 | 87,945 | 44,300 |
| On | On | 54,870 | 87,945 | 88,400 |

The archived synced boundary can precede the synthetic command. It identifies the planned voice edge. The first audible sample after a real callback receives the command still needs a common-clock comparison. Flux changed GenErik's selected source position in this fixture. The archived standalone handler produced the same requests for both Flux values. This leaves the full Flux path, synced launch geometry, and the audio fade open.

The 64 release-voice regressions passed. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r800/`. [Archive geometry replay](../../tools/fidelity/arm_s2mk2_resume_position.py) · [Host transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Callback timing and the outgoing scratch fade

R801 warms the original scratch voice before it supplies the release command. In 192 warm-cache renders, the first nonzero replacement sample occurs one frame after the later of the planned boundary and the first callback that sees the command. In 168 late cases, TDJ1 starts at the planned cache frame and retains the outgoing fade. It does not skip forward to catch up. The rendered blocks contained no silent samples.

GenErik now keeps reading the outgoing scratch at the last measured platter rate during the S2 MK2 slow-release handoff. The fade lasts 256 frames at 44.1 kHz and scales with output rate. The replacement runs at the deck's nominal speed. The existing release path still supplies the destination and prepares its audio. The existing short transition applies when a clean second read is unavailable.

The native host captures checked forward, reverse and stationary outgoing motion at 44.1 and 48 kHz. The 44.1 kHz streamed fade matched the resident PCM. The 64 archived voice regressions, 84 Hotcue fade regressions and 13 focused Mac tests passed. The 72 existing host resume measurements were unchanged. The exact destination, future callback scheduling, and paired cold-cache audio remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r801/`. [Callback replay](../../tools/fidelity/arm_s2mk2_resume_callback.py) · [Host fade probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Unsynced S2 MK2 resume position

R802 uses the latest audio snapshot when the native S2 MK2 platter slows after lift. The archive projects forward by 512 frames at 44.1 kHz and starts the fade from an earlier read. GenErik scales this interval to the track's sample rate. It accounts for the separate Key Lock cache coordinates when it computes the source entry.

The release command keeps that source entry through preparation and retry. It prepares the destination and the moving outgoing scratch together. With Sync off, an ordinary S2 MK2 scratch resumes at that entry with either Flux setting, as in the archived controller release. If the entry exceeds the file's playable bounds, the deck resumes at its current scratch position. Synced releases and loop, slice and waveform gestures continue through their own release paths.

The 36 unsynced pairs put GenErik within 0.75 source frames of the archived cache entry after conversion to source coordinates. All 96 native projection cases passed. The cold-stream fixture verified that the scratch kept moving during preparation and the release retried at its original entry with zero missing output frames. The 72 baseline resume cases, moving fade checks, 13 app tests and four transport cases also passed. The transport fixture initially used the default Sync setting. It passed after the fixture explicitly disabled Sync.

The scheduled output boundary, synced launch, and paired hardware playback remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r802/`. [Archive and host entry comparison](../../tools/fidelity/arm_s2mk2_resume_position.py) · [Native transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Scheduled unsynced scratch handoff

R803 carries the source entry and the output deadline in the same S2 MK2 release command. GenErik computes the deadline from the active beat clock and TDJ1's 256-frame lead at 44.1 kHz. The renderer keeps the scratch active at the final platter rate until that frame. A late command starts at the prepared source entry on arrival. The deadline does not advance during source preparation.

The deadline calculation matched all 36 archived unsynced boundaries. All 15 native cases passed, including on-time and late handoffs with 64-, 128- and 256-frame callbacks. In the cold-stream fixtures, playback stays audible and retries keep their original source entry before and after the deadline. Waveform drop, Hotcue jump, Play and vinyl brake take priority over a pending release. The existing position and fade regressions passed. Thirteen focused Swift interface tests and two Swift transport tests passed.

The scope is an ordinary playing deck with Sync off. Synced release and paired hardware audio remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r803/`. [Native transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Synced scratch handoff on a fixed grid

R804 traces the original S2 MK2 release with Sync on. TDJ1 projects the reported position forward by 512 frames at 44.1 kHz. It rounds that position to the nearest half-beat on the track grid. The master clock selects its nearest half-beat separately. The fade starts 255 frames before that clock boundary. Key Lock changes the source cache coordinates. Flux does not change either choice in the archived controller handler.

GenErik uses those two positions for an ordinary playing scratch on a fixed grid. A late command or a cold source keeps the planned entry. A playable scratch stays audible until the replacement can start. The release uses the existing alignment path for adaptive grids or when the archived entry is outside the file.

All 1,360 archive and host planning comparisons matched, including offset clock anchors and positions on either side of the half-beat rounding threshold. Both synced cold-stream retries kept the planned entry with zero missing output frames. The 15 earlier native deadline cases, the unsynced position and fade regressions and 16 focused Swift tests passed. The archive can request negative cache frames near the start of a track. The rendered result at those boundaries, physical platter response and paired hardware audio remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r804/`. [Archive and host planner comparison](../../tools/fidelity/arm_s2mk2_synced_resume.py) · [Native transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Scratch release before the first sample

R805 renders the S2 MK2 handoff with synthetic audio limited to the file. TDJ1 advances a negative cache position without reading file audio. It divides each callback into segments of at most 128 frames at 44.1 kHz. The first segment with a valid read supplies the incoming audio. The outgoing fade can finish before that segment and leave a brief gap.

GenErik keeps the signed pre-roll position and prepares audio from frame zero. It follows the measured segment timing and keeps the outgoing scratch audible until the first readable segment. It then uses the existing scratch fade to preserve audio continuity.

All 300 archive renders and 61 paired host checks passed. The paired cases matched the handoff frame and came within one source frame of the archived read. The resident and streamed host fixtures had no silent output during the wait. Seventeen focused Swift tests, 192 earlier archive callback cases and the existing native projections, deadlines and fades passed.

The archive replay also found 24 requests beyond the end of the file. Those cases produced no incoming audio and became silent when the outgoing fade ended. The original deck state at the end of the file, GenErik's terminal handoff and paired hardware audio remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r805/`. [Archive replay and host comparison](../../tools/fidelity/arm_s2mk2_resume_edges.py) · [Native transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Scratch release beyond the file

R806 feeds the archived renderer's position and timestamp into the deck query. TDJ1 clears Play when the source report exceeds the file length. The first terminal query clamps the reported beat to the file end. A report exactly at the file length still reports Play. In all 48 renders with a planned entry beyond the file, the query reported stopped while the outgoing scratch was still audible.

GenErik parks the deck at the exact file length when the planned handoff has no playable entry. It prepares only the outgoing scratch and keeps its 256-frame fade at 44.1 kHz. It treats an entry exactly at the file length as terminal because that entry has no next sample. The other deck retains its playback position and advances on the running clock.

All 96 archived renders and 12 threshold checks passed. Twenty-five native terminal checks passed with early and late commands, and the streamed case had zero missing output frames. Eighteen focused Swift tests and the existing lead-in, deadline and fade checks passed. The original reporting lead for a release that starts inside the file and then reaches its end still needs comparison. Paired hardware audio remains open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r806/`. [Archived deck and audio replay](../../tools/fidelity/arm_s2mk2_resume_end.py) · [Native transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Scratch fade across the end of the file

R807 ran 108 archived renders with a playable release entry near the end of the file. In 78 renders, the entry left less than 256 output frames of playable audio. The archive sometimes clears Play while one or both voices are still audible. Polling every third callback instead of every callback moved the stopped report in 50 of 54 pairs. All 54 pairs retained the same last outgoing sample.

GenErik puts both playheads at the file end when the incoming audio runs out and lets the outgoing scratch finish its existing fade. This preserves audio that the general end transition previously cut short. GenErik uses the audio cursor for the Ended state and keeps the 256-frame fade at 44.1 kHz. The isolated TDJ1 replay retained an outgoing contribution for longer in some early callbacks. The full callback mixer and paired hardware playback still need comparison.

Twenty-five native cases checked continuity at the crossing and silence after the fade, including streamed audio. They reproduced both the incomplete fade and the stale continuing position on the baseline. Nineteen focused Swift tests and the existing native lead-in, terminal, projection and fade checks passed.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r807/`. [Archived fade and deck timing replay](../../tools/fidelity/arm_s2mk2_resume_tail.py) · [Native transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Scratch release through the deck mixer

R808 runs the archived audio callback through the deck mixer at `0x190016`. The fixture supplies the platter clock and tagged PCM. It reads the stereo mix before the later output stages. TDJ1 divides the hardware buffer into segments of at most 128 frames.

GenErik now uses the same segment boundaries for a scratch release that starts before the file. With a 512-frame callback, the old source could hand off at the wrong segment because GenErik counted from the middle of the buffer. The corrected renderer reaches the same first readable segment as TDJ1 in all six host comparisons. The source entry differs by at most 0.75 frames. The native regressions and 19 focused Swift tests passed.

The 228 archive renders cover ordinary playback and both file edges. In the ordinary cases with a 56-frame lead and a 256- or 512-frame buffer, the outgoing contribution extends to 328 frames from the planned boundary. A 64-frame buffer gives 264 frames in those cases. GenErik retains the existing 256-frame fade while the two gain envelopes and later output stages remain open. Paired hardware playback also remains open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r808/`. [Archived mixer replay](../../tools/fidelity/arm_s2mk2_mixer_release.py) · [Native transport probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Linear scratch handoff gain

R809 measures both voices around TDJ1's gain routine at `0x18DCA0`. The outgoing ramp starts at 255/256 and falls by one step per sample. The incoming ramp starts at zero and rises by one step per sample. TDJ1 can hold the incoming gain at 255/256 until the next mixer segment. The archive gain arithmetic matched all 56,752 sampled values across 68 renders.

The longer outgoing contribution comes from the separate voice filter at `0x191178`. In the 0.5× platter fixture, the old voice's ramp reaches zero before the filter output does. The five-coefficient fixed-point calculation reproduced all 64,896 checked filter samples across forward and reverse platter motion.

GenErik uses the verified linear incoming ramp for scratch release. It reaches full gain at the end of the ramp. In the baseline 44.1 kHz fixture, the extra first-segment curve caused a maximum gain error of 0.12549. The 12 host comparisons at 44.1 and 48 kHz agreed with the linear model within 0.00000003. Nineteen focused Swift tests and the native scratch regressions passed. All 24 Hotcue renders matched the baseline sample for sample. Matching the voice filter and the final gain step at mixer boundaries, and verifying paired hardware audio, remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r809/`. [Archived gain and filter replay](../../tools/fidelity/arm_s2mk2_release_gain.py) · [Native gain probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Mixer boundary gain and scratch filter coefficients

R810 completes the incoming scratch ramp at the mixer boundary. When the ramp ends inside a segment, GenErik holds its last gain step until the next segment and then uses full gain. The outgoing scratch read ends when its ramp finishes. All 24 native gain cases passed at 44.1 and 48 kHz with 128- and 512-frame buffers. The earlier scratch checks, 24 Hotcue renders and 19 focused Swift tests passed.

The TDJ1 mixer feeds the filter with the absolute platter rate limited to 0.2–1. It maps that control logarithmically from 20 Hz to 20 kHz and limits successive cutoff updates to one octave. The archive computes the five low-pass coefficients at 44.1 kHz and truncates them to Q24 fixed point. The independent calculation matched 85 coefficient updates in direct calls and all 128 calls captured through the mixer. The mixer sweeps covered reverse, stationary and above-unity platter motion.

GenErik still needs to carry the filter history through platter motion and release. Paired hardware audio and sustained A10X performance remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r810/`. [Archived coefficient and mixer replay](../../tools/fidelity/arm_s2mk2_voice_filter.py) · [Native gain probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Scratch filter history at release

R811 gives the native S2 MK2 scratch voice a stereo low-pass filter. The absolute platter rate sets the cutoff target. The mixer moves the cutoff by at most a factor of two per segment. When the slow-release fade begins, the outgoing voice keeps its filter history. The filter processes that voice after its gain ramp and continues through the rest of the final mixer segment. The replacement voice bypasses the scratch filter.

The original mixer supplied all ten coefficient sets used in the 44.1 kHz fixture. All eight native cases matched the reference for the checked held and release samples. They cover both platter directions, in-memory and streamed audio, and release at a mixer boundary or 25 frames into a segment. The streamed cases reported zero missing output frames. The earlier renderer failed this fixture. The previous native scratch and gain cases and 19 focused Swift tests passed. The C source also passed the iOS arm64 syntax check.

Paired scratch audio and A10X timing remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r811/`. [Native filter probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Held platter motion near zero and at unity

R812 traces the held S2 MK2 scratch cursor and the gain before the low-pass filter. Every 22 mixer segments, TDJ1 updates a rate correction from the mean difference between the count-derived reference and the reported speed. A rolling mean of ten corrected speeds sets the scratch read rate. A change of direction can leave the cursor moving briefly in the previous direction.

The gain uses the absolute reported speed before correction. Below 0.03, TDJ1 ramps the input to zero over the segment. When the speed returns above the threshold, the next segment ramps back up. The low-pass filter processes that signal. The check matched 558 segment updates and 130,944 stereo gain samples across ten runs. The runs included five callback sizes and exercised both signed encoder counts and zero counts.

In 155 paired callbacks with zero count input, GenErik's cursor differed from the archive by up to 597.16 source frames with 128-frame callbacks and up to 1,669.49 with 512-frame callbacks. The commanded speeds and callback sizes matched. This is a synthetic motion test. Native integration still needs signed counts that survive command replacement and sufficient prepared audio in both directions during reversals.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r812/`. [Archived motion replay](../../tools/fidelity/arm_s2mk2_held_motion.py) · [Native cursor probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Native held platter motion and gain

R813 sends the cumulative signed encoder position with S2 MK2 scratch commands. The renderer takes the difference once per audio callback. It applies the 22-segment correction and ten-segment mean to the scratch cursor. The latest platter speed still controls the filter and the near-zero gain ramp. Source preparation covers both directions while the averaged cursor changes direction.

The cursor stayed within 2.58 source frames of the archived renderer across 620 paired callbacks at 44.1 kHz. The runs covered five callback sizes, resident and streamed audio, and motion with and without encoder counts. Streamed runs recorded zero missing output frames and zero source read misses. The unity and near-zero gain fixture and eight filter and release cases matched the reference for all checked samples. Twenty focused Swift tests passed. The earlier scratch and gain probes passed, and all 24 Hotcue renders matched the previous source.

GenErik retains the encoder movement when two reports have the same timestamp. It reuses the last finite speed because TDJ1 can emit infinity in that case. The cursor match uses GenErik's existing interpolator. Paired scratch audio, exact source interpolation and sustained A10X performance remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r813/`. [Archive and native cursor replay](../../tools/fidelity/arm_s2mk2_held_motion.py) · [Native filter and release probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Four-point scratch interpolation

R814 uses the archived four-point interpolator for the native S2 MK2 scratch voice. The taps follow the read direction. In reverse, the first tap is one frame behind the integer cursor. The scratch voice retains the single-precision fractional phase between mixer segments and through the outgoing fade. When the taps fit in one stream block, the renderer uses the same pinned span for all four.

The archive replay verified the taps, phase and polynomial in 13,056 calls. Across 10,240 output frames after startup, the highest normalized PCM error fell from 0.06110 to 0.000000179. The comparison covered forward and reverse motion, direction changes, a stream-block boundary and a patterned outgoing fade with silent replacement audio. The streamed cases recorded zero missing reads. The prior scratch motion and release probes, 24 Hotcue renders and 20 focused Swift tests passed.

The comparison keeps the first 384 output frames in its results separately. The archived fixture starts with a 256-frame voice gain ramp. The startup window still showed a maximum normalized PCM difference of 0.01724. Trace the platter press from an already playing deck to establish when that ramp applies. Paired hardware audio and sustained A10X performance remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r814/`. [Archive and native interpolation replay](../../tools/fidelity/arm_s2mk2_scratch_interpolation.py) · [Native audio probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Platter press on an already-playing deck

R815 replays the original S2 MK2 platter-down message `0xB0` from both controller sides. The deck handler retires the playing voice and starts a separate scratch voice. The new read starts 255 frames before the requested source position at 44.1 kHz. In the fixtures this was 254–257 frames before the latest mixer report. With Key Lock on, the report already converts the playback cache cursor to a source position.

The old playback voice fades out over 256 frames as the scratch voice fades in. The old voice keeps its playback path. With a stationary platter, the scratch voice is silent while the old voice continues to fade. The archive verified 27,648 gain samples across 54 cases. The cases covered three callback sizes, three playback rates, Key Lock on and off, and motion that starts on the press, after one callback, or stays still.

The 1,536 native comparisons reproduce the remaining gap. For a stationary press, TDJ1 rendered 255 nonzero playback samples and GenErik rendered 88 at 44.1 kHz. GenErik also kept the press cursor at the mixer report. The implementation still needs the two-voice entry and its source read. Physical validation remains open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r815/`. [Archive press replay](../../tools/fidelity/arm_s2mk2_scratch_press.py) · [Native press probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### Native S2 MK2 press handoff

R816 starts an ordinary playing S2 MK2 scratch 255 source frames before the current playhead at 44.1 kHz. The first accepted contact or motion command starts the handoff. The renderer fades the old playback voice over 256 output frames and applies the incoming gain before the scratch filter. Key Lock supplies a rendered tail for the old voice. The read and fade lengths scale with the relevant sample rates.

The archive and native comparison covered 144 resident and streamed cases and 103,680 output frames at 44.1 kHz. It varied callback size, deck rate, Key Lock and the first platter motion. The stationary press gave 255 audible tail samples. The read entry was within two source frames of TDJ1. Maximum normalized audio error was 0.000033 with Key Lock off and 0.00121 with it on. Streamed runs had zero missing reads. Twenty focused Swift tests passed. The previous scratch comparisons and all 24 Hotcue renders matched their previous output.

R817 covers pre-roll at the start of the file. Presses during active loops or other fades, paired scratch audio and sustained A10X performance remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r816/`. [Archive and native press replay](../../tools/fidelity/arm_s2mk2_scratch_press.py) · [Native audio probe](../../tools/fidelity/s2mk2_resume_position_probe.c)

#### S2 MK2 scratch press at the file start

R817 matches the ordinary playing press entry at 44.1 kHz. TDJ1 rounds the mixer position to the nearest beat tick, rounds back to a whole source frame, then subtracts 255 frames. GenErik keeps negative pre-roll in the scratch renderer. The display and stream planner hold at the first valid frame.

TDJ1 advances the silent cursor by the segment travel plus four source frames while a full read would cross the file start. The scratch voice can read from the next eligible segment. When the old playback cursor starts at zero, its fade begins with one silent mixer segment. The old voice can read during the first segment when it starts at frame one.

The replay compared 84 archive cases with 168 resident and streamed cases across seven start positions, three callback sizes and four platter rates. All callback positions matched across 129,024 paired frames. Maximum normalized audio error was 0.0000373, with zero missing stream reads. The 144 ordinary press comparisons, 24 Hotcue renders and 20 focused Swift tests passed. Near-start release during the press fade, loop overlaps and paired hardware checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r817/`. [Archive and native file-start replay](../../tools/fidelity/arm_s2mk2_press_file_start.py)

#### S2 MK2 lift during the file-start press fade

R818 checks the original S2 MK2 queue on both decks. A lift at up to 3× in either direction emits the contact-end packet and the playback-resume packet. Above 3×, contact-end ships alone and the existing coast path remains active. All 18 packet checks passed. GenErik now schedules resumed playback on a slow lift or when the coast reaches idle. A reverse scratch can stay before the file until that deadline.

The warm mixer replay lifts the platter before the initial 256-frame fade finishes. The archive keeps the original playback tail on its first fade while it schedules a third voice. In the tested unsynced cases at 44.1 kHz, the replacement starts 255 to 257 frames after lift. When scratch gain is still rising at the start of the mixer segment containing the deadline, TDJ1 can reverse that ramp at the segment start. The replacement starts at the planned frame.

The comparison used each archived resume position and deadline in the native mixer. All 160 stationary and reverse pairs passed across 116,480 frames with a maximum normalized audio error of 0.0000161. Of 160 forward pairs, 106 met the same comparison tolerance of 0.00004. The other 54 still differ around the gain handoff. All 20 focused Swift tests passed. They include controller routing and the native deadline from the file start. Exact resume position from the archive's separate scratch report, the remaining forward gain change and paired hardware acceptance remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r818/`. [Controller and mixer lift replay](../../tools/fidelity/arm_s2mk2_release_file_start.py)

#### Overlapping S2 MK2 press and release gains

R819 reverses an unfinished scratch press ramp at the start of the mixer segment that contains the resume deadline. The scratch voice ramps down from its current gain before filtering. It stops at the segment boundary after its gain reaches zero. The replacement starts at the scheduled frame. If the original playback voice still has audible fade samples, it plays those samples on its own ramp.

At 44.1 kHz, the tagged PCM replay used eight callback sizes from 32 to 512 frames. It supplied the archived resume positions and deadlines to both resident and streamed playback. All 716 pairs with nonnegative resume positions matched across 545,496 frames. Maximum normalized audio error was 0.0000373. This includes all 54 forward differences from R818. Twenty focused Swift tests passed. The 24 Hotcue renders and original press probes reproduced their previous outputs.

Four additional runs used unsynced resume positions of −13 or −2 frames. They still differ because GenErik's unsynced release path expects a playable source position. The signed resume entry, projection from the archived scratch report, and paired hardware checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r819/`. [Controller and mixer lift replay](../../tools/fidelity/arm_s2mk2_release_file_start.py)

#### Unsynced S2 MK2 resume before the file start

R820 accepts signed S2 MK2 resume positions with Sync off. The outgoing scratch fades from the scheduled frame. The replacement advances its private cursor through silent mixer segments. Its gain starts rising in the first segment that can read PCM. The display and stream planner use valid file positions. TDJ1 can drop the old scratch filter at the segment boundary where its next input gain reaches zero.

All 720 original and expanded press-to-lift pairs passed at 44.1 kHz, including the four negative-entry cases from R819. An extra 180 resident and streamed pairs used signed entries as early as −378 frames. They verified short and long silent lead-ins with an audible outgoing scratch. All 900 pairs used the original planned positions and deadlines. Maximum normalized audio error was 0.0000373 across 765,416 frames. Twenty-one focused Swift tests and 24 Hotcue regressions passed.

The archived mixer reported its scratch cursor plus the remaining portion of the initial 255-frame travel allowance in all 460 pre-lift checks. The allowance falls with absolute travel. At unity tempo on the 120 BPM fixture, projecting that report 512 frames forward, rounding through the beat ticks and subtracting the 255-frame lead reproduced all 450 archive entries. GenErik still uses its visible cursor for this calculation. Matching that report, verifying non-unity projection, and paired hardware acceptance remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r820/`. [Controller and mixer lift replay](../../tools/fidelity/arm_s2mk2_release_file_start.py)

#### S2 MK2 scratch report and resume calculation

R821 publishes the S2 MK2 scratch report alongside the deck playhead. During an ordinary press, the report adds the remaining part of the 255-frame lead to the signed scratch cursor. Absolute platter travel consumes that lead. The display retains its existing cursor.

With Sync off and a fixed grid, GenErik projects the report by 512 reference frames. It rounds through the source beat ticks and applies the playback rate in the same order as TDJ1's cache conversion. The output clock converts its 512-frame lead to whole master beat ticks, converts back to frames and subtracts 255. The synced path uses the scratch report with its existing half-beat calculation.

All 1,296 archived source cases and 1,008 master clock cases matched. Both matrices checked native arguments at 44.1 and 48 kHz. The source matrix varied grid origin, tempo, rate, Key Lock and report age. The clock matrix covered 18 master tempos. All 1,360 existing synced geometry checks passed.

The native mixer now calculates both the entry and deadline in the 720 paired runs at 44.1 kHz. It matched 560 scratch reports and 549,560 audio frames. Maximum normalized audio error was 0.0000373. Twenty-one focused Swift tests passed, including a reverse lift that produces a negative entry through the controller path. Paired hardware checks and full mixer comparisons at other sample rates remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r821/`. [Source and clock replay](../../tools/fidelity/arm_s2mk2_unsynced_resume.py) · [Controller and mixer lift replay](../../tools/fidelity/arm_s2mk2_release_file_start.py)

#### S2 MK2 press on a shifted beatgrid

R822 uses the track's grid origin to choose the first scratch read. TDJ1 converts the source report to the nearest grid tick, converts back to a source frame, and subtracts 255 reference frames. GenErik uses the same entry for the renderer and streamed preparation. At source frame 254 on the 96 BPM fixture with an origin at frame 6,147, the archived press starts at frame 4. The previous zero-origin calculation gave frame 1.

The source-entry replay passed 896 archive cases. It varied source position, grid origin, BPM, playback rate, Key Lock, Sync and report age. The native entry matched at 44.1 and 48 kHz. All 240 paired mixer cases passed at 44.1 kHz, with resident and streamed PCM across 204,160 frames. Maximum normalized audio error was 0.0000325. The native cursor stayed within half a source frame of the archived integer cursor.

Twenty-two focused Swift tests passed, including a check that preparation and playback use the same shifted entry. The 144 ordinary press pairs, 720 press-to-lift pairs and 24 Hotcue hashes passed. Presses during active loops, full mixer comparisons at other sample rates and paired hardware checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r822/`. [Press geometry and mixer replay](../../tools/fidelity/arm_s2mk2_press_grid.py)

#### S2 MK2 platter press on an active loop

R823 keeps the loop during platter contact and starts the standard scratch pre-roll. The held scratch reads through a loop edge within a mixer segment. At the next segment, reverse motion wraps a cursor below Loop In and forward motion wraps a cursor beyond Loop Out. A cursor exactly at Loop Out can start the segment there. The old playback voice continues its own loop and preserves the final pre-wrap sample when it crosses inside a segment.

Stream preparation includes the samples just outside the loop that the scratch voice can read before wrapping. All 126 native press pairs matched the archived cursor and reported position across 96,768 frames at 44.1 kHz with Sync and Flux off. The largest normalized audio error was 0.0000318. The stream runs had zero missing reads. Twenty-three focused Swift tests passed. The 720 unlooped press-to-lift pairs and 24 Hotcue renders also passed.

The 252 archive traces cover all four Sync and Flux combinations. They retain the loop on release. With both settings off, TDJ1 projects the reported position forward and starts the replacement from its usual pre-roll. When the rounded target falls outside the loop, it uses Loop In for that cue. With Sync or Flux on, the replay produced different source entries or deadlines. The native loop release rules, paired mixer checks with Sync and Flux on, and hardware acceptance remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r823/`. [Active loop press and lift replay](../../tools/fidelity/arm_s2mk2_active_loop.py)

#### S2 MK2 release into an active loop with Flux off

R824 keeps the loop on release and resumes at the archived cue with Sync on or off. With Sync off, TDJ1 uses the projected report on the source beat ticks. With Sync on, it selects the nearest half-beat. If the selected cue falls outside the loop, TDJ1 selects Loop In before it computes the cache lead-in. GenErik now applies those rules to source preparation and the native scheduled release. The scratch voice uses its segment wrap rule until its fade ends.

All 2,592 archive cue comparisons passed with two loop lengths, three BPMs, three origins, three speeds and Key Lock on and off. The native geometry used source rates of 44.1 and 48 kHz. All 252 paired 44.1 kHz mixer runs with Flux off matched the planned entry and deadline. Outside the first ordinary loop-wrap smoothing window, the maximum normalized release audio error was 0.000214. Eighteen runs produced a larger difference in that window from GenErik's existing seam smoothing.

Twenty-three focused Swift tests passed, including release through the active loop with either Sync setting. All 720 unlooped pairs and 24 Hotcue regressions passed. Flux-on release still uses GenErik's previous path. The trace records TDJ1's separate Flux clock conversion and late replacement start. Full PCM comparisons at non-unity rates and paired hardware checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r824/`. [Loop resume geometry](../../tools/fidelity/arm_s2mk2_loop_resume.py) · [Active loop mixer comparison](../../tools/fidelity/arm_s2mk2_active_loop.py)

The playing seek that R675 found for saved-loop pads enters this same voice replacement path. It carries the old loop bounds through the tested render callbacks. The original saved-loop activation gesture and the stopped slicing handoff still need mapping. GenErik retains its existing saved-loop recall. Paired audio must check the exact Loop Out pre-roll, Flux exit and non-unity playback.

#### S2 MK2 release clock in an active loop with Flux on

R825 traced the clock from platter contact to the replacement voice. TDJ1 stores the source beat tick and the corresponding master clock frame at contact. On lift, it advances the source beat from that anchor. With Sync on, TDJ1 applies the master half-beat phase if it differs by less than 0.0125 beats. The calculation uses the final command clock. The earlier read on the same release can differ by one tick.

The source cue can land exactly on Loop Out. TDJ1 retains that cue for the cache lead-in. A cue past Loop Out wraps into the loop. The replacement voice starts on the first available mixer segment in the tested cases. Its deadline includes the 255-frame cache lead-in.

All 606 archive comparisons matched the exact entry and deadline for a one-beat loop at 120 BPM and 44.1 kHz. The check varies platter direction, hold duration, loop position, callback size and Sync. Another 36 checks bracket Loop Out, and 12 check holds up to one second. The native Flux-off regression still matches all 252 mixer pairs within its established audio tolerance. The Flux-on transport change, unequal source and master tempos, Key Lock and paired hardware comparison remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r825/`. [Active loop mixer replay](../../tools/fidelity/arm_s2mk2_active_loop.py)

#### GenErik S2 MK2 release into an active loop with Flux on

R826 applies the archived contact clock to an ordinary S2 MK2 scratch in a fixed-grid loop. The release keeps the loop and uses the captured source beat to plan the replacement voice. Sync applies the same narrow half-beat correction as the archive. The incoming voice can start before Loop In or approach Loop Out through the existing cache lead-in. The source planner keeps the continuing track and outgoing scratch reads available alongside the incoming loop.

The 1,212 paired mixer checks at 120 BPM, unity speed and 44.1 kHz matched the exact source entry, deadline and integer scratch report. The maximum normalised release audio difference outside the existing seam smoothing was 0.000204. In 192 extended holds, the raw native scratch cursor differed by less than one frame. The 24 additional one-second or near-one-second hold pairs passed with no missing stream reads.

All 252 Flux-off loop pairs and 720 unlooped comparisons passed. Eleven focused Swift tests passed, including six new Flux cases. The paired mixer fixture used Key Lock off. Unequal tempos, Key Lock, long-hold scratch cursor rounding and paired A10X controller checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r826/`. [Active loop mixer comparison](../../tools/fidelity/arm_s2mk2_active_loop.py)

#### S2 MK2 Flux loop release at unequal tempos

R827 checks the press and lift commands with separate source and master tempos. Key Lock changes the source cache entry at non-unity playback speeds. The output deadline uses the same master clock with either Key Lock setting.

The quarter-beat loop exposed another endpoint case. After a whole number of forward cycles, TDJ1 uses Loop Out for the replacement cue. GenErik now keeps that cue before it applies the cache lead-in. A position beyond the endpoint with a nonzero remainder wraps into the loop. The focused Swift test checks the release with Key Lock on and off.

All 5,832 native comparisons matched the source entry and output deadline from 2,916 archived command sequences. The host used matching 44.1 or 48 kHz source and output rates. All 504 unity-rate mixer comparisons and 12 focused Swift tests passed. Non-unity PCM, live tempo changes during contact and paired A10X controller checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r827/`. [Flux source and clock comparison](../../tools/fidelity/arm_s2mk2_flux_geometry.py)

#### Non-unity S2 MK2 Flux loop mixer replay

R828 renders both sides of the Flux handoff at 0.75× and 1.25× deck speed. The fixture covers reverse, stationary and forward platter motion. It uses resident and streamed audio, Sync on and off, and both a constant input and source-position tags. It places the old voice at a known source position before press. The streamed short-hold case prepares both voices and the continuing track before it submits the release.

The strongest difference with Key Lock off appears in the retired playback voice at Loop Out. TDJ1 places samples from both sides of the loop in one read buffer before interpolation. Its blend uses the carried resampler phase and two Q15 weights. Eighty archived cross-boundary samples matched this arithmetic. The phase and read bias depend on earlier mixer segments. A model based on the previous segment's required taps and consumed source frames matched all 78 archived states. GenErik's retired voice still differs at that boundary.

All 1,296 native pairs matched the source entry and release deadline across 1,700,352 mixed samples. All 288 stationary onset checks matched. The 504 unity-rate mixer regressions also passed.

With Key Lock off, the maximum normalised release difference outside seam smoothing was 0.000216 after eight held callbacks. That difference reached 0.029493 when release overlapped the press fade. With Key Lock on, the maximum was 0.006663 for the constant input and 0.128392 for the tagged input. The latter came from a short hold. These audio differences remain open. Rendered music, a natural approach to Loop Out, live clock changes during contact and paired hardware checks also remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r828/`. [Active loop mixer comparison](../../tools/fidelity/arm_s2mk2_active_loop.py)

#### Retired S2 MK2 playback voice at Loop Out

R829 carries fractional source phase and the required earlier samples from each mixer segment. On an ordinary S2 MK2 press in a fixed-grid loop with Key Lock off, the fading playback voice takes those values and the loop bounds. It interpolates across Loop Out before it finishes the fade. The release preserves the same playback voice when lift overlaps the press fade. Normal playback retains its seam smoothing.

All 1,296 non-unity pairs matched the replacement entry and deadline. With Key Lock off, the maximum normalised error at the retired voice seam fell from 0.087560 to 0.000020. The short-hold release error outside normal seam smoothing fell from 0.029493 to 0.000038. The 288 natural-approach pairs, 78 additional rate and callback checks, 504 unity-rate pairs and 12 focused Swift tests passed.

Key Lock PCM, the replacement voice's ordinary seam smoothing, tempo changes during contact and paired A10X checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r829/`. [Active loop mixer comparison](../../tools/fidelity/arm_s2mk2_active_loop.py)

#### Key Lock audio on S2 MK2 Flux release

R830 feeds the same signed 16-bit tones and synthetic percussion to TDJ1's archived stretch worker and GenErik's live renderer. The worker produces the actual cached samples for TDJ1's mixer. The archive comparison uses its left lane from the mono fixture. The replay checks two rates, three callback sizes, Sync on and off, both platter directions and stationary holds. It includes lifts during and after the press fade.

All 864 resident and streamed comparisons matched the archived cache entry and release deadline. The native source modes produced identical samples. The archived incoming gain checks matched all 115,200 samples of the fixed-point ramp. In 72 stationary holds after the press fade, GenErik's mixer matched its standalone Key Lock output multiplied by the release envelope. The maximum absolute difference was 0.000000014 of full scale.

The processors produce different waveforms before the fade. The archived worker also produces different samples for the same chunk and rate if it warms from a different earlier chunk. All 2,455 samples changed in each of the eight cache history comparisons. Record cache history with raw PCM comparisons. Matched-history tests on real music, transient timing and level, overlapping spectral tails and paired A10X playback remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r830/`. [Key Lock source and mixer replay](../../tools/fidelity/arm_s2mk2_keylock_audio.py)

#### S2 MK2 Flux release after live tempo changes

R831 changes the tempo while the platter is held. The archive's local rate handler and master clock rebase leave the Flux contact anchor and its continuation tempo intact. The final cue uses that saved continuation. The cache lead-in uses the current deck rate and Key Lock setting.

The master clock edit changes how TDJ1 converts between the hardware frame and the current beat. It truncates the old clock's elapsed beat ticks before it places the new clock origin. GenErik now carries that conversion through successive edits for the active Flux scratch. Normal transport retains its own master phase and precision.

All 1,536 edited-clock comparisons matched the archive's cue and deadline. The 5,832 fixed-tempo comparisons and 13 focused Swift tests also passed. The cases include local rate changes, master tempo changes and two consecutive edits. They vary both clocks, Sync, Key Lock, grid origin, loop length and source and output rates of 44.1 and 48 kHz. Mixing through the tempo edit, simultaneous controller contacts and paired A10X checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r831/`. [Live tempo replay](../../tools/fidelity/arm_s2mk2_flux_geometry.py)

#### Moving S2 MK2 platter during a tempo edit

R832 replays forward and reverse platter motion through a tempo change during a Flux loop. TDJ1 keeps the same platter speed while the deck rate changes. Before the fix, GenErik's final held reports differed by 19 to 23 source frames at 44.1 kHz in the four baseline cases. The Flux release entry and deadline already matched.

The S2 MK2 MIDI path now sends the platter speed in source units. The mixer retains that speed while contact is active. The callback also uses the new deck tempo if it accepts a jog packet and a tempo command together.

All 96 mixer pairs matched the eight held reports, the release cue and its deadline. The constant PCM fixture used 64, 96 and 128 frame callbacks, two loop positions, both directions and rate changes to 0.8 and 1.25. It covered resident and streamed sources with Key Lock off. Maximum normalized audio error was 0.000033. The stream reported zero missing frames and reads. All 1,536 edited-clock regression checks and 27 focused host tests passed. The iOS ARM64 syntax check passed with the existing recorder conversion warning.

Moving-platter audio with Key Lock on, higher platter speeds and paired A10X checks remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r832/`. [Mixer replay](../../tools/fidelity/arm_s2mk2_active_loop.py).

#### Fast S2 MK2 platter motion during tempo edits

R833 checks both directions at 3.5×, 4.25× and 8×. In TDJ1, local and master tempo changes leave the held scratch speed steady. The previous GenErik mixer clipped an 8× packet to 4× at unity speed and 3× after a change to 0.75. The final fast report was 4,608 source frames short in that case.

GenErik now keeps the physical rate from the packet and uses one source-frame bound for the renderer and the stream planner. The reserve follows the fastest packet in the contact. It also covers the filtered scratch during the release fade, when the rolling average can still contain the earlier fast values.

All 288 mixer pairs passed with resident and streamed sources, Flux on and Key Lock off. The replay slows the platter to 0.5× before release. The held reports stayed within one source frame, and all return cues and deadlines matched. Maximum normalized audio error was 0.000033 on the constant PCM fixture. Streamed runs had zero missing frames or reads. All 96 earlier moving-tempo pairs and 28 focused Swift tests passed.

An extra archive trace found that the original mixer skips a scratch read and holds its cursor when the rounded segment travel reaches 4,092 source frames. Its four interpolation taps would fill a 4,096-frame buffer. GenErik uses bounded direct reads. The original limit, exact fractional position after fast loop wraps, Key Lock and paired physical checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r833/`. [Mixer replay](../../tools/fidelity/arm_s2mk2_active_loop.py).

#### Fractional S2 MK2 scratch position at loop wraps

R834 traces TDJ1's scratch loop wrap at `0x196b6a`. The mixer compares the whole source cursor with the loop bounds. It wraps a reverse cursor below Loop In and a forward cursor above Loop Out. An exact reverse overrun of one loop length returns to Loop Out. An exact forward overrun of one loop length returns to Loop In. The signed interpolation fraction stays with the cursor.

Before the fix, a reverse scratch wrapped the combined position and lost the negative fraction. In the failing replay, TDJ1 moved the whole cursor from 43,635 to 65,685 and kept its −0.334167-frame fraction. The next reported position was 64,853. GenErik reported 64,852. GenErik now shifts the whole cursor and retains the fraction for integral loop bounds.

All 296 fast mixer pairs matched every held report and stayed within 0.000005 source frame in the fractional check. The replay covered resident and streamed PCM at 44.1 kHz with Key Lock off. It included eight comparisons with a varying source signal. All 252 ordinary loop release pairs, 96 slower tempo-edit pairs and 28 focused host tests passed. Physical capture, fractional loop bounds at other source rates and Key Lock remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r834/`. [Scratch loop replay](../../tools/fidelity/arm_s2mk2_active_loop.py).

#### Moving S2 MK2 scratch with Key Lock after a tempo edit

R835 compares signed 16-bit tone and percussion fixtures with Key Lock on. The archive worker prepares PCM at both deck rates. TDJ1 and GenErik start the scratch at one rate and apply the local or master change during contact. The replay checks changes from 0.75× to 1.25× and back. It covers 64, 96 and 128-frame callbacks and lifts during and after the press fade.

A stationary control uses the same loop, tempo change, return cue and deadline for each moving case. Subtracting that control within each mixer removes the playback common to both renders. The remaining motion-dependent signal matches within 0.000000022 of full scale while held and 0.00000054 through release. The comparison confirms the held scratch and overlapping fade independently of the resumed stretch waveform.

All 864 resident and streamed renders matched the archive entry and deadline. Both native source modes produced the same samples. The settled full waveform RMS difference ranged from 0.018 to 0.241 of full scale on these fixtures. The stationary GenErik render matched its standalone Key Lock engine with the measured gain envelope. The 216 fixed-tempo renders reproduced the previous result, and all 12 archive cache checks passed.

This check uses mono fixtures, fixed warm-up histories and one deck at 44.1 kHz. Real music, stereo phase, stretch quality and paired A10X checks remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r835/`. [Key Lock mixer replay](../../tools/fidelity/arm_s2mk2_keylock_audio.py).

#### Stereo S2 MK2 Flux release after a tempo edit

R837 replays the same two stereo music excerpts from R836 through the live loop and scratch path. The deck changes from 0.75× to 1.25× or back during contact. The fixture fills both archive cache lanes with the actual worker output. The first replay caught reversed output labels in the fixture. After the correction, the 440 Hz left and 880 Hz right control verified at least 15.7 dB of lane separation in each engine.

All 1,080 stereo renders matched the return cue and deadline. They cover local and master changes, 64, 96 and 128-frame callbacks, forward and reverse motion, resident and streamed audio, and lifts during and after the press fade. Both GenErik source modes returned identical stereo samples. The mono control reproduced all 216 renders from R835 byte for byte.

After subtracting the stationary control, the maximum absolute stereo error was 0.00000049 of full scale while held and 0.00000079 through release. The motion-dependent difference was zero from frame 384 after lift. Both channels of the stationary GenErik return matched the standalone stretch renderer and gain envelope within 0.000000030 of full scale.

The full stereo mix still differs over the short capture. On the two music excerpts, the first 256 frames after lift differ by a median 2.06 dB in side-to-mid ratio and up to 12.74 dB. After the fade, the median difference is 0.91 dB and the maximum is 6.70 dB. These measurements cover windows of a few hundred samples. R836's longer standalone windows showed a maximum difference of 0.42 dB. A longer live return capture, paired listening and physical A10X verification remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r837/`. [Stereo Flux mixer replay](../../tools/fidelity/arm_s2mk2_keylock_audio.py).

#### Stereo Key Lock during the first second after Flux release

R838 extends the live stereo replay to 44,100 output frames after lift. The two R837 music excerpts use both directions of the 0.75× and 1.25× tempo change. The fixtures include local and master changes, two loop positions, and lifts during and after the original press fade.

All 32 resident and streamed renders matched the archived cue and deadline. GenErik's source modes produced identical stereo PCM. The 24 loop crossings fell on the same output frame when projected from the playback cursors. Both mixers produced continuous stereo output after the first 256 frames in these fixtures. The native stream reported zero missing output frames and source reads.

The maximum side-to-mid difference was 12.74 dB in frames 0 to 255. It fell to 2.20 dB across the measured windows from frame 256 through 100 ms. In the 500 to 1,000 ms window, the median was 0.44 dB and the maximum was 1.12 dB. The 512-frame windows centred on later loop crossings reached 2.59 dB. The maximum left-to-right difference in those windows was 4.85 dB. The later differences occur with the loop clock aligned.

All 216 short-control renders reproduced the R837 comparison byte for byte. These checks cover one deck, two excerpts and the specified warm cache history at 44.1 kHz. Paired listening and A10X verification remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r838/`. [One-second Flux replay](../../tools/fidelity/arm_s2mk2_keylock_audio.py).

#### Two cache-ready scratch returns in one callback

R839 places two independently advancing return voices in the archived mixer with the same prepared PCM and release state. Both issue their first cache read in the first callback. The combined samples equal twice the single-voice control in all eight cases at 0.75× and 1.25×, with 64, 96, 128 and 256-frame callbacks. The fixture shares immutable cache data and does not replay two physical platter messages.

The GenErik replay releases two decks from stationary S2 MK2 scratches in active Flux loops. It checks 44.1 and 48 kHz with 64, 96, 128, 256 and 512-frame callbacks. The prepared returns start at the callback edge or halfway through. Each lane has an independent control with the same source cue. The peer stays active during audio isolation.

At 64, 96 and 128 frames, GenErik rebuilds Deck A first. Deck B matches the Key Lock off control sample for sample through the rest of that callback. This lasts 32 to 128 frames, up to 2.90 ms. Its cursor advances at the correct rate, and the next callback starts Key Lock from that cursor. At 256 and 512 frames, both decks match their separate Key Lock on controls from the return.

All 20 native settings and both source modes passed. The streamed runs reported zero missing frames and source reads. The rebuild budget remains in place. Eliminating the short varispeed interval requires preparing the incoming audio before it is needed. Cold and concurrent cache preparation, paired listening and A10X verification remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r839/`. [Dual return replay](../../tools/fidelity/compare_dual_keylock_return.py).

#### Prepare simultaneous scheduled Key Lock returns

R840 prepares Deck B's Key Lock processor during an earlier short callback when both platter returns have the same scheduled frame. The current scratch remains audible according to the platter motion. Preparation uses the exact incoming cue and requires decoded source coverage. It runs after live audio and only takes a callback that had no Key Lock rebuild.

At the return frame, Deck B uses the prepared output if the cue, clock, speed and loop bounds still match. Deck A can use the current callback's rebuild. A retouch cancels the preparation. A tempo edit invalidates the prepared audio and allows another preparation when the deadline leaves time.

All 54 native cases passed at 44.1 and 48 kHz with 64, 96 and 128-frame callbacks. The scheduled pairs matched their solo Key Lock controls sample for sample in both source modes. The tests cover a tempo edit with and without time to prepare again and a retouch before the return. They observed at most one rebuild per short callback. The 28 immediate and archive cases reproduced R839 byte for byte. All 31 focused Swift tests and the ARM64 syntax checks passed.

Immediate returns still use the existing short-callback fallback. Cold-cache preparation and paired A10X audio and deadline checks remain open. Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r840/`. [Dual return replay](../../tools/fidelity/compare_dual_keylock_return.py).

#### Audible deck priority for simultaneous Key Lock returns

R841 gives the available short-callback rebuild to Deck B when both returns are due on the same frame and Deck A has no audible master or cue route. The decision uses the settled mixer and crossfader positions. An audible cue, a moving crossfader or a deck that bypasses the crossfader preserves the usual order. An earlier waiting return retains priority over any new return.

The replay covered 138 settings at 44.1 and 48 kHz with 64, 96 and 128-frame callbacks. These include both crossfader endpoints, the sharp curve, a muted channel, monitor level, cue blend and repeated returns. When a single deck reached the master, its PCM matched its separate Key Lock control sample for sample. Deck A's cue also matched its separate control when its master route was closed. Resident and streamed runs agreed, and neither source mode reported a continuity error.

The one-rebuild budget remains active. All 54 scheduled cases, 28 immediate and archive cases and 37 focused Swift tests passed. The iOS ARM64 syntax check retained the existing recorder conversion warning. When both decks are audible and return immediately, one still uses the short fallback. Paired A10X checks remain open.

Evidence is under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r841/`. [Priority replay](../../tools/fidelity/compare_dual_keylock_return.py).

#### Saved-loop pad messages while playing

R677 extended the archived pad replay to all 12 controller states with the Play flag set. The `0xa4` press emits an immediate seek in states 1, 2, 5, 6, 7, 8, 9 and 12. The other four states skip that seek. The `0xa5` empty-slot creation handler checks occupancy before it proceeds. It leaves the occupied slot alone. With these inputs, the `0xa6`, `0xa7` and `0xa8` release or reset messages leave the existing loop bounds in place. All 4,608 added cases passed, with Sync and Flux on and off, all four Quantize Size values and two slot indices. The original 4,096 cases and 16 Play handoffs also passed. Logs and exploratory probes are in `TestBuilds/r677/`. [ARM replay](../../tools/fidelity/arm_stored_loop_recall.py)

The original tutorial shows saved-loop activation. The 1.6.8.67 archive confirms that the plain playing route preserves the existing loop, including through the unity-rate callbacks in R676. R677 left GenErik's recall in place while the cue creation and reload paths were open. The paired comparison needs a saved loop created by TDJ1, with the Play indicator and active waveform loop visible during the contact. [Native Instruments tutorial](https://www.youtube.com/watch?v=i5OZGtHZz_E&t=136s) · [Paired capture case](fidelity-capture-r630.md#3-browser-preparation-and-recording)

#### Native saved-loop records and playing recall

R678 created eight stored loop cues in the archive through the empty-pad handler at `0x34780` and cue constructor at `0x1823a8`. The collection copy, storage, retrieval and deck restore handlers retained the cue ID, slot, loop type, start and both spans. The fixture uses in-memory collection records and a fixed synthetic grid. The app's disk flush and relaunch remain open. [ARM replay](../../tools/fidelity/arm_native_stored_loop.py)

All 2,048 pad sequences with the restored records passed. With Play set, the press seeks and preserves the active loop. A stopped deck in modes 1 and 2 previews with the current loop state. In modes 6 and 9, a one-beat cue can enter slicing. A long cue installs its bounds and selects mode 6. The first native replay revealed that the older synthetic cue used a fixed four-beat grid span for both lengths. The corrected fixture passed all 4,096 original sequences, 16 Play handoffs and 4,608 playing route cases.

On GenErik source `4aa9af0d0`, an ordinary playing saved-loop pad sends the immediate Hotcue on press. Its release leaves playback running. An existing loop keeps its bounds, and the explicit loop recall command can install the saved bounds. Five focused interface tests passed, including the new pad regression and cold Hotcue preparation. Logs are in `TestBuilds/r678/`. Stopped previews, the slicing handoff and physical touch and audio still need paired checks.

#### Stopped saved-loop preview and Play

R679 replayed 2,048 Play presses and subsequent pad lifts with restored TDJ1 records. The fixture supplied pending and active voices and exercised all four Quantize Size values with Sync and Flux on and off. In the 1,024 ordinary handoffs, Play retained the preview's source coordinates and deadline. Lift kept Play intent set. With Flux on and no parent loop, the archived release helper returned without changing the position. In 512 long-loop handoffs, Play kept the preview's position without requesting a local clock change. In 512 slicing-state handoffs, the active voice requested a clock change while the pending voice kept its deadline. The slicing fixture supplies the clock snapshot and starts without a previous active voice loop. [ARM replay](../../tools/fidelity/arm_native_stored_loop.py)

GenErik source `8a38c7f61` routes an ordinary stopped saved-loop pad to held preview while no loop is active. Lift parks the exact saved cue frame, including before a queued start. Pressing Play first keeps the scheduled launch or the current audible position. The cue drawer keeps the held touch surface during the preview. Six focused interface tests passed across nine cases. The archive also passed the previous creation, dispatch and release checks. Logs are in `TestBuilds/r679/`.

The next comparison needs a stopped deck with a loop already prepared. Check when recall installs the new bounds and enters slicing, and when lift or Play changes the loop and local clock. Keep explicit saved-loop activation available for that workflow. Physical audio and touch remain open.

#### Prepared loop and Flux clock

R680 passed 1,536 restored-cue sequences with a prepared deck loop and the voice-loop flag set. The archive reads the supplied renderer position through `0x18f176`. The test runs the native clock set, expiry and release calculations. It records the resulting requests at the renderer boundary. Quantize Size stays at one beat. The fixture varies the preview mode, Sync, Flux, voice readiness, clock presence, Play, two release messages and three source positions. [ARM replay](../../tools/fidelity/arm_prepared_loop_clock.py)

In ordinary mode, the saved pad previews the existing bounds. A Flux lift exits that loop. In loop and slicing modes, the pad installs the saved bounds. A normal Flux lift with a usable clock can resume inside those bounds. The expiring clock can still supply that final position before its validity flag clears. Play in slicing mode can anchor a new clock to the renderer position. If a clock is already valid, Play clears its expiry and retains its existing anchor. With Flux off, or on the alternate slicing release, lift sends no new renderer request in this fixture.

Four additional probes ran the ordinary loop-entry message `0x96` on a stopped deck. It sets deck mode 2 and prepares the loop bounds. The voice-loop flag remains clear immediately after loop entry. Keep this case distinct from the flagged voice in the clock matrix. Test how voice registration changes that flag and where the cue parks after lift. Probe source and logs are in `TestBuilds/r680/`.

Two focused host cases on app source `fe1ce6381` reproduced the current difference. A saved-loop pad on a stopped deck with a prepared loop installs the saved bounds and starts ordinary playback. The Play control changes to Stop. This check used the same cue drawer recall method with Flux on and off. The archive's numeric phase and requests are verified off-device. Actual output timing and the app's prepared-loop preview are open.

#### Stopped audition of a prepared loop

R681 ran the archived preview voice setup at `0x179638`, renderer callbacks at `0x194c40` and ordinary lift at `0x373ec`. The renderer reads start at the prepared Loop In after pre-roll. The voice-loop flag remains clear. The lift stops the preview, parks at the saved cue and retains the prepared bounds. All 16 cases passed with in-loop and out-of-loop saved cues, Sync and Flux on and off, and two launch delays. The 48 playing seek cases also passed. The fixture supplies synthetic PCM, unity rate and a fixed audio clock. Logs, exploratory probes and the incomplete long-wrap run are in `TestBuilds/r681/`. [ARM replay](../../tools/fidelity/arm_playing_hotcue_render.py)

GenErik source `f04dd340c` auditions the prepared loop from Loop In. It retains the saved cue for parking and uses its existing preview timing rule. The streamed check matches resident audio after preparation and parks at the cold cue while retaining both bounds. Nine core and nine interface tests passed. The iOS ARM64 C syntax check passed with the existing `TDJLoopRecorder.h` conversion warning.

#### Flux lift after Play takes over a prepared loop

R682 passed 32 archived Play and lift cases at 120 BPM. The replay uses the saved cue, the native preview routine at `0x180d28` and the native position report at `0x17f3fc`. The report comes from the archived deck's virtual method table. An early exploratory probe used the display report at `0x17f468`. That report writes a larger record and overwrote the release deadline in the fixture. Its synced results are invalid. [ARM replay](../../tools/fidelity/arm_playing_hotcue_render.py)

Play clears preview intent. With Flux off, lift keeps the prepared loop and sends no replacement request. With Flux on, lift clears the loop and registers an unlooped voice. After the first position report, Sync schedules the first master beat at or after lift. In this one-beat loop, it requests the next source beat at Loop Out. With Sync off, it projects the reported source to a deadline approximately 512 output frames ahead. Eight replacement render checks confirmed that the first read begins 255 frames before the requested source and the reported position then advances past it.

Before the first callback, the fixture has an empty renderer report. The archive still exits the loop with Flux on. Its replacement can request a source beyond the prepared loop or before the file start. These results characterize the empty report. A prior stopped renderer report, mixed audio at the handoff, and different loop spans still need checks. Logs and exploratory probes are in `TestBuilds/r682/`.

GenErik source `ee036097f` consumes the held contact at Play. All 12 host test cases passed. They confirm that a later lift leaves the prepared loop running even with Flux on. App timing and release handling remain open. Slicing and paired physical checks also remain open.

R683 ran 32 more archive cases after the native Stop handler left an older report in the track's renderer slots. The replay covers one-beat and half-beat loops, two launch delays, and lift before and after the first fresh report. With Sync on, the archive rounds the rendered position up for loops longer than 2,456 of its 4,096 ticks per beat. It rounds down at or below that length. With Sync off, it projects the last report even if it came from the previous play. With Sync on and no fresh report, the native request points before the file start. Two diagnostic runs requested negative PCM positions after this replacement. The archived reader zero-fills samples before frame zero. [ARM replay](../../tools/fidelity/arm_playing_hotcue_render.py)

GenErik source `a828acdad` keeps the held pad through Play and uses the scheduled release only if that pad still owns the prepared loop. An audible release uses the verified beat choice with Sync on or the 512-frame interval at the reference's 44.1 kHz with Sync off. The callback keeps the loop until the unlooped source is ready at the scheduled boundary. With no fresh report, GenErik starts from the prepared Loop In to keep the source playable. The archive can retain a previous source or request a negative source in that case. Physical behaviour during renderer pre-roll and the mixed audio transition remain open.

Ten interface tests and nine core tests passed. The streamed test matched resident audio through the transition and reported no continuity error. The iOS ARM64 syntax check passed with the existing loop recorder conversion warning. The archive also passed the 48 playing seek, 16 preview and park, and 32 original lift checks. Logs, including the initial failing host case and the negative-source probe, are in `TestBuilds/r683/`.

#### Saved-loop pads in Freeze and Loop Slicer

On GenErik source `95a94ec03`, pressing a saved-loop pad during playback uses the existing Hotcue seek when Freeze or Loop Slicer is armed and the waveform is idle. With no loop, the deck seeks to the saved cue. With a loop, playback enters at a frame within its current bounds. Lift sends no second transport command. The first host run failed for both frozen cases. All four cases then passed with Flux on and off. Ten focused interface tests passed, including streamed release and ordinary stopped preview.

R684 replayed 768 stopped cases with restored cue records. The archive snaps the saved start to the nearest multiple of the span below one beat, or to the nearest beat for longer spans. It keeps the saved span and keeps the raw cue separately for parking. The checked spans from 2,007 to 65,945 of TDJ1's 4,096 ticks per beat select state 9. The native region writer produced eight enabled slices at the checked bounds, using the integer span divided by eight as the step. Adjacent spans outside that range selected state 6. The fixture uses a fixed 120 BPM grid and supplies the controller's region arrays. [ARM replay](../../tools/fidelity/arm_slicing_pad_recall.py)

With the voice-loop flag clear, a standard lift parks an unpromoted preview at the raw cue and keeps the installed loop. The alternate `0xa8` message keeps a state 9 preview active. In the replay with the voice playback flag clear, Play retains the pending deadline and both source coordinates. The local clock stays unset in this fixture. The archive also passed 2,048 restored-cue pad and 2,048 Play handoff regression cases. The archive's audible clock behavior, the GenErik stopped slicing recall and simultaneous waveform contacts still need end-to-end checks. Logs are in `TestBuilds/r684/`.

GenErik source `254b84e04` previews the snapped bounds when a saved-loop pad starts on a stopped frozen deck. It keeps the saved cue for parking and for queued-start cancellation. A cold lift installs the prepared loop and parks the cue while the deck stays silent. Play retains the same bounds and launch deadline, including while the audio is still preparing. If the snapped bounds would fall outside the playable source, GenErik keeps the valid saved bounds. The frozen view takes its centre and width from the applied loop.

Sixteen host cases checked stopped preview, lift and Play with and without a prepared loop or a running reference, plus both Flux settings. Eleven interface tests and nine core tests passed. The cold stream cases checked a silent lift and exact launch at the host output rate. The archive passed all 768 stopped slicing cases again. One Key Lock stream case initially returned `sourceCold`. It passed on retry and on the final source. The iOS ARM64 C syntax check passed with the existing loop recorder conversion warning. Logs are in `TestBuilds/r685/`.

The archive's controller writes the deck's loop-return flag when it enters state 6 or 9. The Flux release helper consults that flag when it selects the replacement voice. Paired audio through that clock handoff and simultaneous contacts remain open. The archive's exact slice step and span limits still need validation in GenErik's waveform interaction.

#### Fitted Loop Slicer regions

R686 replayed 432 horizontal contacts across four widths, two origins and two row ratios. The archive builds eight equal columns across the overlay width minus one coordinate unit at `0xe6f18`. The lookup at `0xe7ce4` selects the next column at each interior boundary. The exact right boundary returns column one. A position beyond that boundary selects column eight. The deck reads the selected column's audio range from its separate region table. The expanded audio region replay passed 864 saved-loop cases, including a span of 4,103 ticks. [Contact replay](../../tools/fidelity/arm_slicer_columns.py) · [Region replay](../../tools/fidelity/arm_slicing_pad_recall.py)

GenErik source `5f6de1e9f` uses whole-tick audio regions when the waveform fits an active loop on a fixed grid. The last audio slice can end before Loop Out. Manual zoom, Flex Grid and the existing right-edge contact rule retain their current behaviour. The host regression checks both sides of the last interior boundary, the far right and a zoomed-out view. The fitted case failed on the previous source and passed with the change. All 33 focused interface tests passed, including Freeze release, both Flux settings, SuperSlicer and streamed playback. Logs are in `TestBuilds/r686/`.

The original widget's right-edge exception and the four-slice path still need input or device evidence. R687 follows the Flux clock handoff through archived source reads.

#### Flux lift after Play takes over Loop Slicer

R687 corrected the renderer replay to pass the output frame count before its timestamp, as the native caller at `0x190016` does. The previous fixture advanced the source too far on successive callbacks. The corrected replay passed all 128 prior seek, park and ordinary loop release cases. It supersedes the earlier callback position measurements. [Corrected ARM replay](../../tools/fidelity/arm_playing_hotcue_render.py)

The new replay uses a fixed 120 BPM grid, 128-frame callbacks and synthetic PCM. It starts an audible saved-loop preview with no prior local clock. Play sets a clock from the rendered position and keeps the active voice. With Flux off, lift keeps that voice. With Flux on, lift requests a replacement inside the same loop and its first source read confirms the new range. The 64 render cases check two loop lengths, two start delays, Sync and Flux on and off, and lifts before and after wrap. Another 22 cases confirm that Sync corrects the projected phase only when it lies within 0.0125 beat of a half-beat boundary on the shared clock.

GenErik source `86e3d9400` anchors the playing preview's continuing position at Play. The pad keeps ownership of the saved loop until lift. On a fixed grid with Sync and Flux on, lift can correct the phase within the same loop, even after wrap. GenErik uses its continuous render clock and existing audio transition for that correction. The archive uses tick resolution and registers a replacement voice. Two host cases reproduced the missing correction. All six cases then passed across the Sync and Flux settings and wrap. The streamed and resident outputs matched sample for sample, with zero continuity errors. All 35 focused interface tests and nine core tests passed. The iOS ARM64 C syntax check passed with the existing loop recorder conversion warning. Logs are in `TestBuilds/r687/`.

R688 covers the handoff before the first fresh report. Existing local clock anchors, simultaneous pad and waveform contacts, and paired physical output still need checks.

#### Play takes over a queued Loop Slicer preview

R688 ran 120 archive cases at 120 BPM with three original launch delays from 512 to 17,664 frames at 44.1 kHz. The fixture checks Play and lift before the first report, during pre-roll and after onset. It uses both an empty report and a report left by a voice that had played and stopped. The voice running flag is already set at registration. Play retains the scheduled voice and can anchor the local clock to either report. [ARM replay](../../tools/fidelity/arm_playing_hotcue_render.py)

With Flux off, lift retains the preview deadline and the Loop In source read. With Flux on, lift can register a replacement inside the same loop with a deadline at the lift time, including before the scheduled launch. The new source differs between the empty and previous-voice reports. In the 512-frame fixture, a lift immediately after Play requested frames 55,233 and 47,944 respectively for a loop that starts at frame 44,100. The native callbacks confirmed those replacement source reads with pre-roll. Mixed output timing on iPad remains open.

GenErik source `473307d8f` keeps the pad contact when Play takes over a queued or cold preview. The snapped Loop In supplies the phase for a lift after onset. GenErik preserves the scheduled entry and stays silent through a lift before onset. This keeps the selected beat and source when the renderer lacks a current report. A second Play cancels the queue and parks the exact saved cue. The lift verifies that the active loop still matches the saved pad before applying the phase correction.

The late lift failed on the earlier source. All three queued cases passed after the change. The streamed and resident outputs matched sample for sample in both preparation cases. All 36 focused interface tests and nine core tests passed. The iOS ARM64 transport syntax check passed with the existing loop recorder conversion warning. Logs are in `TestBuilds/r688/`.

#### Saved-loop pad and waveform overlap

R689 sent native waveform contacts and saved-loop pad messages through the tablet dispatcher. The 64 cases cover both touch and lift orders on playing and stopped decks, Sync and Flux on and off, and both archived pad release messages. The fixture uses a fixed 120 BPM grid and supplies renderer state at the voice boundary. [ARM replay](../../tools/fidelity/arm_slicer_pad_contacts.py)

When the deck is already playing, a pad press forwards the saved cue and retains the existing loop and slice contact. The native seek reads the held slice's audio bounds. The test's out-of-range cue registers playback at the slice start. On a stopped deck, a pad press can replace a held slice with the saved-loop preview. Movement and lift from the replaced finger issue no new request. If the pad came first, the waveform takes over the stopped audition. The standard pad lift retains the slice. With Flux on, it calls the release helper. The waveform's final lift stops the audition.

GenErik source `89fdd4bfe` follows those ownership rules. A ready pad can replace a stopped slice in one transport command. A cold pad keeps the current audio until its preview can start. The waveform can cancel an unprepared pad preview. While the deck plays, a pad seek uses the held slice's bounds and leaves the parent loop available for release.

Sixteen host cases passed across both touch and lift orders. Two streamed cases checked cold preparation with zero continuity errors. The initial integration run found that the gesture kept its audition flag after the final lift. Clearing the flag restored the next touch. All 38 focused interface tests and nine core tests passed. The final generation check passed the overlap, streamed and touch restart tests again. The archive passed all 334 renderer regression cases, and the iOS ARM64 transport syntax check passed with the existing loop recorder conversion warning. Logs are in `TestBuilds/r689/`.

#### Quantised slice start and saved-loop pads

R694 replays 80 archived overlaps with both touch and lift orders, stopped and playing decks, both Flux settings and four Quantise Size values. On a playing deck, a pad can submit an immediate source read within the selected slice while the scheduled slice start stays in the native queue. The pad lift leaves the queue intact. The waveform lift clears it. When the deck is stopped, a saved-loop pad can replace the pending slice. A waveform contact after a pad preview can schedule its own entry and take over. [ARM replay](../../tools/fidelity/arm_queued_slice_pad_overlap.py)

Another 96 archived cases confirm that Slicer Quantise uses quarter-beat boundaries when Sync is on, including the current boundary if the touch lands on it. This holds across the four general Quantise Size settings and on both playing and stopped decks. The replay records source requests and their deadlines before audio mixing.

GenErik source `968e79bf9` preserves a playing deck's pending slice through an overlapping pad seek. It uses the selected slice bounds for the pad's source read and retains the scheduled effect and any Stutter sequence. Slicer Quantise uses quarter beats and the settings label shows that interval. Eight host variants reproduce the earlier cancellation or wrong seek and pass with the change. The streamed Stutter case reaches the second column with sample-for-sample agreement against resident playback and zero continuity errors. All 45 focused interface tests and nine core tests passed. The ARM64 transport syntax check passed with the existing recorder conversion warning. Logs are in `TestBuilds/r694/`.

R695 replays the first waveform slice on a stopped deck through TDJ1's event dispatcher. All 16 new archive cases passed across both Flux settings and four Quantise Size values. The deck registers the held contact while stopped and makes its first source request at the quarter-beat deadline. A lift before that deadline clears the request. The replay supplies a 120 BPM master clock and captures source reads before mixing.

GenErik source `fab0706b5` leaves the cue and stopped phase in place until the scheduled read. A lift cancels the read. An overlapping saved-loop pad can replace the pending slice and retain its own lift. The clock stays active while the slice waits, even without a playing peer. Output restart prepares the pending source range before playback resumes.

Twelve host cases reproduced the early read and passed after the change. They cover hold, early lift and pad replacement with Flux on and off, with and without a running peer. A file-backed Reverse slice matched resident audio sample for sample at onset and reported zero continuity errors. All 47 focused interface tests and nine core tests passed. The iOS ARM64 syntax check passed with the existing recorder conversion warning. Logs are in `TestBuilds/r695/`.

Paired audible onset, the effect of TDJ1's direct reads on a playing deck and physical touch timing remain open.

#### Play during a stopped waveform audition

R696 passed 32 archived cases through the Play handler and slice dispatcher. The cases cover Play before and after the first slice request, both Flux settings, lift and hold, and four Quantise Size values. Play changes the deck from audition to normal playback. It keeps the source cursor, held contact and existing slice deadline. [ARM replay](../../tools/fidelity/arm_waveform_slice_play_handoff.py)

A later lift ends the slice and requests playback inside the parent loop at the lift clock, with Flux on or off. An early lift clears the original slice request before its deadline. The native helper retains the local clock with Flux on. The replay supplies a fixed master clock and a sampled position. It captures the parent-loop request before rendering the replacement audio.

All four GenErik host cases on `1aa902e71` reproduced the difference. Play stopped the audition before and after the first source read. Logs and the host reproduction are in `TestBuilds/r696/`.

R697 supplied the same master-clock reference at Play and lift. Another 40 archived checks compared the parent-loop destination across wrap and on both sides of the Sync phase correction window. The native return advances from the position reported at Play, then wraps into the prepared loop. The Sync correction applies within 0.0125 beat of the matching half-beat phase. The replay matched within two native ticks.

GenErik source `7aff62f80` keeps the admitted contact, cursor and deadline when Play takes over. The parent-loop position advances while the slice waits or plays. Lift reads that position and applies the fixed-grid Sync correction with either Flux setting. A second Play stops the held audition. The Play control tracks that intent even before the source read.

Twelve resident cases checked onset, lift and Stop. Four file-backed cases matched resident samples through onset and return, with zero continuity failures. The first focused run failed to import one gesture fixture. The import and all 49 interface tests passed on rerun, along with nine core tests. The ARM64 check retained the existing recorder conversion warning. The optimized renderer keeps timeline advancement inline. Logs are in `TestBuilds/r697/`.

A separate file-backed case reproduced a gap on the same source. Play cancelled the pending touch preparation if the first slice still needed PCM, then started normal playback.

#### Play while a waveform read prepares

GenErik source `31d9f75ca` retains Play while the file-backed slice prepares. The parent-loop cursor advances from the parked cue while the audio stays silent. If the samples arrive before the original quarter beat, the slice starts there. If preparation runs late, it waits for the next quarter beat.

A lift before the read returns to the parent loop. A second Play cancels the read and retains the cue. A retarget keeps Play with the latest slice. Track replacement clears the Play request with the old source. The command queue preserves Play and lift order under pressure.

The archive passed 16 new Stop and lift cases with the playing indicator set. The native Stop handler clears the slice events before the next dispatch. The transition of that indicator during a real queued start still needs a paired capture. [ARM replay](../../tools/fidelity/arm_waveform_slice_play_handoff.py)

Eight file-backed cases passed, including exact onset after preparation. All 50 focused interface tests and 13 core tests passed. The ARM64 check retained the existing recorder conversion warning. Logs are in `TestBuilds/r698/`. Play when no parent loop is active and paired physical output remain open.

#### Ordinary Freeze without a parent loop

R699 passed 392 ordinary Freeze press, Play and lift cases through tablet state 6. The press dispatches a cue preview at `0x1791E0`. The source request carries no loop bounds and the deck keeps its loop flag clear. State 9 uses a different press message for Loop Slicer. That path enabled the loop on the staged bounds in the fixture. [ARM replay](../../tools/fidelity/arm_ordinary_freeze.py)

On the fixed grid, the ordinary Freeze press rounds the region start down using the zoom interval. R705 confirmed this with two- and four-beat intervals. A zero interval preserves the region start. This source rounding also happens with Sync off. With Sync on and an audible reference, the launch waits for the next point in the global Quantize Size interval that matches the source phase. At clock tick 79424, a source at tick 8704 and a quarter-beat setting yielded deadline 80384. One beat is 4096 ticks. With no audible reference, Sync off or a zero Quantize Size, the deadline is the current clock tick.

Play takes over the registered preview without a second source request, even before mixer output. Lift stops the preview if Play did not take over. With Play engaged, the deck keeps running with either Flux setting. Flux enters its return handler, but the fixture has no local return clock and the handler makes no replacement request. These checks observe native source requests before mixing.

Four host cases on `17a45d5d5` reproduced the GenErik gap. After 640 output frames, the cursor wrapped from frame 9000 to 9140 through a 500-frame region. An unbounded read would reach frame 9640. The Play control showed Stop and stopped the audition with either Flux setting. Logs and the host reproduction are in `TestBuilds/r699/`. The app change, exact release position on a deck that was already playing, and paired audio output remain open.

R700 added 60 archived cases with the deck already playing. The press seeks immediately to the same zoom-dependent source position. With Flux off, lift leaves the read in place. With Flux on, a supplied return clock gives the continuing position. Sync corrects a mismatch smaller than 0.0125 beat at the matching half-beat phase. The replay matched the projected return within one native tick.

GenErik source `1d5198eed` uses an unbounded read for ordinary Freeze with no active loop. The SuperSlicer setting still selects the separate effects surface. Ordinary Freeze uses the beat length of a visible region as the zoom interval. A stopped deck with an audible Sync reference starts at the matching phase of the global Quantize Size. Play takes over the same read, including when lift comes before its deadline or its first file-backed read. A second Play cancels it. On a playing deck, Flux returns to the continuing position with the fixed-grid Sync correction.

The final run passed 392 stopped and 60 playing archive cases, 51 interface tests and 13 core tests. Seven file-backed variants covered preparation, lift, Stop, retarget, track replacement and a full control queue. The played variants matched resident audio sample for sample. An earlier interface run caught a missing deck generation in the playing hotcue command. The final run passed after restoring that field. The ARM64 syntax check passed with the existing recorder conversion warning. Logs are in `TestBuilds/r700/`.

An exploratory replay of 24 two-contact cases found that the second region press takes over the first. Lifting the old region leaves the new read in place. Lifting the new region releases the read while the old contact is still down. Source `1d5198eed` still selected the lowest held region in ordinary Freeze.

#### Two-finger ordinary Freeze

R701 passed 96 archive cases through the original region press and lift handlers. The latest press replaces the held region in either column order. A press on the same region restarts the read, and lifting either touch on that region releases it. On a stopped deck, an initial press can queue against an audible Sync reference. A second press during that audition starts immediately. [ARM replay](../../tools/fidelity/arm_ordinary_freeze_contacts.py)

GenErik source `0b72822dd` starts the new read on press. The earlier touch-up leaves the new read running. Lifting the active region releases it without a new read at the older contact. If the replacement needs file-backed audio, its admission cancels the superseded queued start. The read can still take Play while its audio prepares.

Twelve contact cases, two synced queue replacements and three file-backed cases passed. The file-backed checks crossed the discarded deadline, matched resident output, and covered both lift orders and Play. All 54 focused interface tests and 13 core tests passed. The older release test now expects ordinary Freeze to keep advancing after the superseded touch lifts. Its Loop Slicer case still checks entry at the surviving slice. The ARM64 syntax check passed with the existing recorder conversion warning. Logs are in `TestBuilds/r701/`.

Eight further archive cases checked a region press after Play took over. With the renderer still reporting a stopped deck, the press replaces the queued read at the new region's Quantize Size deadline. Lift keeps that read under Play. With the playing indicator set, the press seeks immediately. Two host cases on `0b72822dd` reproduced the remaining gap. GenErik kept the old source frame and deadline with either Flux setting. Retargeting during that queued Play handoff and paired physical touch and audio remain open.

#### Retarget after Play takes over ordinary Freeze

GenErik source `2697c6a4c` matches the new region's phase when Play already owns the queued read. Either lift order keeps the replacement queued. A second Play cancels the replacement. A region press that arrives once playback has started seeks immediately and lifts through the normal Flux path.

If the replacement needs audio, the renderer cancels the old deadline and keeps the Play request. The new read uses the next matching phase once its audio is ready. If Play arrives after an immediate retarget has already been requested, Play preserves that immediate start even while the audio prepares.

The repeated archive run passed 96 overlap cases and eight after Play. The latter supplies both values of the original renderer's playing indicator. Ten resident cases and six file-backed cases checked lift, Stop, a full control queue, late preparation, a further region change and track replacement. File-backed output matched the resident reference across onset. All 56 focused interface tests and 13 core tests passed. The first host run caught an order-dependent regression in the existing cold audition case. That case passed after the timing correction. The ARM64 syntax check passed with the existing recorder conversion warning. Paired touch and audio remain open. Logs are in `TestBuilds/r702/`.

#### Freeze on Load

The archived startup reader supplies Off by default. The post-load branch reads the saved preference and sends `0xAF` to the loaded deck when enabled. R703 replayed both preference values and both deck IDs. A separate sweep through 12 controller states confirmed that the new deck enters ordinary Freeze from state 1. The handler clears held regions and leaves the transport position and play state in place. The replay uses a prepared deck fixture. [ARM replay](../../tools/fidelity/arm_freeze_on_load.py)

GenErik source `702b519f5` enters ordinary Freeze when the engine accepts the track. The waveform shows ordinary slice columns and the first touch plays an unbounded read, even with SuperSlicer enabled. Selecting an effect family explicitly enables its rows. Each deck applies the current preference at its own load commit.

The first host run reproduced the late Freeze state and the bounded effect read on both decks. The final run passed 31 focused interface tests, with resident and streamed audio in the new cases. The iOS ARM64 Swift syntax check passed. The original viewport alignment after load still needs comparison. Launch recall keeps GenErik's existing behaviour. Paired touch, audio and display checks remain open. Logs are in `TestBuilds/r703/`.

#### Frozen deck after a rejected replacement

R704 replayed the archived library selection handler with a row the original lookup could not resolve. The handler exits before deck setup and retains the controller and parked source. This held in ordinary mode, ordinary Freeze and Loop Slicer. The replay covers lookup rejection. It does not exercise a decoder fault after a file opens. [ARM replay](../../tools/fidelity/arm_unresolved_library_selection.py)

GenErik source `ce087fd59` restores the frozen mode and waveform centre of the retained load. It also restores automatic Freeze when the engine accepted that track while a newer candidate was pending. The failed-load message and Play interlock follow the existing track source recovery rule. [Track source recovery](track-source-recovery.md)

The new host cases reproduced loss of the mode and waveform centre. The corrected run passed 13 focused interface tests across load failure, cancellation and late acceptance. The iOS ARM64 Swift syntax check passed. Logs are in `TestBuilds/r704/`.

#### Freeze region placement and wide zoom

R705 replayed 24 archived cases with different parked positions, beat origins and display intervals. The original snaps the parked position to the nearest region boundary and builds the regions forward from that boundary. The first span update snaps the first region again, rebuilds the regions and clears the reflow flag. A second span update changes the touch subdivision and keeps the stored region bounds. The parked transport stays in place during both updates. [ARM geometry replay](../../tools/fidelity/arm_freeze_load_geometry.py)

Sixteen archived wide-zoom cases used two- and four-beat intervals on playing and stopped decks with Sync and Flux on and off. The test regions distinguish rounding to the full subdivision from rounding to a single beat. GenErik source `52705afb8` applies the full subdivision to ordinary Freeze in both source preparation and the renderer. [ARM touch replay](../../tools/fidelity/arm_ordinary_freeze.py)

Before the change, the two-beat host cases started a beat late. All 12 focused interface tests, seven core tests and 452 archive touch regressions passed after the change. The iOS ARM64 transport syntax check passed with the existing loop recorder conversion warning. Logs are in `TestBuilds/r705/`.

#### First visible waveform after Freeze on Load

R706 replayed the tablet publisher with the new controller's zero interval, followed by its first span message. The first message expands the initial point to eight regions. The publisher sends each region's source limits and uses the outer limits for the viewport. The centre is their midpoint. The second span message sends no new region limits. The 27 cases cover zero and nonzero parked positions, a delayed beatgrid and three span values. The replay captures the original outgoing view fields. [ARM viewport replay](../../tools/fidelity/arm_freeze_load_viewport.py)

GenErik source `6a4b04169` uses the known span at load acceptance and fits the fixed-grid waveform to the eight regions. The waveform, overview and touch share that centre. On a rejected replacement the retained view restores its span and centre. Flex Grid and tracks with no grid keep their existing initial view. Physical display timing remains open.

The offset-grid host fixture reproduced the blank left contact and wrong region at the time of load. The corrected run passed 18 focused interface tests, including both decks, resident and streamed audio, a nonzero parked position, and rejected replacement. The 24 region and 432 contact archive regressions and the iOS ARM64 Swift syntax check passed. Logs are in `TestBuilds/r706/`.

#### Overview pinch and first lift during ordinary Freeze

R707 replayed 12 tablet-controller cases. The pinch message sends the scale ratio and builds regions around the previous middle boundary. On the first lift, the deck uses the updated interval and publishes the snapped range. A move by the surviving contact snaps its requested centre to the new region interval. The source position and deck state stay in place. The replay supplies the updated span message between pinch movement and lift. [ARM replay](../../tools/fidelity/arm_frozen_stripe_pinch.py)

GenErik source `4b1241607` uses the fixed-grid region scale on first lift and for the surviving contact's movement. Final release retains the panned view. Cancellation restores the original span and centre. The host tests cover both fingers lifting first, manual and automatic ordinary Freeze, and normal release and cancellation.

The first run reproduced the unsnapped centre and lost pan. The corrected run passed 24 focused interface tests. A final five-test run included eight variants of the new gesture case. All 51 archive regressions and the iOS ARM64 Swift syntax check passed. Intermediate view feedback during pinch and paired touch remain open. Logs are in `TestBuilds/r707/`.

#### Overview changes during a held ordinary Freeze slice

R708 replayed 16 archived cases with playing and stopped decks, both Flux settings, zoom with and without pan, and lift with and without a region change. Zoom and pan preserve the held region and leave the current read running. Entering another region starts the read from the rebuilt region table. The final lift follows the original play state and Flux return. The replay captures native seeks and source requests. [ARM replay](../../tools/fidelity/arm_held_freeze_pinch.py)

GenErik source `db3897d85` keeps the running read when the view moves or there is movement within the same region. It uses the visible centre and span when the finger enters another region. All eight new host variants reproduced the stale entry before the change and passed with the correction. The 34-test interface run, 116 archive regressions and iOS ARM64 Swift syntax check passed. Paired touch timing and audio remain open. Logs are in `TestBuilds/r708/`.

#### Manual Freeze after stripe inspection

R709 replayed the manual Freeze button through the tablet controller and the native play-position read. A playing deck fits the regions from the running source position, even when the stripe shows another part of the track. On a stopped deck the original stripe path parks the cue, and Freeze fits the regions from that parked position. The replay includes held and released previews, two beat origins and two spans. Toggling out leaves the transport in place when no slice is held. [ARM replay](../../tools/fidelity/arm_manual_freeze_entry.py)

GenErik source `b1c7ebfa6` fits the fixed-grid view from the current deck position on manual Freeze entry and consumes the detached stripe preview. Explicit SuperSlicer family selection keeps its existing view behaviour. The host checks cover a completed stripe gesture and its first frozen read, with resident and streamed audio on playing and stopped decks. R710 covers Freeze entry while the stopped stripe contact remains down.

Four new host variants reproduced the old view and wrong slice before the correction. All 41 focused interface tests, 24 new archive cases, 59 archive regressions and the iOS ARM64 Swift syntax check passed. Logs are in `TestBuilds/r709/`.

#### Manual Freeze during a held stripe drag

R710 replays the stopped stripe park (`0x9B`), manual Freeze entry (`0x9D`) and lift of the old stripe contact (`0x9C`). TDJ1 uses the parked cue to fit the frozen view. The old contact can lift before or after the first slice touch. Its lift neither moves the cue nor interrupts the new audition. The 16 archive cases cover two grid origins, two spans, both event orders and Play takeover. The replay observes the native controller and voice state. [ARM replay](../../tools/fidelity/arm_held_stripe_freeze.py)

GenErik source `5377b0aae` takes the selected cue from the held stripe and fits the frozen view immediately. If the audio read is pending, the cue marker stays visible while the engine prepares the seek. The first slice waits for that seek. Early lift parks the cue unless Play has taken over, and a second Play cancels that takeover. Freeze can also reuse a seek already submitted by stripe lift and keep its queued Play.

Six new host variants reproduced the old handoff. The wider interface run passed 29 tests before the final cue marker change. Seven focused tests passed on the final source. They cover resident and streamed audio, lift during preparation and Play cancellation. All 16 new archive cases, 40 archive regressions and the iOS ARM64 Swift syntax check passed. Paired physical touch and audible timing remain open. Logs are in `TestBuilds/r710/`.

#### Using Play around Freeze exit while a stripe cue prepares

R711 replayed 32 exit sequences through the archived tablet controller. Closing Freeze stops an unpromoted slice and parks at the pre-slice position supplied by the source-position adapter. Play after exit submits a new source request. If Play took over before exit, TDJ1 keeps the existing request. With Flux on, it also enters the return handler. The fixture supplies no live return clock. Lifting either old contact after exit sends no new source request. [ARM replay](../../tools/fidelity/arm_stripe_freeze_exit.py)

GenErik source `0e7750af1` retains the cue and marker while the seek prepares. Freeze exit drops the pending slice unless Play already owns it. Play can then start at the parked cue, or cancel and restart from that cue. Reopening Freeze fits to the pending cue and accepts fresh contacts. Late events from the old contacts leave the cue alone.

The baseline host run reproduced the marker jump and the relaunch of a discarded slice. All 22 focused interface tests passed on the final source, including eight new gesture variants. The scratch test bundle first lacked the beat-analysis assets. Restoring them allowed the import and gesture regression to pass. All 508 archive regressions and the iOS ARM64 syntax check passed. Paired touch and audible Flux return timing remain open. Logs are in `TestBuilds/r711/`.

#### Range between held waveform slices

R690 replayed two contacts through the archived tablet controller and mode 1 voice planner. The 48 cases cover both column and lift orders, a shared column, movement by either finger, and playing and stopped decks with Sync and Flux on and off. The fixture uses a fixed 120 BPM grid with Slicer Quantize off and bypasses audio output. [ARM replay](../../tools/fidelity/arm_slicer_contact_range.py)

TDJ1 requests the range from the start of the earliest held slice to the end of the latest. The voice planner emits source entries for every slice in between, in source order. Moving within an unchanged selection sends no new request. Lifting one finger narrows the range to the surviving slice. The final lift ends the audition and preserves the parent loop.

GenErik source `0ec4607e9` repeats this range in Freeze and when all valid SuperSlicer contacts select Slice. Either boundary can move independently. An unchanged range preserves the playback cursor. R691 follows up on contacts that select different effects.

The new host contact test failed before the change. Its 16 variants pass after the change, including a full wrap, movement with the same end, both lift orders and the Flux setting. The updated legacy release test checks that shrinking to the surviving slice starts at its In point. A file-backed transport test matches resident audio after the start moves and reports no continuity failure. All 40 focused interface tests, nine core tests and 334 archive regression cases passed. The ARM64 transport syntax check passed with the existing loop recorder conversion warning. Native callback timing for a changed range remains open. R694 follows up on pad overlaps during a quantised start. Logs are in `TestBuilds/r690/`.

#### Mixed SuperSlicer rows

R691 replays both lift orders for each pair of different rows in Loop Stutter, Pitch and Turntablism. The archive fixture covers playing and stopped decks with Sync and Flux on and off. It executes the original mode table initializer and reads the entries emitted by the voice planner. [ARM replay](../../tools/fidelity/arm_superslicer_row_ownership.py)

The first held finger selects the row. Moving the second finger to a different row at the same column sends no new request. Either finger can move the range boundary, and the remaining finger takes over the row when the first lifts. The planner visits the columns in descending order for Reverse. Brake plans one source entry at the lowest selected column. Loop Stutter plans a separate half or third within each selected column.

GenErik source `ce969674c` uses the first playable contact to select the row and its highlight. Slice, Pitch and Reverse use the full held range. Scratch follows the same finger until it lifts. The next Scratch contact starts at rest. Brake starts at the lowest held slice. Fractional Stutter currently repeats the first selected slice at the chosen length. R692 traces the later fractional slices. The original continuous Scratch and Brake response remains open.

All 288 archive cases and 112 archive regressions passed. Three host checks reproduced the old priority, and all four focused checks passed after the change. The focused interface suite passed all 41 tests. A concurrent core run reached a five-second stream preparation timeout in the unchanged Key Lock test. All nine core checks passed on the serial run. Logs are in `TestBuilds/r691/`.

#### Fractional Stutter renderer sequence

R692 runs the archived voice registration at `0x179638` and sends several lookahead intervals through `0x17B118`. It checks the source In frame, duration and clock tick of the commands received at `0x18F24A`. The fixture uses a 120 BPM grid and 44.1 kHz source coordinates. It supplies event storage and captures commands before audio mixing. The 216 cases cover two, five and eight columns, both lift orders, playing and stopped decks, Sync and Flux, and narrow slices around the minimum duration. They check three complete cycles and a new sequence after either finger lifts. [ARM replay](../../tools/fidelity/arm_stutter_sequence.py)

With 512 ticks per column, a five-column hold uses source frames 46,856, 49,612, 52,368, 55,125 and 57,881. The half-slice launches at offsets 0, 256, 512, 768 and 1,024 ticks, then wraps at 1,280. The third-slice launches at 0, 170, 341, 512 and 682, then wraps at 853. Each intermediate column contributes one fractional portion. The dispatcher returns to the first selected column at each group wrap.

The original planner doubles short durations until they reach 650 frames at the fixture's reference rate. It applies this rule to per-column entries and separately to the loop period after truncating the nominal duration to beat ticks. With a 256-tick column, the five-column third-slice uses offsets 0, 170, 341, 512 and 682, then wraps at 852. It issues 918-frame source requests. A surviving single column repeats every 170 ticks. At very narrow zooms the read can extend beyond the next column's In point. The renderer's frame counts retain the archive's integer rounding.

The host reproduction against `80e73715d` confirmed the GenErik gap. During a five-column half-slice hold, four expected column changes left the playhead at frame 8,500. After lift, the surviving contact selected its own slice. The reproduction and archive logs are in `TestBuilds/r692/`.

R693 source `d4baf08ae` maps the archived beat deadlines onto the deck grid. The audio callback advances through the selected columns and wraps to the first. Short holds expand to the reference minimum, including when one finger remains. Each source read ends within the playable file. The preparation worker warms the entry of each segment and retains the continuing source for Flux release. An immediate or quantised hold uses the same range list. Cancelling a queued hold clears that list from the pending command.

Three host contact variants verify the half, third and expanded third deadlines. Three file-backed variants compare the audio samples against the resident path. They cover immediate launch, quantised cancellation and requeue, and Key Lock at 132 BPM on a 120 BPM grid. The file-backed checks reach each distant source region, wrap back to the first and report zero continuity errors. All 43 selected interface tests, nine core tests and 216 archive cases passed. The ARM64 syntax check passed with the existing recorder conversion warning. Logs are in `TestBuilds/r693/`. Paired output remains open for the original renderer's sample rounding, transitions and physical response time.

#### Key Lock during simultaneous Loop Stutter repeats

R990 replays the archived lookahead at `0x17B118` and captures the source windows and deadlines at `0x18F24A`. All 216 archive cases passed. The replay ends at renderer dispatch and does not compare audio on simultaneous decks. [Archive Stutter replay](../../tools/fidelity/arm_stutter_sequence.py)

The GenErik baseline starts both Key Lock processors in one short callback at touch, at the next Stutter column and at the wrap to the first column. This occurs with both immediate and quantised touches. The renderer now uses the existing short-callback start budget at each of those points. Both decks still enter the scheduled source regions together. At 64 or 128 frames, the second deck remains audible through a bypass callback while it waits for its processor. At 512 frames, both starts still occur in the same callback.

The Mac fixture checks every sample for an audible signal on master and isolated Cue. Master matches a single-deck control sample for sample, and both source positions match each expected column. The measured start cost in short callbacks fell from 0.72–0.84 ms of Mac thread CPU to 0.36–0.42 ms per callback.

All 57 focused Mac cases passed, including four streamed Stutter regressions. The iOS ARM64 C syntax check passed with the existing loop recorder warning. Paired transition audio and A10X cost remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r990`.

#### Rendered fractional Stutter boundaries

R995 captures the archived Stutter commands after the native beat-to-frame conversion. It supplies a 120 BPM output clock and runs the original install at `0x18F24A` and renderer at `0x194C40`. The replay loads tagged stereo PCM into the cache, then mixes all scheduled Stutter voices in order. GenErik renders the same tagged source in its production transport. The host supplies the fixed-grid ranges from the same cadence calculation used by the interface.

The sixteen paired renders cover half and third repeats, two and five columns, both slice widths and 64- and 128-frame callbacks. Across 152 column changes and group wraps, neither mixer returned a silent stereo sample in the measured windows. At 128 frames after each deadline, GenErik's source read agrees with TDJ1 to within 0.875 frames. With a constant right channel, TDJ1's largest gain deviation from its settled level was 1.56%. GenErik kept that channel steady. The independent GenErik headphone cue stayed sample-exact.

The fixture runs one Stutter deck at unity with a steady peer on the GenErik cue bus. The source comparison covers the settled frame. The level and silence checks cover the transition window. All 216 archive scheduler regressions and nine focused Mac cases passed. Simultaneous non-unity archive voices and music splices remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r995`. [Paired replay](../../tools/fidelity/arm_rendered_stutter.py)

#### Fractional Stutter at changed tempos

R996 keeps the source grid at 120 BPM. It sets the TDJ1 mix clock to 90 or 150 BPM and enables Key Lock. The planner at `0x1771A8` and the group threshold at `0x17A1CE` use the mix tempo to expand repeats below 650 output frames per column. Dispatch at `0x17B118` converts each tick deadline to a frame. The installer at `0x19414C` stores a stretch-cache cursor with a 255-frame output lead.

At 150 BPM, a half repeat of a 256-tick column would take about 551 output frames. TDJ1 doubles it to about 1,103. GenErik's baseline missed four of five column transitions in the five-column test. `WaveformGestureSession` now takes the current renderer speed and converts the output minimum to source frames. It applies the same minimum to a single slice and to a group of slices.

The archive replay used prepared tagged PCM and ran 32 cases across both tempos, two slice widths, two contact ranges and two callback sizes. All 304 windows across column changes and wraps stayed audible. The constant channel deviated by at most 1.97%. All 14 focused Mac cases passed. They cover the waveform-to-renderer deadlines, streamed slices and the Key Lock start budget.

The paired unity replay passed all 152 boundaries, including the isolated GenErik cue. The changed-tempo audio replay covers one archive deck. Simultaneous non-unity decks, music splices and live tempo changes during a held Stutter remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r996`. [Archive replay](../../tools/fidelity/arm_rendered_stutter.py) · [Waveform fixture](../../Replica/Tests/TDJInterfaceTests/HotcuePadPreviewTests.swift)

#### Two Loop Stutter decks at changed tempos

R1021 installs two groups of native Stutter descriptors through `0x18F24A`. The groups wrap after two and five columns. Both use one output clock and share prepared tagged PCM. The calls to `0x194C40` share an output buffer. The combined render equals the sum of two separate renders across 271,424 stereo frames.

The GenErik fixture sends both holds through `TDJ_TOUCH` and renders with `tdj_render_buses`. Across 16 cases at 90 and 150 BPM, both selected signals stay audible through all 160 changes. Deck A's master audio matches a control with Deck B outside Stutter. Reversing Deck A's polarity leaves Deck B's headphone cue sample-exact over 104,412 frames. Across 2,466 position checks away from the cut, the largest difference is 2.017 source frames. The largest change in the constant channel is 1.97% in the archive and 0.58% in GenErik.

All 152 paired unity boundaries and 304 single-deck changed-tempo boundaries reproduced byte for byte. Nine Mac regression cases passed. They cover streamed Stutter and Key Lock rebuilds across simultaneous wraps. The 64- and 128-frame callbacks each kept one rebuild per callback. The 512-frame callbacks ran both rebuilds together.

The replay uses two- and five-column holds, half and third repeats, and 64- and 128-frame callbacks. It supplies prepared archive cache data and calls the archive voice mixer directly. Paired music splices, tempo edits during a held repeat, archive headphone routing for this case and A10X callback cost remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1021`. [Paired replay](../../tools/fidelity/arm_rendered_stutter.py) · [GenErik renderer fixture](../../tools/fidelity/stutter_render_probe.c)

#### Tempo edit during a held Loop Stutter

R1022 traces the native clock update at `0x4C898` to the deck method `0x182020`. The fixture runs the native clock rebase at `0x173838`, then feeds the old and new clocks to that deck method. The held Stutter branch in `0x176E10` calls `0x1771A8` again with the new tempo. It retains the registered group period and does not issue the ordinary outgoing-voice retirement call. The fixture supplies a renderer position at the edit tick to check the continuation of an active group.

In the five-column half-repeat example, a change from 120 to 150 BPM retains a 640-tick group period. The new advance between columns grows from 128 to 256 ticks. The requested cycle plays three of the five columns and the last request overlaps the following wrap by five output frames. Over the full sweep the fixture captures 270 overlapping request pairs and also sees spacing between future requests. These are mixer requests. The replay does not recover the audio that every installed voice contributes through the edit.

GenErik updates the playback rate and leaves the original source spans in place. At matched output frames, 885 of 954 checks differ from the archived Stutter requests by more than four source frames. The largest difference is 2,763.25 source frames. The baseline GenErik master and headphone cue stay audible through 1,127,686 frames. All 96 cases use a 120 BPM source grid. They cover two and five columns, two repeat fractions, two slice widths and four shared tempo changes.

All 216 archive scheduler regressions passed. The 16 fixed-tempo two-deck comparisons reproduced byte for byte. The archive still needs a rendered handoff with any old voices that remain active across the edit. The production change remains open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1022`. [Tempo replay](../../tools/fidelity/arm_live_stutter_tempo.py) · [GenErik renderer fixture](../../tools/fidelity/stutter_render_probe.c)

#### Archive Stutter audio across a tempo edit

R1023 captures the full renderer commands before and after the tempo edit. It runs their native installer at `0x18F24A` and voice mixer at `0x194C40`. The same prepared PCM supplies both rates. The test uses 32 tempo and slice combinations with 64- and 128-frame callbacks. All 64 unchanged-clock controls stay audible.

With old requests limited to deadlines before the tempo edit, 20 cases contain silent frames. With old requests retained until the first replacement cut, four cases contain silent frames. In a five-column half-repeat example at 120 to 150 BPM, retaining the additional old requests removes a 272-frame gap. The replay sets these admission limits explicitly. Neither limit establishes what the running app admits.

The touch handler also sends a direct preview command. The voice updater at `0x17AF2A` queries its renderer at `0x18F6F2`. An advancing cursor keeps the direct voice active. With a pending comparison, an unchanged cursor retires it. An absent renderer clears the flag. The replay supplies each renderer report. The scheduled-voice mixes do not include this direct preview, so the measured gaps describe the replay conditions.

The 96 paired timing cases, 16 unity renders and 16 paired fixed-tempo renders reproduced byte for byte. The production tempo path stays open until the renderer report and voice admission are tied to the same render clock. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1023`. [Mixer replay](../../tools/fidelity/arm_rendered_stutter_tempo.py) · [Tempo and voice replay](../../tools/fidelity/arm_live_stutter_tempo.py)

#### Direct Stutter audio and replacement admission

R1024 installs the direct preview command and renders it with the archived mixer. The tempo update goes through the native controller at `0x4C898` during that render. `0x18F6F2` reads the installed voice's source cursor for `0x17AF2A`. The fixture uses this same cursor for the tempo edit. The rebuilt group starts earlier on the beat clock than it did in the R1022 replay, which supplied elapsed group time as its report.

All 64 cases cover two- or five-column half repeats at 120 to 150 BPM or 150 to 90 BPM. While the direct flag stays active, its audio and cursor reports match the unchanged-tempo control sample for sample. The direct voice stays audible after the initial fade starts and through a wrap. The native update at `0x176CD0` issues no replacements while the direct flag is active. A controlled double poll of the same rendered position retires the voice when a cursor comparison is pending. The following update issues replacement requests. The test captures those requests at the installer call. The first audible replacement remains open.

The verified state is a direct preview with prepared tagged PCM. The GenErik timing baseline changes the held Stutter playback rate at the tempo edit. The archive's normal transition from direct to scheduled playback, the first audible replacement after retirement and the Key Lock path remain open. The 96 earlier timing cases and 64 staged mixer cases reproduced byte for byte. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1024`. [Direct voice replay](../../tools/fidelity/arm_direct_stutter_voice.py)

#### Hold the Stutter rate through a shared tempo edit

R1025 runs the archived touch path around `0x36584` and `0x36616`. With the deck's playing report set, four contact changes issue direct preview commands. They are the first touch, second touch, second-finger move and first lift. The final lift sends no new direct preview. With the report clear, these same contact changes send no direct preview. All 32 cases passed across both repeat fractions, Sync and Flux settings and two supplied quantize intervals.

GenErik now keeps the audible rate of an active fractional Stutter on a playing, synced fixed-grid deck through a shared tempo edit. The edited shared clock still advances the peer deck and the underlying position that Flux uses. A new range takes the current rate when it starts. Lift keeps the existing Flux destination choice and resumes at the current rate. The stream request covers the held rate and the current transport rate.

All eight resident baseline cases changed the held audio and playhead at the tempo edit. All 16 resident and prepared file-backed cases now keep the held master PCM and source positions sample-exact against their unchanged-tempo controls through wraps. They check Key Lock, Flux, retarget, release and audible headphone cue. All 45 closest regressions passed. The iOS ARM64 syntax check passed with the existing loop recorder conversion warning. The archived first scheduled replacement after natural direct voice retirement and physical A10X timing remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1025`. [Archive touch replay](../../tools/fidelity/arm_stutter_direct_launch.py) · [GenErik audio checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### First audio after the final Stutter lift

R1026 replays the first lift to capture the remaining contact's preview command. It loads that command into TDJ1's renderer, applies the native shared tempo edit and invokes the final-lift transport handler at `0x183afa`. The loop update runs through `0x17e8c4`, `0x17a688` and `0x18f6b2` to the live renderer. The fixture supplies the playing report, the parent loop choice and tagged PCM.

All 32 release comparisons passed at 44.1 kHz. Each compares the release with a hold on the same clock. The PCM and cursor match for the first 14–37 complete 64-frame blocks. With a parent loop, the existing renderer changes bounds and plays through the former slice edge without a silent sample. Four extended cases also passed through the parent loop wrap on the same renderer. Without a parent loop, the release clears the renderer's loop flag and its direct report retires near the former slice edge. Both Flux settings agree across the observed windows.

GenErik drops the held rate on the release command. All 32 Mac cases passed with both immediate lift and retarget before lift. They check that GenErik uses the edited rate from its Flux-selected frame. The first run submitted the immediate release without a preparation ticket. Two streamed Key Lock cases failed. The passing run prepares the source with the release command's targets.

All 64 earlier direct-voice cases also passed. The next archive comparison needs a scheduler call on the render clock after retirement without a parent loop. Advancing directly to the cached refresh frame produces requests with source frame zero in the current fixture. Those requests cannot establish the audible landing. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1026/`. [Archive renderer replay](../../tools/fidelity/arm_stutter_tempo_release.py) · [GenErik audio checks](../../Replica/Tests/TDJCoreTests/KeylockPrimeProbeTests.swift)

#### Stutter reactivates the stored loop

R1027 starts the archived Stutter gesture with stored loop bounds and the loop disabled. The first contact calls `0x18371c`. The deck setter at `0x182ada` enables the loop. The second contact and the first lift leave its bounds intact. Separate replays supplied zero bounds and two other stored ranges. The setter enabled the loop in each case and left those bounds in place.

Eight release cases kept the loop flag from the actual gesture. They ran the native display update at `0x17f468` and scheduler at `0x176cd0` on the render clock. The same direct renderer played through the parent loop wrap with both Flux settings and both tempo directions. No replacement command was sent. Eight controls cleared the loop flag before release. The direct voice retired near the slice edge and the display playing report cleared on the next poll. These controls exercise an injected state. The normal first-touch path enables the loop.

GenErik's waveform path submits the slice as a touch command. It keeps the existing loop flag. The Mac fixture creates and dismisses a loop, starts playback and then presses a Stutter slice. Both Flux cases reproduced the gap. The loop stayed off on press and lift. The fixture and failing run are preserved beside the 16 archived results and 36 passing renderer regressions in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1027/`. The next fix needs the renderer to admit the retained loop and touch together, with prepared audio for both. [Archive display and scheduler replay](../../tools/fidelity/arm_stutter_release_display.py) · [GenErik waveform input](../../Replica/Sources/TDJInterface/WaveformTouch.swift)

#### Restore the retained loop when Stutter starts

R1028 carries the Loop Stutter intent from the waveform gesture to the renderer. A playing deck can restore its valid retained bounds when it admits the slice. Source preparation includes both the slice and the loop return. Flux retains its existing return position within the loop. A quantized touch enables the loop at the slice deadline. Lifting before that deadline cancels the restore and leaves the current audio running.

The R1027 Mac baseline reproduced four loop-state failures across both Flux settings. The 16 updated cases check resident and file-backed sources, immediate starts, quantized starts, a second finger before the deadline and early lifts. They verify continuous output, retained bounds, continued Sync and the loop wrap after release. All 59 focused Mac regressions and 16 archive cases passed. The iOS ARM64 syntax check passed with the existing recorder conversion warning.

Paired musical phase after a shared tempo edit and an explicit Loop Off during a held Stutter remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1028/`. [Mac waveform fixture](../../Replica/Tests/TDJInterfaceTests/HotcuePadPreviewTests.swift) · [Archived loop activation](../../tools/fidelity/arm_stutter_release_display.py)

#### Loop Off during a held Stutter

R1029 sends the tablet Loop Off message `0x96` through `0x2a710` while the direct Stutter renderer plays. The handler at `0x183100` clears both the parent loop flag and the slice flag. The direct voice remains active through the old slice edge. The later final lift sends no mixer command. Leaving the finger held produces identical outgoing and incoming PCM in all eight paired replays.

With a shared tempo edit, the scheduled voice starts three beats into the source, at frame 66,150 in the supplied 44.1 kHz fixture. Its deadline matches the rebased voice origin plus three source-grid beats within one tick. This precedes the next whole beat of the master clock. The first audible sample arrives 254 output frames before the deadline. Both Flux settings give the same result.

Source tags on the outgoing voice stall near the former slice edge while its PCM remains nonzero. The steady-clock controls had no replacement in the observed window. Those controls start from a captured direct preview and need a native ordinary Play setup to establish the full resume path.

GenErik leaves the Stutter touch active when its performance dock sends Loop Off. Both Mac cases reproduced that state. With Flux on, the final lift also moved playback from frame 10,644 to 272 in the fixture. Preserve the failing case when changing the production path. The audio handoff must keep moving through the slice edge and the release must avoid a second seek. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1029/`. [Archive mixer replay](../../tools/fidelity/arm_loop_off_held_stutter.py) · [GenErik Loop Off path](../../Replica/Sources/TDJInterface/PerformanceControls.swift)

#### End held Stutter from Loop Off

R1030 routes Loop Off on a playing Stutter deck through the deck's touch-release queue. When the transport accepts the command, it clears the loop and the slice together. The last lift leaves the playhead alone. The other deck and its cue route keep their existing control path.

After a shared tempo edit, the renderer retains the old rate and unwrapped source cursor until the next beat of the rebased source grid. It prepares the incoming voice and uses the existing splice mix at the edited rate. The outgoing source keeps advancing through the former slice edge. With a steady clock, GenErik continues from its current source frame without scheduling a seek. The supplied archive steady-clock comparison still needs ordinary Play before the Stutter gesture to qualify its longer return.

The R1029 Mac baseline reproduced three failures across two Flux settings. The updated fixture checks the pressed state, final lift, old-rate source movement and the new-rate landing in the production waveform and dock path. An oversized callback exceeded the stream renderer's capacity. The next unpaced run exhausted the cache before the reader could service a later block. The final fixture uses 128-frame callbacks and gives the file worker time between them.

All 86 Mac cases and eight archive comparisons passed. The iOS ARM64 syntax check passed with the existing recorder conversion warning. Paired music and physical A10X qualification remain open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1030/`. [Mac fixture](../../Replica/Tests/TDJInterfaceTests/HotcuePadPreviewTests.swift) · [Archive mixer comparison](../../tools/fidelity/arm_loop_off_held_stutter.py)

#### Lift while Loop Off waits for a file read

R1031 blocks the read for the rebased beat during Loop Off. The fixture lifts the final finger while the read is blocked. With Flux on and off, eight 128-frame callbacks match the held-slice control sample for sample on master and headphone cue. After the read completes, the renderer clears the loop and slice in the same update and schedules the jump to the rebased beat. The lift adds no seek. This check uses the R1030 production code.

The saved Mac logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1031/`. The steady-clock archive comparison still needs ordinary Play before the gesture. [Mac streaming fixture](../../Replica/Tests/TDJInterfaceTests/StreamedPlaybackIntegrationTests.swift)

#### The ordinary playback plan after a steady-tempo Stutter

R1032 traces the TDJ1 track planner at `0x176e10` and the scheduler at `0x176cd0`. The capture used by R1029 starts inside the gesture. It has no ordinary voice events or track end. The native planner supplies 13 ordinary events and an end position. The replay adds both to the captured Stutter state. With only the event vector, the native display update can still clear Play when the source reaches the fixture's zero end position.

After Loop Off, the steady 120 and 150 BPM cases dispatch a replacement only when the fixture has the ordinary plan and track end. The descriptor selects source frame 22,050. Its first audio arrives 25,264 output frames after Loop Off at 120 BPM and 20,135 frames after Loop Off at 150 BPM. Both are 254 frames before their descriptor deadlines. The final lift leaves the PCM identical to the held-contact control with Flux on and off. The outgoing buffer can contain nonzero samples while its source stops advancing.

The steady-tempo landing is still open. The replay combines a native event vector with a captured gesture and its timing fields. A separate probe confirms that the native slice entry at `0x17b980` retires the ordinary voice before it starts the direct slice. A continuous session still needs the live Play and Stutter registration paths to share the same source and clock. GenErik's steady exit continues from the current frame. The assembled reference does not establish a basis for changing it. Logs and the executable checksum are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1032/`. [Archive scheduler replay](../../tools/fidelity/arm_loop_off_held_stutter.py)

#### Steady-tempo Stutter exit from ordinary Play

R1033 uses one TDJ1 clock for ordinary Play, Stutter registration, the direct slice and tablet Loop Off. It runs the native planner at `0x176e10`, then ordinary or loop playback at `0x1791e0` or `0x179638`. The replay supplies a 120 BPM source grid, the parent loop bounds and the arguments for one half-rate Stutter column. The native registration at `0x1799b0` and slice entry at `0x17b980` run after audible playback. No captured voice state is copied into the session.

All 16 archive comparisons passed at master tempos of 120 and 150 BPM. The first audio after Loop Off comes from the live slice cursor. The same renderer advances at one source frame per output frame for all 8,192 checked frames and passes the old slice edge. None of these frames is silent. The final lift leaves the PCM identical to the held-contact control with Flux on and off. Both 64- and 128-frame callbacks show the same result. A separate run at 150 BPM with Flux on and looped Play confirms the same rate for 65,536 frames.

GenErik clears the slice at Loop Off and continues from the current frame at the deck's synced rate. All 20 Mac cases passed. The steady cases check one source frame per output frame at 120 BPM and 1.25 at 150 BPM. The apps agree on the landing policy and differ on the sustained rate when the master tempo departs from the source grid. Keep GenErik's Sync rate in this comparison. A paired two-deck run must establish how long TDJ1 holds the direct rate and how it returns to the shared clock. The evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1033/`. [Archive replay](../../tools/fidelity/arm_steady_stutter_loop_off.py) · [Mac checks](../../Replica/Tests/TDJInterfaceTests/HotcuePadPreviewTests.swift)

#### Two-deck phase after steady-tempo Stutter Loop Off

R1034 plays two 120 BPM sources on one clock at master tempos of 90, 120 and 150 BPM. The TDJ1 replay reads the mix after each deck contributes to it. Deck B's contribution matches its solo control sample for sample through Loop Off and the final lift. With Key Lock off, TDJ1 keeps Deck A's slice voice running at 1× for the full 65,536-frame window. Deck B follows the master tempo. Deck A gains 0.73 beat at 90 BPM and loses 0.76 beat at 150 BPM. The endpoint difference at 120 BPM is 0.012 beat. Both Flux settings give the same result.

The GenErik Mac fixture uses the same master and source tempos and renders the same number of output frames at 44.1 kHz with Key Lock off. It checks source travel on both decks and separates Deck A on master from Deck B in headphone cue. Both decks continue at the synced rate, so their source positions advance by the same amount. Keep that behavior to preserve the beat relationship during a mix. All 24 focused Mac cases passed. A paired physical check remains open. The evidence and earlier fixture failures are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-10-r1034/`. [Archive replay](../../tools/fidelity/arm_steady_stutter_loop_off.py) · [Mac timing and routing test](../../Replica/Tests/TDJInterfaceTests/HotcuePadPreviewTests.swift)

### Original WAV tracklist

R649 replayed eight eligibility cases and five timestamp cases from TDJ1 1.6.8.67. The eligibility update at `0x20cd90` requires strictly more than 220,500 ticks in an uninterrupted active interval. The gain check at `0x40b2a` requires channel gain after crossfade above `0.005` for a playing deck. A drop before qualification resets the start on the next active update. Once qualified, the row keeps the start across later drops. [ARM replay](../../tools/fidelity/arm_recording_tracklist.py)

The export path at `0x20cece` subtracts the recording start and divides by 44,100. The XML writer at `0x20c314` writes whole seconds, artist, title, a 64-bit uppercase hexadecimal ID and a resource type. All 27 retained XML files use the `document` and `tracklist` elements. All 1,039 tracks use `restype="local"`. For the local path, the archived catalog lookup supplies the 64-bit ID. Live observation cadence and ID matching across library sources still need a paired run. Local evidence is in `TestBuilds/r649/`. [Saved exports](../../Analysis/Traktor-DJ-1x/06-sources-and-evidence.md#l2-existing-recording-exports)

R650 samples the eligibility state once per captured block. The writer saves the XML beside the AIFF. WAV shares the XML when available. Other formats and legacy files still share the timed text. The iOS Music path uses its persistent ID. Files use a stable 64-bit value from the content hash. For a split recording, each XML lists intervals that began in that part.

The host run passed 26 core cases and five interface cases. It covered exact-boundary rejection, restart after a mute, whole-second timing, XML escaping and the legacy export path. Recording drain, rollover, effect tails and saved-set playback also passed. An independent reader checked the new fixture against the 27 retained XML schemas and the 26 retained WAV headers. Paired observation timing, repeated loads and persistent IDs remain open. Local logs and a synthetic export are in `TestBuilds/r650/`.

R657 cross-checked the retained XML and the saved NML collection. Of 1,039 recorded entries, 781 have a GUID that also appears as a Music persistent ID in the collection. Of those, 780 also have the same title and artist after case and whitespace normalisation. This confirms the native-ID format in the matched rows. ID differences and tracks absent from the collection still need a paired run.

### WAV tracklist order after a mute

R862 runs the archived row update at `0x20cc54` and the export pass at `0x20ce58` up to the XML writer. The row key includes both words of the track ID and the loaded deck identity. A new qualifying load of the same track can add another row. [Archive replay](../../tools/fidelity/arm_recording_tracklist_order.py)

In all eight cases the exporter retained the row order from first observation. In the mute cases, Deck A reached the five-second threshold after Deck B. The exported rows still listed Deck A first, at second 3, followed by Deck B at second 1. All 27 retained exports were chronological in the saved sets. Five contained repeated GUIDs. The controlled replay establishes the order for a case the saved sets did not exhibit.

The baseline Mac test reproduced the opposite XML row order. GenErik now captures the order of first observation and sorts the qualified rows on the file writer. Each row keeps the start of its qualifying interval. The native row remains 24 bytes. The focused export case also checks that the timed text still follows audible playback and that a new load can repeat a GUID. All 17 focused Mac tests passed. A paired capture of the original observation cadence remains open. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r862/`.

## Music analysis and recommendations

R648 passed four matching variants and two linked-collection checks. The matching pass retained validated Traktor tempo and key data. The failure in the later structure pass did not discard that data. The app code came from `c0a467c52`. Local logs are in `TestBuilds/r648/`.

R657 passed all 50 synthetic checks on `d355cde07`. The reference gate stayed open. Fresh analysis from the retained decoded audio reproduced the earlier grid and key for two real tracks. “I Like It” returned 68.00043 BPM against 68.00000 in the Traktor collection. “...In The End” returned 160.01822 BPM against 79.98570 in that collection. Both saved entries name `application` as the author. The collection leaves the producing build and the history of individual fields unspecified. Local evidence is in `TestBuilds/r657/`.

R651 bases recent-play history on samples that reached the master bus. The renderer retains that observation through zero-frame control processing. It also counts centre-range overlap that reached the master bus from both decks.

R664 traced TDJ1's live display callback through the engine and host-frame updates to the history counter at `0x22520c`. The startup replay checked nine platform classification values. It confirmed display intervals of one, two or three refreshes and timer fallbacks of 1/60, 2/60 or 3/60 seconds. The counter writes both partner IDs on the 1,201st qualifying Deck A update. Off-centre updates keep the count. A playback stop or a replacement clears it. [Display interval replay](../../tools/fidelity/arm_display_interval.py) · [History sequence replay](../../tools/fidelity/arm_history_sequence.py)

At 60, 30 or 20 uninterrupted updates per second, the original threshold spans about 20, 40 or 60 seconds. GenErik keeps its 20 seconds of centred audible overlap. Three host tests passed on `cbd61c204`, including pause reset, two saved pairs and reload order. Record the actual original cadence and audible overlap in a common-clock capture. Logs are in `TestBuilds/r664/`.

Before R638, three iPad recommendation host cases passed. The original archive replay passed 13 checks of individual pairing and score branches. It checked the centred two-deck gate, the partner write, a decaying recency penalty and the ten-point bonus for a saved match. Full candidate order, event timing and persistence remain open.

Prepare identical, labelled real-track pairs for BPM, key, downbeat and energy. Use hashes to bind each annotation to its audio. Compare ranked candidate lists before and after performed transitions and after restart. Keep automatic detection results separate from manual corrections. [Analysis benchmark](../../Analysis/Traktor-DJ-1x/18-music-analysis-fidelity.md#executable-acceptance-benchmark) · [Performer policy](../../Replica/PerformerSuggestions.md) · [Recommendation cases](../../Analysis/Traktor-DJ-1x/16-next-track-suggestion-fidelity.md#reference-comparisons).

### Check TDJ1 preparation at each analysis pass

On `2cb218a9`, the three saved-track cases failed an equality check after all passes had run. The only changed field was the deep-beat result from Pass 2. Pass 1 reuse requires equality before Pass 2 starts.

The revised check compares the saved analysis and preparation at the end of Pass 1. It then verifies that Pass 2 adds valid deep evidence and retains the imported grid, key and loop. A forced Pass 3 failure leaves the imported loop and a locally saved loop intact.

All 28 focused host tests passed, including all four reuse variants. The baseline and verification logs are in `TestBuilds/r994-tdj1-preparation-reuse/`.

### R994 Paired recommendation order

The archived candidate loop calls the scorer at `0x1cc120` for every track
and sorts the results. The replay runs that loop and sort with a synthetic
catalogue of 15 entries, including the seed. The same fixture feeds GenErik's
iPad ranker on source `824a4c60`. It supplies tempo, key, duration, recent
history, loaded IDs and a saved partner. Other track descriptors use empty
or zero values.

The top-ten order differs in all six scenarios. The two lists share six to
eight entries. At a 120 BPM reference, the 126 BPM candidate ranks 12th in
TDJ1 and third in GenErik. Both rank it first when it is the saved partner.
With a 126 BPM performance reference, TDJ1 ranks it first and GenErik
ranks it third. In the isolated tempo comparison, TDJ1 changes the score by
1.5 points for each BPM of distance. GenErik treats candidates inside its
tolerance as one tier. The 900-second recency case also changes TDJ1's order
across musical tiers.

A separate metadata trace follows the original MediaPlayer artist, album
and rating fields into the scorer. With otherwise identical tracks, a
different known artist adds one point. Within that branch, the same known
album subtracts two points. A five-star rating adds one point. The isolated
cases and disassembly are in the same evidence folder.

All eight focused Swift tests passed. The replay establishes an ordering
difference for R05. The original display indicators, real catalogue
metadata and persisted history still require qualification. The frozen
benchmark scores above stay tied to their original runs. Logs are in
`TestBuilds/r994-recommendation-catalogue/`.
[ARM replay](../../tools/fidelity/arm_recommendation_catalogue.py) ·
[Shared catalogue](../../tools/fidelity/recommendation_catalogue.json)

Run the ARM replay with the verified TDJ1 executable and Unicorn available.
Set `GENERIK_FIDELITY_RECOMMENDATIONS_INPUT` to the shared catalogue and
`GENERIK_FIDELITY_RECOMMENDATIONS_OUTPUT` to a writable JSONL path. Run
`bash Replica/Scripts/check.sh --filter offlineFidelityRecommendations`
to capture GenErik's list.

### R994 Recommendation score terms and row grades

The recovered score matches all 2,100 original scores and the full sorted
order across 100 synthetic catalogue scenarios. The inputs vary the key,
tempo, duration, artist, album, rating, recency, saved partner and loaded
state. The two auxiliary history lists are empty in these fixtures.

The archived recommendation row writes three tempo grades at differences
below 3 BPM, from 3 to below 5.5 BPM, and from 5.5 BPM upwards. It also
writes three harmonic grades for the same Open Key group, its neighbours
and more distant groups. The neighbours include the wrap between 12 and 1.
All 46 valid-input grade cases passed. The missing-field cases record raw
flags for a later check of visible behaviour.

R638 gives key, the ±8% tempo tier and energy precedence on iPad. TDJ1
combines the scoring terms in one total. Erik's choice of ordering remains
open. Logs are in `TestBuilds/r994-recommendation-policy/`.
[R638 ranking policy](../../Replica/PerformerSuggestions.md) ·
[Score replay](../../tools/fidelity/arm_recommendation_score_terms.py) ·
[Row-grade replay](../../tools/fidelity/arm_recommendation_indicators.py)

#### 14 December current-source browser comparison

All eight Mac recommendation tests passed on signed build 362 source. The six archived catalogue scenarios still produce different top-ten lists. Each pair shares six to eight tracks. The 126 BPM candidate came third in GenErik when the master tempo was 126 BPM. It came first in TDJ1. Both apps ranked it first when it was the latest saved partner.

The paired lists contain 34 shared row comparisons with known tempo and key. GenErik highlights tempo in all 34. The TDJ1 row routine assigns 26 its closest grade, one its middle grade and seven its most distant grade. GenErik highlights key in all 34. TDJ1 assigns 25 the same Open Key group and nine a neighbouring group. The Mac checks cover the inputs to GenErik's row display and the original's stored row flags. The original's visible presentation and a paired check with a real catalogue remain open.

R638 specifies key first, then the ±8% tempo tier, energy and history. The measured TDJ1 total changes which candidate the DJ sees first. A change to the default order needs Erik's decision on R638. R580 also explicitly specifies 20 seconds of audible overlap. R04 and R05 remain different in the frozen rubric. The source check and row evidence are in `TestBuilds/r994-recommendation-workflow-362/`. [Performer ranking and history](../../Replica/PerformerSuggestions.md) · [Build 362](../testing/builds/362.json)

### Tempo Detection Range

R658 traced the original iPad picker and startup preferences. The four ranges are 50–99, 68–135, 90–179 and 110–219 BPM. Startup defaults to 68–135 BPM. The settings handler and the startup path both supply the bounds to the song analyzer. The archived fallback doubles or halves the tempo according to those bounds. The replay checked all four range selections on both paths and passed 52 fallback cases. [ARM replay](../../tools/fidelity/arm_tempo_detection_range.py)

GenErik's analyzer on source `d355cde07` measured 79.99234 BPM with the original default bounds on the retained “...In The End” audio. This is 0.00664 BPM from the saved Traktor value. The nearest corresponding bar origins differ by about 200 ms. The diagnostic set the bounds in the command-line harness. The comparison and logs are in `TestBuilds/r658/`.

R659 adds the four ranges to Playback settings on app source `1ea35d9fb`. New analysis defaults to 68–135 BPM. Wide 60–200 BPM remains available. A saved preference applies to subsequent analysis and manual grid detection. Prepared tracks keep their saved results when the setting changes. The deep pass retains evidence outside the selected range for review and applies only eligible automatic tempo corrections.

Four interface tests and six core tests passed, including five preset cases. They cover preference restore, file and recording imports, Music preparation, existing grid edits and deep tempo correction. The red run captured the former recording import default. An initial host run picked up a stale resource bundle. The passing run selected the current build's bundle. Logs are in `TestBuilds/r659/`. Paired automatic tempo, beat phase and downbeat checks remain open.

## Audio session recovery after an interruption

R857 replays the TDJ1 1.6.8.67 interruption listener at `0x297bac` and its RemoteIO handler at `0x29aeba`. It follows the actual engine and device vtables to the system calls for session activation and output start. The fixture supplies the notification, the existing device configuration and the system responses. On activation failure, it records the archived error branch before the platform exception unwinds. [ARM replay](../../tools/fidelity/arm_output_interruption.py)

All 64 archived cases passed. TDJ1 attempts to reactivate only on interruption end, with the engine marked active and the output unit marked stopped. It starts the unit after successful activation. It takes the same path with either notification resume option. The begin notification does not call stop through this listener. GenErik explicitly suspends output on begin and retains its iPadOS resume-permission check on end.

All 13 focused Mac tests passed. The new host fixture suspends Deck A 16 frames before Loop Out with Sync and Key Lock active. Deck B runs in one case and stays paused in the other. The first 512 output frames after restart match an uninterrupted render sample for sample. The initial run also showed that the meter peaks clear on suspension. The test now checks the retained transport fields independently of the meters.

The A05 acceptance check still needs a common-clock capture from both apps. Measure the first audible source frame and confirm the resume decision on a real interruption. The replay establishes the archived control path. The host renderer establishes GenErik's software continuity across the output suspension. Evidence is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r857/final/`.

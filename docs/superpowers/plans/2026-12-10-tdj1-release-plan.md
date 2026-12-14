# TDJ1 Fidelity and 2.0 Release Plan

> **For agentic workers:** Use `superpowers:executing-plans` to implement this plan task by task. Use checkbox steps for tracking.

The [2.0 performance execution record](../../coordination/tdj1-performance-2.0.md) sets the current order. Start with the paired two-deck A10X test. Use the steps below to close the remaining cases and qualify the final release.

**Goal:** Bind TDJ1 fidelity and A10X performance acceptance to the exact source and release build for 2.0.

**Architecture:** Re-score the frozen rubric against current `main`, close every unsupported high-priority comparison, and keep device acceptance separate from host results. Release only after all three library plans pass.

**Tech Stack:** Existing `tools/fidelity/benchmark.py`, archived TDJ1 1.6.8.67 evidence, SwiftPM checks, `tools/ipad_test.py` and the A10X iPad.

**Spec:** [Full fidelity 2.0 design](../specs/2026-12-10-full-fidelity-2-0-design.md)

## Global Constraints

- Preserve clean, continuous audio and responsive touch as the first release gates.
- Do not claim TDJ1 fidelity or gig readiness from host tests or build success alone.
- Bind each result to the exact source commit, signed app and test conditions.
- Keep the A10X as the only active acceptance device.
- Do not install or launch a test build until Erik hands over for that test.
- Do not submit or publish the release without Erik's final approval.

## Review Focus

- Re-score with the archived executable when the app source changes. Bind the result to that source.
- A host PCM match does not prove physical output continuity. Require A10X listening and callback evidence.
- A source-level gesture match does not prove touch response. Require physical touches and frame presentation.
- A device installation failure is incomplete evidence, not acceptance.
- A known product difference does not close a fidelity case until Erik accepts it in the release record.

---

### Task 1: Refresh the source-bound fidelity baseline

**Files:**
- Use: `tools/fidelity/benchmark.py`
- Use: `tools/fidelity/rubric.json`
- Modify: `docs/coordination/fidelity-1.5.1.md`
- Modify: `docs/coordination/requests.md`

**Interfaces:**
- Consumes: the archived TDJ1 executable, transport probe, `tdj-tool`, reference collection and current `main` commit.
- Produces: a 40-case result with per-case statuses, source commit, reference hash and retained run logs.

- [ ] **Step 1: Check that the archived reference inputs are available**
  - Use the R843 reference receipt and evidence volume.
  - Expected: the TDJ1 executable hash matches the frozen rubric and the reference collection hash matches its retained receipt.
  - The build 335 source run verified the executable container and the supplied ARMv7 slice again. P05 remains open until the original NML collection is available.
- [x] **Step 2: Run the frozen benchmark against current `main`**
  - Use `tools/fidelity/run.sh` for the host build and replay. Include the original NML collection when available.
  - Expected: `result.json` names the resolved current `main` commit and gives a status and evidence note for all 40 cases.
  - The build 335 source run kept all 40 case classifications from the previous benchmark. [Current result](../../coordination/fidelity-1.5.1.md#13-december-build-335-source-benchmark)
  - The build 345 source run passed all 37 host tests on repeat. The stereo Play comparison confirms a T05 difference. [Reviewed result](../../coordination/fidelity-1.5.1.md#13-december-build-345-source-benchmark)
  - The build 349 source run passed all 37 host tests and ran all 12 archive groups. The reviewed result measures T05 and B04 on this app source. [Reviewed result](../../coordination/fidelity-1.5.1.md#13-december-build-349-source-benchmark)
  - The build 368 source run passed all 37 selected Mac tests and 12 archive probe groups. The reviewed result includes the complete transition and the fresh session start comparison. [Reviewed result](../../coordination/fidelity-1.5.1.md#14-december-build-368-source-benchmark)
  - The build 375 source run passed all 37 selected Mac tests and six review tests. All 12 archive probe groups completed. The full Mac transition recorded the same audio as build 373. [Reviewed result](../../coordination/fidelity-1.5.1.md#14-december-build-375-source-benchmark)
- [x] **Step 3: Review every non-match and unverified case**
  - Link each case to a focused paired replay, an existing accepted product choice or an open physical check.
  - The build 375 handover lists each unverified case and confirmed difference with the test or decision still required. [Unverified cases](../../coordination/handover-2.0-rc6.md#unverified-cases-on-build-375) · [Confirmed differences](../../coordination/handover-2.0-rc6.md#confirmed-differences-on-build-375)
  - R1050 resolved the active-loop part of B04 for the default workflow. Verify the remaining saved-position difference on the iPad and record the release decision. [Session evidence](../../coordination/tdj1-performance-2.0.md#first-play-after-relaunch)
- [x] **Step 4: Record the score and remaining comparisons**
  - Expected: the fidelity record states the exact source, rubric hash, reference hash, score and unresolved cases.
  - [R994 baseline](../../coordination/fidelity-1.5.1.md#r994-weighted-baseline-for-20).
- [x] **Step 5: Commit the updated fidelity record**

### Task 2: Close audio and touch fidelity gaps

**Files:**
- Modify: the owning `Replica/Sources/TDJCore`, `TDJInterface` or `CTDJTransport` files identified by Task 1.
- Test: the owning existing test suite and a focused paired TDJ1 replay.
- Modify: `docs/coordination/fidelity-1.5.1.md`

**Interfaces:**
- Consumes: the current-source gap list from Task 1 and the matching archived TDJ1 workflow.
- Produces: a source change, failing-then-passing focused test and paired evidence for each closed gap.

- [ ] **Step 1: Select the highest-priority open audio or touch case**
  - Choose a case from audio continuity, physical touch/frame pacing, transport, loops or mixer interaction.
  - Keep one case per focused request and branch.
- [ ] **Step 2: Write and run the failing focused test**
  - Compare the same track, clock, gesture and output condition against the archived routine.
  - Expected: the test exposes the documented difference before the fix.
- [ ] **Step 3: Implement the smallest source change that matches TDJ1**
  - Preserve any explicit project contract that prevents a harmful archived behaviour.
  - If such a conflict exists, stop and ask Erik to decide the product behaviour.
- [ ] **Step 4: Run the focused suite and paired replay**
  - Expected: the test passes and its result records both source revisions and measured output.
- [ ] **Step 5: Record the comparison and commit**

#### Cold bar-quantised stripe jumps

- [x] Reproduce a jump that misses its selected bar while the destination prepares. Check before and after the bar with an audible peer.
- [x] Carry the original request clock through preparation. Keep the chosen bar when it is still ahead and start when ready if it has passed.
- [x] Repeat the stripe tests and paired audio replay. Verify [signed iPad test build 349](../../testing/builds/349.json). [Stripe jump evidence](../../coordination/fidelity-1.5.1.md#r994-cold-stripe-jumps-at-the-requested-bar)

#### Ready bar-quantised stripe crossfades

- [x] Measure both voices before the bar and prototype the ready fade. Compare delivery before, during and after the fade window. [Paired gain replay](../../coordination/fidelity-1.5.1.md#r994-stripe-jump-crossfade-before-the-selected-bar)
- [x] Verify a continuous transition for mid-window delivery. Check cancellation and loop exit through the app path and compare spectral Key Lock against build 349. [Production replay](../../coordination/fidelity-1.5.1.md#r994-continuous-stripe-crossfade-before-the-bar)
- [x] Verify [signed iPad test build 350](../../testing/builds/350.json).
- [x] Compare spectral Key Lock onset and continuity with TDJ1 at 0.8× and 1.25×. Use the prepared voice when there is time to fade. [Spectral crossfade](../../coordination/fidelity-1.5.1.md#r994-spectral-key-lock-stripe-crossfade)
- [x] Verify [signed iPad test build 351](../../testing/builds/351.json).
- [x] Compare rendered phase on musical PCM. Check the exact-position archive control and the native reference cache. [Musical replay](../../coordination/fidelity-1.5.1.md#r994-spectral-stripe-phase-on-musical-pcm)
- [x] Record build 351 as [2.0 RC 5](../../coordination/handover-2.0-rc5.md).
- [x] Use the prepared reference PCM through the stripe jump path. Verify the entry fade, the blend back to live Key Lock and the fallback without preparation. [Renderer replay](../../coordination/fidelity-1.5.1.md#r994-prepared-reference-audio-for-spectral-stripe-jumps)
- [x] Verify [signed iPad test build 352](../../testing/builds/352.json).
- [ ] Compare the outgoing and continued live Key Lock voices against TDJ1 musical PCM.
- [ ] Verify sustained physical playback and touch response.

#### Native fixed-rate Key Lock cache

- [x] Replay TDJ1 Play from an armed loop with and without prepared audio. Record the first read, entry gain and loop bounds.
- [x] Use matching prepared audio at the first render of an ordinary Play start. Keep the selected frame and queued deadline.
- [x] Check immediate and queued starts, both cache slots and an invalid cache. [Play evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-on-play-from-a-parked-loop)
- [x] Verify [signed iPad test build 343](../../testing/builds/343.json).

- [x] Replay ordinary Play with prepared audio available at the start, delayed, or absent. Check the launch and loop cursor.
- [x] Check delayed delivery in the GenErik renderer. Keep the start, cursor and live audio, and reject an invalid cache. [Delayed Play evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-that-arrives-after-play-from-a-parked-loop)
- [x] Verify the focused renderer and app checks. Record [signed iPad test build 345](../../testing/builds/345.json) and leave physical acceptance open.
- [x] Compare stereo music with a ready or delayed cache at two rates and through repeated Loop Out transitions. [Stereo Play comparison](../../coordination/fidelity-1.5.1.md#r994-stereo-music-on-play-from-a-parked-loop)
- [x] Replay and verify immediate and queued Synced Play with an audible peer. Cover the exact selected position when alignment falls outside the loop. [Two-deck Play comparison](../../coordination/fidelity-1.5.1.md#r994-synced-saved-loop-play-with-a-running-peer)
- [x] Map the two-deck Play replay to 48 and 96 kHz output. Verify the timing, peer continuity and delayed cache handoff. Record the prepared PCM phase difference and cover the three rates in the native check. [Output-rate comparison](../../coordination/fidelity-1.5.1.md#r994-parked-loop-play-at-48-and-96-khz-output)
- [x] Expose the fractional read error across a non-integer loop length. Compare ready and late cache delivery with resampled 44.1 kHz output.
- [x] Align ordinary Play cache reads to the original Play clock. Keep the musical cursor and use the reference samples on both sides of Loop Out.
- [x] Repeat the native check and music replay. Keep the existing controls for launch, peer continuity and missing cache fallback. [Phase comparison and build](../../coordination/fidelity-1.5.1.md#r994-reference-sample-phase-during-parked-loop-play)
- [x] Verify the same reference reads when Play uses a prepared opening. Check ready and late delivery and the fade to live Key Lock.
- [x] Check an exact Loop Out read after seven prior wraps. Apply the reference rounding tolerance before wrapping the sample position.
- [x] Record the music replay and verify the signed iPad archive. [Prepared opening and wrap evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-loop-openings-on-the-play-clock)
- [ ] Record the release decision on exact-frame Play and TDJ1's prepared audio pre-roll.

- [x] Reproduce the loss of prepared audio after parking a second memory loop. Test return to the first loop with and without performance protection.
- [x] Reuse the two existing cache slots across loop selections on the same track. Check the exact loop, playback rate and track generation at recall.
- [x] Verify preview, Flux return and the existing preparation gate. [Memory-loop evidence](../../coordination/fidelity-1.5.1.md#r994-reuse-prepared-audio-when-returning-to-a-memory-loop)
- [x] Verify [signed iPad test build 342](../../testing/builds/342.json).

- [x] Add a host comparison that reads bounded stereo spans and checks consecutive native cache records against the archive.
- [x] Port the verified 44.1 kHz cache to `CTDJTransport`. Use the existing stereo span copy contract. Give each worker step at most one stereo FFT block and one source read. A cancelled or failed read must leave the worker ready to retry the same span.
- [x] Check fresh starts, the 255-frame overlap, slow-rate phase and the resampler lead at 0.97×. Compare cache PCM at fixed speeds and measure the worker's storage bound. [Native cache evidence](../../coordination/fidelity-1.5.1.md#r994-native-fixed-rate-key-lock-cache)
- [x] Bind prepared records to the live asset generation, speed and recall ticket. Test delivery, cancellation and the current fallback when coverage is missing before changing the live fade. [Delivery evidence](../../coordination/fidelity-1.5.1.md#r994-saved-loop-key-lock-cache-delivery)
  - Add one worker-owned staging slot per deck in `TDJTransport.c`. Transfer ownership only at the saved-loop preview command.
  - Match the ticket, generation, speed and loop bounds. Require PCM coverage from the preview lead-in through Loop Out.
  - Read complete prepared spans on the existing source clock. Use the prepared preview for the outgoing release tail. Keep the existing incoming processor and fade through this step.
  - In `check-keylock-render.sh`, check ready, cold, cancelled, stale, short and late publications. Keep the peer deck audible and retain the original launch clock.
- [x] Schedule a bounded cache for a parked, armed loop through `SampleTransport` and the saved-loop command path. Cancel old work on asset replacement or a new rate or loop. [App preparation evidence](../../coordination/fidelity-1.5.1.md#r994-automatic-saved-loop-key-lock-preparation)
- [x] Use the prepared incoming release voice when the 44.1 kHz cache covers both voices, the handoff and the return fade. Verify the linear fade, deadline and source frames with paired host replays. [Release evidence](../../coordination/fidelity-1.5.1.md#r994-saved-loop-key-lock-release)
- [x] Keep prepared audio through signed file-start pre-roll and check the audible outgoing fade at the mixer segment boundary. Verify EOF decoder padding and host playback through an exact EOF loop. [File-boundary evidence](../../coordination/fidelity-1.5.1.md#r994-saved-loop-recall-at-the-file-boundaries)
- [x] Match unity-rate terminal saved-loop lifts with Key Lock on. Check the projection, fade and streaming path when the scheduled destination reaches or passes EOF. [Terminal release evidence](../../coordination/fidelity-1.5.1.md#r994-saved-loop-release-at-end-of-file)
- [x] Trace TDJ1 voice retirement through the original dispatcher and EOF report. Prepare the bounded stretched PCM tail with the idle cache worker. [Voice retirement evidence](../../coordination/fidelity-1.5.1.md#r994-tdj1-stretched-voice-retirement-at-eof)
- [x] Play and retire the prepared stretched tail past EOF. Compare the destination, deadline and stereo audio at fixed speeds. [Prepared EOF release evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-stretched-release-through-eof)
- [x] Match cold fixed-grid Key Lock release timing at EOF for 44.1 kHz sources. Keep live audio through the handoff while the prepared cache is unavailable. [Cold EOF release evidence](../../coordination/fidelity-1.5.1.md#r994-cold-saved-loop-release-at-eof)
- [x] Finish fixed-grid unity-rate Key Lock releases on the TDJ1 frame by tapering the incoming audio inside EOF. Check the last audible frame and final stereo step. [Unity-rate EOF evidence](../../coordination/fidelity-1.5.1.md#r994-unity-rate-saved-loop-eof-taper)
- [x] Trace the TDJ1 Key Lock tempo replacement during a held loop, a queued release and an active handoff. Compare the source projection and pending-release state. [Tempo edit evidence](../../coordination/fidelity-1.5.1.md#r994-saved-loop-tempo-edits)
- [x] Replace a queued synced Flux exit when the tempo change wins before the exit fade. Check the outgoing rate, the 512-frame handoff, the nearby source position and continuous stereo audio on either deck. [Queued replacement evidence](../../coordination/fidelity-1.5.1.md#r994-tempo-edit-during-a-queued-synced-release)
- [x] Keep the saved loop armed when a local or master tempo edit can finish within its bounds. Compare the old playback rate, replacement position, loop bounds and later Flux lift. [Held tempo evidence](../../coordination/fidelity-1.5.1.md#r994-tempo-edit-during-a-held-saved-loop)
- [x] Handle held tempo edits across Loop Out. Verify the first incoming read against the archived mixer and keep the old voice audible if that read waits for the next segment. [Loop Out evidence](../../coordination/fidelity-1.5.1.md#r994-held-tempo-edit-across-loop-out)
- [x] Match the exact synced lift clock after a held-loop tempo rebase. [Lift clock evidence](../../coordination/fidelity-1.5.1.md#r994-synced-lift-after-a-saved-loop-tempo-rebase)
- [x] Keep both handoffs when the second held-loop tempo edit arrives during the first audible fade. [Repeat edit evidence](../../coordination/fidelity-1.5.1.md#r994-repeat-tempo-edit-during-a-held-loop-fade)
- [x] Keep both scheduled handoffs when two held-loop edits arrive 128 frames apart. Check the overlapping fade, stream coverage, both decks and the later lift. [Overlap evidence](../../coordination/fidelity-1.5.1.md#r994-early-repeated-tempo-edits-with-overlapping-fades)
- [x] Preserve the original release and schedule a new fade when one tempo edit arrives during or after an active fixed-grid release. Check the source and continuing positions and both deck routes. [Release tempo evidence](../../coordination/fidelity-1.5.1.md#r994-tempo-edits-during-and-after-a-saved-loop-release)
- [x] Match whether TDJ1 retains or replaces a queued release when one edit arrives before the release fade. Check overlapping fades, one-frame deadline boundaries and the aligned unsynced clock. [Queued overlap evidence](../../coordination/fidelity-1.5.1.md#r994-tempo-edits-just-before-a-saved-loop-release)
- [x] Match tested longer held-loop sequences and select the last replacement due in each mixer segment. Check clock rebases, both decks and the queue limit. [Tempo sequence evidence](../../coordination/fidelity-1.5.1.md#r994-longer-tempo-sequences-during-a-held-loop)
- [x] Compare held tempo changes on stereo music and retain the admitted cache through a rate excursion. Check the original rate return, a new rate and both deck routes. [Prepared return evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-after-returning-to-the-saved-loop-tempo)
- [x] Match the first source read for the tested held-loop tempo sequences at 44.1 kHz. Check the same output frames on stereo music and verify the lift. [Source position evidence](../../coordination/fidelity-1.5.1.md#r994-source-position-after-a-held-loop-tempo-edit)
- [x] Retain two rates prepared while idle and preserve each retiring voice's gain through held-loop tempo overlaps. Compare stereo PCM and check the cold fallback. [Prepared fade evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-through-overlapping-saved-loop-tempo-fades)
- [x] Match the prepared retirement ramp at 64-, 96- and 128-frame mixer segments and apply the active cache overlap gain. Keep audio through dense edit sequences. [Mixer segment evidence](../../coordination/fidelity-1.5.1.md#r994-mixer-segment-timing-for-prepared-tempo-fades)
- [x] Match the prepared Flux release after held-loop tempo changes. Check the exclusive cache loop boundary, the gain ramps, the cold fallback and the last audible frame at EOF. [Flux release evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-flux-release-at-the-cache-loop-boundary)
- [x] Retain tempo sequences across release and match the selected voices, first cache indices and loop clearance frame. [Release sequence evidence](../../coordination/fidelity-1.5.1.md#r994-tempo-sequences-across-flux-release)
- [x] Reuse the prepared replacement audio and match the overlapping gain ramps across the tested 44.1 kHz release sequences. [Prepared release sequence evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-across-flux-release)
- [x] Schedule saved-loop tempo fades for 48 and 96 kHz sources. Verify the first fade and loop clearance frames against TDJ1. [Native source-rate evidence](../../coordination/fidelity-1.5.1.md#r994-saved-loop-tempo-changes-with-48-and-96-khz-sources)
- [x] Keep prepared file-end fades continuous when a tempo edit arrives. Verify the retained release, prepared replacement audio and the cold path. [File-end tempo evidence](../../coordination/fidelity-1.5.1.md#r994-tempo-edits-during-prepared-file-end-release)
- [x] Match the tagged prepared EOF replacement starts and final audible frames. Check that cancelled and missing alternate caches keep the original release. [Prepared replacement evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-tempo-replacements-at-eof)
- [x] Preserve the outgoing cache cursor and independent stereo gain ramps across the tested exact-EOF overlaps. [Stereo EOF evidence](../../coordination/fidelity-1.5.1.md#r994-stereo-gain-across-exact-eof-tempo-overlaps)
- [x] Verify the tested dense tempo sequences through the queue limit and across Flux release. [Queue evidence](../../coordination/fidelity-1.5.1.md#r994-dense-tempo-sequences-at-the-queue-limit)
- [x] Check saved-loop Flux timing at 48 kHz output. Retain the prepared release at 96 kHz when the fade length rounds differently. [Output-rate evidence](../../coordination/fidelity-1.5.1.md#r994-saved-loop-flux-handoff-at-48-and-96-khz-output)
- [x] Match the first saved-loop cache reads for tempo edits after Flux release at 48 kHz output. [Source read evidence](../../coordination/fidelity-1.5.1.md#r994-source-reads-after-flux-release-at-48-khz-output)
- [x] Align prepared stereo reads after Flux release and retain the independent tempo fade ramps at 96 kHz output. [Stereo phase evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-stereo-phase-after-flux-release)
- [x] Match the tested synced release deadline and the remaining 96 kHz tempo reads. [Reference clock evidence](../../coordination/fidelity-1.5.1.md#r994-synced-flux-deadlines-on-the-reference-clock)
- [x] Align the prepared preview and retiring tail to the reference start. Check stereo music through Flux lift at 48 and 96 kHz. [Preview phase evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-preview-phase-through-flux-lift)
- [x] Wrap both taps of the retiring cache read at Loop Out during resampled Flux release. [Cache boundary evidence](../../coordination/fidelity-1.5.1.md#r994-resampled-retiring-loop-at-loop-out)
- [x] Keep the retiring gain through the replacement start when tempo edits land close to Flux lift. Compare constant stereo audio and music at 44.1, 48 and 96 kHz. [Gain evidence](../../coordination/fidelity-1.5.1.md#r994-retiring-gain-through-closely-spaced-flux-edits)
- [x] Exclude the Loop Out sample in the retiring native-rate WAV cache and trace the archived position jumps. [Native WAV clock evidence](../../coordination/fidelity-1.5.1.md#r994-native-wav-loop-out-and-position-clock)
- [x] Preserve the reference-clock phase in the live and retiring prepared file-end cache reads. Verify stereo audio and last audible frames across 44.1, 48 and 96 kHz. [File-end phase evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-file-end-cache-phase)
- [x] Keep the projected file-end position for cold native-rate Flux releases. Verify resident and streamed handoffs across 44.1, 48 and 96 kHz. [Cold WAV evidence](../../coordination/fidelity-1.5.1.md#r994-cold-native-rate-saved-loop-release-at-eof)
- [x] Match early fixed-grid Key Lock lift positions and deadlines across 44.1, 48 and 96 kHz output. [Early lift evidence](../../coordination/fidelity-1.5.1.md#r994-early-saved-loop-lift-on-the-reference-clock)
- [x] Align the prepared outgoing preview and incoming release through signed file-start lifts. [Stereo phase evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-stereo-phase-through-signed-file-start-lift)
- [x] Apply the reference-clock gain to the tested prepared Flux release. [Fade gain evidence](../../coordination/fidelity-1.5.1.md#r994-reference-clock-gains-for-prepared-flux-release)
- [x] Match the reference gain when a lift retires a prepared preview before its fade-in finishes. [Partial fade evidence](../../coordination/fidelity-1.5.1.md#r994-reference-gain-for-a-partly-faded-saved-loop-preview)
- [x] Apply the shared cache record gain during resampled saved-loop playback and Flux release. Check the two interpolation taps and compare 48 and 96 kHz PCM. [Overlap gain evidence](../../coordination/fidelity-1.5.1.md#r994-shared-cache-record-gain-at-48-and-96-khz)
- [x] Carry the reference-clock gain through the prepared file-end handoff and settled voice. [File-end gain evidence](../../coordination/fidelity-1.5.1.md#r994-reference-clock-gains-at-file-end)
- [x] Apply the reference phase to the settled stop ramp at higher output rates. Preserve the last audible frame. [Stop fade evidence](../../coordination/fidelity-1.5.1.md#r994-reference-phase-of-the-prepared-stop-fade)
- [x] Apply the same stop ramp below 44.1 kHz when the output sample identifies the reference phase. [Stop gain evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-stop-gain-below-441-khz)
- [x] Keep the queued Sync reference through the tested 32 kHz prepared release and first tempo replacement. [Lower-rate evidence](../../coordination/fidelity-1.5.1.md#r994-sync-reference-below-441-khz)
- [x] Map the unsynced file-end replay from absolute reference callback frames. Check the stop against the prepared 44.1 kHz control. [Callback mapping evidence](../../coordination/fidelity-1.5.1.md#r994-map-replay-callbacks-from-the-original-reference-clock)
- [x] Resolve the reference frame of the equivalent 36 kHz tempo replacement from its prepared read head and cue. [Replacement evidence](../../coordination/fidelity-1.5.1.md#r994-reference-frame-for-a-queued-tempo-replacement)
- [x] Keep the 32 kHz Sync reference through the first prepared tempo replacement in the middle of the file. [Interior replacement evidence](../../coordination/fidelity-1.5.1.md#r994-reference-phase-for-an-interior-tempo-replacement)
- [x] Keep the first queued edit's reference gain when a later edit takes over the prepared release. [Queued retirement evidence](../../coordination/fidelity-1.5.1.md#r994-retiring-gain-when-a-queued-tempo-edit-is-skipped)
- [x] Keep the unsynced prepared lift's reference deadline at 22.05 and 24 kHz. [Lift phase evidence](../../coordination/fidelity-1.5.1.md#r994-reference-phase-of-an-unsynced-prepared-lift)
- [x] Verify cold saved-loop release clocks at 32, 88.2, 176.4 and 192 kHz WAV source rates and 88.2 kHz output. [Additional cold WAV rates](../../coordination/fidelity-1.5.1.md#r994-cold-file-end-release-at-additional-wav-rates)
- [ ] Resolve native WAV source position differences, residual file-start and exact-EOF PCM differences, remaining cold-cache cases, other source and output rates and untested dense sequences.
- [x] Compare cache publication before, during and after the Flux fade. Check both source positions, the destination and the deadline. [Publication evidence](../../coordination/fidelity-1.5.1.md#r994-cache-delivery-after-the-flux-fade-starts)
- [x] Blend matching prepared audio into an audible live return when it arrives after the Flux fade starts. Check the running source position and deadline, and reject an old publication after a tempo edit, cue jump or track replacement. [Late return evidence](../../coordination/fidelity-1.5.1.md#r994-blend-a-late-flux-cache-into-the-live-return)
- [x] Blend matching prepared audio into a held saved loop at its current phase. Use the archived read head to check arrivals before and after the first wrap. Verify ready-cache playback through lift and keep the Flux destination and deadline. [Held-loop evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-while-the-saved-loop-stays-held)
- [x] Check cold pad and waveform contact transfer in ordinary Freeze and Loop Slicer. [Contact replay](../../coordination/fidelity-1.5.1.md#r994-saved-loop-pad-and-ordinary-freeze-overlap)
- [x] Replay the original scrolling waveform press and lift packets around a saved-loop pad press. Check the replacement preview and compare with a direct region press. [Waveform route evidence](../../coordination/fidelity-1.5.1.md#r994-scrolling-waveform-lift-after-a-saved-loop-pad-press)
- [x] Check which view receives touches in all eight Freeze and Loop Slicer columns. Replay a waveform move and lift across the saved-loop pad handoff. [Hit targets and movement](../../coordination/fidelity-1.5.1.md#r994-freeze-waveform-hit-targets-and-movement)
- [x] Match the stopped Freeze handoff when the old waveform finger lifts without moving. Check the loop flag, stereo audio past the saved Loop Out and the exact park position. [Host check](../../coordination/fidelity-1.5.1.md#r994-freeze-waveform-hit-targets-and-movement)
- [x] Match the immediate saved-cue takeover with an audible Sync reference. Check that a cold pad cancels the old queued read before its deadline. Trace the moved-lift source and clock through the original position calculator. [Clock and host results](../../coordination/fidelity-1.5.1.md#r994-synced-freeze-takeover-and-moved-lift-clock)
- [x] Check scheduling from the pad voice when the moved waveform finger lifts. Check both lift orders and cancellation before the deadline. [Host and isolated archive results](../../coordination/fidelity-1.5.1.md#r994-moved-freeze-lift-during-a-held-pad-preview)
- [x] Replay the drag start, later movement and lift through the archive mixer. Check the scratch cursor, replacement preroll and stereo output with and without prepared seek audio. [Archived stereo replay](../../coordination/fidelity-1.5.1.md#r994-archived-stereo-audio-on-a-moved-freeze-lift)
- [x] Match the unity-rate scratch entry, projected lift and constant-signal stereo envelope. Check both lift orders, cancellation and a moved lift while the pad audio is cold. [Host results](../../coordination/fidelity-1.5.1.md#r994-scratch-handoff-during-a-saved-loop-pad-preview)
- [x] Compare the unity-rate scratch handoff on stereo music over two drag durations. [Paired music replay](../../coordination/fidelity-1.5.1.md#r994-musical-freeze-drag-at-unity-speed)
- [x] Trace the first source read and output deadline in the archive at 0.8× and 1.25× with Key Lock off. [Archived rate replay](../../coordination/fidelity-1.5.1.md#r994-archived-freeze-drag-at-non-unity-speeds)
- [x] Match the varispeed source and output clocks at 0.8× and 1.25×. Compare the held scratch and lift fade on stereo music with Key Lock off. [Varispeed results](../../coordination/fidelity-1.5.1.md#r994-varispeed-freeze-handoff-on-music)
- [x] Trace the TDJ1 switch from the pitch-preserved pad to raw scratch audio and back. Measure the source position, the lift deadline and delayed cache reads. [Key Lock replay](../../coordination/fidelity-1.5.1.md#r994-archived-freeze-drag-with-key-lock)
- [x] Match the Key Lock scratch and lift clocks. Check prepared and late returns with resident and streamed stereo tones. Keep the raw replacement audible while the return cache is cold. [Host handoff](../../coordination/fidelity-1.5.1.md#r994-freeze-key-lock-handoff-in-generik)
- [x] Compare current Key Lock playback with TDJ1 on stereo music. Use the native cache in a diagnostic to check the pad, scratch and lift mix. [Music results](../../coordination/fidelity-1.5.1.md#r994-freeze-key-lock-comparison-on-music)
- [x] Deliver a published stretch cache to the pad and lift voices in the transport. Retain ownership through raw scratch and compare resident and streamed music against TDJ1. [Published cache results](../../coordination/fidelity-1.5.1.md#r994-published-freeze-pad-cache)
- [x] Prepare the saved-pad caches automatically and select the matching slot on recall. [Automatic cache preparation](../../coordination/fidelity-1.5.1.md#r994-automatic-freeze-pad-cache-preparation)
- [x] Compare both lift orders on stereo music through the app entry point. [Paired app replay](../../coordination/fidelity-1.5.1.md#r994-freeze-lift-orders-through-the-app)
- [x] Trace pad-first release with packets from the original UI. Check the retained preview, a repeat pad tap and Play. [UI and stereo replay](../../coordination/fidelity-1.5.1.md#r994-pad-first-release-through-the-original-touch-handlers)
- [x] Match the pad-first drag ownership and return on waveform lift. Verify the pad and Play exits and cancellation on the host. [Pad-first implementation](../../coordination/fidelity-1.5.1.md#r994-pad-first-freeze-release-in-generik)
- [ ] Verify physical event delivery and feel for both lift orders at A10X acceptance.
- [x] Compare initial warm Key Lock pad admission during an audible Freeze preview. [Onset evidence](../../coordination/fidelity-1.5.1.md#r994-initial-freeze-pad-admission)
- [x] Match the prepared pad read when it takes over an audible Freeze preview. [Lead-in evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-freeze-pad-lead-in)
- [x] Apply the archived waveform-to-pad fade gains when both voices are ready. [Fade evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-freeze-waveform-to-pad-fade)
- [x] Match the initial read of an immediate, fixed-grid Freeze preview at non-unity Key Lock and 44.1 kHz. [Waveform lead-in evidence](../../coordination/fidelity-1.5.1.md#r994-immediate-freeze-waveform-lead-in)
- [x] Use prepared waveform PCM for the immediate preview and the pad fade. [Waveform cache evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-freeze-waveform-audio)
- [x] Match a prepared pad handoff during the waveform entry fade. [Early fade evidence](../../coordination/fidelity-1.5.1.md#r994-early-prepared-freeze-pad-handoff)
- [x] Match the prepared queued waveform lead-in and its source clock. [Queued waveform evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-queued-freeze-waveform)
- [x] Compare the prepared queued waveform on stereo music. Record TDJ1's cold-cache behaviour and the app's live Key Lock fallback. [Paired music and cold replay](../../coordination/fidelity-1.5.1.md#r994-queued-freeze-with-late-key-lock-audio)
- [x] Align the cold queued read with the prepared source clock. Preserve the launch beat and the reference deck. [Cold source clock](../../coordination/fidelity-1.5.1.md#r994-cold-queued-freeze-source-clock)
- [x] Match prepared cache overlap gain during waveform entry and pad takeover at 44.1 kHz. [Cache overlap evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-freeze-cache-overlap-gain)
- [x] Match the final prepared entry gain step through the end of the mixer segment. Trace TDJ1's reported position during that entry. [Entry gain and source report](../../coordination/fidelity-1.5.1.md#r994-last-prepared-freeze-gain-step)
- [x] Use the prepared 44.1 kHz entry report in the overview and waveform playhead paths. Keep gesture and audio positions on the transport cursor. [Playhead evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-freeze-playhead-report)
- [x] Use prepared audio that arrives between the Freeze press and the render block that starts the lead-in. Verify cancellation and keep the queued beat. [Cache arrival evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-that-arrives-after-a-freeze-press)
- [x] Admit prepared audio during the queued lead-in at the current read position. Keep the live fallback continuous if it already started. [Lead-in evidence and worker timing](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-that-arrives-during-the-freeze-lead-in)
- [x] Compare cold, ready and late Key Lock audio during an interior saved-loop release. Verify the live fallback's timing and measure its host prime. [Cold saved-loop evidence](../../coordination/fidelity-1.5.1.md#r994-cold-saved-loop-release-within-the-file)
- [x] Admit matching prepared audio when it arrives before the queued saved-loop preview starts. Verify the original ticket and lead-in, plus the live fallback after start. [Publication evidence](../../coordination/fidelity-1.5.1.md#r994-prepared-audio-before-a-queued-saved-loop-preview-starts)
- [ ] Record Erik's decision on the continuous live Key Lock fallback and verify its callback cost at A10X acceptance.
- [x] Verify repeated moves across both file boundaries in the archived mixer. Measure the current host entry and return for both edges. [Boundary replay](../../coordination/fidelity-1.5.1.md#r994-repeated-freeze-drags-across-file-boundaries)
- [x] Match the signed file-start scratch clock and maintain continuous pad and peer audio while the scratch input is outside the file. Check early lift. [Signed lead-in evidence](../../coordination/fidelity-1.5.1.md#r994-signed-file-start-freeze-scratch-in-generik)
- [x] Measure how TDJ1's file-end poll retires the incoming Freeze return and how long the outgoing scratch remains audible. [File-end replay](../../coordination/fidelity-1.5.1.md#r994-freeze-drag-return-at-file-end)
- [x] Match the clipped return gain and retire both voices at EOF in the tagged 44.1 kHz fixture. Keep the peer playing. [GenErik file-end return](../../coordination/fidelity-1.5.1.md#r994-generik-freeze-return-at-file-end)
- [x] Compare clipped EOF scratch and return on music. Use zero beyond the file and preserve the scratch filter decay. [EOF music comparison](../../coordination/fidelity-1.5.1.md#r994-freeze-scratch-at-eof-on-music)
- [x] Match the prepared return when the file ends during its first mixer block. [Prepared EOF poll comparison](../../coordination/fidelity-1.5.1.md#r994-prepared-freeze-return-across-the-eof-poll)
- [x] Match ordinary return retirement and prepared post-roll on music at 0.8×. [Settled EOF comparison](../../coordination/fidelity-1.5.1.md#r994-settled-freeze-return-at-eof)
- [x] Align the settled Freeze return read to the TDJ1 reference clock at higher output rates. [Return phase evidence](../../coordination/fidelity-1.5.1.md#r994-settled-freeze-return-phase-at-higher-output-rates)
- [x] Compare the file-start fade on music and complete the handoff within the remaining fade time while preserving audible pad playback. [File-start fade](../../coordination/fidelity-1.5.1.md#r994-freeze-scratch-fade-at-file-start-on-music)
- [x] Verify the signed lead-in and return clock across 44.1, 48, 96 and 192 kHz sources. [Source-rate comparison](../../coordination/fidelity-1.5.1.md#r994-freeze-file-start-clock-across-source-rates)
- [x] Trace the WAV and Core Audio source formats. Compare the native worker with archived 48 kHz WAV cache PCM. [Source format and PCM evidence](../../coordination/fidelity-1.5.1.md#r994-key-lock-input-for-wav-at-other-rates)
- [x] Use the archived cache rate for native-rate WAV preparation and playback. Compare 48 kHz pad and settled PCM with archived cache records and verify resident and streamed recall. [Native-rate WAV evidence](../../coordination/fidelity-1.5.1.md#r994-native-rate-wav-saved-loop-preparation)
- [x] Trace the different TDJ1 and GenErik lift positions. Verify prepared recall clocks at 44.1, 48, 96 and 192 kHz in GenErik. [Scratch lift source clock](../../coordination/fidelity-1.5.1.md#r994-native-wav-scratch-lift-source-clock)
- [x] Qualify bounded Core Audio PCM seeks with encoder priming on local AIFF and MP3 fixtures. [Core Audio seek evidence](../../coordination/fidelity-1.5.1.md#r994-native-wav-scratch-lift-source-clock)
- [x] Deliver the qualified AIFF and MP3 cache input through GenErik preparation and recall. [Prepared recall evidence](../../coordination/fidelity-1.5.1.md#r994-core-audio-input-for-prepared-recall)
- [x] Measure scratch entry and cursor advance with the same supplied clock through the archived renderer and callback. Compare GenErik across both lift orders. [Scratch clock evidence](../../coordination/fidelity-1.5.1.md#r994-native-wav-scratch-entry-and-advance)
- [x] Trace the original deck's clock input and compare raw PCM and return through both lift orders. [Original touch clock comparison](../../coordination/fidelity-1.5.1.md#r994-tdj1-touch-clock-and-scratch-silence)
- [ ] Record Erik's decision on the scratch hold and return difference after physical comparison. Keep the acceptance check deferred.
- [x] Qualify local ALAC in M4A through exact reference reads and paired app recall. [ALAC evidence](../../coordination/fidelity-1.5.1.md#r994-alac-input-for-prepared-recall)
- [x] Match 44.1 kHz ALAC preparation to the signed reference and verify 16-bit and 24-bit recall. [Same-rate ALAC evidence](../../coordination/fidelity-1.5.1.md#r994-alac-input-at-441-khz)
- [x] Qualify bounded AAC-LC reads and prepared recall at 24, 32 and 48 kHz. [AAC evidence](../../coordination/fidelity-1.5.1.md#r994-aac-input-for-prepared-recall)
- [x] Align the 44.1 kHz AAC-LC preparation input with the reference. [Same-rate AAC evidence](../../coordination/fidelity-1.5.1.md#r994-aac-input-at-441-khz)
- [x] Qualify bounded FLAC reads and prepared recall at 44.1, 48 and 96 kHz. [FLAC evidence](../../coordination/fidelity-1.5.1.md#r994-flac-input-for-prepared-recall)
- [x] Verify fixed decoder reads for 44.1 kHz stereo AAC-LC through random seeks, recall and the file end. [Fixed-read evidence](../../coordination/fidelity-1.5.1.md#r994-fixed-decoder-blocks-for-441-khz-aac)
- [x] Measure repeatability on longer mono 44.1 kHz AAC-LC reads and verify app recall. [Mono AAC evidence](../../coordination/fidelity-1.5.1.md#r994-mono-aac-prepared-recall)
- [x] Compare 44.1 kHz stereo MP3 preparation and recall with sequential signed PCM and the archived cache. [MP3 evidence](../../coordination/fidelity-1.5.1.md#r994-mp3-input-at-441-khz)
- [x] Match reference cache input for 44.1 kHz 24-bit AIFF and float AIFC. Preserve the recall timeline and 16-bit PCM controls. [AIFF and AIFC evidence](../../coordination/fidelity-1.5.1.md#r994-aiff-and-aifc-input-at-441-khz)
- [x] Match prepared recall for 24-bit integer and 32-bit float CAF at 44.1, 48 and 96 kHz. [CAF evidence](../../coordination/fidelity-1.5.1.md#r994-pcm-caf-input-for-prepared-recall)
- [x] Match the native signed input for packed 24-bit WAV at 44.1, 48 and 96 kHz. [Packed WAV evidence](../../coordination/fidelity-1.5.1.md#r994-packed-24-bit-wav-input-for-prepared-recall)
- [x] Trace TDJ1's 32-bit WAV decoder dispatch and verify audible GenErik recall for signed PCM and float WAV. [32-bit WAV evidence](../../coordination/fidelity-1.5.1.md#r994-32-bit-wav-decoder-dispatch)
- [ ] Qualify the other Core Audio formats.
- [ ] Verify the remaining recall paths. Keep physical iPad acceptance deferred until Erik starts it.

### Task 3: Complete A10X performance acceptance

Erik deferred physical acceptance until the remaining fidelity and connector work is done.

**Files:**
- Use: `docs/coordination/release-gates.md`
- Record: `docs/testing/builds/<2.0-build-number>.json`
- Record: `docs/coordination/fidelity-1.5.1.md`

**Interfaces:**
- Consumes: a signed 2.0 candidate built from committed `main` after the connector plans pass.
- Produces: Erik's acceptance of audio continuity, touch, UI pacing, routes and sustained operation against the exact build.

- [ ] **Step 1: Prepare the signed test build from `main`**
  - Use `python3 tools/ipad_test.py build --notes "GenErik DJ 2.0 fidelity candidate"` after all source changes are merged.
- [ ] **Step 2: Install only after Erik hands over the iPad**
  - Use the saved numbered build. Record the source identity and install result.
- [ ] **Step 3: Run the release-gate workload**
  - Check two decks, Sync, scratch, loops, slices, Flux, six FX slots, recording, background work, route changes and sustained use.
  - Expected: no audio gaps, missed control deadlines, missed touches, visible stutter or UI stalls.
- [ ] **Step 4: Record failures and acceptance against the build**
  - Any failure stays open and returns to a focused implementation plan.

### Task 4: Prepare the 2.0 distribution candidate

**Files:**
- Create or modify: `docs/app-store/release-2.0.md`
- Create or modify: `docs/coordination/handover-2.0.md`
- Record: `docs/testing/builds/<2.0-distribution-build-number>.json`

**Interfaces:**
- Consumes: all three connector receipts, the current-source TDJ1 evidence and the accepted A10X build.
- Produces: a verified distribution archive with release notes that match the shipped app.

- [ ] **Step 1: Verify connector and fidelity gates**
  - Expected: every connector has a passing two-way receipt and no unverified release blocker remains.
- [ ] **Step 2: Build and inspect the distribution archive**
  - Use `python3 tools/ipad_test.py testflight --notes "GenErik DJ 2.0"` from committed `main`.
  - Verify the signed IPA, source commit, version, supported device family, privacy answers and release notes. This command exports the IPA without installing or uploading it.
- [ ] **Step 3: Present the exact archive and evidence for Erik's release decision**
  - Do not upload or submit until Erik approves the final distribution action.

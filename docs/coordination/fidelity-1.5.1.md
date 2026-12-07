# GenErik DJ 1.5.1 fidelity

The reference is the original iPad Traktor DJ 1.6.8.67. Follow the single-change iPad loop for implementation. Keep the signed build, its source and its acceptance evidence together.

The [R632 audit](fidelity-audit-r632.md) measures the build 311 gaps by category and records the application changes after that archive.

## Same-track grid edits

R629 covers explicit fixed-grid phase, downbeat and tempo edits. The render command validates every matching load before it applies the edit. It keeps a stopped copy at its exact cue. The next synced Play reads the edited grid. The different-track R626 and R627 cases remain regression checks. [Archive and app behaviour](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#the-same-track-on-both-decks--7-december-2026).

The archived replay checked six matching-ID cases and six different-ID controls. The focused Mac run passed 17 transport cases and 10 interface cases. The native probe passed 12 cases across both edit directions. A streamed fixture exercised cold-source preparation. Local evidence is in `TestBuilds/r629/`. Signed iPad build 311 comes from `7c9c26fa3`. Its log retains two compiler diagnostics. Runtime framework and signing checks passed. No installation or launch ran. Physical timing and sound remain open. [Build record](../testing/builds/311.json).

## Continuous audio and physical touch

Use the [ordered capture sequence](fidelity-capture-r630.md) for the final paired checks.

R633 starts with streamed SuperSlicer touches. A fixed-rate gesture sends a new command when it enters another slice or action. Movement within the current slice and action keeps the pending audio read. In the reproduction, 24 small moves within Pitch Down caused 24 extra preparation requests. Each request could cancel the previous read. The fix keeps the request active until the audio is ready, the action changes or the contact lifts.

Nineteen focused host tests passed across 29 cases. In the streamed case, those 24 moves now cause zero extra requests. The streamed and resident GenErik renderers agree sample for sample while the slice loads and after the row takes effect. The test also checks release before the read completes. Signed build 312 includes the fix and the R630 Pitch rates. The paired A10X iPad was unreachable during installation. Physical audio and touch remain open. [Build record and logs](../testing/builds/312.json)

Verified all six reference WAV hashes and their PCM metadata against the fixture manifest. The beat clocks include two distinguishable tracks, one tempo mismatch and one pickup. Keep touch visible in the capture and record master output separately. Use the same tracks, settings and output route for the two apps. Measure the wait from input to audible output separately from the musical wait for a quantised command.

On a separately authorised 2017 A10X iPad Pro, exercise two playing decks, moving waveforms, simultaneous touches, browser load and a sustained set with recording. Check for missed inputs, frame stalls, dropout, thermal pressure and recording loss. Preserve the existing workload limits. [Fixtures](../../Analysis/Traktor-DJ-1x/fixtures/manifest.json) · [A10X gates](release-gates.md).

## Effects and overlapping gestures

Host checks passed for filter attenuation, a recorded FX tail and the Key Lock unity-rate bypass. The verified tone and beat fixtures can seed paired measurements of filter movement, FX release tails and Key Lock pitch. Use the original and GenErik at the same source position, tempo ratio and effect setting. Include real transients for Key Lock and SuperSlicer Scratch, Brake and Pitch. Capture the contact order and audible release during Freeze, Loop Slicer, Loop Stutter and Flux with the mixer held. The established Stutter rows are one third, one half and one full slice. [Capture sessions C08–C10](../../Analysis/Traktor-DJ-1x/05-reference-capture-and-open-questions.md#capture-sessions) · [December gesture evidence](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#loop-stutter-touch-release-and-feedback--6-december-2026).

## Browser, preparation and recording

Use the original's up-for-A and down-for-B gesture as the directional load reference. Check cancellation and playing-deck protection. Compare Hotcue and stored-loop creation, recall and relaunch. Check saved recordings, tracklists, interruption and recovery. Use the existing host fixtures for saved state and recovery preparation. Five host cases passed. They cover the earlier import and grid-save workflow, load-slider cancellation, cue persistence, saved recording loads and retaining audio after an open failure. Capture original touch timing separately. Build 284 feedback covers perceived startup speed. [Workflow evidence](../../Analysis/Traktor-DJ-1x/05-reference-capture-and-open-questions.md#capture-sessions) · [Build 284](../testing/builds/284.json).

## Music analysis and recommendations

Three iPad recommendation host cases passed. The original archive replay passed 13 checks of individual pairing and score branches. It checks the centred two-deck gate, the partner write, a decaying recency penalty and the ten-point bonus for a saved match. Those checks exercise isolated routines. They leave full candidate order, event timing and persistence open. The iPad implementation and the documented performer policy both remain comparison inputs.

Prepare identical, labelled real-track pairs for BPM, key, downbeat and energy. Use hashes to bind each annotation to its audio. Compare ranked candidate lists before and after performed transitions and after restart. Keep automatic detection results separate from manual corrections. [Analysis benchmark](../../Analysis/Traktor-DJ-1x/18-music-analysis-fidelity.md#executable-acceptance-benchmark) · [Performer policy](../../Replica/PerformerSuggestions.md) · [Recommendation cases](../../Analysis/Traktor-DJ-1x/16-next-track-suggestion-fidelity.md#reference-comparisons).

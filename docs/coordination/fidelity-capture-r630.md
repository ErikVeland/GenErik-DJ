# Traktor DJ fidelity capture sequence

Use the original iPad Traktor DJ 1.6.8.67 and the final signed GenErik DJ candidate. Use a separately authorised 2017 A10X iPad Pro. Retain the reference library and the gig setup. Perform the captures after the implementation work.

## 1. Continuous audio and physical touch

1. Record the app, build, source revision if known, device, OS, output route and power state.
2. Keep gain, cables, sample rate and output hardware consistent across the paired runs.
3. Record the hands and display with an external camera. Record the master output with a separate audio input.
4. Record a common visible and audible marker at the start and end of each take. Use both markers to estimate clock drift.
5. Start with `clock-a-120.wav` and `clock-b-120.wav`. Their distinct pulse frequencies identify each deck in the master recording.
6. Capture immediate Play, queued Play, Stop, waveform drop and stripe jump. Cancel an identical queued start before its target, then repeat the second press after launch. Include the same track on both decks for the R629 grid-edit case.
7. Capture held loops, repeated gestures, crossfader movement, two moving waveforms and browser opening during playback.
8. Repeat with the tempo-mismatch and pickup fixtures. Record the wait for the scheduled beat separately from input-to-audio delay.
9. Run a representative set with the real library, normal controller and output routes, recording and the permitted background work.
10. Export the GenErik performance report after the set. Retain the mix, timed tracklist, camera footage and raw audio.

Use the camera frames for touch and display evidence. Use the audio samples for click, dropout and launch-timing evidence. Record each run's actual callback size and sample rate. Apply the existing audio and control deadlines for that workload. Use an external camera for the primary pass because iPadOS screen capture changes GenErik's display refresh policy.

Keep audio gaps, invalid samples, source starvation, recording drops and missed control deadlines at zero. Record observed stutter, missed touches, thermal state and maximum memory. Stop an individual take when a fault prevents a useful comparison. Keep its files and timestamp.

[Reference fixture manifest](../../Analysis/Traktor-DJ-1x/fixtures/manifest.json) · [A10X acceptance gates](release-gates.md#real-setup-and-sustained-use) · [GenErik performance report](extended-performance-r506.md#implementation).

## 2. Effects and overlapping gestures

The original Pitch bank table at `0x32d2c0` maps bottom, centre and top to modes 14, 1 and 13. The saved NI demonstration identifies these rows as Pitch Down, Slice and Pitch Up. The ARMv7 initializer at `0x17d3fa–0x17d41a` stores the mode 13 and 14 coefficients. The scheduler at `0x17762e–0x177646` reads the coefficient, scales it by 1/4096 and writes it to the slice event. The active-slice path at `0x179e7a–0x179e8e` uses that event value to advance the source position.

GenErik now uses 5468/4096 for Pitch Up and 3072/4096 for Pitch Down at every height in the respective row. The centre row still repeats a slice. The existing Brake curve, Scratch motion, Reverse and release scheduling remain in place. The new rates passed focused host tests and are in signed build 312. [Build record](../testing/builds/312.json)

1. Capture the same height changes within each Pitch row. Use a tone to read pitch and a pulse to read source movement.
2. Capture Scratch in both directions with a stationary hold. Sweep Brake through its row. Retain the hand motion and raw audio.
3. Capture the filter at centre, intermediate positions and both ends of each axis. Include a diagonal sweep, lock, unlock, lift and cancellation.
4. Capture each FX control with release, bypass and transport Stop. Record the dry level, tail level and decay time separately.
5. Change tempo with Key Lock off. Capture the output before and after enabling Key Lock at the changed ratio. Repeat with percussion and sustained music.
6. Pair each Freeze, Loop Slicer and Loop Stutter hold with EQ or crossfader movement. Lift each order with Flux off and on. Record the last slice contact and the first resumed source transient.

The archived tablet layouts name cutoff and resonance separately and give the filter and FX their own lock controls. DSP curves and release tails require paired captures. Retain the already established Stutter fractions of one third, one half and one full slice.

[Reference gesture evidence](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#superslicer-touch-and-release--5-december-2026) · [Effects implementation](../../Replica/Effects.md).

## 3. Browser, preparation and recording

TDJ1's tablet browser tutorial opens the browser with an upward swipe. Its contextual loader assigns up to A and down to B. The ARMv7 load slider claims a contact within 20 layout units of the knob centre at `0xa8dce–0xa8df4`. Its drag handler follows only the claimed contact. At `0xa8fc4–0xa9030`, release must come from that contact and cross the end threshold. The handler uses the slider and knob heights to calculate the threshold. At `0xa905a–0xa90d8`, it selects the destination by the release side and dispatches the load. A short release recentres the knob.

GenErik keeps R582's instant A/B edge taps. R635 gives the iPad drag the archived 20-unit contact gate and a strict release threshold of half the free travel minus 10 units, measured from the slider centre. The compact and tall layouts supply their own travel. The load path protects queued and playing decks. Keep both layouts in the capture series. Review the original playing-deck warning independently of the load gesture.

1. Open the browser by touch. Select the track without loading it. Record the start region and point at which the browser moves.
2. Start a drag on the knob. Release at each end, below the threshold and after returning to centre. Repeat while the other deck plays.
3. Attempt a load to a queued or playing deck. Record the warning, the load decision and the uninterrupted output of the other deck.
4. Create an ordinary Hotcue and a stored loop in empty slots. Recall each while stopped and while playing, then after reloading the track. For the loop pad, record when the saved bounds appear and when the audio reaches Loop In. Repeat in Freeze and during an existing loop. Use Flux on and off, and capture Play during a held preview.
5. For ordinary Hotcues, record a tap and a hold on a stopped deck. Time the first sound and where playback goes after lift. Repeat with Flux and Sync on and off.
6. Recall an ordinary Hotcue on a playing deck. Repeat between beats at each Quantize Size. Record the audible onset and the playhead after lift.
7. Repeat cue and loop recall after a normal relaunch. Record the visible playhead, exact source onset and loop bounds.
8. Record a short mix with an audible overlap, a headphone-only preview and a repeated track. Include intervals just below and above five continuous seconds. Record a mute before qualification and a second full interval. Compare the saved master and exported XML times and IDs.
9. Use disposable recordings for interruption or low-space cases. Retain incomplete files and capture what the app offers after relaunch.

Build 284 feedback covers perceived startup speed. Use a timed cold launch for catalogue readiness and first Play. Use local copies for all stored data trials. The retained TDJ1 preparation exports contain no saved loops. A physical loop recall capture or an original saved-loop fixture is necessary for that comparison.

[Original browser and preparation routes](../../Analysis/Traktor-DJ-1x/07-ni-tutorial-video-findings.md#newly-documented-touch-workflows) · [R582 edge taps](requests.md) · [Original preparation exports](../../Replica/TraktorPreparation.md#real-data-and-verification) · [Recording format and recovery](../../Replica/Recording.md).

## 4. Music analysis and recommendations

R631 joined the retained TDJ1 NML17 preparation copy from R596 to the local 60-track GenErik pool by native Music persistent ID. The intake contains 58 unambiguous ID matches. Of those, 57 have a local source path, saved GenErik duration within the existing importer tolerance, and original BPM, key and a single grid origin. The 10-track starter list includes contrasting tempo and key examples and a provisional energy range. It is saved in `TestBuilds/r631/analysis-intake.json`. The NML has no original app build or audio hash. Its values can include manual preparation.

1. Use the starter list for the first paired captures. Add real tracks for the missing benchmark tags, including live timing, detuning and mastering variants.
2. Record the original build and decoded audio identity for each pair. Record automatic BPM, key and bar origin before making corrections.
3. Annotate consecutive beats and bars where drift or tempo variation matters. Use performer-labelled energy pairs for similarity and ordering.
4. Enter the captured labels and source hashes in the existing analysis benchmark manifest. Retain the unlabelled cases and the current limits.
5. Capture the full visible recommendation list and compatibility indicators for the same seed and library in both apps.
6. Repeat after each controlled transition event. Include headphone-only preview, centred audible overlap, a second partner, performance restart and recency expiry. Record the original display cadence and the elapsed time of the overlap.

The retained TDJ1 branch replay covers the centred two-deck history gate at `0x22520c`, the recency scoring path at `0x1cc224` and the stored-partner bonus at `0x1cc64e`. Keep the full candidate ordering open. Capture it before selecting changes to candidate scoring, the published GenErik iPad ranking policy or the learned partner history.

[Benchmark and required track coverage](../../Analysis/Traktor-DJ-1x/18-music-analysis-fidelity.md#executable-acceptance-benchmark) · [Recommendation cases](../../Analysis/Traktor-DJ-1x/16-next-track-suggestion-fidelity.md#reference-comparisons) · [GenErik iPad ranking](../../Replica/Sources/TDJCore/BrowserRecommendations.swift).

## End-of-work verification

The SuperSlicer geometry and streamed touch and release checks passed for signed build 312. The paired captures are pending. Use the ordered capture sequence above. Preserve the existing iPad acceptance limits and the source identity for each result. [Build record](../testing/builds/312.json)

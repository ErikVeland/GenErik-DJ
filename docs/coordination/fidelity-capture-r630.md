# R630 Traktor DJ fidelity capture sequence

Use the original iPad Traktor DJ 1.6.8.67 and the final signed GenErik DJ candidate. Use a separately authorised 2017 A10X iPad Pro. Retain the reference library and the gig setup. Perform the captures after the implementation work.

## 1. Continuous audio and physical touch

1. Record the app, build, source revision if known, device, OS, output route and power state.
2. Keep gain, cables, sample rate and output hardware consistent across the paired runs.
3. Record the hands and display with an external camera. Record the master output with a separate audio input.
4. Record a common visible and audible marker at the start and end of each take. Use both markers to estimate clock drift.
5. Start with `clock-a-120.wav` and `clock-b-120.wav`. Their distinct pulse frequencies identify each deck in the master recording.
6. Capture immediate Play, queued Play, cancellation, waveform drop and stripe jump. Include the same track on both decks for the R629 grid-edit case.
7. Capture held loops, repeated gestures, crossfader movement, two moving waveforms and browser opening during playback.
8. Repeat with the tempo-mismatch and pickup fixtures. Record the wait for the scheduled beat separately from input-to-audio delay.
9. Run a representative set with the real library, normal controller and output routes, recording and the permitted background work.
10. Export the GenErik performance report after the set. Retain the mix, timed tracklist, camera footage and raw audio.

Use the camera frames for touch and display evidence. Use the audio samples for click, dropout and launch-timing evidence. Record each run's actual callback size and sample rate. Apply the existing audio and control deadlines for that workload. Use an external camera for the primary pass because iPadOS screen capture changes GenErik's display refresh policy.

Keep audio gaps, invalid samples, source starvation, recording drops and missed control deadlines at zero. Record observed stutter, missed touches, thermal state and maximum memory. Stop an individual take when a fault prevents a useful comparison. Keep its files and timestamp.

[Reference fixture manifest](../../Analysis/Traktor-DJ-1x/fixtures/manifest.json) · [A10X acceptance gates](release-gates.md#real-setup-and-sustained-use) · [GenErik performance report](extended-performance-r506.md#implementation).

## 2. Effects and overlapping gestures

The original Pitch bank table at `0x32d2c0` maps bottom, centre and top to modes 14, 1 and 13. The saved NI demonstration identifies these rows as Pitch Down, Slice and Pitch Up. The ARMv7 initializer at `0x17d3fa–0x17d41a` stores the mode 13 and 14 coefficients. The scheduler at `0x17762e–0x177646` reads the coefficient, scales it by 1/4096 and writes it to the slice event. The active-slice path at `0x179e7a–0x179e8e` uses that event value to advance the source position.

GenErik now uses 5468/4096 for Pitch Up and 3072/4096 for Pitch Down at every height in the respective row. The centre row still repeats a slice. The existing Brake curve, Scratch motion, Reverse and release scheduling remain in place. The changed Pitch behaviour awaits the end-of-work test pass.

1. Capture the same height changes within each Pitch row. Use a tone to read pitch and a pulse to read source movement.
2. Capture Scratch in both directions with a stationary hold. Sweep Brake through its row. Retain the hand motion and raw audio.
3. Capture the filter at centre, intermediate positions and both ends of each axis. Include a diagonal sweep, lock, unlock, lift and cancellation.
4. Capture each FX control with release, bypass and transport Stop. Record the dry level, tail level and decay time separately.
5. Change tempo with Key Lock off. Capture the output before and after enabling Key Lock at the changed ratio. Repeat with percussion and sustained music.
6. Pair each Freeze, Loop Slicer and Loop Stutter hold with EQ or crossfader movement. Lift each order with Flux off and on. Record the last slice contact and the first resumed source transient.

The archived tablet layouts name cutoff and resonance separately and give the filter and FX their own lock controls. They do not establish DSP curves or release tails. Retain the already established Stutter fractions of one third, one half and one full slice.

[Reference gesture evidence](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#superslicer-touch-and-release--5-december-2026) · [Effects implementation](../../Replica/Effects.md).

# On-device stem separation

Updated 4 November 2026.

Erik chose on-device separation of local tracks. Streaming remains deferred. The library must continue to show only audio files available on this device.

## Working design

- Separate each local track into vocals, drums, bass and other.
- Prepare stems in the background before performance. Do not run separation in the audio render callback.
- Cache outputs by source content hash, model identity and separation settings.
- Keep source audio and preparation unchanged. Do not rewrite the source file.
- Preserve one deck clock, beat grid, cue positions, loops and transport for all stems.
- Allow the performer to control each cached stem through the existing deck mixer path.
- Stop or defer separation when playback needs the available CPU/GPU budget.

The four outputs and background workflow are working assumptions. The app has no stem inference or playback route yet.

## Bundled model

HTDemucs separates vocals, drums, bass and other. The Meta repository reports the model family and its MIT license. A third-party Core ML conversion provides a 44.1 kHz stereo model with ten-second input chunks. Its README lists about 200 MB for FP16, while the model repository lists the package at 233 MB. The conversion recommends CPU/GPU units and warns against Neural Engine execution for its current model shapes. It supports iOS 17. See the [conversion README](https://huggingface.co/dexxdean/htdemucs-coreml/blob/main/README.md), [model package listing](https://huggingface.co/dexxdean/htdemucs-coreml/tree/main/HTDemucs_CoreML_FP16.mlpackage) and [Meta Demucs repository](https://github.com/facebookresearch/demucs).

This conversion is a candidate, not an A10X-validated dependency. Erik chose to include it in the app build on 4 November. The model adds about 233 MB to the app bundle. The app does not need an internet connection to access the model. The bundle must use revision `8b4d481` and verify the model SHA-256 `307ddf24af60111ba821d4ad6bf2d1d987d6531ca2f487b6a95ec16a16a9c644` and weights SHA-256 `efab790ad07d93faeb5a19b6e1eedad8c37ad351563a891a153fce307811c099`. The app package splits the weight file into smaller source resources. The model repository rebuilds the package, checks both hashes and compiles it into local storage.

The bundle includes the model package and its MIT attribution. The app has no inference pipeline or stem playback route. This project has not checked the conversion or A10X performance. Build 81 does not include stem processing.

The local model repository is in `Replica/Sources/TDJInterface/StemModelRepository.swift`. It reconstructs the bundled package, verifies model and weight hashes, and compiles it into a caller-provided local directory. Its source check is in `../testing/checks/R17/2026-11-04-stem-model-installer/README.md`. The app does not call the repository yet.

## Implementation gates

1. Verify the bundled model, licence notice, checksums and app size in a signed build.
2. Add cancellable background preparation for local source files and versioned stem caches.
3. Keep playback on the original single-source path until every stem file is complete and verified.
4. Add stem gain controls to the existing deck action and render path. Do not add model inference to playback callbacks.
5. Measure processing time, peak memory, cache storage, thermal effects and clean audio on the target iPad.
6. Retain the original track as the fallback when separation fails or the cache does not match.

The project cannot close the model or performance gates without the model artefact and target-device evidence. No stem-separation claim is made until those checks pass.

## R150 live two-stem experiment

R150 adds a separate test with Deezer's two-stem Spleeter model. The bundled conversion comes from [Ark Tech revision b1ae6a0](https://huggingface.co/ark-tech/spleeter-2stems-coreml/tree/b1ae6a0b706d2843d658a800852471eb3810c852). Its weight SHA-256 is `f511e2c558185481ff847e2f2bc34aee38a29af0ef73140eb4dced5c18192d6a`. Its model metadata targets iOS 17. The published build still needs a physical iPad check.

1. Load two local songs. Choose a 44.1 kHz song with a clear vocal for the test deck.
2. Play both decks. Check audio and touch in **Mix**.
3. Open the stem strip under the cover. Tap the microphone icon and wait for **Live**.
4. Switch between the waveform, microphone and music-note icons while moving the waveform or crossfader.
5. Listen for dropouts, vocal bleed, hollow backing and changes in stereo position.
6. Check touch response as the iPad warms up. Note the build number and any faults.

The worker separates up to 90 seconds on one deck per launch. It reads a separate copy of the audio source. The renderer reads completed frames at the existing deck position. Outside that range, it plays the original mix. The worker stops if a deck stops or the iPad reaches a serious thermal state. The test logs chunk times and changes in audio callback counts. Relaunch to test another deck or track.

[Build 213](../testing/builds/213.json) installed on the 10.5-inch A10X iPad Pro. iPadOS accepted launch. Two focused Mac checks passed. One ran the bundled model. The other checked two-deck playback, source alignment and original-mix fallback. Physical listening, touch and sustained performance checks remain open.

## 23 December reusable live-stem trial

Erik reported successful A10X trial playback, then approved removing the two-deck, one-track-per-launch and fixed-duration restrictions after the audio-buffer ownership risk was explained. The safe single-deck prerequisite change passed six focused Release tests (eight cases) on d2e029d7, including a playing and a stopped deck with no peer loaded.

The reusable candidate retains at most one 90-second window per deck plus a transient replacement, not a 90-second track limit. A producer publishes completed first samples, then appends nonoverlapping ranges identified by deck, generation and window start. The renderer borrows immutable windows inside an epoch; only preparation workers lock or wait for retirement, never the callback. Two independent deck sessions share one serial Core ML inference model. The original mix remains available until coverage is real. A seek or advancing track can prepare a new overlapping window automatically. Changing track resets the old mode and rejects stale appends. The 44.1 kHz model still requires a matching source clock; arbitrary-rate resampling is separate. All 11 focused native and Swift stem tests passed on 86c582d0, including real bundled-model inference, independent per-deck modes, replacement, rolling beyond a bounded window, stale append rejection, cancellation, original-mix fallback, and concurrent window replacement with sample-exact peer output. Twelve additional waveform and transport tests passed on the same compiled Release source. R1462 from the other Mac was documentation-only and preserves the measured rejection of its browser trial. Physical A10X separation, thermal behaviour and audio acceptance remain pending.

Signed iPad test build 423 compiled from 0bb281732 in 142.84 seconds, with valid strict signature and native catalogue trial flag enabled. It remains uninstalled. [Build 423](../testing/builds/423.json).

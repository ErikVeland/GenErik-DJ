# A10X display stalls during playback

R1098 and R1110, 19 December 2026. All times are Brisbane local time. Build 406 installed and launched on the A10X. The device reported build 406 and a running process. It does not contain the candidate fix.

## Release decision

24 December 2026, 22:26 Brisbane: Erik reports that the original 13-second UI freeze has not reproduced across many builds and that A10X responsiveness has improved substantially since Saturday. Close R1110 pending recurrence, retaining the historical incident evidence; do not equate this sign-off with measured sub-frame cue response or an eight-hour live set.

The earlier decision below is retained for provenance. Keep sustained live acceptance open. The main thread spent most of the sampled incident in SwiftUI observation cleanup. Removing a subscription copied a set. The reports do not identify the property or view that accumulated those subscriptions. The first bad commit remains unknown.

## Build 400 incident

On 18 December the user reported two freezes while loading a 64-minute mix. The other deck kept playing an emergency loop. The following records belong to the same A10X and build. The two iPadOS reports identify process 731. Their app UUID matches the saved [build 400 symbols](../testing/builds/400.json) for source `48b2bdd10`.

| Evidence | Finding |
| --- | --- |
| Playback phase with B playing | Display callbacks stopped for 102.308 seconds from 17:56:42.610 to 17:58:24.918. The longest measured callback work in this phase was 67.7 ms. |
| iPadOS CPU samples from 17:55:45 to 17:58:35 | Two branches contain 28 and 7 of 43 samples at offset 28868 in libswiftObservation. Count the power statistics tree once. The heaviest stack repeats its largest branch. |
| Watchdog termination at 19:04:10 | The same process exceeded the five-second termination limit. The main thread was allocating set storage in `_NativeSet.copy`, called from `Set._Variant.remove`, `ObservationRegistrar.State.cancel` and `ObservationTracking.cancel`. This later stack resolves offset 28868 in the same framework image, UUID `E0B0B240-ED39-3194-8412-D76B4E5BB104`. |
| Audio | Samples 33 to 35 advanced from 87,440 to 107,225 callbacks. Deadline overruns, timestamp gaps, render failures and missing output frames stayed at zero. |
| Later phase with A playing | A separate 78.804-second gap ended at 18:41:05.389. Its cause is unknown. |

The report has no Music cue events. The old timer required a local selection on B while A played. No record binds an exact tap or specific audio file to the CPU samples. The library and deck freezes cannot be timed separately from these records. Build 401 moved the pending state ahead of source opening. Seventeen saved reports from builds 377 to 400 cover different durations and workloads. Build 377 lacks comparable display timing.

## Separate one-hour A10X diagnostics

Both runs used the silent `ui3600` preset with `--sample-display-stalls` and a 115,219-track search workload. The sampler checked the main thread every 100 ms after a 250 ms gap. It retained the 256 samples furthest into stalls. These counts describe that selection only.

| Source | Longest gap | Samples in ObservationTracking.cancel | Late control batches |
| --- | ---: | ---: | ---: |
| `97ac1c0f7` with deployment record `236103735` | 89.471 s | 219 of 256 | 99,917 of 133,658 |
| Readout experiment `3bc0a55a9` | 37.433 s | 228 of 256 | 101,421 of 140,220 |

Both runs had zero audio deadline overruns and zero dropped recording frames. Both failed responsiveness. Commit `24ff1dd59` removed the readout experiment. Neither run opened the user's mix. The original 13.23-second stall occurred after its event buffer filled. It has no individual stack sample.

## Candidate and verification

Commit `eb4293014` records source identity, opening fingerprint, thread IDs, registration, transport acceptance and waveform mounting. It keeps the latest 16 native loads and the 32 longest playback display gaps. The touch probe covers accepted TouchSurface events. A mount or the next display callback cannot establish visible presentation.

Twelve focused host checks passed. A 64-minute, 8 kHz mono CAF took 13.58 ms to reach transport commitment on first registration and 11.93 ms on reuse in the final trace run. The decoder and preview read ran off the main thread. All 80 peer loop blocks matched the reference. The host test used generated audio and offline rendering.

Commit `0f064c83f` moves deck visibility, cue and hint reads to the parent of the scrolling waveform. The display clock moves prepared values. Thirteen focused host checks and an unsigned iPad diagnostic compile passed. This change still requires an A10X comparison.

## Next device comparison

1. Wait for an agreed window that keeps the gig rig available. Preserve the installed app and its data during performance.
2. Compare `eb4293014` and `0f064c83f` on the same A10X with the same settings, audio route, source identity, cache state and peer loop. Use the same 64-minute mix. Repeat first and warm loads in both directions. Record thermal state and prior playback duration.
3. Capture the screen and physical touches against a common clock. Time the tap to a visible pending deck, the tap to playable audio and each control touch to visible response. Compare these with callback gaps, control delivery, waveform mounting and audio counters. Check both the library and deck screens.
4. Repeat the one-hour silent workload on each revision with the same sampler settings. Run subscription counts separately. Reject a candidate if audio breaks, a control stalls or the display freezes. Keep the full eight-hour live check open.

Local evidence is under `TestBuilds/r1110/`. The `gig` folder holds device reports. The `baseline` and `readouts` folders hold both diagnostic runs. See `touch2.log`, `wave.log` and `compile.log` for the checks. The initial touch test omitted a Foundation import. Its failed log remains in `touch.log`.

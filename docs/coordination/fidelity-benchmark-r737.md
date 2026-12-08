# TDJ1 1.6.8.67 offline fidelity rerun

The rerun compared TDJ1 1.6.8.67 ARMv7 with local `main` at `71a11c650c5406dc4607db02f20250a32da06dc1`. It used the same executable, saved NML collection and 40-case rubric as [R663](fidelity-benchmark-r663.md). Each workflow divides its weight across five cases. Verification ran on the Mac host and in ARM emulation. No device testing ran.

## Weighted result

| Workflow | Weight | Baseline estimate | Match points | Difference points | Unverified points |
| --- | ---: | ---: | ---: | ---: | ---: |
| Audio and live responsiveness | 20% | 65% | 0.00 | 0.00 | 20.00 |
| Transport and Sync | 16% | 85% | 9.60 | 0.00 | 6.40 |
| Touch, waveform and workspace | 20% | 75% | 8.00 | 4.00 | 8.00 |
| Browser and session recall | 12% | 75% | 2.40 | 2.40 | 7.20 |
| Mixer, FX and performance modes | 10% | 80% | 6.00 | 0.00 | 4.00 |
| Analysis and preparation | 8% | 70% | 1.60 | 0.00 | 6.40 |
| Recommendations | 7% | 50% | 4.20 | 0.00 | 2.80 |
| Routing, recording, backup and help | 7% | 75% | 2.80 | 0.00 | 4.20 |
| **Total** | **100%** | **72.95% weighted** | **34.60** | **6.40** | **59.00** |

The evidence supports a **34.60% to 93.60%** fidelity interval. Its endpoints are 38.35 points below and 20.65 points above the 72.95% baseline estimate. All 40 case classifications carry over from R663. The two observed differences put the distance from full parity at **at least 6.40 points**.

## Changes and remaining comparisons

### Audio and live responsiveness

R671 cleared the previous host stress blocker. Both 45-second native runs passed. The 100-second Release run met all 9,413 audio and 5,000 control deadlines and completed 18 full analyses and ten searches. That run used the R671 source. This rerun verifies the starvation fixture on current main. All five audio cases still need paired TDJ1 evidence for continuity, audible timing, control bursts, sustained work and interruption recovery. [R671 timing record](sustained-offline-timing-r671.md)

### Transport and Sync

Fixed-grid phase, loop scheduling and same-track grid propagation still match. The ordinary Synced Play scheduler matched 1,462 target pairs. Since R663, playing Hotcues seek to the stored position, stopped Hotcues preview while held, and Play retains an admitted preview's timing. Stored-loop recall now covers more playing, parked and Flux paths. T04 and T05 remain open for paired cancellation and Stop, the first audible frame and complete loop bounds. [Transport traces](fidelity-1.5.1.md#ordinary-hotcue-recall)

### Touch, waveform and workspace

The stripe preview matched all 560 target and beat pairs. The pinch ratio and centre matched the archived calculation. New Freeze paths fit the initial view to the regions, retain a held slice through zoom and hand the pan to the surviving finger. W03 still counts four difference points because GenErik shapes bands and stems while TDJ1 uses cached plot tiles. W04 and W05 still need paired overlapping contacts, marker placement and display timing. [Freeze pinch trace](fidelity-1.5.1.md#overview-pinch-and-first-lift-during-ordinary-freeze)

### Browser and session recall

All 126 directional loads matched. The two edge taps still differ. GenErik loads A or B and TDJ1 ignores the taps. Since R663, a rejected or cancelled replacement restores the retained deck's mode and waveform centre. R671 also bounded search cancellation. B03 to B05 still need paired load warnings and cancellation, session restoration and cold library readiness. [Load view trace](fidelity-1.5.1.md#freeze-on-load)

### Mixer, FX and performance modes

Pitch slice rates, Flux return beats and the EQ centre-tap band still match. Channel filters, Delay, Reverb, Iceverb, Flanger, Gater, Beatmasher, Digital LoFi and performance slicing gained focused comparisons since R663. The rerun added seven paired Transpose Stretch renders, 20 paired Reverse Grain renders and the Iceverb silent-interval and host Stop checks. M04 and M05 still need complete paired mixer and Key Lock output, effects in combination, and Freeze and slicing releases across overlapping contacts. [FX evidence](fidelity-1.5.1.md#transpose-stretch-history-overlap-and-lift)

### Analysis and preparation

GenErik read all 5,999 saved entries. All ten sampled identity, tempo, cue and grid records agreed with the NML. The original replay confirmed four tempo ranges and 52 fallback folds. R671 provides stronger evidence for analysis completion during playback. P01 to P04 still need paired automatic tempo, key, downbeat, grid drift and energy results on identical audio. Audio identity pairing also remains open. [R671 timing record](sustained-offline-timing-r671.md)

### Recommendations

The recent-play penalty, saved-partner bonus and loaded-track adjustment still match in isolation. The archive replay confirmed that the original learns at eligible Deck A update 1,201 and retains the outgoing partner on track replacement. GenErik measures 20 seconds of centred audible overlap. R04 and R05 still need a shared overlap clock, original restart, and ranked lists and compatibility indicators from the same catalogue. [R663 history comparison](fidelity-benchmark-r663.md#recommendations)

### Routing, recording, backup and help

The stereo 44.1 kHz, 16-bit PCM WAV header and companion XML matched the original export evidence. R671 saved every recorded frame in its 100-second run. S01, S04 and S05 still need paired master and headphone reconnect, long recording and recovery under matched faults, and backup, conflict and help behaviour. [R671 timing record](sustained-offline-timing-r671.md)

## Evidence record

The frozen scorer used the Mac host build, all seven ARM probes and the same WAV and NML inputs. All 29 benchmark host tests and three focused follow-up tests passed. R737 repaired the test-only Stutter initializer and front-deck slide assertions to unblock the host build. The earlier attempts remain in the run folder. One omitted the committed WAV inputs. In another, a SwiftPM diagnostic split the loader's success line. The final replay separated standard output and diagnostics.

The raw result and logs are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-271eecdef.F4upPnRJ/results-71a11c650-final/`. The parent folder retains earlier build logs, input hashes and the supplemental FX, tempo and history replays.

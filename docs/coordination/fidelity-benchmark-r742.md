# Paired offline TDJ1 timing and overlap

The final rerun compared local main at `31833939661ad1f2770b240412d87ab4bf9f08e2` with the archived TDJ1 1.6.8.67 ARMv7 executable. It uses the same 40 cases, case tolerances, workflow weights and 72.95% baseline as [R737](fidelity-benchmark-r737.md). The benchmark adds evidence to four cases. No device testing ran.

## Weighted results

| Workflow | Weight | Baseline estimate | Match points | Difference points | Unverified points |
| --- | ---: | ---: | ---: | ---: | ---: |
| Audio and live responsiveness | 20% | 65% | 4.00 | 0.00 | 16.00 |
| Transport and Sync | 16% | 85% | 9.60 | 6.40 | 0.00 |
| Touch, waveform and workspace | 20% | 75% | 8.00 | 4.00 | 8.00 |
| Browser and session recall | 12% | 75% | 2.40 | 2.40 | 7.20 |
| Mixer, FX and performance modes | 10% | 80% | 6.00 | 0.00 | 4.00 |
| Analysis and preparation | 8% | 70% | 1.60 | 0.00 | 6.40 |
| Recommendations | 7% | 50% | 4.20 | 1.40 | 1.40 |
| Routing, recording, backup and help | 7% | 75% | 2.80 | 0.00 | 4.20 |
| **Total** | **100%** | **72.95% weighted** | **38.60** | **14.20** | **47.20** |

The new evidence resolves 11.80 previously unverified points. It confirms 4.00 match points and 7.80 difference points. The supported fidelity interval is 38.60% to 85.80%. The baseline estimate lies within that interval.

## Paired audio and control timing

The comparison uses a shared 44.1 kHz callback clock, 128-frame callbacks, neutral gains and a fixed 120 BPM grid. A synthetic PCM ramp encodes source position in its amplitude. The Mac host probe plays an independent reference deck in the other channel. It measures both resident and prepared streaming reads through the production transport. Those two host paths produce identical PCM and transport states in all 18 onset cases.

The archive replay runs the original preview and seek entry points, voice registration, renderer, gain ramps and mix. It supplies the clock, decoded PCM and platform operations. It uses neutral filter coefficients and an affine signal so the interpolation adapter preserves the sampled values. Audio onset is the first sample above the 0.001 amplitude threshold. On a running GenErik deck, it is the first change above that threshold from the old signal.

A02 changes to match. Eight playing Hotcue seeks and ten stopped previews met the 20 ms tolerance. The previews covered an immediate launch and quarter-, half-, one- and four-beat quantise at two clock positions. The scheduled waits matched exactly in the preview fixtures. The largest onset error after removing the musical wait was 5.828 ms. This measures time from the supplied command and clock to the rendered signal. Physical input delivery and output latency remain open.

T04 changes to different. The ordinary Synced Play scheduler still matched all 1,462 target pairs. In ten active Stop comparisons, TDJ1 rounded the supplied current source position to 1/4096 beat. GenErik retained that frame exactly. The largest difference was one source frame. Exact-frame Stop follows the project contract. The original's complete queued cancellation remains open.

T05 changes to different. At callback frame 384 after a playing Hotcue, the decoded tags showed source frame 55,255 in TDJ1 and 55,509 in GenErik. Both tags then advanced through 128 consecutive samples. TDJ1 fades in from its pre-roll. GenErik uses a short transition into the selected cue. Playing and stopped pad audio at other rates and complete stored-loop release remain open.

## Recommendation overlap

R04 changes to different. The archive includes a 30 Hz fallback timer. After 600 centred updates on that clock, TDJ1 leaves both fixture partner IDs unset at 20 seconds. It writes the pair on update 1,201. The host history test supplies the same IDs and clock. It learns the pair at 20 seconds from 882,000 centred audio frames. The existing host restoration test covers saved pairs. Paired original restart and the top-ten candidate order remain open.

## Sustained host timing

On source `b716cbf86`, the two-worker 45-second native run met every 2.667 ms callback deadline. The zero-worker run missed six of 16,875 deadlines. Six callbacks also exceeded the thread CPU limit. Its longest callback took 2.910 ms. Both workloads handled 42,704 commands with no rejections, queue exhaustion or clock errors.

An earlier zero-worker repeat on `4852b3803` missed 40 deadlines. The diagnostic repeat missed 12. Ten of its 11 thread CPU misses landed on the return to normal playback rate from the scratch cycle. A separate instrumented run timed two simultaneous Key Lock rebuilds at 1.073 ms of a 1.150 ms callback.

The experimental contiguous source read matched the existing renderer's full PCM checksum. Its paced test still missed one deadline. The candidate remains in the evidence folder. Repeated zero-worker timing and paired TDJ1 sustained performance remain open.

## Remaining comparisons

- Audio. Paired two-deck PCM continuity through file-backed seeks and loops, equivalent input bursts, sustained recording and analysis, and interruption recovery.
- Touch. Full overlapping contact ownership, waveform markers and display pacing.
- Browser. Load protection and cancellation, session restore and cold readiness.
- Mixer and performance. Full paired DSP and Key Lock output, combined FX, and overlapping Freeze and slice releases.
- Preparation. Automatic tempo, key, downbeat, grid drift and energy on matched audio.
- Recommendations. Ranked IDs and compatibility indicators for identical catalogues and playback contexts.
- Routing and recovery. Master and headphone reconnect, recording fault recovery, backup conflicts and help actions.

## Verification

The code changes add the paired checks and repair two benchmark issues. SwiftPM diagnostics now go to a separate file so a warning cannot split a pass line. The standalone Stop replay now imports the ARM fixture without loading a host library.

All 30 selected Swift tests and nine benchmark probes completed on the final source. The native streaming and transport transition checks passed on `4852b3803`. The original playing Hotcue renderer and the standalone Stop, stripe and Synced Play replays passed.

The final score, input hashes and paired PCM measurements are in the `results-318339396` directory under `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-08-r739/`. The paired JSON logs retain the per-case measurements.

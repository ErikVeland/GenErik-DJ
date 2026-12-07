# TDJ1 offline fidelity follow-up

The weighted benchmark compared TDJ1 1.6.8.67 ARMv7 with local `main` at `0b69488da`. All 31 host tests passed. The run at `6e5d14fbc` passed the 29 benchmark tests, and the follow-up at `cbd61c204` passed 14 tests. The reference collection contained 5,999 entries. Ten sampled entries matched the production reader's output. This work used the Mac host, isolated ARM routines and the existing session recording.

The frozen rubric confirms **34.60 points**, finds **6.40 points of difference** and leaves **59.00 points unverified**. The supported fidelity interval is **34.60% to 93.60%**. The 72.95% starting estimate lies inside the interval. At least 6.40 points separate the current app from complete parity under this rubric. New subcase results leave the weighted totals unchanged.

| Workflow | Weight | Starting estimate | Match points | Difference points | Unverified points |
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

## Audio and live responsiveness

The 45-second native run on `6e5d14fbc` rendered 16,875 blocks at 128 frames and processed 42,704 commands. It reported zero rejected commands, full queues, invalid samples and clock errors. It missed 128 elapsed-time deadlines. In the repeat with a thread CPU clock, five blocks missed the 2.667 ms elapsed-time limit. Zero exceeded the thread CPU limit. The slowest block took 3.811 ms elapsed and 1.401 ms on the render thread. The earlier source at `af2a65de3` missed six deadlines with two workers and 120 without workers. The elapsed-time gate failed in each run.

The 100-second sequential test on `3d347d447` completed 10,248 production callbacks at 512 frames. It reported zero audio deadline misses, timestamp gaps, source read misses and recorder drops. It read 85,196,800 bytes through the 67,108,864-byte PCM pool. The WAV and recorder counts both reached 5,245,952 frames. One control deadline miss and zero completed analysis jobs kept the overall result at fail. The earlier 60-second run had zero callback and control misses. It finished before a background analysis completed or streaming reads exceeded the pool.

The native streaming fixture passed on `6e5d14fbc`. It covers resident and file-backed audio, held producers, cold recall, Key Lock return and forced I/O errors. The wall-clock failures keep performance acceptance open. Comparable original PCM, command timing and interruption audio are also open. The corrected native transition suite passed across 44.1, 48 and 96 kHz. The fixture checks fixed-grid alignment on Sync release and retains exact audio continuity checks. The initial failures and diagnostic reruns are retained.

## Transport and Sync

The archive and host matched all 1,462 ordinary Synced Play launch targets and 270 grid-edit loop targets. The original Play router passed 128 flag combinations. A further 60 synthetic cases set the original Playing indicator with an inactive voice, dispatched Play and ran Stop. Every case cleared the transport flags and retained the parked beat and time. The callback transition into that state remains open.

GenErik preserved the fractional cue on queued cancellation. It also passed host recall for a parked deck, a playing deck, a stored loop and a cold streamed loop after the track ended. The current fixture accounts for sub-sample Flux rounding. R666 replayed 12,288 ordinary Hotcue press and release sequences. It checked the slot, quantise, release mode and parked cue. Six GenErik tests passed. The original first audible source frame and stored loop bounds remain open.

## Touch, waveform and workspace

Host tests passed for either finger lifting during a stripe pinch, cancellation, loop release while mixing and loader contact ownership. R665 then added the original newest-contact filter handoff and survivor restore. Its ARM replay and six host tests passed. The rubric keeps the band and stem-aware waveform as a four-point difference. Paired overlapping contact traces, visual marker positions and display timing remain open.

## Browser and session recall

Host tests passed for the armed warning and for load protection when the already-loaded deck starts during another pending load. Cues and preparation preferences survived restart. The rubric counts the instant A/B edge taps as a 2.40-point difference. The original protection dialogue, restored sessions and cold library readiness remain open.

## Mixer, FX and performance modes

The standard gain probe matched all 514 channel values across 257 fader positions. R662 matched 426 compiled crossfader targets and added the original Sharp Crossfader option. The native follow-up also found no gain spikes in 20 Key Lock reset cases. Nine impulse onsets stayed within one output sample. Those cases use GenErik reference signals. Original and host filter spectra, FX tails, Key Lock audio and overlapping performance release traces remain open.

## Analysis and preparation

The ARM replay confirmed four tempo detection ranges, the 68–135 BPM start setting and 52 fallback cases. New GenErik analysis uses the original default and keeps saved grids eligible. The retained octave example measured 79.992 BPM with that range. The original producing build and edit history are unknown for that example. Paired automatic tempo, key, downbeat, grid drift and energy remain open.

## Recommendations

The original history replay learns on qualifying Deck A update 1,201. Leaving the centre preserves the count. Stopping playback or replacing either track clears it. The archive exposes display update intervals of one, two or three refreshes. GenErik measures 20 seconds of centred audible overlap. Its test confirms that two learned pairs survive JSON restore and that the newer partner wins for the seed. Original persistence, live cadence and paired ranking remain open.

## Routing, recording, backup and help

Nine focused host tests passed for output routing, interruption, retry limits, stored recovery and conflict classification. The recording fixture retained incomplete audio after a rollover write failed. The 100-second run saved every recorded frame. Physical master and headphone reconnect, long interruption recovery, backup conflicts and contextual help parity remain open.

## Saved TDJ1 session

The 119.32-second reference shows the recommendations header at 51.6–59.8, 78.4–79.6 and 85.6–106.6 seconds. The display sample interval was 200 ms. OCR recovered repeated rows from the first and last windows and a changed list later in the final window. The first sustained recorded audio starts at 18.82 seconds. After that onset, no range stayed below −65 dBFS for at least 100 ms in the 20 ms stereo envelope. This observation does not identify individual audio clicks or measure touch latency.

The final score and host test log are in `TestBuilds/offline-fidelity-2026-12-08/benchmark-final/`. The parent folder contains the earlier failures, reruns and saved-session output. The scoped replay tools are [Play and Stop](../../tools/fidelity/arm_play_toggle.py), [recommendation history](../../tools/fidelity/arm_history_sequence.py) and [saved session](../../tools/fidelity/measure_session.py). The [benchmark runner](../../tools/fidelity/run.sh) defines the frozen host cases.

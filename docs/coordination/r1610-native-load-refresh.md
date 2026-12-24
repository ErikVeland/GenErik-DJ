# R1610 · Compare one playback refresh at native load completion

The deck task publishes playback state before it returns. The native caller awaited that task, checked cancellation and ownership, then refreshed playback a second time. Each refresh collects transport messages, reads the transport snapshot and updates the display from that snapshot.

The saved [R1608 profiles](r1608-load-trial-evidence.md) contain samples from both calls in all eight R1235 loads. The Mac recorded the second call between 17.25 and 29.78 ms after transport commit. The profiles include the overhead of the Instruments trace.

| Browser at load | Loads | Deck task refresh samples | Native caller refresh samples |
| --- | ---: | ---: | ---: |
| Partly open | 4 | 146 | 96 |
| Expanded | 4 | 142 | 75 |

The trial removes the refresh from the native caller. The mounted Mac replay pairs the same 64-minute mix, four-second peer loop, 512-frame buffer and partly open playlist in both orders. Cue is due 18 ms after transport commit. Each cell gives the change for the first load, followed by the slowest repeat, in milliseconds.

| Music reply and order | First changed Cue buffer | Longest display gap overlap after commit |
| --- | ---: | ---: |
| Held, control first | +1.19 / +0.92 | +3.54 / −0.02 |
| Held, trial first | −9.25 / −1.85 | +2.46 / −2.19 |
| Immediate, trial first | −11.10 / +1.05 | +10.67 / +3.71 |
| Immediate, control first | −16.18 / +5.03 | +7.32 / −2.23 |

The immediate first Cue arrived sooner in both pairs. The slowest repeat Cue took longer in both. The slowest repeat full waveform also arrived 5.94 to 6.48 ms later. The first post-commit display gap grew in all four pairs. With immediate replies, the callback that ended that gap ran 7.45 ms later relative to commit in both orders. Keep the existing completion path. The traces leave the cause of the later callback unresolved.

Five focused Mac Release tests passed. They cover queued Play, replacement ownership, failed selection, pending presentation and exact peer audio on first and repeated loads. The iOS SDK parsed the trial file.

Two more pairs checked Cue 4 ms after selection. They used the partly open browser with Music held and the expanded browser with immediate replies. All 16 early cues exceeded 16.67 ms. All 48 mounted loads restored the complete saved waveform, 168 sections and eight cues. The peer matched 12,812,288 stereo frames with zero stream faults.

`TestBuilds/r1610` retains the exact trial source and executable digest, both run orders, the profile counts and the timing logs. Physical A10X response, the reported freeze and the eight-hour set remain open.

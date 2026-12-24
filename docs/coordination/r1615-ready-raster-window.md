# R1615 · Compare skipping preparation for a ready waveform window

The scrolling waveform reserves its current strips and lookahead before requesting an index. A browser resize can restore all those strips from the previous-height cache. The trial checks the entire requested window after restoring its strips. When every strip is present, the task returns. A missing loop or lookahead strip still enters preparation.

## Private recording check

The probe uses 99 saved recordings and the two R1235 recordings. It uses 388,443 saved bins for the mix. It verifies the fingerprint of the peer recording and reads its waveform from the authorised audio file.

Each recording starts a four-second loop at four positions. The probe checks the loop tail and return after shrinking and restoring the waveform height. It uses a 1,004-point viewport at 2× scale, a closed height of 259 points and an open height of 86 points.

| State after restoring the height | Requests |
| --- | ---: |
| All requested strips already present | 131 / 808 |
| Visible strips present with at least one missing lookahead strip | 454 / 808 |

One complete cache hit used the saved 64-minute mix. Every complete hit kept the original bitmap objects. A cold preparation for the mix charged 6.67 MiB to the shared index cache. In the first 16 cold runs it took 0.34 to 1.24 ms on the Mac.

The compiled Release coverage check matched all 808 requests. Four focused Mac Release tests passed. They cover missing lookahead, exact-height reuse, the return from the loop, and index cache recovery. The iOS SDK parsed both changed application files.

## Mounted R1235 replay

Each process loaded the mix four times through the mounted Load slider, with the other deck playing a four-second loop. The partly open browser used an immediate Music reply. The expanded browser used a 100 ms held reply. The comparison uses the saved R1613 runs and a fresh pair with the trial first at each height.

Times show the trial minus the control, in milliseconds. Positive numbers mean a longer wait or display gap. The display measurement covers selection through transport commit.

| Browser and comparison | First changed Cue buffer | Slowest repeat Cue buffer | Longest repeat display gap | Slowest repeat full waveform |
| --- | ---: | ---: | ---: | ---: |
| Partly open, saved control | −1.03 | +5.33 | +8.95 | +0.94 |
| Partly open, trial first | −0.85 | −0.60 | −4.91 | +2.29 |
| Expanded, saved control | +6.83 | +0.75 | +7.72 | +2.31 |
| Expanded, trial first | +5.07 | +10.84 | +7.18 | −1.12 |

All 16 trial loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 4,271,616 stereo frames with zero stream faults. All 405 checked headphone buffers matched after the fade. Early Cue took 34.00 to 52.54 ms, above the 16.67 ms limit.

Archive the guard at `1a734d4e`. With the expanded browser, the first Cue and the longest repeat display gap took longer in both comparisons. The probe establishes the redundant index request and its cold cost. Use the expanded held replay when testing related changes to waveform preparation.

`TestBuilds/r1615` holds the guarded source patch, compiled cache probe, test digests and mounted replay logs. Physical A10X response, the reported freeze and the eight-hour set remain open.

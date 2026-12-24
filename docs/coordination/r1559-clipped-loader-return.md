# R1559 · Check the Load knob return during tablet browser dismissal

The iPad Load knob uses a spring when a drag ends. The previous Mac replay used the tablet browser layout and skipped this spring. During a live tablet load, the partly open browser closes at once and clips its contents. This trial checks whether the hidden return adds work to that dismissal.

Both trial paths use the same Mac executable with the tablet spring enabled. The control schedules the spring before starting the load. The other path releases contact ownership, starts the load and then checks whether the knob is still visible. It skips the spring after a successful close with a deck active. Separate traced loads check the chosen return. The timing runs omit those trace messages.

The replay scrolls 448 catalogue steps and selects the authorised R1235 mix through the mounted 208-entry playlist. It uses the partly open browser at 346 points, the mounted Load slider and the same four-second peer loop. The cue remains due 4 ms after slider release. Both Music reply conditions keep the 512-frame buffer and the 16.67 ms cue limit.

## Rapid selection check

A separate check uses the R1558 executable with its original Load knob behaviour. It selects the song in the expanded browser and schedules the initial slider contact after a 16 or 350 ms wait. The replay then drags and releases the knob.

All 24 loads accepted the swipe and restored 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 6,376,960 stereo frames with zero stream faults. The shorter wait increased the worst display interval by 10.58 and 8.98 ms in the immediate-reply pairs, and by 1.94 ms in the held pair. The slowest repeat cue arrived sooner with the shorter wait in the two immediate pairs. The initial slider contact and the cue after release measure separate parts of the interaction.

## Spring return comparison

Both traced loads passed. The control scheduled the return animation. The trial skipped it after the browser reached its closed stop. Nineteen focused Mac Release tests and eight additional Load contact tests passed. The iOS SDK parsed both trial source files.

Each cell gives the trial minus the control in milliseconds. It compares the first load and the slowest repeat separately. Negative values mean an earlier event or shorter interval.

| Music reply and order | Changed headphone buffer | Longest display interval through commit | Full waveform |
| --- | ---: | ---: | ---: |
| Immediate, control first | −0.17 / −2.24 | −7.59 / −4.65 | −6.39 / −3.16 |
| Immediate, trial first | +2.41 / +3.83 | +6.31 / +6.26 | +3.54 / −2.01 |
| Held, control first | −1.20 / +2.77 | +3.42 / −2.60 | −0.06 / −5.91 |
| Held, trial first | +3.92 / −3.78 | −1.27 / −3.93 | −1.15 / −7.08 |

All 32 timed loads accepted the gesture and restored the full waveform and saved preparation. The peer loop matched 8,593,920 stereo frames with zero stream faults. Every early cue exceeded 16.67 ms.

Archive the trial. The slowest repeat waveform appeared sooner in each pair. The first and slowest repeat cue results changed direction in both reply conditions. The Mac replay retains `TDJ_MIX_REPLAY_LOADER_SPRING=1` to exercise the tablet spring in later comparisons. The final source passed a targeted Mac Release interface build and an iOS syntax check.

`TestBuilds/r1559` records the baseline, exact trial patch, binary digests, settings and raw logs. The scoped runtime comparison uses the control and trial paths in the same executable. Physical A10X response, the reported freeze and the eight-hour set remain open.

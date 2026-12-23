# R1502 · Hold the height of closed deck drawers

The deck keeps its FX and mixer drawers mounted when they close. The deck previously passed each new height to their hidden contents when the browser opened, moved or closed.

While a drawer is closed, the trial keeps its last presented height. The outer layout still follows the deck. Open drawers use the current height and keep the existing contact gates and cancellation. A drawer starts at the existing 184-point interaction threshold.

## Private mix replay

The control uses R1500, which matches the application source at `4be3d6ca`. The Mac replay uses the mounted Load slider and the private R1235 64-minute mix. The browser starts partly open at 346 points. The playing deck stays in a four-second loop. Each process makes a first load and three repeats.

The headphone cue falls due 4 ms after selection. The software renderer uses 512-frame blocks and the 16.67 ms cue limit. Two matched pairs hold the Music reply for 100 ms. Two use an immediate reply. Each mode runs in both orders.

Each cell shows the change from the control in milliseconds for the first load and slowest repeat. Negative values mean an earlier event or a shorter gap. Cue time ends at the first changed headphone buffer. Display gaps cover selection through transport commit. Full loaded waveform time starts at selection.

| Source and order | Native cue | Headphone cue | Display gap | Full loaded waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −7.32 / −1.87 | −0.75 / −9.68 | −4.05 / −2.45 | +9.88 / −0.07 |
| Held, trial first | +1.17 / −7.09 | +0.98 / −10.12 | −0.81 / −3.77 | +5.02 / −13.36 |
| Immediate, trial first | −9.62 / −4.10 | −1.50 / −1.93 | −10.86 / −7.83 | −8.41 / −3.68 |
| Immediate, control first | −12.29 / −3.94 | −7.56 / +4.90 | −16.97 / −2.00 | −8.14 / −5.23 |

The first and slowest repeat display gaps fell in all four pairs. The slowest repeat native cue also arrived sooner in all four. In one immediate pair the wait for the changed audio buffer increased despite earlier native acceptance.

The saved waveform reached the pending view at least 51.35 ms before the source returned on every held load. The full loaded waveform arrived later on both first held trial loads. All 32 loads opened the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,510,976 stereo frames without a streaming fault. All 32 headphone cues missed 16.67 ms.

## Rechecks

| Source and order | Native cue | Headphone cue | Display gap | Full loaded waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −10.49 / −0.53 | −12.24 / −8.83 | −3.74 / +1.87 | −11.05 / −6.71 |
| Held, trial first | +1.25 / −3.69 | −1.94 / −9.81 | +0.64 / −8.81 | −5.73 / +0.91 |
| Immediate, control first | −3.94 / +1.35 | −1.77 / −5.16 | −4.07 / −0.47 | −2.08 / +1.09 |

The first loaded waveform arrived sooner in both held rechecks. Every held load showed the full saved waveform in the pending view at least 48.63 ms before the source returned. The immediate recheck brought the slowest repeat headphone cue forward by 5.16 ms.

All 24 recheck loads restored the same waveform and preparation. The playing deck matched another 6,352,896 stereo frames without a streaming fault. The headphone signal missed 16.67 ms on every recheck load.

## Visible layout and input

Eleven focused Mac Release tests passed. They cover browser dismissal, deck control space, waveform ownership, drawer replacement and contact cancellation. The iOS SDK parsed the changed Swift source.

Offscreen portrait and landscape captures matched the archived control pixel for pixel. This includes 12 workspace captures and ten waveform captures with the drawers closed. The separate 64-minute replay uses the R1500 timing control.

A separate hosted check opened the FX and mixer drawers at a deck height of 360 points. It captured each drawer again after a resize to 300 points. The probe repeated the resize with the drawer closed and reopened it before capture. Both image pairs matched after the animation settled. The input gates opened and closed with their drawers. The evidence folder includes earlier captures that caught background preparation or an unfinished animation.

## Decision

Keep the retained drawer height. Across seven comparisons, the slowest repeat display gap fell in six by 0.47 to 8.81 ms. The slowest repeat headphone cue arrived sooner in six by 1.93 to 10.12 ms. The initial held waveform delay and the immediate repeat cue delay changed direction on recheck.

All 56 loads kept the playing deck exact across 14,863,872 stereo frames. The cue deadline, reported freeze, physical A10X response and eight-hour set remain open. `TestBuilds/r1502` holds the tested patch, executable digests, settings, captures and replay logs.

# R1506 · Read deck state once per layout

The Mac replay uses the private R1235 mix and the mounted Load slider. The browser starts at 346 points. The other deck plays a four-second loop. The software replay schedules the headphone cue 4 ms after selection and retains the 16.67 ms limit.

## Current profile

Time Profiler sampled four loads on R1505 with a 100 ms Music reply hold. The first host layout started 17.37 ms after the first selection. The slowest repeat took 24.50 ms to reach layout. SwiftUI graph flush appeared in 735 of 789 running main-thread samples before the first layout. The first layout took 3.27 ms on the first load and up to 7.00 ms on repeats.

Music resolved about 102 ms after selection. The headphone buffer changed within 42.40 ms of the cue deadline on every load. The delay in this early cue therefore occurs before the Music reply. The main thread handled selection and mounted both waveform states. Workers opened the source. The playing deck matched 1,063,424 stereo frames with zero streaming faults.

## Layout trial

The loaded waveform mounted 9.00 to 16.00 ms after audio opening returned to the main thread. The samples in that interval include repeated deck state reads from the deck layout. The trial reads the selection, loaded track and edit state once per layout. It passes the same track availability to the drawer handles and pad row. The mounted views still read live state when they handle a touch.

Seven focused Mac Release tests passed. They cover deck geometry, the pending overview, saved opening reuse and replacement ownership. The iOS SDK parsed the changed source. All 22 portrait and landscape workspace and waveform captures matched pixel for pixel.

## Matched timing

The two binaries use the same R1505 base. Each process walks 448 catalogue steps and opens the same 208-entry playlist. It makes one first load and three repeats. The held and immediate Music replies each run once in both orders. The replay uses 512-frame software buffers.

The values show the trial minus the control in milliseconds. Each cell gives the first load and the slowest repeat for that measure. Negative values mean a shorter wait. The cue time ends when the first changed headphone buffer finishes.

| Music reply and order | First host layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −1.72 / +2.19 | +6.54 / +5.74 | +5.87 / +5.70 | −10.39 / −8.36 |
| Held, trial first | +1.79 / −7.08 | +6.12 / −17.40 | +6.42 / −17.69 | −10.51 / +1.82 |
| Immediate, trial first | −1.78 / +6.43 | −8.22 / +7.63 | −5.75 / +9.60 | −5.18 / +8.23 |
| Immediate, control first | −3.96 / +2.32 | +3.61 / +0.74 | −5.88 / +2.12 | −6.44 / +1.66 |

The first full waveform arrived 5.18 to 10.51 ms earlier in all four comparisons. From audio opening return to waveform mount, the slowest repeat improved by 0.41 to 5.41 ms. In three comparisons the slowest full repeat still took longer from selection. The first and slowest repeat cue each took longer in three comparisons. All 32 cues exceeded 16.67 ms.

All 32 loads restored the exact recording, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,472,064 stereo frames with zero streaming faults. In each held load the pending view had the saved bins before audio opening returned. The shortest lead was 46.86 ms.

## Trial profile

The second trace ran four held-source loads with the trial. The waveform interval starts when audio opening returns and ends when the full waveform mounts. In that interval, main-thread samples with the deck state getter fell from 21 of 409 to 13 of 402. Before the first layout, graph flush accounted for 916 of 972 running samples in the trial. In both traces, every running sample between the first layout and the cue handler included Core Animation commit.

The trial profile matched another 1,062,912 stereo frames with zero streaming faults. Each trace represents one instrumented process. The paired timings above use separate runs without Time Profiler.

## Decision

Remove the trial. The earlier first waveform came with a slower first headphone cue in three comparisons. Treat the wait before the first host layout as a separate cost from the loaded waveform mount. The reported freeze, physical A10X response and eight-hour set remain open.

`TestBuilds/r1506` holds the tested patch, binary digests, fixture settings, profile samples and replay logs.

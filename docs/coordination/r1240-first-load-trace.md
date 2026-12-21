# R1240 · Trace the first gap after transport commit

The [stationary-deck trial](r1239-stationary-decks.md) left a separate first-load gap after transport commit. A temporary Mac probe marked the saved arrangement read, section and cue publication, waveform draws and waveform index work. It recorded elapsed time, thread and CPU time for each marked span.

## Retained replay

The Mac ran four separate processes with the same retained mix and the four-second peer loop. It ran both browser orders. Each process measured one first load and three repeats. All 16 loads kept the saved waveform and eight cues at the check. The offline renderer reported zero read misses, missing frames and I/O errors. The probe adds work and serves to locate events within the gap.

| First load | Transport commit | Longest main queue interval | Main CPU in that interval |
| --- | ---: | ---: | ---: |
| Closed first | 48 ms | 57.52 to 78.94 ms | 16.52 ms |
| Expanded second | 58 ms | 67.62 to 88.38 ms | 16.62 ms |
| Expanded first | 52 ms | 64.65 to 82.72 ms | 15.24 ms |
| Closed second | 48 ms | 56.96 to 79.15 ms | 16.91 ms |

In all four first loads, the saved arrangement read started near the start of that interval. It used 4.10 to 4.79 ms of worker CPU. Main thread 259 published 168 sections during the interval. Cue publication and section alignment together took 0.59 to 0.68 ms of main CPU. The two measured waveform draw closures together took 1.53 to 1.66 ms of main CPU. The measured work leaves most of the main CPU time unattributed.

Both waveform views redrew after the section publication. Their prepared index still covered the 50-bin opening. Main thread 259 published the full 388,443-bin waveform at 138.80 to 159.29 ms. The full waveform index began on a worker later. Those events followed the first gap in every run.

The next comparison should isolate the graphics work that follows section publication. The overview has 168 section boundaries even while its waveform index covers only the opening. Test whether omitting commands for empty waveform paths reduces the gap, and compare the rendered pixels. Keep the 13-second freeze and the A10X display and touch checks open.

The marked source patch, probe file, binary digest and complete traces are in `TestBuilds/r1240`. The probe source stays outside the app.

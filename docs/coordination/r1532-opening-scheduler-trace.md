# R1532 · Trace the wait after the Music opening worker resumes

[R1531](r1531-interpolated-waveform-bins.md) recorded a later first waveform with held Music replies. Most of that extra time passed between worker resume and main-thread receipt. The waveform sampling change only saved a few microseconds per draw.

## Matched scheduler captures

The control uses the Release executable whose app and test source match `main` at `a3aaf8bc`. The trial uses the archived R1531 interpolation build. Time Profiler and Thread Activity ran together. The second pair reverses the run order.

Each offline process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts at 346 points. The Load slider selects the private 64-minute R1235 mix once and repeats it three times. Music holds its reply for 100 ms. The peer plays a four-second loop. The software renderer keeps the 512-frame block and the 16.67 ms cue limit.

The stage log truncates to milliseconds. Each row gives the elapsed time from worker resume to main receipt for all four loads.

| Build and order | First load | Repeat 1 | Repeat 2 | Repeat 3 |
| --- | ---: | ---: | ---: | ---: |
| Control, first | 0 ms | 0 ms | 0 ms | 2 ms |
| Trial, second | 0 ms | 0 ms | 5 ms | 2 ms |
| Trial, first | 0 ms | 0 ms | 0 ms | 2 ms |
| Control, second | 0 ms | 0 ms | 8 ms | 0 ms |

The longer waits appeared on repeats in both builds. The profiles did not reproduce the first-load pattern from R1531. All 16 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 4,233,728 stereo frames with zero stream faults. All 16 early headphone signals exceeded 16.67 ms.

## Render surface allocation

The scheduler analysis uses the interval between the two rounded timestamps. It starts at the end of the recorded worker millisecond. It stops at the start of the recorded receipt millisecond. The table includes only intervals of at least 1 ms. It counts the part of each context switch that falls inside the window.

| Profile and repeat | Measured window | Main thread blocked | Render surface wait with a matching stack |
| --- | ---: | ---: | ---: |
| Control first, repeat 3 | 1.00 ms | 1.00 ms | 1.00 ms |
| Trial second, repeat 2 | 4.00 ms | 3.98 ms | 3.98 ms |
| Trial second, repeat 3 | 1.00 ms | 0.93 ms | 0.93 ms |
| Trial first, repeat 3 | 1.00 ms | 1.00 ms | 1.00 ms |
| Control second, repeat 2 | 7.00 ms | 6.91 ms | 6.64 ms |

The matched stacks show RenderBox waiting for an image queue during a Core Animation commit. The longest control interval included three such waits. The main thread ran for 0.07 ms in that interval. The [R1521 trace](r1521-native-opening-handoff.md) found the same stack on an earlier archived trial. These samples locate the wait on current main as well as the archived trial.

One cue signpost differed from the selection signpost by 0.15 ms. The scheduler summary omits that cue window and uses the held-source selection marker for the opening window. The owning view, the reported freeze and the cost on physical A10X hardware remain open.

## Fractional opening times in the replay

The mounted replay now prints fractional times for preview readiness, worker resume, main receipt and opening return. It uses the existing waveform handoff setting. Five focused Mac Release tests passed. The recorded stage order and thread ownership also passed in four held and four immediate private loads.

The worker-to-main interval was 0.018–0.024 ms in those held loads and 33.736–35.928 ms in the immediate loads. Main receipt to opening return took 0.007–0.011 ms. Both runs restored the saved preparation. The playing deck matched another 2,127,872 stereo frames with zero stream faults.

`TestBuilds/r1532` holds the traces, trace exports, binary digests, replay settings and stage checks. The repository check still reports the ten historical archive links.

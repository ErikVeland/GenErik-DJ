# R1346 Account for main-thread waits during a mix load

[R1345](r1345-post-commit-layer-work.md#paired-replay) recorded a 100.73 ms main queue gap with 29.01 ms of main-thread CPU time. The earlier capture had callback and CPU timers. This replay adds scheduler states, context switches, system calls and virtual memory events to the same workload.

## Matched trace setup

The first capture uses the archived R1345 combined-Canvas trial. The second uses the current drawing path from `d399a572`. Each fresh Mac process walks 448 catalogue steps and makes one first load and three repeat loads. The highlighted song dismisses the browser. Music replies immediately and the four-second peer loop plays throughout. The replay requests the headphone cue 18 ms after transport commit.

The cue signposts align the main thread, callback times and transport stages to each trace. The scheduler analysis clips each state interval to the measurement window. CPU stack counts exclude 0.5 ms at either end. Running plus interrupted time matched the replay CPU timer. The readings differed by at most 0.05 ms in all eight longest queue intervals.

The operating system could retain file pages between runs.

## Main-thread time by window

| Window | Wall time | Running | Preempted | Blocked | Interrupted or runnable |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current build, first callback after selection | 13.68 ms | 13.58 ms | 0.00 ms | 0.03 ms | 0.07 ms |
| Trial, longest repeat gap at selection | 55.26 ms | 39.37 ms | 13.91 ms | 1.42 ms | 0.55 ms |
| Current build, first read-ahead result to main-thread receipt | 9.42 ms | 7.51 ms | 0.01 ms | 1.80 ms | 0.10 ms |
| Trial, first read-ahead result to main-thread receipt | 25.16 ms | 13.84 ms | 0.03 ms | 11.01 ms | 0.28 ms |
| Current build, first headphone cue handler wait | 18.29 ms | 16.53 ms | 0.01 ms | 1.65 ms | 0.10 ms |
| Trial, first headphone cue handler wait | 14.24 ms | 12.76 ms | 0.03 ms | 1.30 ms | 0.14 ms |

### Repeat selection

The 55.26 ms gap began at selection. The provider request went out at 0.82 ms and the pending view mounted at 33.33 ms. Graph, layout or layer work appeared in 39 of the 41 running samples. The kernel accounted for 5.24 ms of preemption. Other processes accounted for 5.35 ms and other threads in the replay process for 3.33 ms.

The longest single preemption lasted 2.72 ms during a SwiftUI animation transaction. A separate RenderBox queue wait took 1.22 ms. The trace recorded 179 memory decompression events. Together they occupied 1.16 ms of wall time in the interval.

### First-load handoff

The trial took 25.16 ms for the ready read-ahead result to reach the main thread. File-backed page-ins covered 14.81 ms of that interval, including 8.76 ms of blocked time. The longest page-in stacks included Core Animation layer setup and RenderBox shared surface allocation. The current build had one file-backed page-in during its matching window. That event covered 0.18 ms of blocked time.

The current build had the longer first headphone cue wait. SwiftUI, host layout or Core Animation appeared in all 15 running samples during its 18.29 ms wait. A synchronous RenderBox queue wait accounted for 0.94 ms. The first changed buffer took 23.76 ms on the current build and 24.27 ms on the trial. All six repeats met 16.67 ms.

## Verification scope

The eight loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 2,122,240 peer frames. The stream reported zero read misses, missing frames and I/O errors. The current and trial main threads were 6173609 and 6166507 respectively.

The 100.73 ms R1345 gap did not recur in these two captures. Its cause remains open. The captures identify CPU work, preemption and layer setup waits on the Mac. The original freeze, physical touch response and eight-hour A10X acceptance remain open.

`TestBuilds/r1346` holds the trace captures, executable digests, queue windows, scheduler analysis and replay checks. The repository check reported the same ten historical broken links.

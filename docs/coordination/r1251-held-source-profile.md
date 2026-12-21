# R1251 · Profile the first callback while the source waits

The Mac sampled the private 64-minute mix with the four-second peer loop and a 100 ms provider delay. Four recordings covered both browser states in both orders. Each recording had one first load and three repeats. The pending deck used scheduled layout. See the [replay conditions](r1250-source-wait-replay.md).

A temporary marker aligned selection, pending mount, the first queue callback and the source reply with the samples. The marker ran after the load. The counts include running stacks on the main thread and omit 0.5 ms at each boundary. A stack can contain both graph and layer work.

| Main-thread window | First loads | Repeat loads |
| --- | ---: | ---: |
| Selection to first callback, graph or layer work | 59 of 59 | 173 of 177 |
| End of first offline render to pending mount, graph flush | 38 of 38 | 81 of 81 |
| Pending mount to first callback, Core Animation commit | 13 of 14 | 64 of 77 |
| First callback to source reply, AppKit host layout | 218 of 339 | 676 of 1,010 |

The slowest repeat started with the browser expanded. The first offline render ended at 0.46 ms. The pending deck mounted at 11.11 ms on main thread 259. The first callback arrived at 20.47 ms. The main thread used 20.33 ms of CPU, including 4.38 ms in one host layout. Worker 88067 replied at 100.59 ms and then started the decoder.

All nine sampled stacks from the first render to that mount contained a graph flush. Seven of nine stacks from the mount to the first callback contained a Core Animation commit. Across all repeats, 17 first-callback stacks included waveform drawing. One observation cancellation appeared later during the source wait.

## Layout while waiting for the reply

The Mac host made one layout call before the first callback on every captured load. The same pattern appeared on all 32 unprofiled held loads from R1250. After the first callback, the unprofiled repeats made 527 to 602 layout calls before the source replied. Those calls used 53.75 to 61.70 ms of main-thread CPU per repeat.

After the first callback on the profiled repeats, 743 of 1,010 sampled stacks came through AppKit window layout. Check which calls come from the offscreen host before using these counts to compare device layout. For the initial gap, isolate pending-deck graph updates and layer commits around the mount.

Two focused checks and all 16 profiled loads passed. The full waveform, 168 sections and eight cues stayed available. The offline renderer reported zero read misses, missing frames and I/O errors. The 13-second freeze and physical A10X acceptance remain open.

`TestBuilds/r1251` holds the patch, binary digest, timing logs, traces, `summary.txt` and `unprofiled-layout.txt`.

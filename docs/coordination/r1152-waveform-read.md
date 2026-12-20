# R1152 · Reuse the saved waveform read

The pending Music view started a file read. When audio opened first, the deck started a second read. Cancelling the first task could leave the first decoder busy on the same serial queue. The deck now takes ownership of the pending read. Transport submission continues independently.

The deck checks the track ID, waveform reference, settings, source dimensions and amount decoded. If they differ, it reads the current file. A cancelled deck request also cancels its pending read. Only the current request can update the cache.

## Mac comparison

The [linked mix replay](r1151-linked-mix.md) ran eight times in one test executable with 12 selections per process. It alternated the order of the two paths. The Mac continued a private analysis job for the duration of the comparison. Both paths used the same opening preview and saved waveform.

| Measurement | Separate reads | Reused read |
| --- | ---: | ---: |
| Reads in each of four processes | 2 | 1 |
| Full waveform at first check | 0 of 4 | 4 of 4 |
| Median first full waveform in ms | 278.02 | 145.27 |
| Worst first full waveform in ms | 446.72 | 151.32 |
| Worst pending mount in ms | 12 | 11 |
| Worst scheduled cue to SwiftUI in ms | 29.24 | 28.26 |
| Worst main queue gap through commit in ms | 25.55 | 24.53 |
| Worst interval ending after commit in ms | 19.77 | 20.66 |
| Worst transport commit in ms | 55.09 | 54.52 |

All 96 selections preserved the playing loop. Every cue reached SwiftUI before transport commit. The offline stream reported zero missing frames, read misses and I/O errors. Each process released its stream buffers. The remaining gap at selection still needs work. Check actual displays, touches and sound on the A10X after the hold.

The regression test removed the temporary file after the first read. The old path lost the full waveform. The new path reused the first result. A second case supplied a stale reference and confirmed that the current file took precedence.

See `TestBuilds/r1152` for the base revision, `before.log`, `handoff.patch`, `compare.py`, `compare-compile.log`, the eight logs and patches, `cold-comparison.txt`, `BaseCombined.txt`, `WithCombined.txt` and `normal.log`.

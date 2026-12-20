# R1210 · Use the same arrangement path on the deck and in the pool

The deck built a filename on the main thread before sending the arrangement read to the file queue. The pool, audit and recovery code built the same filename separately. Each path required a formatting call for every byte of the track ID.

Both paths now use one function. It writes lower-case hexadecimal digits to a single buffer and identifies the directory and file explicitly. No files need renaming.

## Check the saved paths

A Mac check used all 6,036 track IDs from the saved library. It compared each URL from both functions with the previous deck path. All paths matched. A separate test covered leading zeros, punctuation, accented text, combining marks and emoji.

The optimised Mac helper used the functions from both source versions. It reversed the order on alternate passes. The first run overlapped compilation. Each median below covers four passes in the separate idle run.

| CPU time to build 6,036 paths | Original | Revised |
| --- | ---: | ---: |
| Deck | 266.48 ms | 15.79 ms |
| Pool | 273.55 ms | 15.89 ms |

A single deck path saved about 0.04 ms. This cannot account for the earlier multi-second stall. The test excludes reading and decoding the arrangement.

Fifteen focused Mac tests passed. All six storage replays matched the earlier track, timing and deck reports. Both reply orders retained the 926 usable crate cues and the same 19 flags. The tests included the [interrupted cache recovery](r1209-pending-sections.md).

## Check the combined source

The Mac replay used the 64-minute mix and a four-second loop on deck B. It repeated cycles 0 and 2 of the [header comparison](r1208-pending-header.md). All 96 loads retained the playing loop, 168 sections and eight suggested cues. The offline renderer reported zero missing frames, read misses and I/O errors. It released the stream buffers.

| Mac measure | Median | Worst |
| --- | ---: | ---: |
| Pending view mounted | 8.00 ms | 13.00 ms |
| Source open | 15.50 ms | 22.00 ms |
| Cue due to handler | 11.74 ms | 18.58 ms |
| Cue due to SwiftUI callback | 12.90 ms | 19.87 ms |
| Main queue gap | 16.06 ms | 22.72 ms |
| Transport commit | 45.50 ms | 57.34 ms |

Fourteen callbacks exceeded 16.67 ms. Seven were already late when the handler started. Of 42 long queue gaps, 36 began at selection. The first layout still needs investigation. This run has no paired control. Verify actual display, touch, first playable audio and sound on the A10X after the hold.

The private Mac evidence in `TestBuilds/r1210` uses `cda0b7529` and the patch beside each log. See `before.log`, `final.log`, `generate.py`, `probe.swift`, `measure-idle.txt`, `compare.txt` and the `Verified` timing reports.

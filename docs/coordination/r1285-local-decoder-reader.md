# R1285 · Reuse the local reader that supplies the audio format

The local decoder opened an audio file to read the format and frame count. It then opened the same file again to read samples. The first reader now supplies both the format and the samples. A duplicate decoder still opens its own reader so it can seek independently.

## Exact opening and timing comparison

The optimised Mac comparison alternated executable order. Each process opened the private 64-minute mix 48 times and the peer recording 48 times. Each version ran four processes. The first open of the peer followed the mix in the same process. The operating system file cache could stay warm between processes.

All 768 openings matched their saved fingerprints and frame counts. Both versions produced identical opening analysis and waveform bins for each recording. The stage interval starts before the local decoder opens the file and ends when the decoder is ready.

| Decoder open | Control median | Revised median | Control worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Mix, first | 4.079 ms | 3.846 ms | 4.617 ms | 4.373 ms |
| Mix, repeat | 0.095 ms | 0.062 ms | 0.196 ms | 0.143 ms |
| Peer, first | 0.095 ms | 0.053 ms | 0.322 ms | 0.063 ms |
| Peer, repeat | 0.089 ms | 0.045 ms | 0.139 ms | 0.073 ms |

Six focused tests passed. The PCM comparison now checks the native file reader and the asset reader across cached opening reads and seeks. The first run also checked the asset reader's internal cursor on the file reader. The cursor belongs to the asset reader. The final test keeps the cursor check on that backend and compares the samples on both.

## Private mix replay

Each process made one first load and seven repeats of the retained mix with the four-second peer loop playing. The comparison used both browser states and reversed the order of the executable versions. The held source delayed its reply by 100 ms. The Mac used an offscreen window and simulated cue input.

| Worst queue gap through saved writes | Control | Revised |
| --- | ---: | ---: |
| Held source, first | 21.86 ms | 25.35 ms |
| Held source, repeat | 20.05 ms | 19.10 ms |
| Immediate source, first | 23.16 ms | 23.85 ms |
| Immediate source, repeat | 19.97 ms | 17.57 ms |

The longest held first gap began after the source replied and ended near the transport request. The worst held first transport commit fell from 144.35 to 143.09 ms. The worst immediate first commit fell from 53.22 to 44.94 ms. Late held cues stayed at one of 32. Late immediate cues fell from two of 32 to zero.

All 128 loads kept the peer loop, full waveform, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. All runs released the stream buffers. Six cold overview jumps matched 386,048 stereo master frames against the peer loop control. Four landed on the queued bar. Two kept their target after preparation ran late.

The decoder change applies to local file URLs. The iPad Music asset reader, reported screen freeze and eight-hour acceptance remain open. The repository check reported the same ten broken links in the historical TDJ1 references.

`TestBuilds/r1285` holds the implementation patch, fixture and binary digests, first test failure, optimised timings and paired load results.

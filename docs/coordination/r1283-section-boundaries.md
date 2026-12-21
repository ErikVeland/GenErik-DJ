# R1283 · Reuse the downbeat at a shared section boundary

Adjacent sections often share one source frame. The alignment now reuses the previous end when the next start uses that same frame. A gap still gets its own alignment. A section that collapses still supplies its end to the next section.

The private 64-minute mix has 168 sections. It now needs 167 interior downbeat lookups per alignment, down from 334. The fixed and adaptive timing paths use the existing downbeat rules.

## Exact comparison and CPU time

The Mac compared 1,872 compatible saved arrangements, the retained mix and the same mix with an adaptive test grid. Both versions produced the same 22,187 aligned sections, all landmarks and 14,072 cue slots. The comparison checked the encoded values. Twelve focused Mac tests passed, including a gap followed by a collapsed section.

The optimised comparison alternated execution order. Each measurement batch aligns the arrangement 128 times. The table divides each batch's main thread CPU time by 128.

| Retained mix input | Control median | Revised median | Control worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Saved grid | 14.75 µs | 14.01 µs | 17.11 µs | 15.07 µs |
| Adaptive test grid | 46.52 µs | 34.05 µs | 55.46 µs | 35.13 µs |

## Private mix replay

Each version loaded the same mix while the other deck played the four-second loop. Each process made one first load and seven repeats. The runs alternated order with the browser closed and expanded. The file cache could stay warm between processes.

| Queue gap through saved writes | Control worst | Revised worst |
| --- | ---: | ---: |
| Held source, first load | 24.23 ms | 25.36 ms |
| Held source, repeat | 19.51 ms | 20.48 ms |
| Immediate source, first load | 25.18 ms | 24.42 ms |
| Immediate source, repeat | 16.85 ms | 16.13 ms |

Held-source repeat gaps over 16.67 ms increased from 12 to 16 of 28. Late cues fell from two to one of 32. The revised late cue took 17.00 ms. All immediate-source cues met 16.67 ms. The slowest held first commit took 152.19 ms, up from 151.70 ms.

All 128 loads kept the peer loop, full waveform, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. All runs released their stream buffers.

Six cold overview jumps matched 386,560 stereo master frames against the peer loop control. Four landed on the queued bar. Two kept their target after preparation ran late. The repository check reported the same ten broken links in the historical TDJ1 references.

Keep the lower CPU cost of the identical alignment. The Mac load comparison still shows short queue gaps above the display interval. The reported 13-second freeze, physical A10X response and eight-hour acceptance remain open.

`TestBuilds/r1283` holds the source patch, fixture and binary digests, exact alignment audit, CPU samples and paired load timings.

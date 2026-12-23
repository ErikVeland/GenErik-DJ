# R1447 · Align catalogue, display and audio timing

The [R1446 replay](r1446-waveform-input-handoff.md) recorded a 91.96 ms catalogue queue gap, a 141.59 ms software display interval and a 21.59 ms software audio callback interval in one process. The three maxima had no shared timestamps. They could belong to different events.

The Mac replay now records the queue, display clock and audio callback on the same monotonic clock. It records main-thread and process CPU time across the longest catalogue queue gap. It also records the scroll and layout calls that overlap that gap. Complete callback intervals retain both measured endpoints.

## Private comparison

The replay uses the R1235 catalogue, the saved 64-minute mix and the four-second peer loop. Network access stays denied. Each process starts with the browser expanded and runs 448 steps on the same 32 ms schedule. The scroll condition travels down the catalogue and returns to the initial position. The stationary condition runs layout at the initial position.

Each process then loads the mix once and repeats the load three times. Before selection, it places the browser at the partly open or closed stop. Both catalogue conditions run first once in each browser position. The source reply is immediate. The headphone cue falls due 4 ms after selection. The 512-frame software buffer and 16.67 ms cue limit apply.

## Catalogue results

| Catalogue condition | Longest queue interval across four runs | Longest display interval during the walk | Longest audio callback interval during the walk |
| --- | ---: | ---: | ---: |
| Stationary | 14.70 ms | 16.76 ms | 13.43 ms |
| Scroll | 88.31 ms | 89.51 ms | 13.31 ms |

Three scroll runs had longest queue intervals of 26.01 to 44.61 ms. The main thread used 24.95 to 34.85 ms of CPU in those intervals. Each included a scroll step whose host layout used 20.05 to 28.73 ms of main-thread CPU. The scroll call itself used at most 0.23 ms in those steps. The slowest explicit layout in the stationary runs took 1.95 ms.

The fourth scroll run spent 0.16 ms of main-thread CPU and 1.60 ms of process CPU during its 88.31 ms queue interval. It overlapped no measured scroll or layout call. Almost the whole interval overlapped the 89.51 ms display gap. The longest audio callback interval that overlapped the same queue gap was 11.48 ms. The trace does not identify what the main thread was waiting for.

Another scroll run recorded a 175.04 ms display gap that started 1.22 seconds after the walk ended. The longest queue gap after the first transport commit took 174.89 ms and used 6.93 ms of main-thread CPU. The 18.10 ms audio callback maximum in that run started about 626 ms after the display gap began.

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 7,938,560 stereo frames with zero read misses, missing frames or I/O errors. Thirty early headphone buffers exceeded 16.67 ms. Both late-cue and display timing remain open on A10X.

## Verify the phase boundaries

The follow-up stamps the return to the top, the browser resize, each selection, transport acceptance and the end of writes. It keeps the callback on each side of the walk where one is available. Four focused Swift tests passed across five cases. They cover intervals that cross a phase boundary and waveform contact ownership.

Five more private processes made 20 loads. The longest display interval was 126.89 ms, entirely within a scroll walk. The overlapping queue gap took 73.04 ms. The host layout call for that step took 53.73 ms and used 43.76 ms of main-thread CPU. The longest audio callback gap in that process began before the walk.

The display clock delivered 233 intervals in the 14.65-second walk. The timeline check flagged that count. The subsequent closed-browser scroll run delivered 796 intervals and had a maximum display interval of 61.58 ms. Both stationary walks delivered more than 1,720 intervals. These are software clock deliveries on the Mac.

The follow-up matched 4,969,984 stereo frames with zero streaming faults. All 20 loads restored the full waveform and saved preparation. Thirteen early headphone buffers still exceeded 16.67 ms. The reported freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1447` holds both test patches and executable digests, the original timeline check failure, the replay logs and both summaries.

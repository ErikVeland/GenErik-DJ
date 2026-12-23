# R1498 · Start the saved waveform read during selection

The first Music load needs to read the saved waveform before it can show the exact opening. The existing request starts that read when its main-actor preview task runs. Deck layout can delay that task after the browser closes.

The first trial starts the cold read during selection. The existing waveform storage worker verifies the full file. The main-actor preview task receives the result and publishes it for the current load. The preview task cancels the read when it loses ownership. The shared index and cached preview serve repeat loads.

The load report records when the background task requests the read and when storage returns it. It records the first pending mount and saved opening publication separately.

## Focused checks

Eight Mac Release tests passed. The held-source check recorded the read off the main thread and the opening publication on the main thread. The held-index check preserved the saved detail through acceptance and cleared it on cancellation or replacement. The iOS SDK parsed the changed source.

## Private mix replay

The control uses R1497. Each process walks 448 catalogue steps and loads the private 64-minute mix once from the same 208-entry playlist. It then makes three repeat loads. The browser starts partly open at 346 points and closes at selection. The playing deck keeps its four-second loop.

Two pairs use a 100 ms Music reply and two use an immediate reply. Each reply mode runs in both orders. The mounted headphone cue falls due 4 ms after selection. The software block stays at 512 frames and the cue limit at 16.67 ms.

The first background read returned 10 to 13 ms after selection. In every trial, that was before the pending view mounted. The saved opening reached the main actor between 30 and 42 ms. The control published it at 42, 48 and 58 ms in three runs. In the fourth, transport took over before the control published a saved opening.

Each cell gives the first load and slowest repeat in milliseconds. Cue time starts when the cue falls due and ends at the first changed headphone buffer. The display gap covers selection through transport commit. Full waveform time starts at selection.

| Reply and order | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held A | Control | 46.93 / 54.47 | 52.07 / 52.81 | 127.97 / 115.04 |
| Held A | Trial | 38.86 / 56.11 | 39.40 / 54.91 | 119.24 / 115.14 |
| Held B | Trial | 47.94 / 52.58 | 47.81 / 46.67 | 118.25 / 118.19 |
| Held B | Control | 46.81 / 47.31 | 40.46 / 41.96 | 121.67 / 115.58 |
| Immediate A | Trial | 35.74 / 51.23 | 37.32 / 50.06 | 56.97 / 66.13 |
| Immediate A | Control | 48.68 / 58.55 | 44.49 / 56.06 | 77.88 / 67.50 |
| Immediate B | Control | 44.22 / 52.43 | 48.04 / 49.55 | 80.76 / 66.56 |
| Immediate B | Trial | 50.10 / 50.97 | 46.13 / 55.14 | 73.91 / 65.83 |

The first full waveform arrived 3.42 to 20.91 ms sooner in all four pairs. Both first immediate loads gained at least 6.85 ms. First headphone cues improved in two pairs and took longer in two. The slowest repeat cues also moved in both directions.

All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,457,216 stereo frames with zero streaming faults. Every early cue exceeded 16.67 ms.

## Initial trial recheck

The recheck repeated the two pairs with slower first cues in the same order.

| Reply | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held | Trial | 35.78 / 49.44 | 37.09 / 54.21 | 124.32 / 128.34 |
| Held | Control | 45.02 / 48.10 | 37.61 / 43.75 | 120.86 / 116.42 |
| Immediate | Control | 38.96 / 48.04 | 41.69 / 47.53 | 79.53 / 61.37 |
| Immediate | Trial | 51.70 / 46.59 | 46.22 / 50.51 | 72.19 / 60.37 |

With the immediate reply, the initial trial took 5.88 ms longer to serve the first cue. The recheck took 12.74 ms longer. The saved opening published before the cue handler in both trial runs. In the control it published after the cue handler. The timing identifies an overlap in view work and the cue interval.

The 16 recheck loads matched another 4,249,088 peer stereo frames with zero streaming faults. Every early cue exceeded the limit.

## Give the completed read to transport

The second trial preserves the early read. When the concurrent audio decoder has already opened the source, the preview task holds its result for the existing transport handoff. The pending waveform can still use the decoder preview. If Music still holds its reply, the saved opening and full overview follow the existing pending path.

The first read returned within 10 to 11 ms in all four trial runs. When Music held its reply, the verified saved opening published 3 and 22 ms earlier. With immediate replies, the trial gave the verified read to transport and omitted the separate saved opening update.

| Reply and order | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held A | Control | 40.65 / 42.76 | 38.88 / 47.20 | 129.73 / 112.85 |
| Held A | Trial | 48.02 / 54.62 | 43.71 / 55.48 | 122.04 / 116.16 |
| Held B | Trial | 35.92 / 59.66 | 42.67 / 52.87 | 127.14 / 128.18 |
| Held B | Control | 46.07 / 51.95 | 43.75 / 52.17 | 119.32 / 117.99 |
| Immediate A | Trial | 48.30 / 57.13 | 43.18 / 54.66 | 82.78 / 68.66 |
| Immediate A | Control | 42.09 / 46.94 | 38.56 / 48.96 | 81.47 / 61.51 |
| Immediate B | Control | 38.71 / 44.25 | 44.12 / 47.20 | 81.65 / 57.79 |
| Immediate B | Trial | 56.16 / 54.98 | 48.39 / 50.32 | 84.03 / 65.08 |

The slowest repeat headphone cue took 7.70 to 11.86 ms longer in all four pairs. The first full waveform took 1.31 and 2.38 ms longer in the immediate pairs. All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched another 8,467,456 stereo frames with zero streaming faults. All 32 early cues exceeded the limit.

## Decision

Remove both trials. The early worker result can bring the first full waveform forward. It also delayed the first cue in the immediate control-first pair and its recheck. Passing the result straight to transport removed the separate saved opening publication in the immediate runs. The slower cues in that variant leave the cause of the delay open.

The reported freeze, cue deadline and physical A10X acceptance remain open. `TestBuilds/r1498` contains both patches, executable digests, focused checks, settings and raw replay logs.

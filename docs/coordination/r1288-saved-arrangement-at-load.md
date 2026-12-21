# R1288 · Read saved arrangements during transport preparation

The first live load requested the saved arrangement after transport commit. The trial starts the same background file read while transport prepares a native track. It only starts early when the other deck is playing and the arrangement is absent from memory.

If a readable, current cache is ready at commit, the load publishes the sections and cues with the ready deck state. The cache must agree with the current audio identity, arrangement version and musical context. If the file read is still pending, the ready deck can use the same read when it returns. Transport and queued Play continue without waiting for the arrangement.

## Focused checks

Six Mac tests passed. The new test held transport at the decoded checkpoint and confirmed that a completed read did not publish early. It also held the file queue and verified that the replacement deck started playing before release. The ready deck reused the pending read. Both cases preserved the manual cue and restored saved sections. Existing tests covered a replacement load, a waveform task restart, a busy library file queue and alignment to the saved grid.

## Private mix replay

The Mac used the private R1235 64-minute mix and the four-second peer loop. Each process made a first load and seven repeats. The pair order alternated with the browser closed or expanded. The source replied immediately or after 100 ms. Simulated cue deadlines covered the transport commit window. The private fixture supplied 168 saved sections, eight automatic cue slots and the full waveform.

The first trial started the read when transport requested the playback asset. All eight first loads restored their saved cues through the fallback. The worst held first cue rose from 25.33 to 28.88 ms. The worst immediate first cue rose from 16.00 to 22.32 ms. All 128 loads kept the loop, waveform, sections and cues. Six separate cold overview jumps matched the exact reference master output. The first trial therefore gave no private-mix evidence for publishing the saved arrangement at commit.

The second trial starts the file read on a background task before publishing the deck. The main actor received the cache at or before the transport request on all eight first loads. Sections and cues published in the same or following millisecond bucket as transport commit. The 56 trial repeats used the in-memory arrangement.

| Worst first-load measure | Current path | Second trial |
| --- | ---: | ---: |
| Held source, main queue gap through saved writes | 26.39 ms | 28.82 ms |
| Immediate source, main queue gap through saved writes | 21.50 ms | 30.66 ms |
| Held source, simulated cue response | 10.01 ms | 24.50 ms |
| Immediate source, simulated cue response | 22.93 ms | 20.12 ms |

The first queue gap grew in all eight pairs. With the source held, two of four trial first cues exceeded 16.67 ms. All four control first cues met the limit. With immediate replies, both versions had two late first cues. All 112 repeat cues met the limit. The longest trial queue interval began at 38.29 ms and ran across the 40.18 ms transport commit. The main thread used 29.15 ms of CPU in that 30.66 ms interval.

All 128 second-trial comparison loads and 16 trial smoke loads kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps matched 385,536 stereo master frames against the peer loop control. The six jumps from the first trial matched 386,560 frames.

The app keeps the existing arrangement restore path. The earlier read made the cache available at commit. Publishing it with the ready deck increased the first queue gaps. The private Mac replay used simulated input and offline audio. The reported screen freeze, physical touch response and eight-hour A10X set remain open. `TestBuilds/r1288` and its `early` subfolder hold both patches, fixture and binary digests, and replay results.

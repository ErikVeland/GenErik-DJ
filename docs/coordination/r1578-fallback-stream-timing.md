# R1578 · Time the verified Music fallback stream

[R1577](r1577-first-music-fallback-save.md) shortened the first Music export save. The next replay read the full waveform from the loaded deck and compared its bins with the saved file.

The first control run saw all bins in the deck model 10.40 ms after the load request. The probe sampled that model about every 9 ms. Playback received the stream 1.57 seconds after the probe saw the bins. Reusing the bins would address only the short waveform read in this replay.

The fallback now records when the asset worker starts, when source verification starts and succeeds, and when the worker finishes. The existing asset Ready marker records when the main thread receives the asset. The markers use the existing load owner and contain the thread ID and timestamp.

The phase checks distinguish time spent waiting for the worker, verifying the complete file, opening the playback asset and returning to the main thread.

## Private replay

Both run orders used the authorised R1235 mix, an unprepared incoming Music export and the looping peer from [R1577](r1577-first-music-fallback-save.md). The Mac file cache could stay warm. Each run reopened the exact 388,437 bins and the load event. The loop matched 1,105,408 stereo frames across the four runs.

The full waveform reached the deck model 8.34 to 12.28 ms after the load request. The two instrumented runs recorded these times on the path to the playback asset.

| Interval | Time in milliseconds |
| --- | ---: |
| Transport request to worker entry | 0.08 to 0.09 |
| Worker entry to verification start | 0.11 to 0.16 |
| Complete source verification | 1,545.00 to 1,772.77 |
| Verification to worker finish | 6.86 in both runs |
| Worker finish to main-thread asset Ready | 0.07 to 0.09 |

The quick waveform analysis already checks the complete file during first registration. The stream opens after a second complete source check. That second read accounts for nearly all the measured time on the fallback asset worker.

## Focused checks

The first direct-load test run found a stale expected stage sequence. The unchanged R1577 executable reproduced it. The corrected expectation includes the existing dismissal stages and checks their order before the provider request.

Five Mac Release tests passed across ten cases. They cover fallback ownership, source verification with and without a PCM cache, the independent stream worker and the direct Music load. The iOS SDK parsed all four changed Swift files.

All eight mounted loads restored 388,443 saved bins, 168 sections and eight cues. The looping deck matched 2,147,328 stereo frames with zero stream faults. First changed headphone buffers arrived in 31.34 to 55.36 ms. All eight exceeded the 16.67 ms limit.

`TestBuilds/r1578` retains the tested patches, executable digests, both test results and the replays. The archived inputs matched their digests. The reported freeze, physical A10X response and eight-hour set remain open.

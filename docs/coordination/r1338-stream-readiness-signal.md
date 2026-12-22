# R1338 Signal when the load ticket is ready

[R1273](r1273-opening-read-ahead.md) signals when the worker finishes the first pass for a native opening. A ticket can still need more reads. The load then polls on the main actor every 5 ms. An ordinary load reserve polls from the outset.

The worker now checks the load ticket after each service pass. It signals the load when the ticket becomes ready or returns an error. The load checks the ticket again on the main actor before it submits transport. Cancellation releases the ticket even when a decoder read is still in progress.

The transport report now records when the worker first sees a usable ticket. The existing main-thread readiness stage records when the load task sees it. The two timestamps measure the wait after the worker completes its pass.

## Verification

The focused checks paused the decoder in the first and second service passes. Cancellation returned before the decoder resumed. The worker reported a ready ticket for the replacement. The native load checks held the Music reply. They verified stage order, source identity and audio from the playing peer.

### Multi-pass reserve

The Mac probe opened the real R1235 mix and checked its saved opening fingerprint and exact frame count. It requested 17 blocks at the normal rate from the 60-second position. The worker can read up to 16 blocks per pass. The probe ran 16 pairs in one Release binary and reversed the order between pairs.

| Wait method | Median request to main-thread readiness | Worst request to main-thread readiness |
| --- | ---: | ---: |
| Poll every 5 ms | 6.06 ms | 6.43 ms |
| Signal when ready | 1.44 ms | 1.78 ms |

The signal reached the main thread sooner in every pair. The longest wait after the worker signalled was 0.14 ms in this probe. The probe measured readiness before transport submission.

### Private mix replay

The Mac ran 32 selection cues and 16 first-output loads with the four-second peer loop. The 32 cue loads kept the exact mix opening, 388,443 waveform bins, 168 sections and eight cues. All runs matched 8,661,504 stereo master frames against the independent loop control. The stream counters recorded zero read misses, missing frames and I/O errors.

The first-output runs reached the headphone bus. Their worst Play-to-output time stayed near 129 ms in both versions. The longest readiness wait in the selection replays fell from 7.90 to 7.15 ms. The worker finished that trial request in 0.07 ms. The main thread took another 7.09 ms to receive the signal.

The slowest selection cue took 25.73 ms on the control and 31.23 ms on the trial. Late cues rose from 13 to 14 per 16 loads. Every cue in both versions changed the headphone signal before its read-ahead request. The early layout and cue delays remain open.

Twenty focused Debug tests and five focused Release tests passed. The initial Debug target lacked a shared test helper. The evidence in `TestBuilds/r1338` includes that build log, the source patches, input digests and paired timings.

These results cover source readiness and software audio on the Mac. Physical output, touch response, the reported freeze and eight-hour A10X acceptance remain open.

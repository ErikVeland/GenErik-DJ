# R1398 Skip Music preview work after browser dismissal

A complete Music waveform already in memory could queue a task to close the browser after it had closed. This also happened when selecting a long local mix, which closes the browser immediately. The task returned the same waveform and could no longer close the browser.

Music now checks that the selection still owns the open browser before queuing the task. It still reads saved waveform files when the deck needs their bins. A short track with a complete preview still closes its browser while the audio file opens. A partial preview keeps the browser open until the audio file opens.

## Held audio source

The regression test held the audio source while checking four cases. The baseline queued an extra task for the closed browser and for a long mix that had already closed it. The fixture uses long-mix catalogue metadata to trigger the mix branch. With the change, the pending preview published once and the full waveform carried through to the loaded deck. All nine focused Mac cases passed, including the saved-waveform reads. The changed source also passed the iOS syntax check.

## Private R1235 replay

The replay started with the browser closed or partly open. It walked 448 catalogue steps, loaded the private mix once and repeated the load three times. It scheduled a headphone cue 4 ms after selection and used 512-frame buffers. The private replay checks the saved waveform path. The held audio source test exercises the in-memory path.

All 48 loads retained the exact file opening, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 11,497,984 stereo frames. There were zero read misses, missing frames and I/O errors.

| Browser | Build | Median first full waveform | Median headphone output | Late headphone buffers |
| --- | --- | ---: | ---: | ---: |
| Closed | Baseline | 51.57 ms | 28.23 ms | 8/8 |
| Closed | Change | 52.58 ms | 25.35 ms | 8/8 |
| Partly open | Baseline | 56.74 ms | 39.14 ms | 16/16 |
| Partly open | Change | 60.55 ms | 38.95 ms | 16/16 |

The first full waveform with the browser partly open arrived 12.75 ms sooner in one pair and 0.39 to 22.28 ms later in the other three. The slowest first load took 77.52 ms on the baseline and 77.91 ms with the change. All cues took effect in the first eligible callback. All headphone buffers missed the 16.67 ms limit.

Keep the change that removes the extra task. The replay shows mixed timing. The reported freeze and physical A10X response remain open. `TestBuilds/r1398` holds the source patches, fixture and executable digests, and replay logs.

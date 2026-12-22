# R1406 Keep saved timing in the verified Music opening

The deck can verify a Music recording while its saved waveform is still unavailable. It then has enough audio to draw the opening. The temporary track used for that drawing could lose the saved beat grid and section colours until the transport or full waveform caught up.

When the verified opening fits the saved frame and bin units, its bins now draw against the saved track's timing and sections. The same display data carries through the transport request, including when the opening covers a short clip in full. The display uses the opening's own waveform index and leaves the saved analysis available for the full waveform read.

## Offline verification

The focused test withholds the saved waveform file and holds the transport task. The original code lost the saved track identity, grid and sections in both cases. It also lost the waveform across the transport request for the 250 ms clip. The fixed tests keep the preview through the request, check that it stays out of the saved cache and restore the original waveform file. Queued Play starts after the hold. All 18 focused cases passed, including the replacement-recording checks. The changed Swift files passed the iOS SDK syntax check.

In the private R1235 replay, the original 64-minute mix preview had 50 opening bins with no grid and zero of the 168 saved sections. The fix kept the accepted grid and all 168 sections with the same 50 bins. This passed with the browser closed and partly open. The replay then restored the saved file, read all 388,443 bins and heard the incoming mix in headphones. The four-second peer loop stayed sample-exact throughout.

## Private mix playback

Each paired Mac process walks 448 catalogue steps, then loads the mix once and repeats the load three times. The saved waveform is available and Music replies without a test delay. A peer headphone cue falls due 5 ms after the deck load request. The replay uses 512-frame software buffers and the existing 16.67 ms deadline.

| Browser and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, baseline | 70.00 ms | 60.51 ms | 22.95 ms | 17.75 ms | 3/8 |
| Partly open, fix | 73.92 ms | 56.36 ms | 25.24 ms | 16.27 ms | 2/8 |
| Closed, baseline | 65.25 ms | 48.70 ms | 23.13 ms | 19.59 ms | 4/8 |
| Closed, fix | 74.44 ms | 49.42 ms | 28.28 ms | 20.34 ms | 5/8 |

The first full waveform with the browser closed took 17.15 ms longer in the first pair and 1.14 ms less in the reverse pair. In the first pair, the first main-queue callback was already 9.12 ms later. The replay logged the opening return at about the same time as that callback.

All 32 loads matched the source opening, full waveform bin count, section count and cue count. The peer loop matched 7,647,232 stereo frames with zero read misses, missing frames or I/O errors. Both builds recorded seven late buffers. Every headphone command reached the first render callback after native acceptance.

Keep the preview's verified timing and sections. `TestBuilds/r1406` holds the baseline failures, source patches, private probe, executable digests and replay logs. The reported freeze, cue deadline and physical A10X response remain open.

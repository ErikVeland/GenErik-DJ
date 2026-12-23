# R1439 · Recover when a saved Music file is missing

A Music catalogue entry can still show a download after its local file disappears. The Mac decoder returned a generic Core Audio error when asked to open an absent file. That error did not tell the DJ how to recover the download.

The native decoder now checks file reachability after a local open fails. A confirmed missing file uses the existing Music download-or-sync message. The check holds the source access lease. A file that exists but fails to decode keeps the decoder error, and the existing temporary-file cleanup still runs.

## Replay

The network-denied Mac replay copies the saved R1235 workspace. It plays the real 64-minute mix on one deck and a four-second peer loop on the other. Once the mix deck stops, the test changes the saved track's catalogue URL to an absent file, then requests that track by its saved ID. It restores the original catalogue entry for the retry. The original audio files stay in place.

The load showed the download-or-sync message and cleared the pending waveform and queued Play request. Pressing Play again left the previous recording stopped. The failed request preserved the saved preparation and the playing deck's generation and loop. The next 8,192 peer stereo frames matched the control sample for sample, and the headphone bus stayed quiet.

The retry by saved ID reached the headphone bus with the exact source opening. It cleared both the deck load error and the Music notice. The grid, key, full rhythm record, 388,443 waveform bins and 168 sections matched the saved preparation. Eight cues remained usable. Three cold waveform seeks landed on their expected bars and kept the peer audio exact. Both native decoder paths again matched through the last frame of the mix and peer files.

Fifteen focused Mac cases passed, including the missing-file message, invalid-file cleanup, cancellation and native load behaviour. The iOS SDK parsed the changed decoder source.

All four ordinary saved-ID loads with the browser partly open also reopened the exact source and full preparation. The peer loop matched 962,560 stereo frames. The stream reported zero read misses, missing frames and I/O errors. All four cues due 4 ms after selection exceeded the existing 16.67 ms headphone limit. The recovery change addresses the failed open. The reported freeze, early cue delay and A10X acceptance remain open.

`TestBuilds/r1439` holds the missing-file probe, replay settings, source patch, binary and fixture digests, and the network-denied results.

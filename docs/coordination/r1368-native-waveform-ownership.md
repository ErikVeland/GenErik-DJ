# R1368 Keep a completed waveform with its Music source

A Music registration can keep its library track ID when the file changes. The background waveform job used sample rate and frame count to decide whether it could save. Two recordings can share both values.

The Mac baseline registered a second recording with the same format and duration. The new preview reopened with the second recording's bins. The first recording's background job then saved its bins, which reopened as the complete waveform.

The library now checks the registered source revision, opening fingerprint and preview configuration before it accepts a completed waveform. It also checks the analysis identity and coverage. The library adds the complete bins to the current analysis. The deck adds those bins and their saved reference only to a load with the same source and preview.

## Mac verification

The focused regression completes the replacement's waveform after it rejects the old job. A second case rejects a short result and preserves the manual grid and corrected key when the complete result saves.

The private replay used exact PCM from the R1235 transfer and a recovered [R1265 waveform](r1265-private-waveform-replay.md). The deck loaded all 21,985 saved bins and the original grid. A second run started with a 50-bin preview of that recording. The deck, reopened library and separate decode matched across all 9,695,232 frames. The deck kept its generation and rendered audio offline.

The first private run refreshed the catalogue and started background preparation. The isolated recheck supplied the same local source directly to the deck. It made no preparation requests. This checks the deck and local library path on the Mac. Music download discovery and A10X playback need device checks.

The 64-minute mix replay loaded the prepared recording eight times. Four loads dismissed the browser and four started with it closed. Both runs kept the exact 388,443-bin waveform and matched 948,736 peer loop frames each. Seven headphone cues exceeded 16.67 ms. The slowest took 25.31 ms during dismissal.

Five focused Mac tests passed across eight cases. The changed Swift files passed the iOS syntax check. The local logs, source patches and binary digests are in `TestBuilds/r1368`.

The PCM cache for the colour waveform has its own track-based path. Its revision handling still needs a separate check.

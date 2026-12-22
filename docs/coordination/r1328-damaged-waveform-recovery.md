# R1328 Continue the catalogue scan past a damaged waveform

Replacing saved sections requires a recovery copy of the old arrangement and waveform. A missing waveform already deferred that replacement. A waveform with damaged data stopped the page. The baseline Mac checks reproduced this failure with versions 6 and 8 and with the private catalogue.

The reader now keeps the validated reply and continues the page if the waveform data fails validation. It keeps the old sections until it can verify the recovery copy. The same audio identity, cue and manual edit checks apply.

During idle Music matching, a saved reply triggers a waveform check for that recording. The waveform worker checks the file. If it is damaged, the existing repair verifies the audio digest, sample rate, channel count and frame count before it replaces the cache. The catalogue can then apply the saved reply through the existing recovery path.

## Verify the saved catalogue

The Mac replay used 152 recordings from the private R1235 transfer. It changed one byte in a copy of the verified waveform for Music Box (Remix). The reader advanced the cursor and kept the previous arrangement and damaged file byte for byte. After the test restored the verified waveform, a failed request still let the reader apply the saved reply. The reopened recording had 15 sections and eight suggested cues.

Both reply orders reopened the same 152 arrangements and cue sets. They contained 1,838 sections and 1,156 suggested cues. All 152 recordings had full deep rhythm coverage. The replay reopened 80 complete waveforms. Nine recordings lacked a grid, 14 lacked a key and 72 used the version 6 migration. Seventy had no audit flags. These counts can overlap.

Ten focused Mac tests passed, including cancellation, wrong-source rejection and playback opening while the waveform worker was busy. The private replay injected a local fault and used archived replies. It used a verified file copy to repair the waveform. The separate Music matching test checked the automatic rebuild with local audio. Current service coverage, actual offline Music playback and device adoption remain open.

`TestBuilds/r1328` holds the source patch, both binaries, verified input digests and replay logs. All 405 private input files passed the same digest checks after the replay.

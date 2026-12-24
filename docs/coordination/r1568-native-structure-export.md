# R1568 · Prepare sections from an exact Music export

[R1567](r1567-waveform-export-recovery.md) recovered the saved waveform for an authorised recording in the R1456 workspace. The arrangement worker still received the original MP3 from the Music provider. It rejected that file because the saved analysis uses the digest of the lossless Music export.

The baseline Mac probe reproduced the rejection before the worker wrote any PCM. The exact Music export then reproduced the saved digest, 9,695,232 frames, sample rate and channel count. The arrangement worker wrote the same stereo PCM bytes from that export and from the retained reference.

The idle Music arrangement pass still checks its existing cache and any saved analysis reply first. If a local file fails the direct source identity check, the pass can use a private lossless export. The existing PCM writer verifies the full export digest before and after it writes the analysis input. It also checks the sample rate, frame count and channel count. The app removes the export and temporary PCM when preparation ends.

This recovery applies to Music providers that return a local file. A provider that has already exported a source uses the existing path. [Identity contract](r1319-arrangement-source-identity.md)

## Verification

The normal library pass prepared 17 sections and eight automatic cues from the authorised MP3. The app reopened them without an audio source. It kept the saved cue loop, library revision, waveform, grid, key and deep rhythm. A crossed file with the same Music metadata produced no arrangement. Both runs removed their temporary files.

Three focused Mac Release tests passed across six cases. Four network-denied checks also passed for section recovery, waveform recovery, playback and interrupted shared-rhythm recovery. The R1235 playback check reopened 388,443 bins, 168 sections and eight cues. It matched 236,544 stereo peer frames with zero stream faults. The iOS SDK parsed both changed application files.

`TestBuilds/r1568` holds the baseline proof, tested source and binary digests, and replay records. The repository check found the same ten historical archive links. Live pool and physical A10X acceptance remain open.

# R1622 · Recover independent sections after a rhythm write fails

A failed rhythm save ended the whole catalogue page. Three recordings with matching local rhythm and verified section replies stayed without sections. A newly received reply for the recording waiting on rhythm could disappear before the app retained it.

The app records the rhythm save error and continues with independent section replies. It retains a verified reply for a recording whose rhythm save failed and waits for that rhythm before it aligns and saves the arrangement. Cancellation and the existing playback, consent and catalogue checks still govern each save.

The first storage error remains visible. The page keeps its cursor and retry delay. A failed staged file replacement reports its destination and underlying system error through the existing Cocoa file-error interface.

## Private offline replay

The probe uses five recordings, their waveforms and original pool replies from the authorised archive. It blocks the library file in a disposable workspace. It checks a page with replies already on disk and a page with a simulated partial service response. The fifth section reply belongs to a different recording and fails matching.

The control saved zero of the three independent arrangements in both cases. It retained the original rhythm reply. During the partial response, it missed the chance to retain the dependent section reply.

The revised build saved all three independent arrangements in both cases. It retained the dependent section and rhythm replies and held the cursor. It kept the local 300-second retry and the service's 601-second retry in their respective cases. Once the workspace became writable, the offline restart recovered the dependent rhythm and arrangement before the remaining lookup. All four arrangements reopened with automatic cues, exact waveform data and saved preparation. The crossed reply stayed unresolved.

Five focused Mac Release tests passed across 13 cases. The iOS SDK parsed both changed application files. A separate archived replay recovered four retained rhythm replies before lookup. The 41-page partial response replay reopened usable sections and cues for all 152 recordings.

All eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 2,119,680 stereo frames with zero stream faults. All 190 checked headphone buffers matched after the Cue fade. Early Cue took 19.31 to 52.95 ms, above 16.67 ms in every load.

`TestBuilds/r1622` holds the source and binary digests, the control and recovery probes, and the replay logs. Live pool adoption and A10X acceptance remain open.

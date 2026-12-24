# R1617 · Restore saved sections after a grid edit during the read

Changing the grid while a saved section reply waited on the file queue could leave the loaded deck without sections. The deck correctly rejected the result aligned to the old grid. The completed read had no way to supply sections for the edited grid.

The reader now shares a pending request only when the deck load, audio identity and alignment context match. If the context changes during a saved reply read, the active caller reads the original reply again against the latest preparation. Deck load ownership and Global Analysis consent govern publication.

## Verify the handoff

The Mac probe uses an exact saved recording and original section reply from the authorised priority-crate archive. It holds the arrangement queue until the app saves a grid correction. The other deck plays a four-second loop from the authorised R1235 peer recording.

The control committed the grid correction and showed zero sections when the read returned. It kept the manual cue. The peer matched 206,336 stereo frames across a loop wrap.

The revised Release build restored 17 sections at the edited grid positions. The cue slots matched the expected allocation. The manual cue and all 16,638 saved waveform bins matched. The peer again matched 206,336 stereo frames across the loop wrap.

Three focused Mac Release tests passed across 13 cases. They cover a grid edit with and without a waveform task restart, deck replacement, a busy library file queue and recovery during peer playback. The iOS SDK parsed the changed Swift source.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 2,130,944 stereo frames with zero stream faults. All 201 checked headphone buffers matched after the Cue fade. Each early Cue exceeded 16.67 ms.

`TestBuilds/r1617` holds the exact patch, control and revised probes, fixture checks and replay logs. Physical A10X response, the reported freeze and the eight-hour set remain open.

# R1616 · Save independent arrangement replies before retrying a failed write

The catalogue saves each verified arrangement after it receives a page of replies. A file error on the first arrangement could end the page before the app used the other replies. The valid later replies then needed another lookup.

The app now saves the other replies while the catalogue version and playback gate still allow writes. It reports the first file error after those saves and keeps the cursor on the failed page. Cancellation or a change in catalogue or playback state interrupts the writes.

## Private archive check

The offline probe uses five recordings from the authorised archive. It verifies their rhythm and current arrangement replies. It blocks the first arrangement file by placing a directory at its path. The fifth reply has the audio identity of another recording. The other three replies match their recordings.

The control saved zero of the three independent arrangements. It retained the failed reply, kept the cursor and applied the retry delay. It rejected the crossed reply.

The revised Release build saved all three independent arrangements and their automatic cues in the same pass. It reported the original file error and kept the cursor and retry delay. The blocked reply stayed on disk. After removing the block and restarting offline, the app restored that arrangement before the next lookup failed. The crossed reply stayed unresolved. All five recordings reopened with identical waveforms, rhythm and preparation.

Five focused Mac Release tests passed. They cover interrupted writes, the service retry delay, damaged waveforms and existing arrangement edits. The iOS SDK parsed the changed Swift source. The archive replay reopened usable arrangements and cues for all 152 recordings across 41 pages with simulated partial replies.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 2,121,216 stereo frames with zero stream faults. All 194 checked headphone buffers matched after the Cue fade. Each early Cue exceeded 16.67 ms.

`TestBuilds/r1616` holds the source patch, control and revised probes, fixture digests and replay logs. Live pool coverage, physical A10X response and the eight-hour set remain open.

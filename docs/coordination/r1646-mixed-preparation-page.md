# R1646 · Recover ready arrangements after a retained rhythm write fails

[R1622](r1622-independent-rhythm-and-section-saves.md) lets the app save independent arrangements after a rhythm write fails. The next attempt could still stop before lookup if the failed rhythm reply was already on disk. It recovered the local arrangements, then left other ready recordings without sections.

After a retained rhythm write fails, the page now requests missing sections for recordings with complete current rhythm. It uses the normal audio identity and arrangement checks. It skips arrangements that already saved at the current version.

The failed rhythm reply stays available for the next save. The page retains its cursor, reports the file error and honours the retry delay. The existing playback and consent checks also apply to the new lookup.

## Private archive replay

The network-denied Mac probe uses five recordings, their saved waveforms and original catalogue replies. One retained rhythm reply cannot save because the disposable library destination is blocked. One independent arrangement is already on disk. Two more independent arrangements are available through the test lookup. A fifth reply belongs to a different recording.

The control recovered one arrangement from disk and skipped the lookup.

The fix recovered all three independent arrangements with both complete and partial replies. It requested sections for ready recordings and rejected the reply for the wrong audio. The failed rhythm and its dependent sections stayed on disk. Each run kept the original file error, cursor and retry delay of 300 or 601 seconds.

After the library became writable, an offline restart restored the rhythm and all four matching arrangements with automatic cues. The saved waveform bins and preparation matched the original records.

## Verification

Four focused Mac Release tests passed across 13 cases. A separate archive replay restored four retained rhythm replies and their arrangements before lookup. The 41-page partial-reply replay reopened arrangements and automatic cues for 152 recordings. The iOS SDK parsed the changed source.

All eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 2,124,288 stereo frames with zero stream faults. All 189 headphone buffers checked after the fade matched. Early Cue took 31.36–57.95 ms, above the 16.67 ms limit in every load.

`TestBuilds/r1646` holds the source and executable digests, the control probe and the replay logs. Live pool adoption, the reported freeze and physical A10X acceptance remain open.

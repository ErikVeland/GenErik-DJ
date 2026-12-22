# R1403 Retry cancelled structure preparation on the next idle pass

A source or saved file operation can report cancellation before the library task receives a cancellation signal. The queue recorded the cancelled attempt, then marked the job and scan complete. A later idle pass skipped the recording, even when a verified section reply had reached disk.

The queue now stops before marking the cancelled job complete. It retains the completed matching and rhythm work. The next eligible idle pass can retry the interrupted job through the existing saved-reply path.

## Offline verification

The focused regression cancels a source request while the library task remains active. It then supplies a verified section reply and starts the next idle pass. The baseline skipped the retry on the focused fixture and on a private R1235 recording.

The fixed queue recovered all 18 arrangements in the private R1235 fixture, with 200 sections and 134 suggested cues. It made zero additional audio requests. Each recording kept its waveform bytes, manual cue and track preparation. The logged attempts confirmed that the retry left matching and rhythm work in place.

The original executable also reproduced four outdated assertions in the queue ordering test. The test now checks the exact order with and without the optional deep rhythm pass and includes the resume count from the matching log. All 15 focused cases passed on the final source.

`TestBuilds/r1403` holds the baseline failures, the candidate Mac replay, verified input checks and the iOS SDK syntax result. Live service coverage and A10X adoption remain open.

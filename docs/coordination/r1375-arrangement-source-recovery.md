# R1375 Recover sections after the source recording changes

A Music registration can keep its library ID when it opens a replacement recording. The saved section file can still carry the old audio digest. When a verified reply arrived for the replacement, the writer tried to add the old section file to a recovery archive for the current audio. The archive rejected it and the new arrangement did not save.

The writer now checks the previous file's audio digest and section bounds before it carries forward edits. A matching file keeps its locked sections and landmarks in the updated arrangement. The writer also retains a full recovery revision for that recording.

If the previous file belongs to different audio, the writer keeps its exact bytes under `RecoveryVersions/Arrangements`. It then saves the new arrangement and uses the new sections to calculate suggested cues. Before writing, the file queue checks that the previous bytes are still current and playback work remains idle.

## Offline verification

The baseline failed with `The cloud sections do not match the audio.` The fixed tests saved the replacement sections and retained the other recording's section file byte for byte. The same-source case still carried forward locked sections. Both cases kept the manual grid, corrected key and saved hotcue. A second save returned the same arrangement.

The focused Mac run passed 65 cases across 29 tests. The iOS SDK parsed the changed application file.

Two private replays used the archived R1235 catalogue replies and temporary libraries. One started with a real section file from another recording and retried 17 temporary record failures. The stored result matched the replacement's verified reply. The other recording's file remained byte for byte in recovery. The second replay withheld the save while a matching waveform was damaged. After repair, the idle library pass recovered the sections from the saved reply without a new request.

Each replay reopened 152 complete rhythm results, 143 grids, 138 keys and 80 full waveforms. Each also reopened 152 arrangements with actionable cues, including 72 entries migrated from version 6. The arrangements contained 1,838 sections and 1,156 suggested cues. These counts cover the archived fixture. Live pool coverage, the reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1375` holds the baseline failure, source patch, private replay patch, verified fixture digests and logs.

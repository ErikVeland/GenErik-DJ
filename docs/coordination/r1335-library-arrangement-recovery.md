# R1335 Recover saved sections during library preparation

The library structure pass checks its arrangement cache before it opens the track's audio. An original reply can still be on disk after a waveform repair or interrupted save. The structure pass previously skipped that reply and could start arrangement analysis while the shared catalogue was waiting to retry.

If the recording has current rhythm and needs an arrangement, the library pass checks for an original reply before it opens audio. It verifies the exact recording and aligns the sections to the saved grid. The shared preparation writer keeps the recovery copy and the existing corrections. The library pass removes the recovered reply after a successful save.

The recovery runs in the idle library job when global analysis is enabled. It checks the job owner, deck state and playback activity before it writes. Cleanup checks that the job is still active and that the saved reply is the one it used. The operation uses the local file queue and preserves the catalogue's page position and retry time.

## Verify the recovery

The baseline returned no arrangement in both focused cases and in the private R1235 case. Each case supplied a saved reply and repaired waveform, with no audio source supplied to the structure pass. The fixed reader recovered the two focused arrangements from versions 6 and 8. It saved their section cues and retained the previous arrangement and waveform in recovery history.

The private Mac replay repaired one damaged waveform and recovered its arrangement through the library pass. The pending reply cleared during the simulated catalogue backoff. The page position and retry time matched their values before local recovery.

All 28 focused tests passed. Four private replays reopened 152 full rhythm results, 143 saved grids, 138 keys and 80 full waveforms. Each replay reopened 152 arrangements with actionable cues, 1,838 sections and 1,156 suggested cues. The replay with partial replies retried 31 simulated record failures.

`TestBuilds/r1335` holds the attempted and final source patches, binary digests and replay logs. The private replay uses archived replies and temporary files. Live catalogue coverage, offline Music playback and physical A10X acceptance remain open.

# R1401 Retain verified sections through an interrupted save

The shared catalogue already saved original section replies for tracks that still needed a rhythm result. When rhythm was current, a deck load could interrupt the section save and discard the verified reply. The deck then needed a new response to recover its sections and suggested cues.

The catalogue now retains the exact verified reply before it writes the deck cache. Validation and staging run on the background file queue and check the playback gate. A successful save clears the reply when the track has current rhythm. An interrupted save leaves the original available to the offline recovery path.

## Offline checks

The regression starts a simulated deck load after the reply reaches disk. It checks that the deck cache and catalogue position have not advanced. After reopening, the catalogue restores the sections without a service response. The check keeps the saved rhythm result, locked grid, corrected key and manual cue, then checks that recovery clears the pending file. The original code failed the interrupted-save checks. The final source passed 64 focused Mac cases. The iOS SDK parsed the changed source.

The private R1235 replay interrupted a save for a recording with current rhythm. The reopened workspace recovered five sections and five suggested cues from the retained version 8 reply without advancing the page. A separate sections-first run kept all 139 originals awaiting rhythm, retried 31 temporary record failures and recovered the damaged-cache case after waveform repair. The idle library pass used the saved reply during catalogue backoff.

| Check on the 152-recording fixture | Reopened in each replay |
| --- | ---: |
| Current rhythm with exact identity and complete frame coverage | 152 |
| Saved beat grid | 143 |
| Selected musical key | 138 |
| Full saved waveform | 80 |
| Usable arrangement | 152 |
| Actionable cue in the deck slots | 152 |

Both replays reopened 1,838 sections and 1,156 suggested cues. `TestBuilds/r1401` holds the before and after tests, private replay patch, fixture digests and logs. Live service coverage, offline Music playback and adoption on the A10X require separate checks.

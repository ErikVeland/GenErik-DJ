# R1402 Reuse a saved arrangement upgrade before opening audio

[R1401](r1401-interrupted-arrangement-save.md) retains a verified reply when a deck load interrupts its save. The idle structure pass could still reopen audio if a usable version 6 cache already existed. That cache made the pass skip a saved version 8 reply for the same recording.

The idle pass now checks for the saved upgrade before it opens audio. It verifies the exact recording and uses the existing writer to carry forward manual corrections and retain the prior arrangement. If only a version 6 reply is available and the deck already has a usable migrated cache, the normal upgrade path continues. The Global Analysis setting and playback checks still apply.

## Offline verification

The focused baseline attempted to open audio when it had a usable migrated cache and a verified version 8 reply on disk. The test also reproduced the issue on a private R1235 recording. The fixed cases covered both reply versions with Global Analysis on and off. They checked the locked grid, corrected key, manual cue, landmark and previous arrangement. The final source passed 72 focused cases. The separate power and heat cancellation cases and the iOS SDK syntax check also passed.

The private replay ran all 18 recordings in the R1235 fixture with both archived versions and verified waveforms. It used the regular idle library queue with a provider that refused every audio request. Each version 8 upgrade succeeded with zero requests. The checks matched the retained waveform and prior arrangement bytes and confirmed that each saved reply cleared after the upgrade. The separate sections-first catalogue replay reopened all 152 arrangements after 31 simulated lookup failures and a damaged waveform repair.

| Check | Private replay |
| --- | ---: |
| Exact full rhythm results in the fixture | 18 |
| Saved beat grids | 17 |
| Selected musical keys | 16 |
| Verified full waveforms | 18 |
| Reopened version 8 arrangements | 18 |
| Sections | 200 |
| Suggested cues | 134 |

`TestBuilds/r1402` holds the baseline failure, the focused tests, the private replay patch and verified inputs. Live catalogue coverage, offline Music playback and adoption on the A10X remain open.

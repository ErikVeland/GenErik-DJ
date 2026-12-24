# R1590 · Restore the saved waveform during an exact Music export load

[R1585](r1585-exact-export-waveform-reuse.md) reads the saved waveform after it verifies a Music export. If the cache file is missing or damaged, the worker decodes a fresh waveform. The app kept the prepared recording's old file reference and discarded those new bins. The deck could reach Ready with a broken waveform cache.

The export worker now remembers which saved waveform failed to open. After a complete decode, it checks the current audio identity, bin size and saved reference. The existing waveform worker writes the verified bins atomically to that reference. The grid, key and cue data stay with the original recording. Source changes and cancellation still stop the load. A cache write failure leaves the verified audio available to the load path.

## Private baseline

The probe used a disposable workspace and the authorised 64-minute R1235 mix. It assigned a new Music alias to an exact earlier export and seeded the recording with a manual grid, corrected key and cue loop. The two runs removed or truncated the copied cache file.

| Saved cache | Export release to Ready | Fresh waveform decodes | Saved waveform reopened | Peer frames matched |
| --- | ---: | ---: | --- | ---: |
| Missing | 3.20 s | 1 | No | 262,144 |
| Truncated | 3.31 s | 1 | No | 262,144 |

## Exact export recovery

The revised build reopened all 388,437 waveform bins in both cases. The recovered files matched the intact control bin for bin. Each load kept the track ID, manual grid, corrected key, cue loop and saved load event.

| Saved cache | Export release to Ready | Fresh waveform decodes | Peer frames matched |
| --- | ---: | ---: | ---: |
| Missing | 3.17 s | 1 | 262,144 |
| Truncated | 3.37 s | 1 | 262,144 |
| Intact | 1.76 s | 0 | 262,144 |

Each run verified the complete export once. The intact case reused the saved bins and skipped the repair. The fault runs measure a correction to saved waveform availability. The Ready times varied across the runs.

In a separate replay with a truncated cache, the Mac recorded the full waveform mount 11.17 ms after transport commit. The saved file reopened with the same 388,437 bins. The playing deck matched 262,144 stereo frames through one loop wrap.

## Verification

Four focused Mac Release tests passed across 15 cases. They cover later reuse of a repaired waveform, mismatched frame counts, a blocked cache write, changes to the export after verification and peer audio. The iOS SDK parsed the changed source.

Eight ordinary mounted loads with held and immediate Music replies restored 388,443 bins, 168 sections and eight cues. The playing deck matched 2,131,456 stereo frames with zero stream faults. The first changed headphone buffers took 30.04 to 56.13 ms. All eight missed the 16.67 ms limit.

`TestBuilds/r1590` retains the exact patch, executable digests, baseline failures and real-mix results. The repair applies to an exact export load that already decodes the full waveform. The early cue deadline, reported freeze, physical A10X response and eight-hour set remain open.

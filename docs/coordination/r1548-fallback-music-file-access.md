# R1548 · Isolate fallback Music file access

A fallback load opens a file lease after the provider returns its export. Catalogue writes and interrupted-export cleanup could delay that request. R1131 removed a similar wait from the direct decoder. [R1131](r1131-playback-access.md)

The fallback load now uses a playback file worker. That worker opens the lease, releases it and removes the temporary export. The load retains ownership of cleanup through success, cancellation and failure.

## Private fallback replay

Deck B plays a four-second loop of the authorised R1235 mix. Deck A loads the exact-length peer recording through the Music fallback provider. The probe waits for the provider to prepare the export before it starts the queue comparison.

One condition holds the general file worker for up to 1.5 seconds. The other encodes and atomically writes the actual 7,208-entry catalogue, as the app does during a refresh. The probe measures the time from provider release to the deck load request and Ready. It compares the playing deck with an independent render through one loop wrap.

| Worker condition | Request before | Request after | Ready before | Ready after |
| --- | ---: | ---: | ---: | ---: |
| Held worker | 1,502 to 1,504 ms | 0.377 to 0.458 ms | 1,991 to 2,034 ms | 455 to 501 ms |
| Catalogue write | 97 to 105 ms | 0.392 to 0.431 ms | 577 to 592 ms | 440 to 479 ms |

Each version ran twice in each condition. Both patched loads reached Ready while the general worker remained held. Both patched catalogue runs issued the load request while the write continued. The writes took 96 to 104 ms on the baseline and 79 to 97 ms on the candidate.

Each run removed its temporary export after loading. Across all eight runs, the playing deck matched 2,097,152 stereo frames and completed one loop wrap per run.

## Focused checks

Four Mac Release tests passed across five cases. They cover cancellation, interrupted-export cleanup and fallback loading with either background worker held. The changed Swift file parsed with the iOS SDK.

Eight mounted direct Music loads restored all 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,119,168 stereo frames with zero stream faults. All eight early cues exceeded 16.67 ms.

`TestBuilds/r1548` holds the exact patch, executable digests, queue probe and replay logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.

# R1579 · Reuse verification of a private Music export

[R1578](r1578-fallback-stream-timing.md) measured a second full-file check after the first waveform analysis. The check delayed the fallback stream by 1.55 to 1.77 seconds in the private Mac replay.

On a first load or a source replacement, the app can keep the verification from waveform analysis. The export must be a regular file with one directory entry inside the directory for that load. The app makes the export read-only and computes the full checksum through its open file descriptor.

The stream uses that result only when the saved audio identity and export match. The worker checks the file before and after opening the decoder. These checks include the file and device IDs, size and change times. A fresh export for an already prepared track still needs a full source check.

## First load from a private export

Both run orders used the 64-minute R1235 mix and the same 1.37 GB export. Each run started without a registration for the incoming mix. The looping peer used an independent stream for comparison. All replays ran on the Mac with network access denied.

| Measure | Control | Revised |
| --- | ---: | ---: |
| Export release to Ready, pair 1 | 5.44 s | 3.77 s |
| Export release to Ready, pair 2 | 5.23 s | 3.67 s |
| Asset worker time, both runs | 1.54 to 1.60 s | 5.41 to 7.47 ms |

Ready moved forward by 1.56 to 1.67 seconds. Each run reopened the same 388,437 waveform bins and its load event. The peer loop matched 1,071,616 stereo frames across four runs.

A separate warm reload used the saved registration and a fresh export. The worker verified the new export and the deck reached Ready in 1.56 seconds after export release. The peer loop matched another 262,144 stereo frames.

## Focused checks

The integrity cases replaced or edited an export after analysis. They kept the size and modification time the same. Playback rejected both changes. The checks also covered fallback cleanup, saved-waveform readback and the ordinary checks for fresh sources.

Nine focused Mac Release tests passed across 17 cases. A separate source replacement check rendered one second of nonzero peer audio in both playback modes and matched it against the reference. The iOS SDK parsed all ten changed Swift files.

Eight mounted loads restored all 388,443 saved waveform bins, 168 sections and eight cues. The looping deck matched 2,143,232 stereo frames with zero stream faults. The first changed headphone buffers arrived in 21.02 to 53.17 ms. All eight exceeded 16.67 ms.

`TestBuilds/r1579` retains the source patches, executable digests, replay logs and failed checks. The archived fixtures matched their digests. The physical A10X response, reported freeze and eight-hour set remain open.

# R1542 · Separate fallback Music loads from the analysis queue

The fallback Music load looks up the saved recording after it prepares a local source. This lookup waited on the serial worker that also prepared the analysis queue. Build 432 added the iPad coverage summary to that worker. A catalogue scan could therefore run ahead of an off-air load.

The fallback load now reads its immutable workspace snapshot on a separate worker. The coverage summary, analysis queue and analysis lookups share the analysis worker. The change uses the existing Music source lookup and load ownership checks.

## Coverage contention on the Mac

The Release probe used 7,208 saved Music entries and 6,036 workspace tracks. It submitted a lookup just as the existing analysis coverage calculation started. Sixteen pairs alternated the shared-worker and separate-worker runs.

| Lookup route | Wait before lookup | Started during coverage |
| --- | ---: | ---: |
| Shared worker | 2.35 to 2.68 s | 0 / 16 |
| Separate worker | 0.031 to 0.085 ms | 16 / 16 |

Both routes returned the same registered recording. On the separate worker the coverage calculation still took 2.38 to 2.70 seconds. The table measures queue wait at the start of an overlapping coverage calculation.

## Private fallback load

The authorised 64-minute mix played a four-second loop on Deck B. Deck A loaded the exact-length saved peer through the fallback provider while the analysis worker remained held. The fallback reached Ready before the probe released that worker.

The playing deck matched 20,992 stereo frames against an independent loop. The saved waveform retained 388,443 bins, 168 sections and eight cues. The long mix used the normal direct Music path. Its export differs from the saved frame count by 2,739 frames. The strict fallback check used the exact-length peer recording.

## Native load tests

The new test holds the analysis worker and verifies that a fallback load reaches Ready while the other deck plays. The existing ownership test now holds the load lookup itself. It still checks both Stop and replacement while the lookup waits.

The temporary-source test initially found two preparations on both the candidate and unmodified `main` at `46b8395b`. The load can complete before optional deck analysis finishes its own preparation. The test now checks one load, removal of its copy at Ready and removal of all copies after shutdown.

All eight focused Mac Release tests passed across nine cases. They cover load ownership, temporary files, fallback loading, analysis Resume and catalogue coverage. The iOS SDK parsed the changed Swift files.

## Direct Music replay

The mounted Mac replay loaded the private mix eight times. Four loads used an immediate reply and four waited 100 ms. The replay restored 388,443 waveform bins, 168 sections and eight cues in all eight loads. The playing deck matched 2,126,336 stereo frames with zero stream faults. All eight early cues still exceeded 16.67 ms.

`TestBuilds/r1542` holds the exact patch, executable digests, queue measurements, probe source and replay logs. The repository check reports the same ten historical archive links. The original freeze, physical A10X acceptance and eight-hour set remain open.

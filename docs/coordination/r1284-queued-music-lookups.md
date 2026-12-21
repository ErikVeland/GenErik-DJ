# R1284 · Cancel superseded Music lookups before they run

The iPad validates a Music download on a serial playback queue. Replacing a track cancelled the Swift task. A lookup that was already queued still queried Music, which could delay the latest selection.

Cancellation now releases a caller whose lookup is still queued. When the queue reaches that lookup, it skips the read. A synchronous query that has started can finish. Its cancelled caller discards the result. A live read performs the MediaPlayer checks for permission, identity and download availability.

## Private mix replay

The Mac test submitted four superseded selections and the retained 64-minute mix to the same serial lookup path. It gave each obsolete query a 50 ms service time. The test controlled when each request entered the queue. The real audio and catalogue came from the private transfer. A separate transport played the four-second peer loop as a sample reference.

The first load and repeat used the same files and settings in both versions. Each version ran first once with the browser expanded and once with it closed at the start of the burst. The old unit test path ran a queued read after cancellation. The old mix replay ran all five reads and failed the superseded lookup check on each load.

| Mac measure across eight loads per version | Before | After |
| --- | ---: | ---: |
| Superseded reads executed | 32 | 0 |
| Selection to source reply | 214.84 to 225.25 ms | 3.74 to 7.07 ms |
| Selection to transport commit | 251.57 to 269.19 ms | 35.53 to 39.85 ms |

All 16 loads committed the retained recording. They matched 438,784 stereo master frames with their peer loop references. The offline renderer reported zero missing frames, read misses and I/O errors. Six focused tests and four loads on the existing retained path passed with the fix. The tests checked cancellation both before and after the read started.

These Mac timings include the imposed delay on obsolete reads. The iPad Music service, physical touch response, the reported 13-second freeze and the eight-hour set remain open. The repository check reported the same ten broken links in the historical TDJ1 references.

`TestBuilds/r1284` holds the source and baseline patches, fixture and binary digests, failed checks, paired timings and audio results.

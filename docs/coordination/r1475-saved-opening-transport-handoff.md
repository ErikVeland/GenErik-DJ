# R1475 · Keep the saved waveform opening through transport handoff

R1474 showed the saved detail while the Music source and overview index prepared. When the transport load started, the pending view released those bins. The loaded detail could then fall back to the shorter decoder preview until the full waveform arrived.

The transport load checks the verified source and saved analysis. If they match and the playhead starts at frame zero, it takes the saved bins from the pending view. The loaded detail keeps the opening until the complete waveform arrives. The overview uses its existing decoder preview while it waits. Touch contacts wait for transport acceptance.

## Private mix with the overview index held

The offline Mac replay held the Music reply and overview index for the saved R1235 mix. It then released the Music reply and held the transport load before acceptance. The handoff kept the same 128 detail bins and timing. The opening renderer produced the same pixels on both sides of the handoff with the same viewport and overlays. The overview still used 50 decoder bins.

Transport accepted the track at frame zero. The detail kept the opening until the overview worker returned. Both views then had all 388,443 saved bins. The opening and full waveforms matched across all 1,024 detail columns. On a black background, the full render differed by one colour level in 246 of 204,800 pixels.

The overview matched all 1,024 reference ranges on a warm load, after track replacement and after index eviction.

The reference kept the other deck playing its four-second loop. The replay matched 786,432 stereo frames across four checkpoints with zero streaming faults. Five focused Mac tests passed across 12 cases. They include source replacement, cancellation, saved timing, browser dismissal and the new transport handoff. The iOS SDK parsed the four changed application files.

## Mounted browser comparison

The control uses source `79330606`. Each run takes 448 catalogue steps and loads the private mix four times from the mounted Load slider. The peer plays a four-second loop. The headphone cue falls due 4 ms after selection. The buffer stays at 512 frames and the cue limit stays at 16.67 ms.

Each cell shows control followed by the change in milliseconds. Display gaps overlap the time from selection through transport commit.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open Songs, control first | 45.91 → 47.70 | 39.22 → 44.02 | 91.41 → 113.87 | 47.20 → 52.16 | 46.03 → 40.15 |
| Partly open Songs, change first | 41.85 → 41.87 | 54.76 → 49.25 | 98.39 → 97.44 | 49.00 → 42.68 | 58.81 → 49.08 |
| Expanded native playlist, control first | 29.50 → 42.65 | 44.93 → 44.17 | 78.70 → 94.51 | 30.37 → 41.82 | 44.64 → 47.54 |
| Expanded native playlist, change first | 45.56 → 52.91 | 47.43 → 45.77 | 90.90 → 96.86 | 47.69 → 54.93 | 47.74 → 48.23 |

The first cue took longer in three of four pairs. The transport task also started later in those pairs. The rounded stage times show no more than 1 ms from prior load settlement to deck publication. All 32 cues missed the 16.67 ms deadline. All 32 loads restored the saved mix. The peer matched 8,446,464 stereo frames with zero streaming faults.

A separate four-load replay sent contacts to the detail and overview before transport acceptance. The contacts kept the outgoing playhead in place. The peer matched another 1,059,328 stereo frames.

The reported freeze, physical A10X response and eight-hour set remain open. `TestBuilds/r1475` holds the source patch, executable digests and replay logs, including the initial failed checks.

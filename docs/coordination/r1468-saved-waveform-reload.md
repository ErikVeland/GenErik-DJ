# R1468 · Reuse the saved waveform after a track swap

When a deck switches tracks, it releases the previous waveform. The shared drawing cache can still have every bin. Previously, returning to that track started a new read of the saved waveform file.

The load can now share the complete bins from the drawing cache. It checks the saved waveform reference, audio identity, analysis version and full bin count. It also checks the fingerprint for native previews. It uses the existing file read if the exact index is absent. The deck still waits for the audio source before it accepts waveform touches.

## Private Music replay

The offline Mac replay used the 64-minute R1235 mix. A four-second loop played on the peer deck. The replay opened the mix and replaced it with a different recording. It removed the saved waveform file from a temporary workspace copy. Then it selected the mix again with the Music source held.

The return showed all 388,443 bins immediately and matched all 1,024 overview ranges. It started no waveform read. The deck kept the saved waveform and timing at frame zero after the source opened. With the index evicted, the same return started with zero bins. The file read then restored all 1,024 ranges.

The first unpaced run diverged at a streaming block boundary. The recheck rendered 512-frame buffers at 48 kHz playback cadence. The peer loop matched 393,216 stereo frames across the held and accepted checks. Both streams reported zero read misses, missing frames and I/O errors.

The first version added the saved-file checks to the drawing key. The worst repeat display gap grew in all four pairs. The revised cache checks that information only when a Music load asks to reuse the saved bins. The revised swap reproduced the full overview and the exact peer loop.

Eight focused Mac tests passed across ten cases. The existing preview handoff test failed at the same assertion on both source revisions. It looked for the committed track while it held the transport task.

The iOS SDK parsed the changed source. Local evidence under `TestBuilds/r1468` includes both versions, the unpaced result, source patches and executable digests.

## Mounted browser comparison

The control uses R1466 application source (`a36e3612`). Each process walked 448 catalogue steps, then used the Load slider for one first load and three repeats. The peer used the same four-second loop. The headphone cue fell due 4 ms after selection. The test kept the 512-frame buffer and the 16.67 ms limit.

Each cell shows control followed by trial in milliseconds. The display gaps overlap selection through transport commit.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | 47.72 → 37.75 | 48.49 → 46.95 | 93.94 → 82.40 | 47.87 → 37.66 | 47.39 → 47.85 |
| Partly open, trial first | 39.67 → 38.71 | 46.55 → 45.95 | 93.07 → 84.72 | 46.42 → 41.24 | 46.70 → 50.34 |
| Expanded, control first | 25.00 → 32.72 | 30.33 → 25.01 | 82.01 → 85.97 | 34.91 → 29.71 | 27.53 → 32.63 |
| Expanded, trial first | 22.41 → 29.28 | 24.57 → 30.06 | 74.03 → 92.42 | 31.87 → 32.15 | 31.01 → 34.32 |

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 8,404,480 stereo frames with zero streaming faults.

The partly open browser showed the first full waveform 8 to 12 ms sooner. The expanded browser took longer in both first loads. The worst repeat headphone buffer took longer in every pair. All 32 headphone buffers missed the limit.

Keep the immediate saved waveform after a track swap. Expanded handoff timing, the early cue deadline, the reported freeze and physical A10X response remain open.

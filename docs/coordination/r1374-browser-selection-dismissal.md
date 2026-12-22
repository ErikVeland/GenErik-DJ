# R1374 Keep newer browser selections when a deck load finishes

A load can wait for Music while the library stays open. If the DJ selects another song during that wait, the older load can finish and dismiss the browser. The existing check tracks a new browser presentation and a change in visibility. A new highlight within the same presentation can still be cleared.

The change adds the browser selection revision to the existing dismissal check. Each new highlight advances the revision. Returning to the original row also invalidates the earlier dismissal. A repeated assignment of the current highlight does not affect it.

The deck can still finish loading and use its queued Play request. The browser keeps the newer highlight when the older load no longer owns dismissal.

## Focused Mac checks

Both baseline tests closed the browser, cleared the highlight and sent a dismissal event. One moved to a different song and one moved away and returned to the original song. The revised code kept the browser open in both cases. The requested track still loaded, played its queued start and produced audio.

Nine focused Mac tests passed across 11 cases. They also verified that an unchanged highlight can dismiss once, that a reopened browser stays open, and that a normal dismissal restores both deck headers. The iOS SDK parsed both changed application files.

## Private mix replay

Each Mac process walked 448 catalogue steps before loading the private 64-minute mix. The other deck played a four-second loop. Each process measured one first load and three repeats. The expanded browser used the highlighted song's load command. The closed browser used the direct Music load command.

One baseline repeat with a highlighted-row cue due at 36 ms committed transport at 35.55 ms. The cue fell due at 35.97 ms and failed the existing check for input before commit. The matched highlighted-row pair used 28 ms to reach that interval. Both 36 ms highlighted-row logs remain in the evidence. The closed-browser pair kept its 36 ms setting.

| Route and cue time | Late cues, baseline | Late cues, revised | Worst headphone response, baseline | Worst headphone response, revised |
| --- | ---: | ---: | ---: | ---: |
| Highlighted row, 4 ms | 8/8 | 8/8 | 34.89 ms | 33.28 ms |
| Highlighted row, 28 ms | 3/8 | 4/8 | 26.07 ms | 21.25 ms |
| Browser closed, 4 ms | 4/4 | 4/4 | 29.20 ms | 31.49 ms |
| Browser closed, 36 ms | 2/8 | 2/8 | 26.42 ms | 25.15 ms |

The highlighted-row first headphone buffer at 4 ms took about 5 ms longer in both run orders. Native submission changed direction and differed by up to 1.22 ms. The renderer completed one more buffer before submission in the first pair. The first buffer after the deadline started 4.51 ms later in the reversed pair. The first cue differences at 28 and 36 ms changed direction when the run order reversed. Cue acceptance stays open.

All 56 matched loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The master matched 13,337,088 stereo frames against the independent peer render. Both versions sampled a peak of 96 MiB of PCM and reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1374` holds the failed baseline checks, the tested source patch and binaries, and the replay logs. The reported freeze, physical A10X response and eight-hour set remain open.

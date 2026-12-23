# R1472 · Skip new browser artwork prefetch during playback

The browser asks for nearby cover art as rows come into view. It previously built the cover sources for up to 24 entries before it checked for playback or a pending load. That work ran on the scroll path even when the request could only wait.

The first trial deferred source construction and kept a copy of the latest 24 entries. It delayed the first headphone buffer in all four paired runs. The delay grew by 3.33 to 20.76 ms. All 32 loads kept the playing deck sample-exact. The local evidence retains this trial separately.

The revised change checks for an active deck before it builds a new prefetch window. It also uses the existing idle check for recording, loading and other protected work. A window queued while idle retains its existing cancellation rules. Visible covers continue to use the normal thumbnail path.

## Checks

The focused test opens the browser while an import holds the idle gate. It verifies that the first request stays out of the queue. The next request queues after the gate clears. Closing the browser cancels it.

Five focused Release Mac tests passed across eight cases. The iOS SDK parsed the changed source.

## Private mix replay

The control uses application source `81e0849a`. Each Mac run walks 448 catalogue steps and loads the 64-minute mix four times. The playing deck keeps its four-second loop. The replay uses a mounted Load slider and a headphone cue due 4 ms after selection. The cue limit stays at 16.67 ms.

The partly open replay uses Songs. The expanded replay uses the saved playlist and the native Mac catalogue. Each route runs both versions first once.

Each cell gives the control followed by the change in milliseconds. The display columns use intervals that overlap selection through transport commit.

| Browser and order | Worst scroll gap | First display gap | Worst repeat display gap | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open Songs, control first | 34.37 → 32.12 | 40.63 → 40.05 | 38.76 → 47.02 | 49.50 → 39.12 | 45.12 → 53.19 |
| Partly open Songs, change first | 32.63 → 36.61 | 45.77 → 36.71 | 52.82 → 53.26 | 42.42 → 34.26 | 48.06 → 52.99 |
| Expanded native playlist, control first | 58.70 → 32.82 | 40.71 → 44.69 | 46.88 → 50.49 | 44.32 → 42.06 | 50.84 → 48.75 |
| Expanded native playlist, change first | 29.70 → 28.90 | 46.27 → 49.16 | 50.35 → 50.26 | 48.38 → 55.95 | 50.93 → 50.73 |

The first Songs cue arrived 8 to 11 ms sooner in both pairs. Its slowest repeat took 5 to 8 ms longer. The first native playlist cue changed direction between run orders. All 32 cues exceeded 16.67 ms and reached the first available native render block after acceptance.

All 32 loads restored the exact audio, 388,443 bins, 168 sections and eight cues. The peer loop matched 8,439,296 stereo frames with zero streaming faults. Keep the idle check that removes speculative work from active playback. The replay shows mixed timing. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1472` holds both trial patches, executable digests and replay logs. The `idle-only` directory contains the final comparison.

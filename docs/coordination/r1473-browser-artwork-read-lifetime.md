# R1473 · Stop queued cover reads when the browser closes

The browser retains its rows below the deck workspace. Their thumbnail tasks could keep queued image reads alive after dismissal. Each browser opening now grants its own read permission. Closing the browser revokes that permission in one step.

The artwork worker checks that a caller still needs the cover before it starts a read or follow-up decode. An operation that already started can finish. A deck can share the same pending cover and keep the read active. The browser waits for its next opening before it retries a revoked request. Visible browser covers use the cache and can load during playback.

## Held artwork queue

A Mac test holds one decode on the artwork worker. It queues covers for two retained browser rows while the worker waits. The test requests the second cover from the deck path and closes the browser. The decoder uses a 4,082,017-byte embedded cover from the private music files. The deck gets its cover with one decode. The browser-only cover waits until the browser opens again.

Eight focused Release Mac tests passed across 11 cases. They cover the held queue, cache reuse, cancelled waiters, background decoding and browser load dismissal. The iOS SDK parsed the changed source.

## Private mix replay

The control uses application source `8877a916`. Each Mac run walks 448 catalogue steps and loads the 64-minute mix four times. The playing deck keeps its four-second loop. The replay uses a mounted Load slider and a headphone cue due 4 ms after selection. The cue limit stays at 16.67 ms.

The partly open replay uses Songs. The expanded replay uses the saved playlist and the native Mac catalogue. Each route runs both versions first once.

Each cell gives the control followed by the change in milliseconds. The display columns use intervals that overlap selection through transport commit.

| Browser and order | Worst scroll gap | First display gap | Worst repeat display gap | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open Songs, control first | 39.15 → 35.17 | 48.46 → 44.02 | 48.18 → 49.11 | 52.91 → 42.08 | 49.28 → 50.46 |
| Partly open Songs, change first | 33.95 → 31.97 | 40.07 → 49.93 | 44.73 → 49.43 | 43.01 → 50.38 | 46.19 → 51.73 |
| Expanded native playlist, control first | 49.93 → 28.14 | 39.05 → 48.23 | 43.59 → 49.63 | 51.43 → 46.45 | 48.48 → 46.18 |
| Expanded native playlist, change first | 28.19 → 31.90 | 42.67 → 39.83 | 42.96 → 40.55 | 40.67 → 45.06 | 46.90 → 45.71 |

First cue timing changed direction with run order. The slowest repeat cue took longer in Songs and arrived sooner in the native playlist. All 32 cues exceeded 16.67 ms. Each cue reached the first available native render block after acceptance.

All 32 loads restored the exact audio, 388,443 bins, 168 sections and eight cues. The peer loop matched 8,446,976 stereo frames with zero streaming faults. Both replay paths released their session and playback controller at shutdown.

Keep the browser read permission to avoid queued cover work for hidden rows. The reported freeze and physical A10X response remain open. `TestBuilds/r1473` holds the source patch, fixture and executable digests, and replay logs.

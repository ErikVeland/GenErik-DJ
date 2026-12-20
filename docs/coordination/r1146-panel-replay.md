# R1146 · Callback intervals during the 64-minute mix load

The [previous replay](r1145-library-priority.md) animated the browser on the Mac. With a deck playing, the iPad already skips this animation and keeps the deck layout. The Mac replay can now use that same panel policy. It checks that the control display shows active playback before it opens the window. The app keeps its existing behaviour on both platforms.

The test continues to measure main queue callbacks from selection to transport commit. It also measures intervals that end after commit, up to the return from `flushWrites()`. It keeps an interval that spans commit intact. A separate test covers the interval across commit, a final interval without a callback and events outside the measurement window.

## Matched comparison

The offscreen window used the same [catalogue, 64-minute mix and peer loop](r1142-library-replay.md) throughout. Each run included two new registrations and 18 repeats. The first and last runs used normal Mac animation. Both middle runs used the tablet policy.

| Time in ms | Mac policy, 40 selections | Tablet policy, 40 selections |
| --- | ---: | ---: |
| Median first layout | 27.44 | 13.23 |
| Worst interval up to commit | 47.26 | 24.77 |
| Worst interval ending after commit | 24.94 | 22.22 |
| Worst pending mount | 11 | 10 |
| Worst first transport commit | 130.40 | 75.08 |
| Worst repeat transport commit | 108.67 | 52.66 |

## Longer run with the tablet policy

The two new registrations took 17 and 16 ms. Transport committed 78.05 and 70.62 ms after selection. The 238 repeats took at most 60.55 ms to commit. The stage log drops fractions of a millisecond. It recorded maxima of 13 ms for pending mount, 1 ms for decoder readiness and 9 ms for preview readiness.

| Longest callback interval per selection | Median | 95th percentile | Maximum |
| --- | ---: | ---: | ---: |
| Up to transport commit | 19.13 ms | 21.87 ms | 35.07 ms |
| Ending after commit | 14.39 ms | 18.28 ms | 23.90 ms |

The worst interval began at selection in 219 of 240 loads. At index 159, the preview was ready at 9 ms. The pending view mounted at 11 ms. Layout returned at 15.54 ms. The main actor received the opening at 35 ms. The trace leaves about 20 ms between layout and that callback unexplained.

The longest wait for outstanding writes occurred at index 61. It lasted 54.84 ms. The worst callback interval ending after commit on that load was 14.44 ms. A wait for writes can overlap main queue work.

All five runs matched the file openings, kept the peer loop and released the stream buffers. The offline renderer reported no missing frames, read misses or I/O errors. Three focused tests passed. Check the actual A10X display intervals, visible response to touch, time to playable and external sound after the hold. The Mac window has no physical display link.

## Local evidence

Set `TDJ_MIX_REPLAY_TABLET=1` with `TDJ_MIX_REPLAY_WINDOW=1` to use the tablet policy in the Mac test. The default remains the Mac policy. See `TestBuilds/r1146` for the source revision, patches, `policy.log`, `mac1.log`, `tablet1.log`, `tablet2.log`, `mac2.log`, `paired.txt`, `tablet240.log` and `sustained.txt`.

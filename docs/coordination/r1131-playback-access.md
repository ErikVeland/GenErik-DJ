# R1131 · Catalogue work delayed audio source access

A [Mac replay](r1130-pending-width.md) recorded 90 ms between source resolution and decoder start. The source waited for a serial background queue that also reads, decodes and saves the Music catalogue. The trace did not record the specific work ahead of that request.

The controlled test held the file queue while deck A played. Deck B requested a local track. The test released the queue when the load completed, with a three-second timeout to prevent a deadlock.

| Observation | Original | Revised |
| --- | ---: | ---: |
| Source resolution to decoder start with queue held | 3,153 ms | 0.012 ms |
| Deck ready before the test released the queue | No | Yes |
| Worst wait at this step in 16 ordinary mix loads | 12 ms | 1 ms |
| Worst repeat transport commit | 120 ms | 114 ms |
| Worst new registration transport commit | 126 ms | 132 ms |
| Worst selection to first Mac layout | 29.66 ms | 33.31 ms |

The decoder now starts security-scoped access only for file URLs. Its existing lease stops access and runs cleanup when the decoder releases the source, including a failed open. The new `sourceAccessStart` stage records the executor handoff before file access. The controlled test verified that both access and decoder start ran off the main thread.

The 13 focused Mac tests passed. The mix replay used the normal Mac policy and an offline loop. It had zero missing frames, read misses and I/O errors. Startup and layout times varied. A blocked catalogue queue can delay readiness, but the test did not reproduce a frozen display. After the hold, measure the same stages, display gaps, touch response and audible output on the A10X.

The private evidence is in `TestBuilds/r1131/before.log`, `after.log` and `TestBuilds/r1130/production.log`.

Three more held-queue runs in `check-1.log` through `check-3.log` measured 0.012, 0.010 and 0.016 ms. All three also passed the failed-open cleanup test.

# R1193 · Use the saved arrangement when the page request fails

The [earlier recovery](r1189-paired-replies.md) needed a successful request after the waveform repair. An empty reply worked. A connection failure left the same local file pending. The four tests covered versions 6 and 8, with and without an original from the earlier run. All four reproduced the delay.

## Keep the same page

After a failed request, the reader can use a saved reply for a track on the current page. The track must already have deep rhythm analysis. The reader checks the audio identity again and aligns the sections to the local grid. It still requires a recovery copy before replacing an arrangement. All file reads and alignment stay on the file queue.

The page position stays unchanged. The next network request waits at least five minutes. Cancellation, a change of scope, a deck load or disabled sharing still stops the work.

This change does not scan later pages during an outage. It cannot recover a reply the Mac or iPad never received. The remote request can still take time to fail.

## Check the repair

The four offline cases now pass. The tests also start a deck load or disable sharing during the request. In both cases the app leaves the pending file and the previous sections in place. On the idle retry it restores the sections and keeps the previous arrangement and waveform in the recovery archive.

The Mac verified 80 waveform files and replayed the saved 152 recordings. After repair, the test set the page position to item 99, Music Box (Remix). It forced the network request to fail. The app cleared the pending file and retained the position. After an empty retry, the reopened recording had 15 aligned sections and eight suggested cues.

Both reply orders matched the earlier result for every recording. The Mac reopened 1,838 sections and 1,156 suggestions across 152 recordings. Only 70 recordings had no flags. The earlier test still lacks 72 waveforms. It also has 72 older arrangements, 14 missing keys and nine missing grids. These groups overlap.

The [138 crate recordings](r1172-crate-preparation.md) and [48 historical registrations](r1192-final-mix.md) also matched their earlier results in both orders. These tests include simulated registrations. They cannot verify current iPad coverage.

## Evidence

The private files in `TestBuilds/r1193` use `8bfdf631` and the patches beside the logs. See `before.log`, `local.log` and `testFixture.log`. Eight interface tests and 11 core tests passed. The six storage tests used `testFixture.patch`. See `run-split.log`, `run-joint.log`, `run-check.csv` and the four crate and historical comparisons.

The Mac test accepts `TDJ_POOL_REPAIR_OFFLINE=1` with the waveform repair fixture and sections first. It uses a local request stub. No request went to the public pool or the iPad. Check actual adoption and offline access after the hold.

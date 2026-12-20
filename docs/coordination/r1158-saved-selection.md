# R1158 · Saved track selection and local Music copies

## Two paths to the same recording

Selecting a Music row can start the audio reader while SwiftUI lays out the deck. Selecting a saved track used a placeholder with no local URL. The loader waited for the library queue to search the catalogue. The first request to the provider ran on the main actor. The library stayed open even for a downloaded mix.

The second failure involved two linked Music sources. If an unavailable row came before the downloaded copy of the original source, the revision check stopped at the unavailable row. This prevented reuse of a valid registration. The new test reproduced that result before and after saving the catalogue. This case does not explain the unregistered entries in the saved audit. Each Music ID there was unique.

The loader now uses the [download index](r1155-pool-playlists.md) to select the first local copy in catalogue order. Providers that support concurrent opening can start at selection. Recall still checks the saved track ID and can wait for a refresh if the download is absent. The preview and linked source checks use the same local lookup. Both revision checks and the opening fingerprint still apply. The public pool continues to require the full audio identity.

## Saved library

The comparison used 6,036 recordings and 7,208 Music rows. Of those recordings, 151 had multiple Music sources. Both methods returned the same 5,973 local items and the same 63 misses. The old search took 6,373 and 6,276 ms for the full library. The indexed lookup took 9.33 and 7.06 ms. This test covered file selection only.

All 21 focused checks passed. The private [catalogue replay](r1153-saved-aac.md) still accepted 1,522 rhythm results and 1,728 arrangements with cue suggestions for playlists. With all downloads, it accepted 1,523 rhythm results and 1,774 arrangements with suggestions. The replay did not change the device settings or publish any data.

## Two routes into the mix replay

Set `TDJ_MIX_REPLAY_SAVED_IDS=1` in the [local window replay](r1157-play-feedback.md) to select by saved ID after initial registration. This adds two Music rows to the disposable catalogue. Each run started with the same saved library and two new registrations. The table covers the next 38 selections. The other deck kept its emergency loop.

The original saved route failed the pending deck check on every repeat. Its waveform mounted behind the library. The library closed on the first layout in both changed runs. The test reports elapsed whole milliseconds for provider and decoder stages. An entry of zero means less than 1 ms.

| Median / worst in ms | Saved ID before | Saved ID after | Music row after |
| --- | ---: | ---: | ---: |
| Provider request | 18 / 21 | 0 / 0 | 0 / 1 |
| Decoder ready | 20 / 23 | 1 / 1 | 1 / 2 |
| Preview ready | 27 / 32 | 12.5 / 14 | 13 / 14 |
| First layout | 11.00 / 12.75 | 14.76 / 20.43 | 15.47 / 18.26 |
| Scheduled cue to SwiftUI | 9.36 / 11.40 | 23.28 / 29.30 | 23.89 / 28.77 |
| Main queue interval through commit | 24.08 / 27.60 | 20.22 / 25.92 | 21.07 / 24.11 |
| Interval ending after commit | 9.48 / 14.20 | 10.30 / 15.96 | 10.39 / 17.05 |
| Transport commit | 55.29 / 61.78 | 46.31 / 52.18 | 46.46 / 52.23 |

The saved route opened audio sooner. Closing the library during selection moved work into the first layout. The scheduled cue took longer to reach SwiftUI. The old run also logged 38 failed assertions during measurement. The timing comparison includes that overhead. The next check must reduce this delay while keeping the pending deck visible.

## Longer replay

The next 120 selections included two new registrations. All 118 saved repeats requested audio in less than 1 ms. The slowest transport commit took 70.70 ms for a new registration and 52.00 ms for a repeat. The worst pending mount took 15 ms. The worst scheduled cue took 22.29 ms to handle and 30.49 ms to reach SwiftUI.

The worst main queue interval measured 25.79 ms through commit and 17.90 ms after commit. The longest interval began at selection on 114 of 120 loads. All 120 cues reached SwiftUI before transport commit. All openings matched. The peer loop and its queued Play state stayed intact. The renderer reported no missing frames, read misses or I/O errors. It released its 64 MiB of stream buffers.

The Mac measures a view mount and a scheduled callback. After Erik returns, check actual touch response, visible updates on both displays, first playable audio and uninterrupted output on the A10X. The 13.23-second freeze and eight-hour performance need separate verification.

See `TestBuilds/r1158` for the source revisions and patches. The first test compile is in `red.log`. The two failing tests are in `redChecks.log`. See `checks.log`, `downloads.log`, `before.txt`, `after.txt`, `saved120.txt`, `repeats120.txt` and the two pool logs for the comparisons.

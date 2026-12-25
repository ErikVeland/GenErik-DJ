# R1654 · Prepare catalogue text keys once per sort

[R1649](r1649-large-catalogue-dismissal.md) measured a 2.36–2.53 second wait for the playlist picker with 103,277 Songs rows. The picker repeated the catalogue title sort while the pane asked for a playlist.

[R1650](r1650-playlist-picker-rows.md) reused the Songs rows and index. It opened the picker faster and recorded longer repeat Cue and handoff times. This change prepares each collation key once inside the existing sort. It uses the same Foundation comparison and preserves source order for equal keys in either direction.

## Check the row order

An offline Mac Release probe compared title, artist and album in both sort directions. It checked all 103,277 row positions against the existing projection. Each sequence ran in both orders.

| Key | Compare through each row | Prepare the keys once |
| --- | ---: | ---: |
| Title | 602–680 ms | 491–539 ms |
| Artist | 528–648 ms | 414–458 ms |
| Album | 472–513 ms | 370–386 ms |

All 12 comparisons of the prepared keys matched. Nine focused Mac Release tests passed. The iOS SDK parsed the changed source.

## Check through Load

The offline Mac replay walks 448 catalogue steps before it opens Playlists. It selects the same row in the 208-entry playlist and loads the private R1235 mix once and then three more times. The peer plays the same four-second loop.

The 103,277-row fixture uses both browser heights and both build orders. Music holds its reply for 100 ms. The replay keeps 512-frame blocks and the 16.67 ms Cue limit.

| Stage | Control | Candidate |
| --- | ---: | ---: |
| Mount Songs | 2,057–2,606 ms | 1,886–2,186 ms |
| Open Playlists | 2,516–2,686 ms | 1,910–2,226 ms |
| Mount the selected playlist | 638–675 ms | 655–722 ms |

Songs opened 172–560 ms sooner in the paired runs. Playlists opened 290–702 ms sooner. The selected playlist took longer in three of four pairs.

Values below give candidate minus control in milliseconds. Each cell gives the first load and the slowest of its three repeats.

| Browser and order | First changed Cue buffer | Longest display interval | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | −17.66 / +0.57 | −7.34 / +6.50 | −4.02 / −8.00 | −3.23 / −4.62 |
| Partly open, candidate first | −3.77 / +0.19 | +2.24 / +9.12 | −0.90 / +7.13 | +7.94 / +7.09 |
| Expanded, control first | −3.34 / +4.06 | −3.43 / +10.55 | +6.38 / +1.48 | +6.15 / +8.85 |
| Expanded, candidate first | −6.56 / −3.01 | −7.82 / −2.58 | +4.70 / +0.54 | +4.42 / −1.74 |

## Where the delay remains

Both partly open runs had a longer worst repeat display interval. Its part after selection grew by 6.34 ms with the control first and 3.43 ms with the candidate first. Both intervals ended before Music replied. The first full waveform also took longer in both expanded pairs.

The replay restores the selected playlist in playlist order. That request takes the unsorted path in both builds. The earlier sort saving and the later delay occurred at different stages. The replay leaves the cause of the additional display wait open.

Archive the candidate. Use the isolated close to study work between dismissal and first layout. It reproduces a late Cue while the incoming deck stays idle. [R1639](r1639-isolated-browser-dismissal.md)

All 32 loads missed the Cue limit and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 10,510,848 stereo frames with zero stream faults. All 769 checked headphone buffers matched after the fade.

`TestBuilds/r1654` holds the probe, exact candidate patch, binary digests and paired replay logs. The application control matches `f73dd0ca` under `Replica`. The reported freeze, physical A10X response and eight-hour set remain open.

# R1384 Publish the Music preview once while audio opens

Music registration can leave waveform bins in memory while the library saves the track. A new load published the preview at selection. The hydration task then returned the same bins and published the preview again.

The load now starts a waveform read only when it has a saved reference and needs bins. A complete preview in memory can still dismiss the browser on its scheduled turn. The load publishes the bins when a saved waveform read finishes. Source verification still takes place when Music opens the audio.

The Mac regression holds the audio reply after the first publication. One preview shows the opening of a 16-second file. The other shows the complete quarter-second clip. The control published both previews again. Each repeat reached the waveform observer on the deck.

The revised load publishes each preview once. The complete preview dismisses the browser while the reply waits. The opening preview keeps the browser open until Music opens the file. Both tests finish with the selected recording on the deck.

Seven focused Mac tests passed across 12 cases. They also cover saved waveform reads, replacement recordings, a newer browser highlight and peer playback. The iOS SDK parsed the changed source.

## Private mix replay

The Mac loads the private R1235 64-minute mix against a four-second peer loop. Each process walks 448 catalogue steps before the first load and three repeats. Both builds run in both orders with the browser closed or partly open.

The replay checks the headphone cue due 4 ms after selection and 5 ms after the deck load request. It uses a 512-frame buffer and the existing 16.67 ms limit.

The Release control uses the R1381 executable. Its source under `Replica` matches `c4b6e093`. The replay checks the executable and private fixture digests before loading audio.

The first comparison covers 64 loads. Each cell lists the control followed by the revised load. Times measure the wait from the cue deadline to the end of the first changed headphone buffer.

| Browser and cue schedule | Worst first cue | Worst repeat cue | Late cues |
| --- | ---: | ---: | ---: |
| Closed, 4 ms after selection | 28.72 → 23.28 ms | 31.78 → 31.69 ms | 8/8 → 8/8 |
| Partly open, 4 ms after selection | 43.69 → 40.67 ms | 51.52 → 51.57 ms | 8/8 → 8/8 |
| Closed, 5 ms after deck request | 33.44 → 27.67 ms | 23.54 → 24.34 ms | 6/8 → 6/8 |
| Partly open, 5 ms after deck request | 23.55 → 25.52 ms | 16.36 → 17.34 ms | 2/8 → 3/8 |

One extra repeat missed the limit in the partly open deck-request pair. It reached the native queue in 7.47 ms. Its control took 7.80 ms. The software headphone buffer took 17.34 ms on the revised load and 9.64 ms on the control.

The recheck repeats the partly open deck-request pair in both orders. The control missed five of eight cues. The revised load missed two of eight. The revised load met the limit on all six repeats. First cues still missed the limit in both builds.

All 80 loads kept the exact audio opening, 388,443 visible waveform bins, 168 sections and eight cues. The peer loop matched 19,168,256 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

Keep the single preview publication. It removes the duplicate deck update in both held-source cases. The Mac replay still shows late cue responses. The reported freeze and A10X acceptance remain open.

`TestBuilds/r1384` holds the source patch, executable and fixture digests, test logs and replay data. It also has the initial fixture-length and decoder failures.

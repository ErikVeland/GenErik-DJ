# R1441 · Run the tablet waveform renderer in the Mac replay

[R1440](r1440-sustained-clocked-replay.md) used the tablet workspace layout with the stationary Mac detail waveform. The iPad detail waveform follows a display clock and moves prepared raster strips. That work could affect browser dismissal and the handoff to the loaded waveform.

The private Mac replay can now run the same scrolling waveform view, raster cache, strip positions and frame client. An AppKit view presents the shared raster layers. The replay supplies a software frame clock at a target of 120 Hz. Both comparison modes use that clock. The ordinary Mac app uses the stationary waveform.

The replay checks that the playing deck has a prepared raster before selection and receives frame callbacks. After handoff, both decks must have prepared rasters. The stationary comparison must have zero raster surfaces. The existing source, waveform coverage, cue timing and exact peer audio checks still apply.

## Keep catalogue refresh outside the replay

The first version marked the entire offscreen scene active. Both renderer modes then ran catalogue reconciliation and failed the saved library count check. The saved catalogue has available sources for 5,973 of the 6,036 recordings in the replay workspace. The other 63 had no matching catalogue source or copied managed audio. The archived control passed with the original scene state.

The replay now enables motion at the waveform view. The offscreen scene keeps its normal lifecycle. The failed logs and their executable remain in `TestBuilds/r1441`.

## Compare the two renderers

Each process walks 448 catalogue steps and loads the 64-minute mix four times. The peer keeps its four-second loop. Each browser position runs both renderers in both orders. The Music reply is immediate and the cue falls due 4 ms after selection. The existing 512-frame audio buffer and 16.67 ms limit apply.

Set `TDJ_MIX_REPLAY_WAVEFORM_RENDERER` to `stationary` or `scrolling` in the private replay settings. Both modes require the clocked audio replay and tablet workspace.

The table shows stationary then scrolling in each pair. Callback and waveform times start at selection. The headphone buffer uses the cue deadline.

| Browser and run order | First callback | First full waveform | First changed headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Partly open, stationary first | 30.10 to 23.88 ms | 66.67 to 58.78 ms | 35.57 to 20.04 ms | 34.81 to 43.99 ms |
| Partly open, scrolling first | 34.54 to 38.77 ms | 69.78 to 78.62 ms | 31.41 to 44.18 ms | 51.60 to 39.18 ms |
| Closed, scrolling first | 31.15 to 28.58 ms | 71.95 to 70.95 ms | 30.82 to 26.99 ms | 39.12 to 32.00 ms |
| Closed, stationary first | 27.89 to 29.27 ms | 68.36 to 75.81 ms | 27.46 to 28.50 ms | 29.01 to 28.05 ms |

All 32 paired loads missed the early headphone cue limit. The first-load timing differences changed direction between the two run orders for each browser position. The scrolling runs recorded 1,648 to 1,670 peer waveform frame intervals each. The longest software frame interval in the paired runs was 57.47 ms. The measurements include the catalogue walk.

All 32 paired loads and the corrected smoke load opened the exact mix. Each restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,772,096 stereo frames with zero read misses, missing frames or I/O errors. Each of these runs also kept the full saved library.

Six focused Mac tests passed across ten cases. The iOS SDK parsed the changed source. The software clock and AppKit presentation exercise the shared renderer. The reported freeze, physical A10X cadence and eight-hour set remain open.

The raster cache key includes tile height. A height change sends the detail waveform through its fallback until the new strips are ready. The scrolling replay can now exercise that path during browser dismissal.

The evidence folder `TestBuilds/r1441` holds the source patch, binary digests, fixture checks, settings and replay results.

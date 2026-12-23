# R1430 · Locate layer activity during the Music handoff

[R1429](r1429-music-transport-task.md) moved the wait to after the transport request and added late cues. In the [R1428](r1428-registration-handoff-profile.md) closed-browser trace, AppKit created a graphics view 12.23 ms after the first deck request. The stack identifies a SwiftUI display-list update without identifying its deck or control.

The Mac replay can sample the host layer tree after each layout call with `TDJ_MIX_REPLAY_LAYER_INVENTORY=1`. It records layers that are new since the previous sample or marked for display. It records their model bounds and hidden state before printing the results after playback. The inventory uses layer identities within one load.

Use the ordinary replay for timing. The inventory adds work to layout and samples the model layer tree at specific points. It cannot count drawing between samples or tell when a frame reached the screen.

## Private mix replay

Each process walks 448 catalogue steps before it loads the 64-minute R1235 mix. It then repeats the load three times beside the four-second peer loop. The browser starts closed or partly open. Each cue falls due 5 ms after the deck request and retains the 16.67 ms headphone-buffer limit.

The first load with pads enabled adds 56 layers in the workspace during the sampled pass between the deck and transport requests. Nine AppKit backing layers match the eight pads and the Delete button. All nine occupy a 96 × 48 point cell in the same row. The repeat loads add 19 workspace layers and show no new pad cells.

Turning off the optional pad row for the attribution check removes the nine cells. The first handoff then adds 19 workspace layers in either browser position. The workspace count excludes model layers outside the window or in the rightmost 96-point dock strip.

In the pass after the pending view mounts and before the first queue callback, 14 dock layers are marked for display on each partly open load. The closed-browser loads have zero in the same interval. The counts match with pads disabled. The dock activity precedes the work that creates the hotcue row.

## Verification

The ordinary runs reached the first callback in 23.87–27.38 ms from a closed browser and 35.94–37.55 ms from a partly open browser. Five of eight closed cues and two of eight partly open cues missed the limit. These timings use the existing layout probe with the layer inventory disabled.

Three focused Mac tests passed across eight cases. They cover resizing during a Music load, the saved waveform during an audio-source hold and queued Play during registration. All 40 private loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 9,574,400 stereo frames with zero read misses, missing frames or I/O errors.

The next comparison can test the first pad mount with the browser closed and the dock resize with a partly open browser. Physical touch, audible output and the reported A10X freeze remain open.

`TestBuilds/r1430` holds the probe patch against `dd7ef001`, executable and fixture digests, layer captures and replay settings.

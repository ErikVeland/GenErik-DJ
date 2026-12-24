# R1554 · Keep the pending deck layout off the incoming load identity

After the Music opener returns, the app installs the load request before the transport task starts. The pending selection still supplies the header and waveform during that wait. The deck layout also reads the new load identity for zoom and section-editor validation. With Hot Cues on, the layout reads the track to decide whether to mount the hidden row.

The trial reads the load identity for layout only when the deck has no pending selection. It moves the track read into the hidden row. This keeps the same row, height, visibility and touch gate. The native load still pins the track, yields for queued controls and uses the existing transport task. [R1553](r1553-ready-waveform-handoff.md)

## Verification method

The focused observation check starts a warm reload while Music holds its reply. It checks that the deck layout gets its first identity update when the pending selection clears. It also confirms that the saved waveform remains available.

Both mounted paths use one Mac Release executable from `f0cb2c00` plus the trial patch. The control restores the two direct reads in the parent layout. Both paths use the same hotcue row view. This comparison isolates the reads within the trial build.

Each process walks 448 catalogue steps and opens the same 208-entry playlist in the partly open browser. The mounted Load gesture selects the authorised 64-minute R1235 mix once and repeats the load three times. Hot Cues stay enabled on the load deck. The other deck keeps a four-second loop.

The early cue falls due 4 ms after selection. Separate runs use 5 ms after the deck request or a fixed 48 ms after selection. Keep the 512-frame software buffers and the 16.67 ms cue limit. Measure the main actor wait from the installed load intent to task entry in whole milliseconds.

## Mounted results

The slowest repeat wait for the queued task fell by 1–2 ms in every pair. In the four early-cue pairs, the first wait fell by 1–3 ms. Every early cue reached the native handler before the app installed the load intent. All 32 early cues still exceeded 16.67 ms at the first changed audio buffer.

Each cell shows the trial minus the control in milliseconds. The first value is for the first load. The second compares the slowest repeat in each run. Waveform time starts at selection. The display gap covers selection through transport commit.

| Cue and reply | Load intent to task entry | First changed cue buffer | Full waveform | Longest display gap |
| --- | ---: | ---: | ---: | ---: |
| Early, immediate, control first | −3 / −2 | +10.75 / −2.88 | +2.87 / −4.51 | +9.14 / −3.01 |
| Early, immediate, trial first | −2 / −1 | +7.27 / +0.57 | +2.84 / −1.19 | −2.28 / −9.21 |
| Early, held, control first | −2 / −1 | −1.11 / +9.24 | −11.40 / +1.28 | −0.04 / +9.19 |
| Early, held, trial first | −1 / −1 | +1.56 / +7.97 | −0.84 / −4.71 | −5.48 / −2.29 |
| Handoff, immediate | −1 / −2 | +6.48 / +0.09 | +2.05 / −4.76 | −1.59 / −1.04 |
| Handoff, held | −2 / −1 | +5.79 / −7.38 | −1.56 / −4.07 | +6.02 / −1.98 |
| Fixed 48 ms, immediate | +3 / −2 | +1.24 / +1.30 | +3.26 / +3.38 | +0.17 / +3.84 |

The handoff cue missed the first-buffer limit in five of eight control loads and six of eight trial loads. The fixed-time cue missed in three of four loads on each path. The replay records the changed buffer and the audible threshold separately. For the fixed-time cue, the audible threshold missed in four control loads and three trial loads.

All 56 loads restored 388,443 waveform bins, 168 sections and eight cues. The looping deck matched 14,874,624 stereo frames with zero stream faults. The mounted replay renders the direct Music stream offline. [Streamed fallback check](r1549-streamed-fallback-worker.md)

## Focused checks

Six Mac Release tests passed across 12 cases. They check the pending layout identity, saved waveform, browser dismissal, hidden pad input and deck geometry. They also check that the peer loop keeps its exact audio. The iOS SDK parsed both changed application files. The old layout reads triggered the two expected observation failures in the same executable.

The first compile attempt exceeded the SwiftUI expression type-check limit. The second compiled the app and tests, then the sandbox rejected debug-symbol generation. The final build passed and restored the package manifest. The local evidence retains both earlier logs and their patches.

## Decision

Keep the current deck layout on `main`. Archive the exact trial at `5c3cba9d`. The first early-cue buffer took 7.27–10.75 ms longer with immediate replies. The slowest repeat took 7.97–9.24 ms longer with held replies. The earlier cue wait still needs investigation before the app installs the incoming load intent.

`TestBuilds/r1554` holds the exact patch, binary digest, focused results and paired replay logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.

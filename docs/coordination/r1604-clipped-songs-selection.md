# R1604 · Check whether the playlist dismissal gain applies to Songs

[R1481](r1481-partly-open-playlist-dismissal.md) reduced Cue waits by keeping the highlight in a clipped playlist. The load target still cleared immediately. The partly open Songs view clears both. This check applies the same policy to Songs during live playback.

## Comparison

Use the same Mac Release executable for both policies. The app and replay differ from `177e96c4` by the archived patch. Each process walks 448 catalogue steps and selects the saved Songs entry by ID. The mounted Load slider loads the authorised 64-minute R1235 mix once and repeats three times. The browser starts at 346 points and the other deck plays a four-second loop.

The cue falls due 4 ms after Load release. Use 512-frame audio blocks and keep the 16.67 ms cue limit. Test immediate and 100 ms held Music replies. Run each policy first once per reply mode. The replay checks that the load target clears under both policies and that the drawn highlight follows the configured policy.

Each cell shows the change in milliseconds when the highlight stays. It gives the first load and the slowest repeat. Positive values show a longer wait or gap. The display interval covers selection through transport commit.

| Music reply and order | First host layout | First changed headphone buffer | Display interval | Full loaded waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, clear first | +3.96 / +1.20 | +9.52 / +1.54 | +13.31 / +4.18 | −3.50 / +0.62 |
| Held, retain first | +7.76 / −0.76 | +12.94 / +7.48 | +13.95 / +3.12 | +2.44 / −0.38 |
| Immediate, retain first | +1.89 / −2.30 | −2.37 / −4.11 | +0.29 / −5.40 | +2.62 / −3.23 |
| Immediate, clear first | +0.84 / +3.31 | −7.24 / −2.16 | +3.93 / +7.95 | +3.05 / +6.05 |

All 32 paired loads recovered 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,325,632 stereo frames with zero stream faults. All 793 checked headphone buffers matched after the fade. Every early Cue exceeded 16.67 ms.

## Decision

The first held-reply Cue and display gap took longer in both orders. Both immediate first Cues arrived sooner, while both first layouts and full waveforms arrived later. The focused tests confirmed that the change removed a selection notification during dismissal. That check alone cannot establish a timing gain. Keep the verified playlist behaviour and archive the Songs patch. Apply the [load comparison criteria](r1600-verified-load-work.md) to the next confirmed source of delay.

Two focused Release tests passed across 12 cases. They cover reopening the browser, clearing its selection and keeping the pending deck mounted while transport waits. The iOS SDK parsed the changed application file. `TestBuilds/r1604` holds the source patch, executable digest, baseline and paired logs. The reported freeze and physical A10X acceptance remain open.

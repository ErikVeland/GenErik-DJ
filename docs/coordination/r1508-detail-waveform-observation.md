# R1508 · Scope detail waveform position to its own deck

The parked detail waveform read the shared playback snapshot and the dictionary of all viewport positions. A tick on the playing deck could invalidate the parked detail view. This includes the incoming waveform after it mounts beside a playing deck.

The trial uses the viewport and playhead values already published for each deck. The playhead gives priority to a provisional stopped position. The queued lead-in marker has its own observed value on the deck display. The drawing uses it only when the transport generation belongs to the current load. The playing waveform follows the renderer clock.

## Focused checks

The Mac test advanced the playing deck through 20 playback updates beside the parked deck. The original position reads received 20 notifications and the scoped reads received zero. A seek on the parked deck updated both its playhead and viewport. The queued lead-in test compared the marker with the audio clock during lead-in, cancellation and start.

Nine focused Mac Release tests passed. The iOS SDK parsed the three changed Swift files.

## Selection-time cue replay

The mounted slider loads the private R1235 mix beside a four-second peer loop. Each process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts at 346 points. Each run makes one first load and three repeats. The cue is due 4 ms after selection. The software renderer uses 512-frame buffers and retains the 16.67 ms cue limit.

Each reply condition runs once in both orders. The table shows trial minus control in milliseconds. Each cell gives the first load and the slowest repeat for that measure. Negative values mean an earlier event or a shorter gap. The display gap covers selection through transport commit.

| Music reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | −1.31 / +1.12 | +1.58 / +10.75 | −2.53 / −1.77 |
| Held, trial first | −6.07 / −4.14 | −0.35 / −7.00 | −6.76 / +5.83 |
| Immediate, trial first | −5.41 / +3.22 | −8.15 / +4.00 | −10.26 / +2.51 |
| Immediate, control first | −8.00 / +2.11 | −7.71 / +3.17 | −0.78 / +0.40 |

The first headphone cue and full waveform arrived sooner in all four comparisons. The slowest repeat cue took longer in three. The worst repeat display gap also grew in three comparisons.

All 32 selection-time cues exceeded the 16.67 ms limit. The playing deck matched the reference for all 8,476,672 rendered frames.

## Cue after transport commit

This replay uses immediate Music replies. It calls the cue through the model on the main thread 5 ms after transport commit. The selection-time replay uses the mounted headphone button.

The display gap covers transport commit through the end of the deferred writes. Full waveform times still start at selection.

| Order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Control first | +0.78 / −0.48 | −2.25 / +6.95 | −2.41 / −8.55 |
| Trial first | −3.28 / −2.68 | +1.37 / −0.13 | −2.31 / +4.31 |

The slowest repeat cue arrived sooner in both orders. The first changed signal arrived within 16.67 ms on all 16 loads. The settled signal took longer than 16.67 ms on 15 loads. The playing deck matched all 4,192,256 rendered frames.

## Immediate-reply recheck

The mounted headphone button replay ran again in both orders. The display gap covers selection through transport commit.

| Order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Control first | +16.93 / −0.03 | +6.01 / +6.60 | +14.91 / −3.52 |
| Trial first | −19.31 / +9.43 | −20.05 / +7.16 | −15.57 / +2.00 |

All 16 cues exceeded the 16.67 ms limit. The playing deck matched all 4,256,768 rendered frames.

## Decision

Remove the trial. The worst repeat display gap grew in both rechecks. One order also delayed the first cue and the other delayed the slowest repeat cue.

All 64 private R1235 loads kept the playing deck sample-exact across 16,925,696 rendered frames. The mounted early cue missed the deadline in all 48 selection-time loads. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1508` holds the tested patch, binary digests and replay logs. The first recheck launch stopped when the outer sandbox blocked the replay sandbox. The relaunch kept the replay offline.

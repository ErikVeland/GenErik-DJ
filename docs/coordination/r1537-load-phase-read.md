# R1537 · Read one transport phase for the Load guard

The library Load guard needs the current transport phase. It previously read and converted the full playback snapshot to get that phase. The full read also copies both main deck snapshots, any enabled extra decks and their adaptive grid anchors.

The guard now reads one phase from the same published snapshot bank. The read uses the same eight attempts and revision check as the full snapshot. An unavailable extra deck reports empty. The same display phase supplies the fallback when the read cannot get a stable revision.

The iPad Load diagnostic also uses the small read. The guard still takes a fresh reading at release. The render callback, snapshot publication and final transport load protection use the existing paths.

## Verification

Five focused Mac Release tests passed across 12 cases. They cover empty, ready, queued, playing, paused and ended phases. They include an extra deck and a library load when the display still shows playing after the source ends. The iOS SDK parsed the changed C and Swift source.

The timing probes use a stable published snapshot. They alternate the full and small reads in blocks of 100,000 calls. Each cell gives the median of ten blocks in nanoseconds. The Swift probe also includes conversion to the Swift types.

| Decks and adaptive anchors per deck | Full C read | C phase read | Full Swift read | Swift phase read |
| --- | ---: | ---: | ---: | ---: |
| 2 decks, 0 anchors | 670 | 1.75 | 1,687 | 3.19 |
| 2 decks, 256 anchors | 1,065 | 1.74 | 4,052 | 3.19 |
| 4 decks, 0 anchors | 967 | 1.91 | 2,219 | 3.61 |
| 4 decks, 256 anchors | 1,831 | 1.88 | 7,111 | 3.61 |

## Mounted replay

The control executable matches app and replay source on `main` at `e5df37d2`. Both builds walk 448 catalogue steps and open the same 208-entry playlist. The mounted Load slider uses the 346-point browser and the private 64-minute R1235 mix. The playing deck keeps a four-second loop.

The replay schedules the headphone cue with a 4 ms delay just before slider release. It uses 512-frame blocks and the 16.67 ms early cue limit. The immediate reply and the 100 ms Music hold both run in each build order.

Each timing cell gives the first load and the slowest repeat. Values show trial minus control in milliseconds.

| Reply and run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, control first | +0.97 / −1.28 | +11.79 / −0.14 | −2.65 / +0.25 | −0.06 / +2.35 |
| Immediate, trial first | +4.68 / −1.62 | +3.75 / −5.21 | +11.17 / −3.13 | +3.16 / −6.08 |
| Held, trial first | +3.88 / +6.05 | +8.07 / +4.04 | +10.62 / +13.15 | −7.97 / +0.27 |
| Held, control first | +3.90 / −0.06 | +8.43 / −3.86 | +2.60 / −2.49 | −4.25 / +6.39 |

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,493,568 stereo frames with zero stream faults. All 32 early cues exceeded the limit.

## Held-reply recheck

| Run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Control first | −3.59 / −0.54 | −7.30 / −3.02 | −10.72 / +2.11 | −1.62 / −7.80 |
| Trial first | −7.21 / +0.73 | −6.36 / +4.60 | −7.97 / +2.62 | +10.24 / +0.13 |

The rechecks brought both first cues forward. The repeat display gap increased by 2.11 and 2.62 ms. The [same-build check](r1536-replay-repeatability.md) recorded differences up to 6.24 ms for that measure. The recheck restored the same preparation on all 16 loads. The playing deck matched another 4,251,136 stereo frames with zero stream faults. Every early cue exceeded the limit.

## Decision

Keep the smaller read. It reduces work on the load guard and retains the published phase checks. The release-to-selection ranges overlap between builds. The whole replay leaves a user-visible latency gain unverified. The original freeze, physical A10X acceptance and eight-hour set remain open.

`TestBuilds/r1537` retains the exact patch, executable digests, native and Swift probe samples and replay results. The repository check reports the same ten historical archive links.

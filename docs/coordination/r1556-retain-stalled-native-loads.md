# R1556 · Keep the native load traces for older display stalls

The performance report keeps the latest 16 native loads and the 32 longest playback display gaps. The lists can retain different parts of the same session. The final gap can survive after its load and thread information expires. [R1232 display stages](r1232-display-stages.md)

## Saved A10X evidence

Six saved build 409 exports passed the private transfer digest check. They contain 25 distinct native load traces. The final export keeps 16. Seven gaps in the final export have unique matches in the expired traces, ranging from 157.66 to 189.29 ms.

All seven cross selection and the pending deck mount. Six end before the Music provider request. The longest also crosses the request and ends before the source resolves. The earlier exports make this comparison possible. A final export by itself loses those seven load timelines.

The reported 13.23-second freeze remains a separate incident. Its original diagnostic timeline had filled. These saved build 409 reports supply no matching trace for that freeze. [A10X incident](r1110-a10x-stalls.md)

## Report change

When the recent history fills, the recorder moves up to 16 older load traces to `olderNativeLoadsWithLongestDisplayGaps`. It ranks them by their longest display interval of at least 50 ms. The trace carries its original identity, deck, stages, thread IDs and gap timing into the next ordinary report export.

The recorder skips a load that still owns a display window or an incoming waveform. This lets the load collect the later stages before it becomes eligible for the older list. New stages still go to the recent history. Load recording still keeps 16 entries in `nativeLoads`.

The app ranks the older traces when it admits a new load. Display callbacks keep their existing timing work. The report still uses the existing background writer. If the app stops before a callback resumes or the report saves, use the corresponding system evidence.

## Focused checks

Seven Mac Release tests passed. The rollover test exported a 13.23-second test interval with its load owner, stages, thread and end time after the recent history filled. It also checked the capacity and duration order. A separate case kept an in-flight load and a late waveform trace through 40 later requests. The existing checks covered touch timing, waveform ownership and peer audio. The iOS SDK parsed the two changed application files.

## Mounted replay

Two processes each loaded the authorised R1235 64-minute mix 20 times through the mounted Load slider in the partly open browser. One used immediate Music replies. The other held the replies for 100 ms. Both ran through the history rollover with the peer deck playing a four-second loop.

All 40 loads restored the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 3,979,264 stereo frames with zero stream faults. The largest display interval from selection through transport commit was 48.62 ms with immediate replies and 51.38 ms with held replies. Every early cue still exceeded the 16.67 ms limit. The Mac replay renders the direct Music stream offline.

`TestBuilds/r1556` holds the historical report audit, exact source patch, executable digest, focused tests and mounted replay logs. The repository check found the same ten historical broken links. The original freeze is closed pending recurrence based on Erik’s 24 December feedback; physical cue timing and the eight-hour set remain open. See [A10X incident](r1110-a10x-stalls.md).

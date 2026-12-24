# R1613 · Keep the newest waiting waveform preview

The native decoder sends cumulative waveform previews. The old path queued a main-actor task for each preview. If the main actor fell behind, it could still process every obsolete preview and ask the deck to update its drawing.

Progressive decoding now keeps one waiting preview per load. Each new preview replaces the waiting one. Delivery still checks the load owner, recording and playback gate. The preview stream closes when decoding ends, before the full waveform can take its place.

The probe uses eight previews from the native decoder for the authorised R1235 mix. It holds the Mac main actor while a background task submits the same eight previews to each delivery path.

The old path publishes eight times. The compiled delivery path publishes once, with all 12,136 bins in the newest preview exact. The eight previews contain 48,729 bins in total. Closing a stream with a waiting preview produced zero publications.

The [R1600 comparisons](r1600-verified-load-work.md) show where timing changes shifted the delay to the next touch or display frame. This change removes redundant publications and keeps the verified waveform data. The held main-actor probe measures queue behaviour under contention.

Three focused Mac Release tests passed. They cover the opening preview, the saved full waveform, the playback gate and peer audio on cold and warm loads. The iOS SDK parsed both changed application files.

All 12 mounted R1235 loads on the revised build restored 388,443 saved bins, 168 sections and eight cues. The peer matched 3,191,296 stereo frames with zero stream faults. All 284 checked headphone buffers matched after the Cue fade.

With the partly open browser and immediate Music reply, the first Cue took 9.23 ms longer in the original order. It took 13.67 ms less in the reverse order. The slowest repeat took 3.82 ms less in the original order and 0.35 ms longer in reverse. Early Cue took 29.62 to 49.06 ms across the 12 revised loads. Each exceeded 16.67 ms.

`TestBuilds/r1613` holds the probe source, application patch, executable digests and mounted replay logs. Physical A10X response, the reported freeze and the eight-hour set remain open.

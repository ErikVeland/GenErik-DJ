# R1181 · Repair the waveform for a saved Music entry

[Two Music entries for the 77-minute recording](r1180-archive-bars.md) matched a single pool record. One kept its original library ID after the full audio analysis supplied a different digest. The workspace accepts this when the track has a valid native playback identity.

The waveform repair checked the complete audio digest before decoding. It then compared that digest with the library ID. This discarded the correct result. The repair now checks the recorded audio identity, configuration, implementation and bin size. A different ID still requires a valid native playback identity.

## Check the original recording

The Mac decoded the private MP3 copy of *GenErik Relives His Boyhood*. It verified all 203,662,176 frames at 44.1 kHz in stereo. Each test used the same file in a separate workspace. Each started with one of the two waveform files missing.

The original code rejected the rebuilt waveform and wrote no file. The corrected code restored 461,819 bins. The library ID, Music sources and saved preparation stayed the same. Both waveform files contained 5,541,900 identical bytes.

## Check the Music provider

A Music entry can lack a local file in the app media folder. The idle pass reused the saved grid and key even when the waveform file was absent. The isolated test made no source request and failed to reopen the waveform.

When a complete waveform reference points to a missing file, the matching pass can now use the Music provider. The file check runs on the background queue. Playback, pending loads and a loaded copy of the track prevent the repair. The analyser checks the source again before it writes the file.

A separate resume test expected three source requests. The Mac made four even with the repair call disabled. The test now checks the exact passes. After one interrupted request, the foreground runs matching and structure. Hardware with a supported Neural Engine also runs deep analysis between those passes.

All nine focused tests passed. Cancellation before decoding left the cache empty. The next attempt repaired the waveform. A third launch needed no source request for matching. The repair rejected different audio and an unregistered ID.

The private two-entry library reopened after shutdown. Both tracks matched the rhythm record and retained sections, cue positions and complete waveforms. The repaired entry had no audit issues. The older entry still needed bar analysis. The provider test used a short fixture. The 77-minute repair used a verified file in the private workspace.

## Repeat the prepared 64-minute load

The Mac ran 40 loads per route with a loop playing on the other deck. All 80 retained 168 sections and eight usable cues. Each scheduled headphone cue reached SwiftUI before commit. The renderer recorded no missing frames, read misses or I/O errors. Both runs released their streams.

| Worst time in ms | Highlighted row | Saved ID |
| --- | ---: | ---: |
| Pending mount | 9 | 7 |
| Opening returned | 17 | 14 |
| Cue to handler | 12.13 | 13.29 |
| Cue to SwiftUI | 17.60 | 17.74 |
| Main queue gap through commit | 17.17 | 15.41 |
| Main queue gap through writes | 19.19 | 19.34 |
| Transport commit | 47.17 | 43.97 |

The longest remaining gap occurred during the check that includes later writes. These timings exclude actual touch events and display presentation. Verify Music exports, both displays, physical input and sustained audio on the A10X after the hold.

## Evidence

The private files in `TestBuilds/r1181` use `f85964952`. See `Original.log` and `New.log` for the real recording before and after the identity change. The second run used `New.patch`. Later changes added the provider path. Both binaries have source signatures.

The first test failed with the original code. A shorter test used the wrong sample rate. After correction it reproduced the original error. See `before.log`, `beforeFast.log`, `matchedRate.log` and `fixed.log`.

The provider check failed in `nativeBefore.log`. The earlier count assertion failed in `nativeFix.log`. Only the repair call differs between `passControl.patch` and `final.patch`. See `passControl.log`, `final.log`, `readback-proof.txt` and `timing.txt`.

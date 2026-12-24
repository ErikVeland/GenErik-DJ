# R1547 · Protect active Music exports during cleanup

The startup cleanup checks for active deck loads before it submits work to the file queue. A load can create a temporary export before that queue scans the workspace. The scan could remove that export while its provider still had the request open.

The app now gives its temporary Music paths a process-specific prefix. Cleanup recognises interrupted files from earlier launches, including paths that older builds created. Loads, imports and analysis still remove their temporary files when they finish.

## Private replay

The Mac replay uses the authorised R1235 recordings. The probe queues cleanup, then starts a four-second loop of the 64-minute mix on Deck B. Deck A exports the exact-length peer recording through the fallback provider. The provider holds the request until cleanup finishes.

The baseline removed both interrupted directories and the new export. Deck A reported a load failure. The probe matched the audio on Deck B against an independent control through one full loop wrap.

In all three patched runs, cleanup removed both interrupted directories. The new export survived and Deck A reached Ready with the saved track. Its load then removed the export. Deck B matched 786,432 stereo frames across the three runs, with one loop wrap per run.

## Focused checks

Four Mac Release tests passed. The new regression checks interrupted files, a current-process import directory and the new fallback export. The other tests check batch import, temporary-file removal and a load during provider contention. The changed Swift files parsed with the iOS SDK.

Eight mounted direct Music loads restored all 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,141,184 stereo frames with zero stream faults. All eight early cues exceeded 16.67 ms.

`TestBuilds/r1547` holds the exact patch, executable digests, race probe and replay logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.

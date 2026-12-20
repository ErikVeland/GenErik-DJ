# Artwork during track selection

The saved build 414 trace contains 61,761 main thread samples over 104 seconds. The header read artwork in 46 samples. Of those, 42 included image creation from a file. The cover lookup appeared in 31 samples, including 19 with file checks. The trace shows repeated work near both mix selections. Sample counts cannot establish the cause or duration of a display gap.

The header and About screen now share a decoded logo. A background queue loads the images and saves or removes the custom logo. A failed import keeps the previous logo. Cover and audio paths specify a file so the system can construct the URL without checking the directory.

## Mac comparison

The comparison used source `06455e70e` and the R1120 change. Both runs used the saved library with 6,036 tracks. Each of eight passes built 4,739 file paths in a temporary directory. Median time fell from 45.34 ms to 15.48 ms per pass. This measures path construction across the library. It does not measure display latency.

Five focused tests passed with `TDJ_ARTWORK_REPLAY` set to the saved library. They covered stable URLs, the library replay, thumbnail reuse, embedded covers and logo edits. The initial test needed a module import. The baseline then failed both directory assertions. A Mac restart interrupted the first run after the change. The logs remain in `TestBuilds/r1120` from `before.log` through `after2.log`.

After the hold, repeat both 64-minute selections on the A10X with the other deck looping. Measure the pending display, control response, longest display gap and time to playable. Check both logos and listen for audio interruptions.

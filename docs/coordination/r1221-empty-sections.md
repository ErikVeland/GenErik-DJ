# R1221 · Request shared sections when the saved list is empty

The app checked each section boundary. A file with no sections passed this check. The reader then skipped both versions of the shared arrangement. The library and audit also counted the file as current.

The Mac reproduced the miss with deep rhythm already present. Both versions 6 and 8 had an exact reply available. Neither request ran. The two controls with a single locked section passed.

## Keep manual edits

The cache now requires at least one section before it can supply a usable arrangement. The existing audio, timing, profile and version checks still apply. An empty file can still supply manual landmarks during recovery.

The tests kept the locked landmark and recovered the cue at frame 176,400. Both files with a single locked section stayed identical. The audit flagged the two empty files before repair. All 27 focused tests passed.

## Reopen saved results

Six standard Mac replays matched [the earlier checks](r1217-pool-cancellation.md). They included 99 temporary record failures. A separate test then removed all sections and automatic cue suggestions from temporary copies. It kept deep rhythm and the original cache metadata.

The test repeated the scan after each initial reply order. It used rhythm and sections together, then sections first in a separate library.

| Saved recordings | Restored per order | Unchanged per order | Additional retries per order |
| --- | ---: | ---: | ---: |
| Crates | 138 | 0 | 9 |
| Other recordings | 80 | 72 | 10 |
| Historical registrations | 48 | 0 | 4 |

The test left 72 files intact because the recovery copy needs the missing waveform. It checked that their bytes stayed identical. Each of the 266 repaired arrangements matched the aligned reply and its automatic cues. All 338 recordings matched the controls for timing, installed cue counts and audit flags.

The crate replay retained 926 usable cues and 19 flagged recordings. It included 39 simulated registrations. The experiment used saved replies. The build 411 audit lacks the original arrangement files. It cannot show how often the app missed a match for this reason. Check actual adoption after the hold.

Private evidence in `TestBuilds/r1221` uses ed40fccc7 and the patch beside each log. See `before.log`, `final.log`, `compare.txt`, `probe-only.patch` and `verify.txt`. The app and regular tests exclude the temporary file changes.

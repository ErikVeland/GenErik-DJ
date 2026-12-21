# R1216 · Check the original section reply before requesting rhythm

The app can receive sections before rhythm. The first grid can merge the opening into the next section. After rhythm moves the downbeat, the app needs the original reply to recover that opening.

The reader checked only the filename. A truncated file or a reply for different audio stopped it from requesting another copy. The app kept the old arrangement after the downbeat changed. It missed the cue at frame 44,100.

All four Mac cases failed for versions 6 and 8. Four controls with valid or absent files passed.

## Check before the request

The file queue now checks the original reply before the page omits its record name. It uses the same size, format, recording and section checks as the pool reader. It leaves alignment until the app has the new grid. The check runs only for an automatic grid that can change and still needs rhythm.

All 18 focused tests passed. Six storage replays matched [the previous results](r1213-section-write-retry.md) in both reply orders. They included 99 temporary failures.

## Check the saved recordings

The Mac supplied sections first. It cut half of the temporary originals to 12 bytes. It replaced the other half with replies for different recordings. Each subsequent request had to ask for both rhythm and the correct section reply.

| Saved set | Damaged originals | Requested together | Largest page |
| --- | ---: | ---: | ---: |
| Crates | 80 | 80 | 16 |
| Other saved recordings | 152 | 152 | 15 |
| Historical registrations | 48 | 48 | 15 |

All 280 requests for replacements accompanied the corresponding rhythm request. Every recording matched the control for timing, section count, cue slots and audit flags. Each saved arrangement and its suggested cue positions matched the direct result after alignment. The crate set retained 926 usable cues and 19 flagged recordings. It includes 39 simulated registrations.

The tests used private replies. They cannot establish how often this happens or whether the live pool has replacements. Check adoption on the iPad after the hold.

Private evidence in `TestBuilds/r1216` uses 7e925498c with the patch beside each log. See `before.log`, `final.log`, `compare.txt`, `probe-only.patch`, the three probe logs and `probe-compare.txt`. The app and regular tests exclude the large damage test.

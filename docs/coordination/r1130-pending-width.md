# R1130 · Pending deck width

With the tempo fader enabled, the pending selection removed the fader column. The available width changed from 936 to 1,004 points and back. SwiftUI reported a second update from the panel sizing state. Skipping the reset of closed panels alone did not remove it.

The deck now keeps the 64-point fader column and its four-point gap during a load. The placeholder accepts no input. An empty deck still fills the workspace, with the panel limits ready for the first selection. Existing drags cancel before the panels close. Closed panels keep their sizing state.

## Mac replay

The [browser comparison](r1128-library-dismissal.md) used the same two copies of the 64-minute mix, peer loop and window. The run with 24 loads and the repeat with 16 loads each included one start on an empty deck.

| Selection work | Before R1128 | R1128 | R1130 first run | R1130 repeat |
| --- | ---: | ---: | ---: | ---: |
| Loads | 16 | 16 | 24 | 16 |
| Playing deck layouts | 16 | 0 | 0 | 0 |
| Incoming deck layouts | 31 | 31 | 24 | 16 |
| Dock updates | 15 | 15 | 0 | 0 |
| Median of layouts 5 through 16 | 17.40 ms | 15.17 ms | 15.87 ms | 14.09 ms |
| Worst layout in that interval | 19.97 ms | 15.54 ms | 20.55 ms | 15.96 ms |

Both new runs had zero missing output frames, source read misses and I/O errors. The first run still had a 90 ms gap between source resolution and decoder start. Transport commit took up to 161 ms for two new registrations and 104 ms for repeat loads. The second run peaked at 66 ms and 65 ms respectively. The worst pending mount was 14 ms. These measurements do not establish a display or touch deadline on the iPad.

The private logs in `TestBuilds/r1130` preserve each step. See `closed.log` for the initial panel change and `session.log` for the width changes. The first fader change in `fader.log` still resized the empty deck. The final comparisons are in `empty.log` and `emptyRepeat.log`.

All 16 checks in `production.log` passed without the probes. They cover both starting states, control cancellation, peer isolation and 16 loads with the normal Mac window policy. Repeat with the tempo fader enabled and disabled on the A10X after the hold.

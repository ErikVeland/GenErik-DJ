# Waveform throw: physical test feedback on build 420

Erik reports that a throw still stops at lift. R44 implemented a coast in e72fde5b6. The exact-drop change fc4b5b57b removed the coast on 21 November. R1085/R1091 subsequently verified the ordinary TDJ1 controller's last tracked displacement, not the full raw-touch gesture recognition and post-lift motion. The exact TDJ1 curve is therefore not established by those tests.

The candidate distinguishes a recent fast horizontal release from a slow drag, a hold, and a system cancellation. It keeps the first-move anchor and continuous scratch voice. Restore the former R44 scroll-style decay and use the shared native display clock on iPad. A fresh touch catches the throw. The glide clamps at file boundaries, preserves the existing Sync and snap rules at the final drop, and cancels when ownership changes. This does not alter the grid editor or Freeze/Slicer gestures.

The standalone physics probe passed in both directions, including deceleration, slow/held exact release and the start boundary. New host checks compare active and stopped decks, both directions and system cancellation. They require the peer audio to remain exact. The physical TDJ1 throw feel and the decay curve need Erik's test; do not claim exact equivalence before that acceptance.

## Focused verification, 23 December

The Release host test run at 8cc732cad passed all six selected tests. Eight throw/system-release combinations covered playing and stopped decks, both directions, continuous scratch output and sample-exact peer output. Additional cases checked decay, boundaries, held release, Beat Fix and snap. The other Mac merged R1457 and the native catalogue trial into main after this test ran. Their source changes do not overlap the throw files. The combined device build and physical acceptance are separate checks.

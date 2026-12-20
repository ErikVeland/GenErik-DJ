# R1173 · Locate the longest delay in a load

The load report recorded a maximum display interval without its position in the load. The longest input delay and longest wait for a display callback could also belong to different touches.

Each load now records the following times on the same uptime clock as its stages.

- The end of the longest display interval. Subtract the interval to locate its start.
- The original input, handler and display callback for the touch with the longest wait for a callback.
- The first display callback after the scrolling waveform mounts, if that happens within the measurement window.

The original maxima remain available. The window still ends on the first callback after load completion. The report retains 16 loads. The new fields use existing callbacks. A callback cannot prove when a pixel changed.

## Verification

Nine focused checks passed. The simulated gap lasted 13 seconds. Another test put a 50 ms handler delay on a different touch from the longest display wait. The recorder kept the correct 10 ms handler delay with the 90 ms wait. A stale waveform mount left the new timestamp empty.

Both 16-load Mac replays passed. The worst main queue gap was 19.81 ms. The slowest scheduled cue reached SwiftUI in 15.86 ms. Two updates followed commit. The playing loop stayed intact. The offline renderer reported zero missing frames, read misses or I/O errors.

The private logs in `TestBuilds/r1173` use `7a5b71a83` with `focused.patch`. See `focused.log`, `bounds.log`, both replay logs and `timing.txt`. After the hold, compare these timestamps with physical input, audio and both displays on the A10X.

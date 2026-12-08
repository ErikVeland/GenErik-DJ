# App Store creative loops (R788)

[R789](creative-loops-r789.md) supersedes this cut and its export command.

“DJ the Wave” is the only text in both placements. The two waveforms from the iPad capture span the full background. The word “Wave” uses mint for emphasis.

| Placement | Export | Format |
| --- | --- | --- |
| Product-page header | `generik-dj-product-page-header-3840x1646.mp4` | 3840 × 1646, 30 fps |
| Search results | `generik-dj-search-results-1920x1280.mp4` | 1920 × 1280, 30 fps |

The exports are eight-second H.264 MP4s with stereo AAC. Both use “Demon Beat” by GenErik. The soundtrack comes from the track file. The waveforms come from the physical iPad build 301 capture.

## Source and edit

- iPad recording `RPReplay_Final1796511951.MP4`, SHA-256 `e66f374e3837d57467f9b76c175c528d7d156cdcd6a867fa484aa111b92a2ce4`.
- Track file `Demon Beat.m4a`, SHA-256 `32a9b0ad5ca7f6c248daf8d23730fdac3156812c352953fac38008f84bdc6497`. The track tags list GenErik as artist and Erik K Veland as composer.
- The recording starts at 9.200 seconds. The track starts at 1.035 seconds, aligned to deck B in the capture. The edit blends each tail into its head. It then moves the file boundary 15 frames forward to preserve continuous motion at a quiet point.

Run the export script on macOS with Swift and FFmpeg on the path.

```sh
python3 Replica/Scripts/export-store-video-loops.py \
  /path/to/RPReplay_Final1796511951.MP4 \
  "/path/to/Demon Beat.m4a" \
  TestBuilds/app-store-header-r788
```

## Verification

Both exports decoded to 240 video frames and 384,000 audio samples per channel. The picture step at the file boundary was smaller than ordinary waveform motion. The audio step was below the 99th percentile of nearby sample steps.

The layout passed a visual check at phone size using the central safe areas from Apple. The files and the measurements are in `TestBuilds/app-store-header-r788` on the export host.

Both placements autoplay muted. People can unmute the product-page header. [Apple creative asset specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications)

App Store Connect upload, preview and approval remain open.

# DJ the Wave creative assets (R789)

The larger two-line hook sits in front of the GenErik mark. Two waveform bands fill the frame and scroll behind the artwork.

Both bands use the same eight-second “Demon Beat” soundtrack. The upper band shows low frequencies. The lower band shows higher frequencies. The waveform tiles repeat at a fixed speed. The video wraps at the same speed as any other frame.

## Regenerate the exports

Use the “Demon Beat” by GenErik track file with SHA-256 `32a9b0ad5ca7f6c248daf8d23730fdac3156812c352953fac38008f84bdc6497`. Run the exporter on macOS with Swift and FFmpeg.

```sh
python3 Replica/Scripts/export-store-video-loops.py \
  "/path/to/Demon Beat.m4a" \
  TestBuilds/app-store-header-r789
```

## Local verification

Both H.264 MP4s decoded to 240 video frames and 384,000 audio samples per channel. The waveform tiles matched pixel for pixel. The header advances 32 pixels per frame. The search video advances 16 pixels per frame. All encoded frames advanced, including the wrap.

The decoded audio step at the wrap was 0.000198. The 99th percentile of nearby steps was 0.000668. The phone-size crops show that the full hook fits and the mark stays visible. The exports and verification details are in `TestBuilds/app-store-header-r789`.

## App Store Connect

Apple processed both videos and generated their one-second poster frames. Both poster frames match the intended layouts. The phone-size crops of both Apple frames show the full hook and the mark.

| Placement | Format | Asset ID |
| --- | --- | --- |
| Product-page header | 3840 × 1646, 30 fps | `12800019-73b4-878e-811c-4f82506b1179` |
| Search results | 1920 × 1280, 30 fps | `8fc00019-73b4-878e-8136-2b7e705be284` |

Version 1.5 is live. Apple requires asset approval before replacing its active header and search videos. [App Store Connect workflow](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-your-app-store-assets)

Apple received the standalone video submission at 10:51 pm Brisbane time on 8 December 2026. Apple approved both videos in submission `209c588e-fa56-4e0f-8c55-cb60d7e713ea`.

On 9 December 2026, App Store Connect published both replacements on iOS 1.5 in English (Australia). The API confirmed both placement IDs as Active.

| Placement | Published in Brisbane | Active placement ID |
| --- | --- | --- |
| Product-page header | 5:41 pm | `42c00019-73b4-878e-8f35-ee8fd1e04d91` |
| Search results | 5:41 pm | `7e800019-73b4-878e-8f31-0268b75bb919` |

Both iPhone Device Preview layouts show the complete hook and the background mark.

The full decode, crop images, submission receipt and publication receipt are in `TestBuilds/app-store-header-r789`.

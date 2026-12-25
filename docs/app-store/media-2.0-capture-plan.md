# GenErik DJ 2.0 — candidate-native media runbook

25 Dec 2026. Source-only planning; no simulator creation/boot, foreground capture, install, upload or review submission in this step. Corrected public iOS437 and Mac439 are Apple VALID and attached; personal 438 is on Erik's actual iPad, **do not touch its real performance library for media**. Exact app code `0d280d64c`, tooling-only release/engine guards `4c56ee4b3`. No fabricated screens, placeholder artwork, private library titles or soundtrack. Keep the original/master captures and hashes.

## Existing media: retain only what is still genuine

- R427/R430 screenshot source (`docs/app-store/screenshots-r427`, `screenshots-r430`) and capture records describe 1.0 (228) from `b8827365e6a5`; 1.5 Mac309/iOS captures in `release-1.5-macos.md` and R616/R672 provenance, not the corrected 2.0 candidate. Current ASC en-AU inherited sets were already processed: iPhone61, Duo, iPad10.5, iPad13, Mac. Existing secondary deck/FX screenshots may be retained only if actual visual comparison confirms their UI and shown features remain unchanged; they are not newly captured 2.0 media. No genuine current 2.0 marketing screenshots were found in tracked source/provenance. Do not reuse captures showing private catalogue details or third-party recordings for new media.
- R789 existing product header and search-results Creative Assets are **not** conventional App Preview sets. Approved and active 9 Dec with IDs `42c00019-73b4-878e-8f35-ee8fd1e04d91` (header), `7e800019-73b4-878e-8f31-0268b75bb919` (search). Version-neutral waveform brand creative with the user's original track; keep the already approved assets unchanged rather than restart review. Current conventional App Preview sets are empty.
- Prioritise 3 genuine screenshots per required platform: performance hero, recent-search/browser or duration ordering, grid/loop control. Secondary exact-match captures only after these. At least iPhone with Dynamic Island (medium), iPad13 and Mac are required. Duo/10.5 are valuable platform-tailored optional slots; existing accepted captures can cover them until a genuine updated capture if UI matches. Preserve the existing display order until fresh replacements are approved and processed; don't delete current valid assets early.

## Content / safety / capture order

Use only checked-in locally synthesised diagnostic recordings in `Analysis/Traktor-DJ-1x/fixtures` (`clock-a-120.wav`, `clock-b-128.wav`, `clock-b-120.wav`; manifest states synthetic stereo PCM44.1kHz, 32 diagnostic pulses, no protected recording). Verify fixture SHA against `manifest.json`, copy only these WAVs into a disposable capture folder and label visually as `Demo Clock A 120`, `Demo Clock B 128`, `Demo Clock B 120`. Do not source music from the internet, use Erik's library, transfer the live iPad's data, or add soundtrack. Files are short; use a genuine four-beat loop during the video so it does not run out. No invented album artwork or artificial grid. If auto analysis marks an uncertain grid, show honest grid editing or fixed BPM evidence and do not claim flex-grid demonstration from fixed-clock tests. No fabricated variable-tempo result. All captures silent (no system mic or speaker capture, audio stream removed or silent stereo AAC as accepted by Apple).

1. First hero: actual two decks and waveform, meaningful safe fixture names, no analysis progress overlay, no developer-only four-deck/controller features advertised. Make first screenshot sharp and readable without fake frame/mockup. For iPhone portrait real workspace appropriate to phone; iPad landscape desk two-deck. Mac native wide.
2. Second screenshot: real browser with recent searches (`clock`, `128`), duration sort and selected incoming track with deck choices; do not show private playlists, actual user artwork or personal recents. Demonstrate search dismissal and return to deck via actual actions.
3. Third screenshot: real waveform zoom/loop or beat-grid editor showing measured data from fixture; if available visible fixed-grid classification and BPM. Show a real accepted/shared analysis setting only with choices off and no account info. More Apps/Support secondary if needed; do not imply tip unlocks features. No automatic four-part stems advertising. Do not claim UI-independent Play/Stop or TDJ1 parity.
4. Preview 20–25 seconds, actual UI only: 0–3s performance hero; 3–9s open browser and pick second fixture; 9–12s load/return; 12–20s show waveform movement/cue/loop/Sync or EQ via real touches; 20–24s return to main mix. No animated mockup, fabricated features, app frames or external app footage. Use true native screen record; poster frame within actual clip. Avoid edits that misrepresent speed; if preparation takes long, show real Ready state, not a fictitious instant transition. Stop capture if any Notification, personal account or library appears.

## iOS/iPad capture, after explicitly granted compile/foreground slot

Use disposable newly created simulator devices so no real data, existing simulator state or Apple accounts are touched. Build one matching **Release** simulator binary (same exact 437 app code/config, no developer access, not the physical IPA; correct current version shown). On the Mac's external Music volume with dedicated cache, max 2 jobs; preserve ≥14 GiB boot, ≥16 GiB Media/Music, ≥10 GiB iTunes. Run existing model guard/source guard before building, and inspect actual app with native engine/model guard. No simulator audio unmute or VoiceOver activation. Only boot one capture simulator at a time; shut down only created devices after finished, never erase existing. Example commands (resolve exact device type/runtime identifiers from actual inventory, not guesses):

```sh
D=/Volumes/Media/Portfolio-Release-20261225/GenErikDJ
S="$D/HardwareSource"; CAP="$D/Media-2.0-actual"; DD=/Volumes/Music/GenErikDJ-Media437DerivedData
cd "$S"; test -z "$(git diff 0d280d64c..HEAD -- Replica)"; python3 tools/check_analysis_model_bundle.py; python3 tools/check_store_privacy_manifests.py
mkdir -p "$CAP/raw" "$CAP/fixtures" "$CAP/final"
# Verify known fixture hashes from the source manifest, then copy the named synthetic files.
python3 - "$S" "$CAP" <<'PY'
import json,pathlib,hashlib,shutil,sys
s,c=map(pathlib.Path,sys.argv[1:]); f=s/'Analysis/Traktor-DJ-1x/fixtures'; m=json.loads((f/'manifest.json').read_text()); hashes={x['file']:x['sha256'] for x in m['files']}
for src,dst in [('clock-a-120.wav','Demo Clock A 120.wav'),('clock-b-128.wav','Demo Clock B 128.wav'),('clock-b-120.wav','Demo Clock B 120.wav')]:
 p=f/src; assert hashlib.sha256(p.read_bytes()).hexdigest()==hashes[src];shutil.copyfile(p,c/'fixtures'/dst)
PY
PATH=/usr/bin:/bin:/usr/sbin:/sbin xcodebuild -project Replica/iPad/GenErikDJ.xcodeproj -scheme GenErikDJ -configuration Release -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DD" -jobs 2 CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER=org.generikdj.media.capture MARKETING_VERSION=2.0.0 CURRENT_PROJECT_VERSION=437 GENERIK_DEVELOPER_ACCESS=NO GENERIK_APP_INFO_PLIST=AppStore-Info.plist GENERIK_FOUR_DECK_TRIAL=NO TARGETED_DEVICE_FAMILY=1,2 build
APP="$DD/Build/Products/Release-iphonesimulator/GenErikDJ.app"; python3 tools/check_analysis_model_bundle.py --app "$APP"
# Simulator capture app has deliberately unique bundle ID and no signing/real CloudKit identity. Verify Info.plist and release source, engine library in built app/dSYM; do not use signed iOS-device engine guard's strict signature mode on unsigned simulator output.
xcrun simctl list devicetypes --json; xcrun simctl list runtimes --json
# Assign specific iPad Pro 13-inch current device type and available iOS runtime identifiers from output.
UDID=$(xcrun simctl create 'GenErik Capture 13inch 437' "$IPAD13_TYPE" "$IOS_RUNTIME")
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
xcrun simctl status_bar "$UDID" override --time '9:41' --batteryState unplugged --batteryLevel 100 --wifiMode active --wifiBars 3
CONTAINER=$(xcrun simctl get_app_container "$UDID" org.generikdj.media.capture data)
# Documents is Files-visible (AppStore-Info.plist UIFileSharingEnabled). Copy only synthetic fixtures; do not copy saved user workspace.
mkdir -p "$CONTAINER/Documents/MediaCapture"; cp "$CAP/fixtures/"*.wav "$CONTAINER/Documents/MediaCapture/"
xcrun simctl launch "$UDID" org.generikdj.media.capture
# Use native Simulator GUI, after permission from root; decline Music/Apple account, select Settings > Library & Preparation > Music sources > Import audio files; Files > On My iPad > GenErik DJ > MediaCapture. Wait for analysis of fixtures; do not import device's Music library.
# Native screenshots at each real state (iPad landscape is 2752x2064 if device reports that resolution):
xcrun simctl io "$UDID" screenshot "$CAP/raw/ipad13-01-performance.png"
xcrun simctl io "$UDID" screenshot "$CAP/raw/ipad13-02-browser.png"
xcrun simctl io "$UDID" screenshot "$CAP/raw/ipad13-03-grid.png"
# Start native screen recording in one shell, perform storyboard actions; terminate that recordVideo process only with Ctrl-C/SIGINT after desired length.
xcrun simctl io "$UDID" recordVideo --codec=h264 "$CAP/raw/ipad13-preview.mov"
xcrun simctl status_bar "$UDID" clear; xcrun simctl shutdown "$UDID"
# Repeat same binary with newly created medium-Dynamic-Island iPhone (18/17 Pro, exact inventory ID), screen portrait; three native files + optional preview, then clean shutdown. Duo inner/outer only if slot allows, do not erase its existing simulator.
```

The simulator binary's unique capture identifier prevents accidental installation over real device app. No private workspace migration. Exact candidate visual logic preserved, no app-code changes. Actual signed public binary is already verified separately; simulator performance is **not a physical A10X benchmark**. Avoid launching if user needs computer foreground. If file picker does not reveal fixture folder, solve using authorized simulator Files import, never seed fabricated analysed records; screenshot no empty/fake hero.

## Native Mac capture, safe account requirement

Mac actual `StoreMain` uses application support `GenErikDJ` in the launching user's sandbox, so do **not** open exact 439 app in Erik's current Mac user, alter its existing container, or read his Music catalogue. Preferred: existing authorised clean local capture user with no Apple Music/iCloud account and no user library, distinct login/foreground explicitly coordinated. Use actual development-signed archive app from `Mac-439.xcarchive/Products/Applications/GenErik DJ.app` (matching 439 UI) in that clean session; don't install systemwide or sign in to another user's account. If no clean account exists, wait for authorisation for a disposable capture profile rather than running against Erik's data. Alternatively a same-source release Store target capture-only bundle with isolated verified container, no CloudKit account and public developer access false is a fresh build requiring slot; do not pretend it is signed 439. Do not use TDJPreview snapshot renderer, developer silent replay or mockups for marketing. Import only same authorised fixture copies through native Settings > Music sources > Import audio files; decline Music access. Window size 1920x1080 if display allows, no other windows/desktop in frame. Read actual window bounds/ID with supported native UI; screenshot command `/usr/sbin/screencapture -x -o -l"$WINDOW_ID" "$CAP/raw/mac-01-performance.png"`. Repeat browser/grid. For actual 16:9 window region on isolated session with no overlays, `/usr/sbin/screencapture -x -v -V25 -R"$X,$Y,$WIDTH,$HEIGHT" "$CAP/raw/mac-preview.mov"` (no `-g`, `-G` or `-A` audio flags). Validate first/last frames contain only app window and no desktop/other user data; if screen permissions absent or region not truly isolated, skip video until safe capture can be done. Apple accepts Mac screenshots 1440x900, 1280x800, 2560x1600, 2880x1800; size window accordingly for screenshot capture, avoid stretching. Preserve old validated secondary assets until replacement.

## Delivery encoding and validation

Apple official [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications), [app preview specs](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications), [app preview guidance](https://developer.apple.com/app-store/app-previews/), [upload instructions](https://developer.apple.com/help/app-store-connect/manage-app-information/upload-app-previews-and-screenshots/). Capture native pixels; iPhone medium 1206x2622/1179x2556, iPad13 2752x2064/2732x2048 landscape; Duo native accepted sizes only. Video iPhone 886x1920 portrait/1920x886 landscape, iPad 1600x1200 landscape, Mac 1920x1080. H.264 progressive max30fps, target 10–12Mbps, 15–30s. No UI width/height distortion. Example only after raw footage accepted:

```sh
# Use a genuine 24s contiguous source sequence; strip sound, add silent AAC track only to meet container specs.
ffmpeg -i "$CAP/raw/ipad13-preview.mov" -f lavfi -i anullsrc=r=48000:cl=stereo -t 24 -map 0:v:0 -map 1:a:0 -vf 'scale=1600:1200:force_original_aspect_ratio=decrease,pad=1600:1200:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=30' -c:v libx264 -profile:v high -level:v 4.0 -pix_fmt yuv420p -b:v 11M -maxrate 12M -bufsize 24M -c:a aac -b:a 256k -movflags +faststart "$CAP/final/ipad13-preview.mp4"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,channels,sample_rate:format=duration -of json "$CAP/final/ipad13-preview.mp4"
# Apply exact accepted width/height to iPhone or Mac; no crop of meaningful UI and no title overlays. Silence verification:
ffmpeg -v info -i "$CAP/final/ipad13-preview.mp4" -map 0:a:0 -af volumedetect -f null - 2>&1 | tail -8
shasum -a 256 "$CAP/raw/"* "$CAP/final/"*
```

Review visual first/middle/last and screenshots at full resolution for private titles, account overlays, misleading UI and stale controls. Record commit, device/runtime, bundle/version, frame sizes, timestamps, hashes, fixture IDs and source original provenance in manifest. Upload to exact existing App Store versions only after outgoing files reviewed; never remove currently accepted media until new sets processed/available. iOS draft 298d1b33… already has appropriate accepted sets and tip review item; Mac 2860b602… separate. Media editing must preserve exact corrected build relationships and no review submit. Existing Creative Assets remain active; conventional preview upload is distinct. If actual Apple UI requires removing app-version item to edit, retain IAP item and re-add only exact app version after media; no final submit.

## Minimum time budget / dependencies

Once exclusive Mac foreground + compile slot granted, approximately 3–5 minutes build one simulator package, 3–4 minutes per iPad/iPhone fresh simulator setup and honest fixture preparation, 3–5 minutes each three screenshot+short preview capture, 2–4 minutes QC/encoding/upload. Core required iPad/iPhone static 3 shots each ~12–18 minutes; adding videos + Duo ~10–15 minutes, native Mac isolated session ~5–10 minutes beyond if safe account already available. If time-constrained, prioritise browser/search/duration+performance screenshot on iPad13 and medium phone, and one native Mac hero; retain accurately matching existing secondary acceptable shots and already approved Creative Assets. No new Mac compile for fresh native screen if isolated account safely available. User's physical iPad remains untouched and available for engineering tests. These estimates exclude Apple processing, foreground authorization, account permission and any unexpected setup failure.

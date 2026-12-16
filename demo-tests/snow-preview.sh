#!/bin/bash
set -euo pipefail
OUT="$RUNNER_TEMP/snow-preview"
APP="$OUT/SnowPreview.app"
mkdir -p "$APP"
SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
ARCH=$(uname -m)
sed '/^import TelegramCore$/d' submodules/WallpaperBackgroundNode/Sources/GhostGramSnowView.swift > "$OUT/GhostGramSnowView.swift"
xcrun swiftc -swift-version 5 -sdk "$SDK" -target "$ARCH-apple-ios15.0-simulator"   submodules/TelegramCore/Sources/TelegramEngine/Payments/GhostGramSnowSettings.swift   "$OUT/GhostGramSnowView.swift" demo-tests/SnowPreview.swift   -framework UIKit -framework Foundation -o "$APP/SnowPreview"
python3 - "$APP/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],"wb") as f:
    plistlib.dump(dict(CFBundleIdentifier="dev.grastey.SnowPreview",CFBundleExecutable="SnowPreview",
        CFBundleName="SnowPreview",CFBundleVersion="1",CFBundleShortVersionString="1.0",
        CFBundlePackageType="APPL",LSRequiresIPhoneOS=True,UILaunchScreen={},
        UIApplicationSceneManifest=dict(
            UIApplicationSupportsMultipleScenes=False,
            UISceneConfigurations=dict(UIWindowSceneSessionRoleApplication=[
                dict(UISceneConfigurationName="Default", UISceneDelegateClassName="SnowPreviewSceneDelegate")
            ])),
        UISupportedInterfaceOrientations=["UIInterfaceOrientationPortrait"]),f)
PY
codesign --force --sign - "$APP"
RUNTIME=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys; print(next(x["identifier"] for x in json.load(sys.stdin)["runtimes"] if x["isAvailable"] and ".iOS-" in x["identifier"]))')
TYPE=$(xcrun simctl list devicetypes -j | python3 -c 'import json,sys; print(next(x["identifier"] for x in json.load(sys.stdin)["devicetypes"] if x["name"].startswith("iPhone 17")))')
UDID=$(xcrun simctl create GhostGramSnowQA "$TYPE" "$RUNTIME")
REC=""
cleanup() {
  if [ -n "$REC" ]; then kill -INT "$REC" 2>/dev/null || true; wait "$REC" 2>/dev/null || true; fi
  xcrun simctl shutdown "$UDID" || true
  xcrun simctl delete "$UDID" || true
}
trap cleanup EXIT
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/snow.mov" >"$OUT/record.log" 2>&1 &
REC=$!
for i in $(seq 1 100); do if grep -q 'Recording started' "$OUT/record.log"; then break; fi; sleep .1; done
xcrun simctl launch "$UDID" dev.grastey.SnowPreview
DATA=$(xcrun simctl get_app_container "$UDID" dev.grastey.SnowPreview data)
for i in $(seq 1 180); do
  if [ -s "$DATA/Documents/snow-qa.json" ]; then break; fi
  sleep 0.5
done
xcrun simctl io "$UDID" screenshot "$OUT/simulator.png"
if [ ! -s "$DATA/Documents/snow-qa.json" ]; then
  echo "SnowPreview did not finish within 90 seconds." >&2
  xcrun simctl spawn "$UDID" log show --last 45s --predicate 'process == "SnowPreview"' >"$OUT/preview.log" || true
  exit 1
fi
kill -INT "$REC"
wait "$REC" || true
REC=""
cp "$DATA/Documents/"*.png "$DATA/Documents/"*.json "$OUT/"
python3 -m pip install --quiet pillow numpy --break-system-packages
python3 - "$OUT" <<'PY'
from pathlib import Path
import json,sys
import numpy as np
from PIL import Image
root=Path(sys.argv[1])
checks=json.loads((root/"snow-qa.json").read_text())
assert checks and all(checks.values()),checks
images={name:np.array(Image.open(root/(name+".png")).convert("RGB")) for name in ["00-off","01-flakes","02-motion","03-circles","04-disabled"]}
base=images["00-off"]
h,w,_=base.shape
def changed(a,b):
    return np.max(np.abs(a.astype(int)-b.astype(int)),axis=2)>12
flakes=changed(base,images["01-flakes"])
circles=changed(base,images["03-circles"])
assert flakes.sum()>200,("No visible snowflakes",int(flakes.sum()))
assert circles.sum()>50,("No visible circles",int(circles.sum()))
assert changed(images["01-flakes"],images["02-motion"]).sum()>100,"Snow is not moving"
geometry=json.loads((root/"snow-size.json").read_text())
scale=w/geometry["width"]
for y in [240,350]:
    region=flakes[int((y+10)*scale):int((y+66)*scale),int(40*scale):int((w/scale-40)*scale)]
    assert region.sum()==0,"Snow covered a message bubble"
assert changed(base,images["04-disabled"]).sum()==0,"Snow remained after disabling"
checks.update(visibleSnowflakePixels=int(flakes.sum()),visibleCirclePixels=int(circles.sum()),messageLayering=True,motion=True)
(root/"snow-qa.json").write_text(json.dumps(checks,indent=2))
print(checks)
PY
if ! command -v ffmpeg >/dev/null; then brew install ffmpeg; fi
# A cold simulator may hold its first frame for over 10 seconds. Keep the
# full timeline and downsample only the contact sheet inputs to limit size.
python3 tools/animation_sheet.py "$OUT/snow.mov" "$OUT/frames" --scale 6 --tile-width 180 --columns 6 --rows 4

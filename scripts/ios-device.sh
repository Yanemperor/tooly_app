#!/bin/bash
# Build an unsigned iOS device app with the installed SDK and no simulator runtime.
set -euo pipefail
cd "$(dirname "$0")/../ios"
out="$PWD/../build/ios-device"
mkdir -p "$out"
plist="$out/Info.plist"
plutil -convert xml1 -o "$plist" Runner/Info.plist
plutil -remove UIMainStoryboardFile "$plist"
plutil -insert CFBundleIcons -json '{"CFBundlePrimaryIcon":{"CFBundleIconFiles":["Icon-App-60x60"]}}' "$plist"
args=(-configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO SYMROOT="$out" OBJROOT="$out/objects")
xcodebuild -project Pods/Pods.xcodeproj -target Pods-Runner "${args[@]}"
xcodebuild -project Runner.xcodeproj -target Runner "${args[@]}" \
  'EXCLUDED_SOURCE_FILE_NAMES=Assets.xcassets Main.storyboard' \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) DEVICE_ONLY' \
  INFOPLIST_FILE="$plist"
app="$out/Release-iphoneos/Runner.app"
cp Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@*.png "$app/"
cp Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage*.png "$app/"
test -d "$app/Base.lproj/LaunchScreen.storyboardc"
test "$(plutil -extract UILaunchStoryboardName raw "$app/Info.plist")" = LaunchScreen
test -x "$app/Runner"
test -f "$app/Frameworks/App.framework/App"
test -f "$app/Frameworks/Flutter.framework/Flutter"
plutil -lint "$app/Info.plist"
echo "Unsigned: $app"
python3 - "$app" "$out/Suiyong-unsigned.ipa" <<'PY'
from pathlib import Path
import sys, zipfile
app = Path(sys.argv[1])
with zipfile.ZipFile(sys.argv[2], 'w', zipfile.ZIP_DEFLATED) as archive:
    for file in app.rglob('*'):
        if file.is_file():
            archive.write(file, 'Payload/Runner.app/' + file.relative_to(app).as_posix())
with zipfile.ZipFile(sys.argv[2]) as archive:
    if archive.testzip() is not None:
        raise ValueError('IPA verification failed')
print(sys.argv[2])
PY

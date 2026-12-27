#!/bin/bash
# builds a release copy and puts it in /Applications
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -project NovaStats.xcodeproj -scheme NovaStats -configuration Release \
  -derivedDataPath build/dd build -quiet

app="build/dd/Build/Products/Release/Nova Stats.app"
dest="/Applications/Nova Stats.app"

# widgets only load from a sandboxed extension, don't install a build without one
if ! codesign -d --entitlements - --xml "$app/Contents/PlugIns/"*.appex 2>/dev/null | grep -q app-sandbox; then
  echo "widget extension isn't sandboxed, not installing" >&2
  exit 1
fi

# xcode makes the build known to macOS too, and widgets found twice get mixed up
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/$app" >/dev/null 2>&1 || true

# goes in with one move: when macOS sees a half copied app it sometimes forgets
# the widgets and takes them off the desktop. an old date on the folder does that too
new="$(mktemp -d)/Nova Stats.app"
ditto "$app" "$new"
xattr -dr com.apple.quarantine "$new" 2>/dev/null || true
touch "$new"

pkill -x "Nova Stats" 2>/dev/null && sleep 1 || true
rm -rf "$dest"
mv "$new" "$dest"
# the old widgets can go on running without their files
pkill -f "^$dest/Contents/PlugIns/" 2>/dev/null || true
open "$dest"
echo "installed $dest"

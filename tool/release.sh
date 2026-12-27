#!/bin/bash
# makes Nova-Stats.dmg and the signed update for the app itself, and publishes
# both as a github release: tool/release.sh 1.0.0
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:?usage: tool/release.sh 1.0.0}"
gh="$(command -v gh || echo "$HOME/.local/bin/gh")"

if [ -n "$(git status --porcelain)" ]; then
  echo "commit your changes first" >&2
  exit 1
fi
if ! grep -q "MARKETING_VERSION = $version;" NovaStats.xcodeproj/project.pbxproj; then
  echo "the project's version isn't $version" >&2
  exit 1
fi

rm -rf build/release
xcodebuild -project NovaStats.xcodeproj -scheme NovaStats -configuration Release \
  -derivedDataPath build/dd build -quiet

app="build/dd/Build/Products/Release/Nova Stats.app"
# the build folder's copy must not compete with the installed one
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/$app" >/dev/null 2>&1 || true
if ! codesign -d --entitlements - --xml "$app/Contents/PlugIns/"*.appex 2>/dev/null | grep -q app-sandbox; then
  echo "widget extension isn't sandboxed, not releasing" >&2
  exit 1
fi
# xcode never changes the folder's date. if two versions have the same one, macOS
# mixes them up and throws the widgets off the desktop
touch "$app"

# updates are signed with a key that lives in the login keychain. the app only
# takes updates signed with the one it knows
sparkle="build/dd/SourcePackages/artifacts/sparkle/Sparkle/bin"
key="$("$sparkle/generate_keys" --account nova-stats-updates -p)"
if [ "$key" != "$(plutil -extract SUPublicEDKey raw "$app/Contents/Info.plist")" ]; then
  echo "the app expects another update key, not releasing" >&2
  exit 1
fi

# the dmg opens to the app next to a link to Applications
mkdir -p build/release/dmg
ditto "$app" "build/release/dmg/Nova Stats.app"
ln -s /Applications build/release/dmg/Applications
hdiutil create -volname "Nova Stats" -srcfolder build/release/dmg -ov -format UDZO build/release/Nova-Stats.dmg -quiet

ditto -c -k --sequesterRsrc --keepParent "$app" build/release/Nova-Stats.zip
signature="$("$sparkle/sign_update" --account nova-stats-updates build/release/Nova-Stats.zip)"
number="$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")"
tool/appcast.sh "$version" "$number" \
  "https://github.com/Mammad-Ali/nova-stats/releases/download/v$version/Nova-Stats.zip" "$signature" \
  > build/release/appcast.xml

git tag "v$version"
git push origin "v$version"
"$gh" release create "v$version" build/release/Nova-Stats.{dmg,zip} build/release/appcast.xml \
  --title "Nova Stats $version" --notes-file .github/release-notes.md
echo "released v$version"

#!/bin/sh
# Builds dist/Pawparazzi.app and dist/Pawparazzi-mac.dmg.
set -e
cd "$(dirname "$0")"
PATH="$HOME/.blood/bin:$PATH"
app=dist/Pawparazzi.app
rm -rf "$app" dist/Pawparazzi-mac.dmg
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp app/Info.plist "$app/Contents/"
cp app/Pawparazzi.icns assets/*.wav cat.metal "$app/Contents/Resources/"
blood build -o "$app/Contents/MacOS/Pawparazzi"
xattr -cr "$app"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

stage=$(mktemp -d)
cp -R "$app" "app/How to open.txt" "$stage/"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -fs HFS+ -volname Pawparazzi -srcfolder "$stage" -format UDZO dist/Pawparazzi-mac.dmg
rm -rf "$stage"
echo "Built $app and dist/Pawparazzi-mac.dmg"

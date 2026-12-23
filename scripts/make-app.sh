#!/bin/zsh
# Builds build/Almanak.app with its widgets. Pass "debug" for a faster build.
# The widgets need the full Xcode. Without it, the app is built without them.
set -e
cd "${0:A:h}/.."
configuration=${1:-release}
xcode=/Applications/Xcode.app/Contents/Developer
extension=build/xcode-mac/Build/Products/${(C)configuration}/AlmanakWidgets.appex

if [[ -d $xcode ]]; then
  # The two builds do not depend on each other.
  DEVELOPER_DIR=$xcode xcodebuild -quiet -project Almanak.xcodeproj -scheme AlmanakWidgets -configuration ${(C)configuration} \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/xcode-mac build &
  widgetBuild=$!
fi
scripts/swift.sh build -c $configuration --product Almanak
binary=$(scripts/swift.sh build -c $configuration --show-bin-path)/Almanak
[[ -n $widgetBuild ]] && wait $widgetBuild

app=build/Almanak.app
rm -rf $app/Contents/PlugIns
mkdir -p $app/Contents/MacOS
cp Resources/Info.plist $app/Contents/Info.plist
# A new file, not new contents in the old one: macOS stops a running copy whose program file changes.
rm -f $app/Contents/MacOS/Almanak
cp "$binary" $app/Contents/MacOS/Almanak
if [[ -n $widgetBuild ]]; then
  mkdir -p $app/Contents/PlugIns
  cp -R $extension $app/Contents/PlugIns/
  codesign --force --sign - --entitlements Resources/MacWidgets.entitlements $app/Contents/PlugIns/AlmanakWidgets.appex
fi
# Signed for this Mac only. macOS may ask for calendar access again after a rebuild.
codesign --force --sign - $app
echo "Built $PWD/$app"

#!/bin/zsh
# Builds build/Almanak.app with its widgets. Pass "debug" for a faster build,
# or "download" for the zip people download: it also runs on Macs with Intel chips.
# The widgets need the full Xcode. Without it, the app is built without them.
set -e
cd "${0:A:h}/.."
configuration=${1:-release}
if [[ $configuration == download ]]; then
  forDownload=1
  configuration=release
fi
xcode=/Applications/Xcode.app/Contents/Developer
extension=build/xcode-mac/Build/Products/${(C)configuration}/AlmanakWidgets.appex

if [[ -d $xcode ]]; then
  # The two builds do not depend on each other.
  DEVELOPER_DIR=$xcode xcodebuild -quiet -project Almanak.xcodeproj -scheme AlmanakMacWidgets -configuration ${(C)configuration} \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/xcode-mac build &
  widgetBuild=$!
fi
scripts/swift.sh build -c $configuration --product Almanak
binary=$(scripts/swift.sh build -c $configuration --show-bin-path)/Almanak
[[ -n $widgetBuild ]] && wait $widgetBuild
if [[ -n $forDownload ]]; then
  [[ -n $widgetBuild ]] || { echo "The download needs the widgets, so it needs the full Xcode."; exit 1 }
  # Its own folder: in a shared one, the second build replaces the first.
  intel=(--triple x86_64-apple-macosx15.0 --scratch-path .build/intel)
  scripts/swift.sh build -c release $intel --product Almanak
  lipo -create "$binary" "$(scripts/swift.sh build -c release $intel --show-bin-path)/Almanak" -output build/Almanak-universal
  binary=build/Almanak-universal
fi

app=build/Almanak.app
rm -rf $app/Contents/PlugIns
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp Resources/Info.plist $app/Contents/Info.plist
cp LICENSE Resources/AppIcon.icns $app/Contents/Resources/
# A new file, not new contents in the old one: macOS stops a running copy whose program file changes.
rm -f $app/Contents/MacOS/Almanak
cp "$binary" $app/Contents/MacOS/Almanak
if [[ -n $widgetBuild ]]; then
  mkdir -p $app/Contents/PlugIns
  cp -R $extension $app/Contents/PlugIns/
  codesign --force --sign - --entitlements Resources/MacWidgets.entitlements $app/Contents/PlugIns/AlmanakWidgets.appex
fi
# Signed without an Apple developer account. macOS may ask for calendar access again after a rebuild.
codesign --force --sign - $app
echo "Built $PWD/$app"
if [[ -n $forDownload ]]; then
  zip=build/Almanak-$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist).zip
  rm -f $zip
  # Without hidden "._" files, which some unzip programs would leave inside the app.
  ditto -c -k --norsrc --noextattr --keepParent $app $zip
  echo "Packed $PWD/$zip"
fi

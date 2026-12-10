#!/bin/sh
# The app for a Mac, where there is no Xcode: the package's own Mac program, built for release and put
# together as Viridian.app, with the icon the iPhone app has. Signed by nobody (ad hoc): it runs where it
# was built, and anywhere else once its owner has said so (System Settings, Privacy & Security, Open Anyway).
#
#   sh Mac/make_app.sh [OUT]      from this folder; OUT is where Viridian.app and Viridian-mac.zip go
#                                 (default: /tmp/viridian-mac)
#
# For the Mac it is built on only (Apple silicon here): one architecture is what the command line tools build.
set -eu
out="${1:-/tmp/viridian-mac}"
sdk="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk}"
build="${VIRIDIAN_BUILD:-1}"
swift build -c release --sdk "$sdk" --product ViridianMac
rm -rf "$out"
app="$out/Viridian.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/ViridianMac "$app/Contents/MacOS/Viridian"
set_="$out/AppIcon.iconset"
mkdir -p "$set_"
for size in 16 32 128 256 512; do
  sips -z $size $size App/Assets.xcassets/AppIcon.appiconset/icon-1024.png --out "$set_/icon_${size}x${size}.png" >/dev/null
  twice=$((size * 2))
  sips -z $twice $twice App/Assets.xcassets/AppIcon.appiconset/icon-1024.png --out "$set_/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$set_" -o "$app/Contents/Resources/AppIcon.icns"
rm -rf "$set_"
sed "s/@BUILD@/$build/" Mac/Info.plist > "$app/Contents/Info.plist"
codesign --force --deep -s - "$app"
ditto -c -k --keepParent "$app" "$out/Viridian-mac.zip"
echo "$app"
echo "$out/Viridian-mac.zip"

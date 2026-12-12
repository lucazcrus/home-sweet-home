#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."

if [ "$(uname -s)" != Darwin ]; then
  printf 'Build the macOS app on a Mac with the Xcode Command Line Tools.\n' >&2
  exit 1
fi

npm run build
out="$PWD/dist-mac"
mkdir -p "$out"
stage=$(mktemp -d "$out/.build.XXXXXX")
app='Home Sweet Home.app'
cleanup() {
  if [ -d "$stage/previous.app" ] && [ ! -e "$out/$app" ]; then
    mv "$stage/previous.app" "$out/$app"
  fi
  rm -rf "$stage"
}
trap cleanup EXIT

bundle="$stage/$app"
resources="$bundle/Contents/Resources"
mkdir -p "$bundle/Contents/MacOS" "$resources"
ditto dist "$resources/Web"
version=$(node -p "require('./package.json').version")

cat > "$bundle/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key><string>Home Sweet Home</string>
  <key>CFBundleName</key><string>Home Sweet Home</string>
  <key>CFBundleExecutable</key><string>HomeSweetHome</string>
  <key>CFBundleIdentifier</key><string>com.lucazcrus.homesweethome</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>CFBundleIconFile</key><string>Home.icns</string>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>com.lucazcrus.homesweethome.spotify</string>
    <key>CFBundleURLSchemes</key><array><string>homesweethomespotify</string></array>
  </dict></array>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

target="$(uname -m)-apple-macos13.0"
sdk=${MACOS_SDK_PATH:-"$(xcode-select -p)/SDKs/MacOSX.sdk"}
if [ ! -d "$sdk" ] && [ -z "${MACOS_SDK_PATH:-}" ]; then
  sdk=$(xcrun --sdk macosx --show-sdk-path)
fi
cache="$out/.swift-module-cache"
swiftc -sdk "$sdk" -module-cache-path "$cache" -target "$target" -O tools/macos/main.swift tools/macos/SpotifyConnect.swift tools/macos/SpotifyOAuth.swift tools/macos/HouseToolbar.swift tools/macos/WeatherBridge.swift \
  -o "$bundle/Contents/MacOS/HomeSweetHome"
swiftc -sdk "$sdk" -module-cache-path "$cache" -target "$target" tools/macos/icon.swift -o "$stage/draw-icon"
"$stage/draw-icon" "$stage/Home.png"
sips -s format icns "$stage/Home.png" --out "$resources/Home.icns"
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"

if [ -e "$out/$app" ]; then
  mv "$out/$app" "$stage/previous.app"
fi
mv "$bundle" "$out/$app"
printf '\nApp ready at %s\n' "$out/$app"

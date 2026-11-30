#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$DIR"

VERSION="${APP_VERSION:-${1:-1.0.0}}"
ARCH="${APP_ARCH:-universal}"
echo "=== Building Niuyouguo Player v${VERSION} (${ARCH}) (Go + Wails with production tags) ==="
mkdir -p bin
export CGO_ENABLED=1

if [ "$ARCH" = "universal" ]; then
    echo "=== Building arm64 and amd64 binaries for Universal build ==="
    GOARCH=arm64 go build -tags production -ldflags "-s -w -extldflags '-framework UniformTypeIdentifiers'" -o "bin/niuyouguo-player-arm64" .
    GOARCH=amd64 go build -tags production -ldflags "-s -w -extldflags '-framework UniformTypeIdentifiers'" -o "bin/niuyouguo-player-amd64" .
    lipo -create -output "bin/niuyouguo-player" "bin/niuyouguo-player-arm64" "bin/niuyouguo-player-amd64"
else
    GOARCH="${ARCH}" go build -tags production -ldflags "-s -w -extldflags '-framework UniformTypeIdentifiers'" -o "bin/niuyouguo-player" .
fi

APP_NAME="牛油果短剧"
APP_BUNDLE="bin/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS="${CONTENTS}/MacOS"
RESOURCES="${CONTENTS}/Resources"

echo "=== Creating macOS App Bundle ==="
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS}" "${RESOURCES}"

cp "bin/niuyouguo-player" "${MACOS}/niuyouguo-player"
chmod +x "${MACOS}/niuyouguo-player"

if [ -f "bin/ffmpeg" ]; then
    echo "=== Bundling ffmpeg ==="
    cp "bin/ffmpeg" "${MACOS}/ffmpeg"
    chmod +x "${MACOS}/ffmpeg"
fi

echo "=== Bundling decryptor worker assets ==="
mkdir -p "${RESOURCES}/decryptor"
cp pkg/media/decryptor/xg_worker.js "${RESOURCES}/decryptor/"
cp pkg/media/decryptor/decrypt_helper.cjs "${RESOURCES}/decryptor/"

cat << EOF > "${CONTENTS}/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleName</key>
    <string>牛油果短剧</string>
    <key>CFBundleDisplayName</key>
    <string>牛油果短剧</string>
    <key>CFBundleIdentifier</key>
    <string>com.niuyouguo.player</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleExecutable</key>
    <string>niuyouguo-player</string>
    <key>LSMinimumSystemVersion</key>
    <string>11.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSRequiresAquaSystemAppearance</key>
    <false/>
</dict>
</plist>
EOF

if [ -f "$DIR/build/appicon.icns" ]; then
    echo "=== Copying prebuilt ICNS icon ==="
    cp "$DIR/build/appicon.icns" "${RESOURCES}/appicon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string appicon" "${CONTENTS}/Info.plist"
elif [ -f "$ICON_SOURCE" ]; then
    echo "=== Generating ICNS icon ==="
    ICONSET="bin/app.iconset"
    rm -rf "${ICONSET}"
    mkdir -p "${ICONSET}"

    sips -z 16 16     "$ICON_SOURCE" --out "${ICONSET}/icon_16x16.png" >/dev/null
    sips -z 32 32     "$ICON_SOURCE" --out "${ICONSET}/icon_16x16@2x.png" >/dev/null
    sips -z 32 32     "$ICON_SOURCE" --out "${ICONSET}/icon_32x32.png" >/dev/null
    sips -z 64 64     "$ICON_SOURCE" --out "${ICONSET}/icon_32x32@2x.png" >/dev/null
    sips -z 128 128   "$ICON_SOURCE" --out "${ICONSET}/icon_128x128.png" >/dev/null
    sips -z 256 256   "$ICON_SOURCE" --out "${ICONSET}/icon_128x128@2x.png" >/dev/null
    sips -z 256 256   "$ICON_SOURCE" --out "${ICONSET}/icon_256x256.png" >/dev/null
    sips -z 512 512   "$ICON_SOURCE" --out "${ICONSET}/icon_256x256@2x.png" >/dev/null
    sips -z 512 512   "$ICON_SOURCE" --out "${ICONSET}/icon_512x512.png" >/dev/null
    sips -z 1024 1024 "$ICON_SOURCE" --out "${ICONSET}/icon_512x512@2x.png" >/dev/null

    iconutil -c icns "${ICONSET}" -o "${RESOURCES}/appicon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string appicon" "${CONTENTS}/Info.plist"
    rm -rf "${ICONSET}"
fi

echo "=== Ad-hoc signing & removing quarantine ==="
codesign --force --deep --sign - "${APP_BUNDLE}"
xattr -cr "${APP_BUNDLE}"

echo "=== Packaging DMG & ZIP ==="
DMG_PATH="bin/${APP_NAME}-${VERSION}-${ARCH}.dmg"
ZIP_PATH="bin/${APP_NAME}-${VERSION}-${ARCH}.zip"
rm -f "${DMG_PATH}" "${ZIP_PATH}"
hdiutil create -volname "${APP_NAME}" -srcfolder "${APP_BUNDLE}" -ov -format UDZO "${DMG_PATH}"
xattr -cr "${DMG_PATH}"
(cd bin && zip -r -y -q "${APP_NAME}-${VERSION}-${ARCH}.zip" "${APP_NAME}.app")

echo "=== Packaging Complete ==="
echo "App Bundle: ${APP_BUNDLE}"
echo "DMG:        ${DMG_PATH}"
echo "ZIP:        ${ZIP_PATH}"
ls -lh "${DMG_PATH}" "${ZIP_PATH}"

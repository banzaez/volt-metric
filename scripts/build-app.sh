#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "Building VoltMetric (release)..."
swift build -c release

APP_DIR="$ROOT_DIR/build/VoltMetric.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
BIN_PATH="$ROOT_DIR/.build/release/VoltMetric"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$ROOT_DIR/assets"

cp "$BIN_PATH" "$MACOS_DIR/VoltMetric"
chmod +x "$MACOS_DIR/VoltMetric"

echo "Generating AppIcon (Assets.car + AppIcon.icns)..."
TEMP_ICON_DIR="$(mktemp -d)"
ICONSET_DIR="$TEMP_ICON_DIR/AppIcon.iconset"
XCASSETS_DIR="$TEMP_ICON_DIR/Assets.xcassets"
APPICONSET_DIR="$XCASSETS_DIR/AppIcon.appiconset"
mkdir -p "$ICONSET_DIR" "$APPICONSET_DIR"
trap 'rm -rf "$TEMP_ICON_DIR"' EXIT

"$MACOS_DIR/VoltMetric" --render-icon "$TEMP_ICON_DIR/master-fullbleed.png"
"$MACOS_DIR/VoltMetric" --render-preview-icon "$ROOT_DIR/assets/app-icon.png"

for sz in 16 32 128 256 512; do
    sips -z "$sz" "$sz" "$TEMP_ICON_DIR/master-fullbleed.png" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
    cp "$ICONSET_DIR/icon_${sz}x${sz}.png" "$APPICONSET_DIR/icon_${sz}x${sz}.png"
    sz2=$((sz * 2))
    sips -z "$sz2" "$sz2" "$TEMP_ICON_DIR/master-fullbleed.png" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
    cp "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" "$APPICONSET_DIR/icon_${sz}x${sz}@2x.png"
done

cat > "$XCASSETS_DIR/Contents.json" << 'EOF'
{
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
EOF

cat > "$APPICONSET_DIR/Contents.json" << 'EOF'
{
  "images" : [
    { "filename" : "icon_16x16.png", "idiom" : "mac", "scale" : "1x", "size" : "16x16" },
    { "filename" : "icon_16x16@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "16x16" },
    { "filename" : "icon_32x32.png", "idiom" : "mac", "scale" : "1x", "size" : "32x32" },
    { "filename" : "icon_32x32@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "32x32" },
    { "filename" : "icon_128x128.png", "idiom" : "mac", "scale" : "1x", "size" : "128x128" },
    { "filename" : "icon_128x128@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "128x128" },
    { "filename" : "icon_256x256.png", "idiom" : "mac", "scale" : "1x", "size" : "256x256" },
    { "filename" : "icon_256x256@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "256x256" },
    { "filename" : "icon_512x512.png", "idiom" : "mac", "scale" : "1x", "size" : "512x512" },
    { "filename" : "icon_512x512@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "512x512" }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
EOF

if command -v xcrun >/dev/null 2>&1 && xcrun --find actool >/dev/null 2>&1; then
    xcrun actool "$XCASSETS_DIR" \
        --compile "$RESOURCES_DIR" \
        --platform macosx \
        --minimum-deployment-target 14.0 \
        --app-icon AppIcon \
        --output-partial-info-plist "$TEMP_ICON_DIR/assetcatalog_generated_info.plist" >/dev/null
fi

if [ ! -f "$RESOURCES_DIR/AppIcon.icns" ]; then
    iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ru</string>
    <key>CFBundleExecutable</key>
    <string>VoltMetric</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.voltmetric.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>VoltMetric</string>
    <key>CFBundleDisplayName</key>
    <string>VoltMetric</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Ad-hoc signing VoltMetric.app..."
codesign --force --deep --sign - "$APP_DIR"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
    "$LSREGISTER" -f "$APP_DIR" >/dev/null 2>&1 || true
fi
touch "$APP_DIR"

echo "Done: $APP_DIR"

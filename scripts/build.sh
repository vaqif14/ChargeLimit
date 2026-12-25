#!/bin/zsh
# Builds dist/ChargeLimit.app (ad-hoc signed, for this Mac).
set -euo pipefail
cd "${0:A:h}/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift build -c release
app=dist/ChargeLimit.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers"
cp "$(swift build -c release --show-bin-path)/ChargeLimit" "$app/Contents/MacOS/ChargeLimit"
cp "$(swift build -c release --show-bin-path)/ChargeLimitHelper" "$app/Contents/Helpers/ChargeLimitHelper"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.chargelimit</string>
<key>CFBundleName</key><string>ChargeLimit</string>
<key>CFBundleExecutable</key><string>ChargeLimit</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>2.2.0</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>26.4</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --options runtime --identifier local.chargelimit.helper --sign - "$app/Contents/Helpers/ChargeLimitHelper"
codesign --force --options runtime --sign - "$app"
codesign --verify --strict "$app"
echo "$app"

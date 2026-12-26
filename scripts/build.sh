#!/bin/bash
# 編譯並打包成 build/MouseDetect.app。只需要 Xcode Command Line Tools。
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64 --product MouseDetect
binary="$(swift build -c release --arch arm64 --show-bin-path)/MouseDetect"

app=build/MouseDetect.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"

# 有 Developer ID 或自簽憑證時可用 SIGN_IDENTITY 指定；預設為 ad-hoc 簽章。
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "完成：$PWD/$app"

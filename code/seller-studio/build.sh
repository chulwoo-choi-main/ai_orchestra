#!/bin/bash
# 셀러 스튜디오 앱을 만든다. 결과: dist/셀러 스튜디오.app
# --check 폴더: 시험용 앱(폴더/check.app). --package 폴더: 다른 맥에 설치할 앱(폴더/셀러 스튜디오.app)
set -euo pipefail
cd "$(dirname "$0")"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/셀러 스튜디오.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$WORK/icon.iconset" dist

SOURCES=()
while IFS= read -r file; do SOURCES+=("$file"); done < <(find Sources -name "*.swift" | sort)
swiftc -O -wmo -num-threads 6 -swift-version 5 -target arm64-apple-macosx14.0 -o "$APP/Contents/MacOS/SellerStudio" "${SOURCES[@]}"

cp settings.env install-*.sh tools/voice.py tools/voice_lines.py tools/voice_natural.py tools/image.py tools/video.py "$APP/Contents/Resources/"
cp -R tools/voices "$APP/Contents/Resources/voices"
swift tools/icon.swift "$WORK/icon.png"
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon.png" --out "$WORK/icon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$WORK/icon.png" --out "$WORK/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/icon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>셀러 스튜디오</string>
<key>CFBundleDisplayName</key><string>셀러 스튜디오</string>
<key>CFBundleIdentifier</key><string>local.orchestra.seller-studio</string>
<key>CFBundleExecutable</key><string>SellerStudio</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleDevelopmentRegion</key><string>ko</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSDocumentsFolderUsageDescription</key><string>만든 숏폼과 상세페이지를 저장합니다.</string>
<key>NSDownloadsFolderUsageDescription</key><string>[다운로드]를 누른 제품 이미지를 다운로드 폴더에 저장합니다.</string>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>이미지</string>
<key>CFBundleTypeRole</key><string>Viewer</string>
<key>LSHandlerRank</key><string>None</string>
<key>LSItemContentTypes</key><array><string>public.image</string></array>
</dict></array>
</dict></plist>
P
# 앱을 다른 곳으로 옮겨도 결과를 저장할 Orchestra 폴더를 찾을 수 있게 적어 둔다.
[ "${1:-}" = --package ] || plutil -insert OrchestraFolder -string "$(cd ../.. && pwd)" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" 2>/dev/null
# 설정값이 잘못됐으면 여기서 멈추고, 전에 만든 앱은 그대로 둔다.
"$APP/Contents/MacOS/SellerStudio" --cli settings
[ "${1:-}" = --check ] && { rm -rf "${2:?}/check.app"; ditto "$APP" "$2/check.app"; echo "시험용: $2/check.app"; exit 0; }
[ "${1:-}" = --package ] && { ditto "$APP" "${2:?}/셀러 스튜디오.app"; exit 0; }
rm -rf "dist/셀러 스튜디오.app"
ditto "$APP" "dist/셀러 스튜디오.app"
echo "완료: $(pwd)/dist/셀러 스튜디오.app"

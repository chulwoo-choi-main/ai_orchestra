#!/bin/bash
# 다른 맥에 설치할 파일을 만든다. 결과: dist/셀러 스튜디오 설치.pkg
# 앱만 들어 있고, 폰트와 AI 프로그램과 모델은 앱이 처음 켜질 때 내려받아 설치한다(Sources/Setup).
set -euo pipefail
cd "$(dirname "$0")"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/root" "$WORK/scripts" "$WORK/resources" dist
./build.sh --package "$WORK"
# pkgbuild는 한글 이름을 자음과 모음으로 풀어 적은 것(NFD)만 읽는다.
APP="$(printf '셀러 스튜디오' | iconv -f UTF-8 -t UTF-8-MAC).app"
ditto "$WORK/셀러 스튜디오.app" "$WORK/root/$APP"
VERSION=$(date +%Y.%m.%d)

# 이 맥의 다른 곳에 있는 같은 앱을 찾아 덮어쓰지 않고 언제나 응용 프로그램 폴더에 넣는다.
pkgbuild --analyze --root "$WORK/root" "$WORK/parts.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$WORK/parts.plist"
plutil -replace 0.BundleIsVersionChecked -bool NO "$WORK/parts.plist"

# 설치를 마치면 로그인한 사용자로 앱을 연다. 열지 못해도 설치는 성공이다.
cat > "$WORK/scripts/postinstall" <<'P'
#!/bin/bash
user=$(stat -f %Su /dev/console)
[ "$user" = root ] || launchctl asuser "$(id -u "$user")" sudo -u "$user" open "$2/셀러 스튜디오.app" || true
exit 0
P
chmod +x "$WORK/scripts/postinstall"
pkgbuild --root "$WORK/root" --component-plist "$WORK/parts.plist" --scripts "$WORK/scripts" --identifier local.orchestra.seller-studio.pkg --version "$VERSION" --install-location /Applications "$WORK/app.pkg" >/dev/null

cat > "$WORK/resources/welcome.html" <<'P'
<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><style>body{font:13px -apple-system;line-height:1.6}@media(prefers-color-scheme:dark){body{color:#eee}}</style></head><body>
<p><b>셀러 스튜디오</b>를 응용 프로그램 폴더에 설치해요.</p>
<p>설치를 마치면 앱이 열리고, 폰트와 AI 프로그램, 음성·이미지·동영상 모델을 인터넷에서 자동으로 받아요. 처음 한 번만 하고, 중간에 꺼도 이어서 받아요.</p>
<ul><li>애플 실리콘(M1 이상) 맥, macOS 14 이상</li><li>저장 공간 약 25GB</li><li>음성, 이미지, 동영상 모델은 메모리 16GB 이상에서 설치돼요</li></ul>
<p>AI 로그인(클로드, 코덱스, 안티그래비티 중 한 곳)은 앱이 열린 뒤 직접 해 주세요.</p></body></html>
P
cat > "$WORK/distribution.xml" <<P
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
<title>셀러 스튜디오</title>
<welcome file="welcome.html" mime-type="text/html"/>
<options customize="never" require-scripts="false" hostArchitectures="arm64"/>
<domains enable_localSystem="true"/>
<allowed-os-versions><os-version min="14.0"/></allowed-os-versions>
<choices-outline><line choice="app"/></choices-outline>
<choice id="app" title="셀러 스튜디오"><pkg-ref id="local.orchestra.seller-studio.pkg"/></choice>
<pkg-ref id="local.orchestra.seller-studio.pkg" version="$VERSION">app.pkg</pkg-ref>
</installer-gui-script>
P
productbuild --distribution "$WORK/distribution.xml" --resources "$WORK/resources" --package-path "$WORK" "$WORK/out.pkg" >/dev/null
mv -f "$WORK/out.pkg" "dist/셀러 스튜디오 설치.pkg"
echo "완료: $(pwd)/dist/셀러 스튜디오 설치.pkg"

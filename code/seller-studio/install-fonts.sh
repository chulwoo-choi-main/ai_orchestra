#!/bin/bash
# 프리텐다드 4종(Pretendard, GOV, JP, Std. SIL Open Font License)을 내 계정의 폰트 폴더에 설치한다. 이미 있는 파일은 바꾸지 않는다.
set -euo pipefail
cd "$(dirname "$0")"
source ./settings.env
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$HOME/Library/Fonts"
for entry in ${FONT_FILES//,/ }; do
  name=${entry%%:*}
  [ "$(find "$HOME/Library/Fonts" -name "$name-*.otf" | wc -l)" -ge 9 ] && continue
  curl -fsSL --retry 3 -o "$WORK/$name.zip" "$FONT_URL/v$FONT_VERSION/$name-$FONT_VERSION.zip"
  echo "${entry#*:}  $WORK/$name.zip" | shasum -a 256 -c - >/dev/null || { echo "받은 폰트 파일이 공식 파일과 달라요: $name" >&2; exit 1; }
  unzip -qj "$WORK/$name.zip" 'public/static/*.otf' -d "$WORK/$name"
  for font in "$WORK/$name"/*.otf; do
    [ -e "$HOME/Library/Fonts/$(basename "$font")" ] || cp "$font" "$HOME/Library/Fonts/"
  done
done
echo "완료: $HOME/Library/Fonts"

#!/bin/bash
# 전에 생긴 오류가 다시 생기지 않는지 확인한다. 앱과 결과 폴더는 건드리지 않는다.
set -euo pipefail
cd "$(dirname "$0")"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
python3 -B tools/check-layers.py
SOURCES=()
while IFS= read -r file; do SOURCES+=("$file"); done < <(find Sources tests -name "*.swift" ! -path "Sources/Start/main.swift" | sort)
swiftc -Onone -num-threads 6 -suppress-warnings -swift-version 5 -target arm64-apple-macosx14.0 -o "$WORK/test" "${SOURCES[@]}"
cp settings.env "$WORK/"
"$WORK/test"

#!/bin/bash
# AI 프로그램 하나를 만든 회사의 공식 설치 프로그램으로 설치한다. 로그인은 하지 않는다.
# 사용법: ./install-ai.sh codex|claude|antigravity
set -euo pipefail
cd "$(dirname "$0")"
source ./settings.env
case "${1:-}" in
  codex) URL=$CODEX_INSTALLER ;;
  claude) URL=$CLAUDE_INSTALLER ;;
  antigravity) URL=$ANTIGRAVITY_INSTALLER ;;
  *) echo "codex, claude, antigravity 중 하나를 적어 주세요." >&2; exit 1 ;;
esac
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
# 받다가 끊긴 설치 프로그램을 실행하지 않도록 다 받은 뒤에 실행한다.
curl -fsSL --retry 3 -o "$WORK/install.sh" "$URL"
cd "$HOME"
CODEX_NON_INTERACTIVE=1 bash "$WORK/install.sh" </dev/null

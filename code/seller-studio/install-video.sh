#!/bin/bash
# 숏폼 장면을 움직이게 하는 동영상 모델(LTX-Video 2B)을 앱 전용 폴더에 설치한다. 약 11GB를 쓴다. 메모리 16GB 이상인 애플 실리콘 맥이 필요하다.
# 모델 사용 조건: https://huggingface.co/Lightricks/LTX-Video 의 LTX-Video-Open-Weights-License-0.X.txt (판매용으로 쓸 수 있고, AI로 만들었다고 밝혀야 한다)
# 지우려면 아래 폴더를 삭제한다. 다른 Python이나 터미널 설정은 바꾸지 않는다.
set -euo pipefail
cd "$(dirname "$0")"
source ./settings.env
DIR="${VIDEO_ENGINE_DIR/#\~/$HOME}"
mkdir -p "$DIR/bin"
cd "$DIR"
# 끝까지 마치지 못했으면 이 표시가 남아, 앱이 설치되지 않은 것으로 본다. 다시 실행하면 이어서 받는다.
touch .installing
export UV_CACHE_DIR="$DIR/cache" UV_PYTHON_INSTALL_DIR="$DIR/python" HF_XET_CACHE="$DIR/cache/xet"
[ -x bin/uv ] || curl -LsSf https://astral.sh/uv/$UV_VERSION/install.sh | UV_UNMANAGED_INSTALL="$DIR/bin" sh
[ -x env/bin/python ] || bin/uv venv --managed-python --python "$PYTHON_VERSION" env
bin/uv pip install --python env/bin/python $VIDEO_PACKAGES
env/bin/hf download "$VIDEO_MODEL" --include "$VIDEO_FILE" --include "LTX-Video-Open-Weights-License-0.X.txt" --include "tokenizer/*" --revision "$VIDEO_REVISION" --local-dir model
env/bin/hf download "$VIDEO_CONFIG_MODEL" --include "vae/config.json" --include "transformer/config.json" --include "scheduler/*" --revision "$VIDEO_CONFIG_REVISION" --local-dir config
env/bin/hf download "$VIDEO_TEXT_MODEL" "$VIDEO_TEXT_FILE" --revision "$VIDEO_TEXT_REVISION" --local-dir text
rm -rf cache
rm -f .installing
echo "완료: $DIR"

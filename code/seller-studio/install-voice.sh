#!/bin/bash
# 숏폼 음성(Supertonic 3, 여자 5명과 남자 5명)을 앱 전용 폴더에 설치한다. 약 0.6GB를 쓴다. 애플 실리콘 맥이 필요하다.
# 지우려면 아래 폴더를 삭제한다. 다른 Python이나 터미널 설정은 바꾸지 않는다.
set -euo pipefail
cd "$(dirname "$0")"
source ./settings.env
DIR="${VOICE_ENGINE_DIR/#\~/$HOME}"
mkdir -p "$DIR/bin"
cd "$DIR"
# 끝까지 마치지 못했으면 이 표시가 남아, 앱이 설치되지 않은 것으로 본다. 다시 실행하면 이어서 받는다.
touch .installing
export UV_CACHE_DIR="$DIR/cache" UV_PYTHON_INSTALL_DIR="$DIR/python" HF_XET_CACHE="$DIR/cache/xet"
[ -x bin/uv ] || curl -LsSf https://astral.sh/uv/$UV_VERSION/install.sh | UV_UNMANAGED_INSTALL="$DIR/bin" sh
[ -x env/bin/python ] || bin/uv venv --managed-python --python "$PYTHON_VERSION" env
bin/uv pip install --python env/bin/python "$VOICE_PACKAGE" huggingface_hub
env/bin/hf download "$VOICE_MODEL" LICENSE config.json voice_styles/{F,M}{1,2,3,4,5}.json \
  onnx/tts.json onnx/unicode_indexer.json onnx/duration_predictor.onnx onnx/text_encoder.onnx onnx/vector_estimator.onnx onnx/vocoder.onnx \
  --revision "$VOICE_REVISION" --local-dir model
rm -rf cache
rm -f .installing
echo "완료: $DIR"

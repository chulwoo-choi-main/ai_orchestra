#!/bin/bash
# 숏폼 음성(Supertonic 3의 여성 목소리 F1)을 앱 전용 폴더에 설치한다. 약 0.6GB를 쓴다. 애플 실리콘 맥이 필요하다.
# 지우려면 아래 폴더를 삭제한다. 다른 Python이나 터미널 설정은 바꾸지 않는다.
set -euo pipefail
DIR="$HOME/Library/Application Support/SellerStudio/voice-supertonic"
MODEL=Supertone/supertonic-3
REVISION=3cadd1ee6394adea1bd021217a0e650ede09a323
mkdir -p "$DIR/bin"
cd "$DIR"
export UV_CACHE_DIR="$DIR/cache" UV_PYTHON_INSTALL_DIR="$DIR/python" HF_XET_CACHE="$DIR/cache/xet"
[ -x bin/uv ] || curl -LsSf https://astral.sh/uv/0.14.0/install.sh | UV_UNMANAGED_INSTALL="$DIR/bin" sh
[ -x env/bin/python ] || bin/uv venv --managed-python --python cpython-3.12-macos-aarch64-none env
bin/uv pip install --python env/bin/python supertonic==1.3.1 huggingface_hub
env/bin/hf download "$MODEL" LICENSE config.json voice_styles/F1.json \
  onnx/tts.json onnx/unicode_indexer.json onnx/duration_predictor.onnx onnx/text_encoder.onnx onnx/vector_estimator.onnx onnx/vocoder.onnx \
  --revision "$REVISION" --local-dir model
rm -rf cache
echo "완료: $DIR"

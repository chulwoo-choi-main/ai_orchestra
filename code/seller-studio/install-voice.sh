#!/bin/bash
# 숏폼 음성(Qwen3-TTS 소희)을 앱 전용 폴더에 설치한다. 약 4GB를 쓴다. 애플 실리콘 맥이 필요하다.
# 지우려면 아래 폴더를 삭제한다. 다른 Python이나 터미널 설정은 바꾸지 않는다.
set -euo pipefail
DIR="$HOME/Library/Application Support/SellerStudio/voice"
MODEL=mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit
REVISION=41d3337e8b7f2843a75841595fc14e4b9a7a4b96
mkdir -p "$DIR/bin"
cd "$DIR"
export UV_CACHE_DIR="$DIR/cache" UV_PYTHON_INSTALL_DIR="$DIR/python"
[ -x bin/uv ] || curl -LsSf https://astral.sh/uv/0.14.0/install.sh | UV_UNMANAGED_INSTALL="$DIR/bin" sh
[ -x env/bin/python ] || bin/uv venv --managed-python --python cpython-3.12-macos-aarch64-none env
bin/uv pip install --python env/bin/python mlx-audio==0.6.13 huggingface_hub
env/bin/hf download "$MODEL" --revision "$REVISION" --local-dir model
rm -rf cache
echo "완료: $DIR"

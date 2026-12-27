#!/bin/bash
# 상품 이미지를 만드는 모델(FLUX.2 klein 4B, Apache 2.0)을 앱 전용 폴더에 설치한다. 약 6GB를 쓴다. 메모리 16GB 이상인 애플 실리콘 맥이 필요하다.
# 지우려면 아래 폴더를 삭제한다. 다른 Python이나 터미널 설정은 바꾸지 않는다.
set -euo pipefail
DIR="$HOME/Library/Application Support/SellerStudio/image"
MODEL=Runpod/FLUX.2-klein-4B-mflux-4bit
REVISION=7ee1b3aa8178a1240050490072196a57da2bf2a9
mkdir -p "$DIR/bin"
cd "$DIR"
export UV_CACHE_DIR="$DIR/cache" UV_PYTHON_INSTALL_DIR="$DIR/python"
[ -x bin/uv ] || curl -LsSf https://astral.sh/uv/0.14.0/install.sh | UV_UNMANAGED_INSTALL="$DIR/bin" sh
[ -x env/bin/python ] || bin/uv venv --managed-python --python cpython-3.12-macos-aarch64-none env
bin/uv pip install --python env/bin/python mflux==0.25.0 huggingface_hub
env/bin/hf download "$MODEL" --revision "$REVISION" --local-dir model
rm -rf cache
echo "완료: $DIR"

"""상품 사진을 참고해 새 장면의 이미지를 만든다(FLUX.2 klein 4B). 이 맥 안에서만 실행한다.

사용법: python image.py 모델폴더 작업폴더
작업폴더의 0.json, 1.json …을 차례로 읽어 그리고, 다 그리면 0.jpg처럼 저장한다. 만들지 못하면 0.fail을 남긴다.
작업: {"prompt": 영어 설명, "width": 가로, "height": 세로, "seed": 숫자, "references": [사진 경로]}
모델을 한 번만 읽도록 다음 작업이 올 때까지 기다린다. 앱이 끝내거나 작업폴더가 없어지면 끝난다.
"""
import json
import os
import sys
import time
from pathlib import Path

import mlx.core as mx
from mflux.models.common.config.model_config import ModelConfig
from mflux.models.flux2.model.flux2_text_encoder.prompt_encoder import Flux2PromptEncoder
from mflux.models.flux2.variants import Flux2KleinEdit
from mflux.models.flux2.variants.edit import flux2_klein_edit

# 앱이 settings.env의 값을 환경 변수로 넘긴다.
STEPS = int(os.environ["IMAGE_STEPS"])


def encode_text(prompt, *, tokenizer, text_encoder):
    """설명 길이에 맞춰 글 칸을 줄인다. 늘 512칸을 쓰면 빈칸까지 계산하느라 느려진다."""
    used = int(tokenizer.tokenize(prompt=prompt, max_length=512).attention_mask.sum())
    return Flux2PromptEncoder.encode_prompt(
        prompt=prompt, tokenizer=tokenizer, text_encoder=text_encoder, num_images_per_prompt=1,
        max_sequence_length=min(512, max(256, -(-used // 64) * 64)), text_encoder_out_layers=(9, 18, 27),
    )


def main() -> None:
    model_dir, folder = sys.argv[1], Path(sys.argv[2])
    # 앱이 갑자기 꺼지면 함께 끝난다.
    parent = os.getppid()
    # 메모리를 다 차지해 맥이 느려지지 않게 한다.
    mx.set_cache_limit(1 << 30)
    flux2_klein_edit._Flux2KleinEditHelpers.encode_text = staticmethod(encode_text)
    model = Flux2KleinEdit(model_path=model_dir, model_config=ModelConfig.flux2_klein_4b(), compute_precision=mx.float16)
    # 모델은 처음 쓸 때 읽히므로, 문구를 기다리는 동안 미리 읽어 둔다.
    for part in (model.text_encoder, model.transformer, model.vae):
        mx.eval(part.parameters())
    number = 0
    while True:
        file = folder / f"{number}.json"
        if os.getppid() != parent or not folder.exists():
            return
        if not file.exists():
            time.sleep(0.1)
            continue
        job = json.loads(file.read_text(encoding="utf-8"))
        try:
            image = model.generate_image(
                seed=job["seed"], prompt=job["prompt"], num_inference_steps=STEPS,
                width=job["width"], height=job["height"], image_paths=job["references"],
            )
            part = folder / f"{number}.part"
            image.image.convert("RGB").save(part, format="JPEG", quality=94)
            part.rename(folder / f"{number}.jpg")
        except Exception as error:  # noqa: BLE001
            print(f"fail {number}: {error}", file=sys.stderr, flush=True)
            (folder / f"{number}.fail").touch()
        mx.clear_cache()
        number += 1


if __name__ == "__main__":
    main()

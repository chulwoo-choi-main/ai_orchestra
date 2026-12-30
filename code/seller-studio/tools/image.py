"""상품 사진을 참고해 새 장면의 이미지를 만든다(FLUX.2 klein 4B). 이 맥 안에서만 실행한다.

사용법: python image.py 모델폴더 작업폴더
작업폴더의 0.json, 1.json …을 차례로 읽어 그리고, 다 그리면 0.jpg처럼 저장한다. 만들지 못하면 0.fail을 남긴다.
작업: {"prompt": 영어 설명, "width": 가로, "height": 세로, "seed": 숫자, "references": [사진 경로]}
작업에 "boxes": [[왼쪽, 위, 오른쪽, 아래]](0~1)가 있으면 첫 참고 사진에서 그 자리만 새 그림으로 바꾼다.
모델을 한 번만 읽도록 다음 작업이 올 때까지 기다린다. 앱이 끝내거나 작업폴더가 없어지면 끝난다.
"""
import json
import os
import sys
import time
from pathlib import Path

import mlx.core as mx
import numpy as np
from mlx import nn
from mflux.models.common.config.model_config import ModelConfig
from mflux.models.flux2.model.flux2_text_encoder.prompt_encoder import Flux2PromptEncoder
from mflux.models.flux2.variants import Flux2KleinEdit
from mflux.models.flux2.variants.edit import flux2_klein_edit
from PIL import Image, ImageDraw, ImageFilter

# 앱이 settings.env의 값을 환경 변수로 넘긴다.
STEPS = int(os.environ["IMAGE_STEPS"])


class Unpacked(nn.QuantizedLinear):
    """줄여 저장한 값(4비트)을 쓰기 직전에 풀어서 곱한다. 결과는 같고, M1에서는 바로 곱하는 것보다 6%쯤 빠르다."""

    def __call__(self, x):
        y = x @ mx.dequantize(self.weight, self.scales, self.biases, self.group_size, self.bits).astype(x.dtype).T
        return y + self.bias if "bias" in self else y


def encode_text(prompt, *, tokenizer, text_encoder):
    """설명 길이에 맞춰 글 칸을 줄인다. 늘 512칸을 쓰면 빈칸까지 계산하느라 느려진다."""
    used = int(tokenizer.tokenize(prompt=prompt, max_length=512).attention_mask.sum())
    return Flux2PromptEncoder.encode_prompt(
        prompt=prompt, tokenizer=tokenizer, text_encoder=text_encoder, num_images_per_prompt=1,
        max_sequence_length=min(512, max(256, -(-used // 64) * 64)), text_encoder_out_layers=(9, 18, 27),
    )


def patched(path, drawn, boxes):
    """원본에서 boxes 자리만 새 그림으로 바꾼다. 가장자리는 부드럽게 섞고, 새 그림의 색은 원본에 맞춘다."""
    base = Image.open(path).convert("RGB")
    w, h = base.size
    mask = Image.new("L", base.size, 0)
    for left, top, right, bottom in boxes:
        ImageDraw.Draw(mask).rectangle([left * w, top * h, right * w, bottom * h], fill=255)
    old, new = np.asarray(base, np.float32), np.asarray(drawn.convert("RGB").resize(base.size, Image.LANCZOS), np.float32)
    outside = np.asarray(mask) == 0
    if outside.mean() > 0.05:
        # 바꾸지 않는 곳의 색 차이만큼 새 그림의 색을 고친다.
        new = new + np.median((old - new)[outside], axis=0)
    soft = min(w, h) * 0.008
    alpha = np.asarray(mask.filter(ImageFilter.GaussianBlur(soft)) if outside.any() else mask, np.float32)[..., None] / 255
    return Image.fromarray(np.clip(old * (1 - alpha) + new * alpha, 0, 255).round().astype(np.uint8))


def main() -> None:
    model_dir, folder = sys.argv[1], Path(sys.argv[2])
    # 앱이 갑자기 꺼지면 함께 끝난다.
    parent = os.getppid()
    # 메모리를 다 차지해 맥이 느려지지 않게 한다.
    mx.set_cache_limit(1 << 30)
    flux2_klein_edit._Flux2KleinEditHelpers.encode_text = staticmethod(encode_text)
    model = Flux2KleinEdit(model_path=model_dir, model_config=ModelConfig.flux2_klein_4b(), compute_precision=mx.float16)
    for _, part in model.transformer.named_modules():
        if type(part) is nn.QuantizedLinear and part.mode == "affine":
            part.__class__ = Unpacked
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
            if job.get("boxes"):
                patched(job["references"][0], image.image, job["boxes"]).save(part, format="JPEG", quality=98, subsampling=0)
            else:
                image.image.convert("RGB").save(part, format="JPEG", quality=94)
            part.rename(folder / f"{number}.jpg")
        except Exception as error:  # noqa: BLE001
            print(f"fail {number}: {error}", file=sys.stderr, flush=True)
            (folder / f"{number}.fail").touch()
        mx.clear_cache()
        number += 1


if __name__ == "__main__":
    main()

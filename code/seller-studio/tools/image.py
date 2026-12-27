"""상품 사진을 참고해 새 장면의 이미지를 만든다(FLUX.2 klein 4B). 이 맥 안에서만 실행한다.

사용법: python image.py 모델폴더 작업.json
작업.json: {"references": [사진 경로], "jobs": [{"prompt": 영어 설명, "width": 가로, "height": 세로, "seed": 숫자, "out": 저장 경로}]}
한 장이 끝날 때마다 "done 번호"를 출력한다. 실패한 장면은 건너뛴다.
"""
import json
import sys
from pathlib import Path

import mlx.core as mx
from mflux.models.common.config.model_config import ModelConfig
from mflux.models.flux2.variants import Flux2KleinEdit


def main() -> None:
    model_dir, job_file = sys.argv[1:3]
    work = json.loads(Path(job_file).read_text(encoding="utf-8"))
    # 메모리를 다 차지해 맥이 느려지지 않게 한다.
    mx.set_cache_limit(1 << 30)
    model = Flux2KleinEdit(model_path=model_dir, model_config=ModelConfig.flux2_klein_4b(), compute_precision=mx.float16)
    made = 0
    for i, job in enumerate(work["jobs"]):
        try:
            image = model.generate_image(
                seed=job["seed"], prompt=job["prompt"], num_inference_steps=4,
                width=job["width"], height=job["height"], image_paths=work["references"],
            )
            image.image.convert("RGB").save(job["out"], quality=94)
            made += 1
            print(f"done {i}", flush=True)
        except Exception as error:  # noqa: BLE001
            print(f"fail {i}: {error}", file=sys.stderr, flush=True)
        mx.clear_cache()
    if made == 0:
        sys.exit(1)


if __name__ == "__main__":
    main()

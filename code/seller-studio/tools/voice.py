"""광고 문구를 Supertonic 3의 고른 목소리로 읽는다. 이 맥 안에서만 실행한다.

사용법: python voice.py 모델폴더 문구.json 저장폴더 목소리(F1~F5, M1~M5) 빠르기
문구.json은 문자열 배열이다. 저장폴더에 0.wav, 1.wav …를 만든다. 빈 문구는 건너뛴다.
억양이 이어지도록 몇 문장씩 한 번에 읽은 뒤, 문장 사이의 쉬는 곳에서 나눈다.
"""
import os
import sys
from pathlib import Path

import numpy as np
from supertonic import TTS

from voice_lines import record, split

# 앱이 settings.env의 값을 환경 변수로 넘긴다.
STEPS = int(os.environ["VOICE_STEPS"])
SEEDS = (11, 12, 13)


def main() -> None:
    model_dir, lines_file, out_dir = map(Path, sys.argv[1:4])
    voice, speed = sys.argv[4], float(sys.argv[5])
    model = TTS(model_dir=model_dir, auto_download=False)
    style, rate = model.get_voice_style(voice), model.sample_rate

    def say(text: str, seed: int) -> np.ndarray:
        np.random.seed(seed)
        audio, _ = model.synthesize(text, voice_style=style, total_steps=STEPS, speed=speed, lang="ko")
        return np.asarray(audio, dtype=np.float32).reshape(-1)

    def read(part: list[str]) -> list[np.ndarray]:
        cut = next((c for c in (split(say(" ".join(part), seed), rate, part, speed) for seed in SEEDS) if c), None)
        print(f"{len(part)}문장 {'이어 읽음' if cut else '따로 읽음'}", flush=True)
        # 나눌 곳을 찾지 못하면 문장마다 따로 읽는다.
        return cut or [say(line, SEEDS[0]) for line in part]

    record(lines_file, out_dir, rate, read)


if __name__ == "__main__":
    main()

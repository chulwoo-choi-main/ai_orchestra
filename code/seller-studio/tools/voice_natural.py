"""광고 문구를 VoxCPM2로 말하듯 자연스럽게 읽는다. 이 맥 안에서만 실행한다.

사용법: python voice_natural.py 모델폴더 문구.json 저장폴더 기준소리.wav 빠르기
기준소리는 이 모델이 글로 쓴 설명만 보고 지어낸 목소리다. 실제 사람의 녹음이 아니다. 같은 폴더의 text.txt에 그 말이 적혀 있다.
기준소리에 이어 말하게 해서 늘 같은 사람의 목소리와 억양이 나온다.
"""
import sys
from functools import cache
from pathlib import Path

import mlx.core as mx
import numpy as np
from mlx_audio.tts import load_model

from voice_lines import natural, record, syllables, talking

SEEDS = (7, 8, 9)
STEPS = 10
# 온전히 읽었을 때 1초에 말하는 글자 수의 범위. 쉬는 시간은 빼고 센다.
SLOWEST, FASTEST = 4, 11
# 모델이 한 번에 만드는 소리의 길이(초)
PATCH = 0.16


def stretch(audio: np.ndarray, rate: int, speed: float) -> np.ndarray:
    """목소리의 높이는 그대로 두고 빠르기만 바꾼다. 물결이 이어지는 자리를 찾아 조각을 겹친다."""
    if abs(speed - 1) < 0.01:
        return audio
    size, room = int(rate * 0.04), int(rate * 0.01)
    hop = size // 2
    if len(audio) < size * 3:
        return audio
    window = np.hanning(size + 1)[:-1]
    padded = np.pad(audio, (0, size * 2 + room))
    count = int(len(audio) / speed) // hop
    out, weight, last = np.zeros(count * hop + size), np.zeros(count * hop + size), 0
    for i in range(count):
        at = int(i * hop * speed)
        if i:
            want, low = padded[last + hop : last + hop + size], max(0, at - room)
            around = padded[low : at + room + size]
            at = low + int(np.argmax(np.correlate(around, want, "valid")))
        out[i * hop : i * hop + size] += padded[at : at + size] * window
        weight[i * hop : i * hop + size] += window
        last = at
    return (out / np.maximum(weight, 1e-3)).astype(np.float32)


def main() -> None:
    model_dir, lines_file, out_dir, sample = map(Path, sys.argv[1:5])
    speed = float(sys.argv[5])
    said = (sample.parent / "text.txt").read_text(encoding="utf-8").strip() + " "
    model = load_model(model_dir)
    rate = model.sample_rate
    # 기준소리는 문장마다 같으므로 한 번만 읽는다.
    model._encode_wav = cache(model._encode_wav)

    def say(text: str, seed: int) -> np.ndarray:
        mx.random.seed(seed)
        # 말을 끝내지 못하고 계속 이어 가면 여기서 멈춘다.
        most = int(syllables(text) / 2.5 / PATCH) + 12
        made = model.generate(text=text, ref_audio=str(sample), prompt_audio=str(sample), prompt_text=said, inference_timesteps=STEPS, max_tokens=most)
        return np.concatenate([np.array(r.audio.astype(mx.float32)).reshape(-1) for r in made])

    def read(part: list[str]) -> list[np.ndarray]:
        """한 문장씩 읽는다. 이 모델은 문장 사이를 거의 쉬지 않아서, 이어 읽고 나누면 말이 잘린다."""
        return [stretch(whole(line), rate, speed) for line in part]

    def whole(line: str) -> np.ndarray:
        """말을 빠뜨리거나 덧붙였으면 다시 읽고, 끝내 안 되면 멈춘다."""
        for seed in SEEDS:
            audio = say(line, seed)
            seconds = talking(audio, rate)
            good = natural(seconds, line, slowest=SLOWEST, fastest=FASTEST)
            print(f"{syllables(line)}자 {seconds:.1f}초{'' if good else ' 다시 읽음'}", flush=True)
            if good:
                return audio
        sys.exit(f"문장을 온전히 읽지 못했습니다: {line}")

    record(lines_file, out_dir, rate, read)


if __name__ == "__main__":
    main()

"""광고 문구를 소희(Qwen3-TTS) 목소리로 자연스럽게 말하듯 읽는다.

사용법: python voice.py 모델폴더 문구.json 저장폴더
문구.json은 문자열 배열이다. 저장폴더에 0.wav, 1.wav …를 만든다. 빈 문구는 건너뛴다.
"""
import json
import sys
import wave
from pathlib import Path

import mlx.core as mx
import numpy as np
from mlx_audio.tts.utils import load_model

# 힘주어 읽거나 끊어 읽으라고 하면 억양이 부자연스러워진다.
STYLE = (
    "표준 서울말 억양으로, 친구에게 좋은 물건을 소개하듯 편안하고 자연스럽게 말한다. "
    "과장하지 않고 부드럽게 이어서 말한다."
)
TAKES = 3


def pitch(audio: np.ndarray, rate: int) -> np.ndarray:
    """목소리가 있는 부분의 높이(Hz)."""
    size, hop, low, high = int(0.04 * rate), int(0.015 * rate), int(rate / 420), int(rate / 120)
    found = []
    for i in range(0, len(audio) - size, hop):
        x = audio[i : i + size] - audio[i : i + size].mean()
        if np.sqrt((x**2).mean()) < 0.015:
            continue
        c = np.fft.irfft(np.abs(np.fft.rfft(x, 2 * size)) ** 2)[:size]
        k = low + int(c[low:high].argmax())
        if c[k] > 0.5 * c[0]:
            found.append(rate / k)
    return np.array(found)


def oddness(audio: np.ndarray, rate: int, line: str) -> float:
    """편안한 말투에서 벗어난 정도. 0이면 고칠 곳이 없다. 빠르기, 높낮이 폭, 목소리 높이, 문장 가운데의 긴 침묵을 본다."""
    step = int(0.01 * rate)
    loud = np.array([np.sqrt((audio[i : i + step] ** 2).mean()) for i in range(0, len(audio), step)]) > 0.01
    if not loud.any():
        return 99.0
    on = np.flatnonzero(loud)
    syllables = sum("가" <= c <= "힣" for c in line)
    speed = syllables / ((on[-1] - on[0] + 1) / 100)
    f0 = pitch(audio, rate)
    if len(f0) < 5:
        return 99.0
    middle = float(np.median(f0))
    tones = 12 * np.log2(f0 / middle)
    span = float(np.percentile(tones, 95) - np.percentile(tones, 5))
    pause = float(np.diff(on).max()) / 100 if len(on) > 1 else 0.0

    def outside(value: float, low: float, high: float, unit: float) -> float:
        return max(low - value, value - high, 0.0) / unit

    return outside(speed, 4.6, 6.6, 1) + outside(span, 5, 11, 3) + outside(middle, 200, 265, 25) + outside(pause, 0, 0.6, 0.3)


def main() -> None:
    model_dir, lines_file, out_dir = map(Path, sys.argv[1:4])
    style = sys.argv[4] if len(sys.argv) > 4 else STYLE
    model = load_model(model_dir)
    rate = model.sample_rate
    for i, line in enumerate(json.loads(lines_file.read_text(encoding="utf-8"))):
        line = line.strip()
        if not line:
            continue
        # 1초가 12.5토큰이다. 글자 수에 비해 지나치게 길거나 짧으면 잘못 읽은 것이다.
        limit = 2.5 + len(line) * 0.32
        best, score = None, float("inf")
        for take in range(TAKES + 2):
            if best is not None and take >= TAKES:
                break
            mx.random.seed(7 + take)
            parts = [
                np.array(r.audio, dtype=np.float32).reshape(-1)
                for r in model.generate_custom_voice(
                    text=line, speaker="Sohee", language="Korean", instruct=style, max_tokens=int(limit * 12.5) + 1,
                )
            ]
            audio = np.concatenate(parts) if parts else np.zeros(0, dtype=np.float32)
            if not (len(line) * 0.06 < len(audio) / rate < limit - 0.1 and np.abs(audio).max() > 0.02):
                continue
            odd = oddness(audio, rate, line)
            if odd < score:
                best, score = audio, odd
            if odd < 0.15:
                break
        if best is None:
            sys.exit(f"{i + 1}번째 문장을 읽지 못했습니다")
        print(f"{i + 1}번째 문장: 여러 번 읽은 것 중 가장 고른 것, 점수 {score:.2f}", flush=True)
        with wave.open(str(out_dir / f"{i}.wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(rate)
            f.writeframes((np.clip(best, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()

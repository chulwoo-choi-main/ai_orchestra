"""voice.py가 쓰는 일. 문장을 다듬고, 온전히 읽었는지 확인하고, 문장마다 저장한다."""
import json
import re
import sys
import wave
from pathlib import Path
from typing import Callable

import numpy as np

FRAME = 0.01


def syllables(text: str) -> int:
    return max(1, sum("가" <= c <= "힣" or c.isdigit() for c in text))


def clean(text: str) -> str:
    """읽을 수 없는 그림 문자 등을 빼고, 문장이 끝난 곳에서 쉬도록 마침표를 붙인다."""
    text = re.sub(r"\s+", " ", re.sub(r"[^가-힣ㄱ-ㅎㅏ-ㅣa-zA-Z0-9 .,!?%~'\-]", " ", text)).strip()
    return text if not text or text[-1] in ".!?" else text + "."


def natural(seconds: float, text: str, slowest: float, fastest: float) -> bool:
    """말한 시간이 글자 수에 맞는지. 너무 짧으면 빠뜨린 말이, 너무 길면 덧붙인 말이 있다."""
    return slowest < syllables(text) / max(seconds, 0.01) < fastest


def sounding(audio: np.ndarray, rate: int) -> np.ndarray:
    """0.01초마다 소리가 나는지."""
    step = int(FRAME * rate)
    return np.array([np.sqrt((audio[i : i + step] ** 2).mean()) for i in range(0, len(audio), step)]) > 0.01


def talking(audio: np.ndarray, rate: int) -> float:
    """쉬는 시간을 뺀 말하는 시간(초)."""
    return float(sounding(audio, rate).sum()) * FRAME


def record(lines_file: Path, out_dir: Path, rate: int, read: Callable[[str], np.ndarray]) -> None:
    """문구 파일을 `read`로 한 문장씩 읽어 0.wav, 1.wav …로 저장한다. 빈 문구는 건너뛴다."""
    every = [clean(line) for line in json.loads(lines_file.read_text(encoding="utf-8"))]
    for i, line in enumerate(every):
        if syllables(line) > 1 or any(c.isalnum() for c in line):
            piece = read(line)
            if not len(piece) or np.abs(piece).max() < 0.02:
                sys.exit(f"{i + 1}번째 문장을 읽지 못했습니다")
            with wave.open(str(out_dir / f"{i}.wav"), "wb") as f:
                f.setnchannels(1)
                f.setsampwidth(2)
                f.setframerate(rate)
                f.writeframes((np.clip(piece, -1, 1) * 32767).astype("<i2").tobytes())

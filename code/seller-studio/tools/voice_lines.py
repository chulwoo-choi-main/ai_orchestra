"""음성 모델 두 가지(voice.py, voice_natural.py)가 함께 쓰는 일. 문장을 다듬고, 이어 읽은 소리를 문장마다 나누고, 저장한다."""
import json
import re
import sys
import wave
from pathlib import Path
from typing import Callable

import numpy as np

# 한 번에 이어 읽는 양. Supertonic은 한국어를 120자까지만 이어 읽는다.
MAX_LINES, MAX_CHARS = 3, 115
FRAME = 0.01


def syllables(text: str) -> int:
    return max(1, sum("가" <= c <= "힣" or c.isdigit() for c in text))


def clean(text: str) -> str:
    """읽을 수 없는 그림 문자 등을 빼고, 문장이 끝난 곳에서 쉬도록 마침표를 붙인다."""
    text = re.sub(r"\s+", " ", re.sub(r"[^가-힣ㄱ-ㅎㅏ-ㅣa-zA-Z0-9 .,!?%~'\-]", " ", text)).strip()
    return text if not text or text[-1] in ".!?" else text + "."


def groups(lines: list[str]) -> list[list[int]]:
    out: list[list[int]] = []
    for i, line in enumerate(lines):
        if out and len(out[-1]) < MAX_LINES and sum(len(lines[k]) + 1 for k in out[-1]) + len(line) <= MAX_CHARS:
            out[-1].append(i)
        else:
            out.append([i])
    return out


def natural(seconds: float, text: str, speed: float = 1.0, slowest: float = 2.5, fastest: float = 9) -> bool:
    """말한 시간이 글자 수에 맞는지. 너무 짧으면 빠뜨린 말이, 너무 길면 덧붙인 말이 있다."""
    return slowest < syllables(text) / max(seconds, 0.01) / speed < fastest


def sounding(audio: np.ndarray, rate: int) -> np.ndarray:
    """0.01초마다 소리가 나는지."""
    step = int(FRAME * rate)
    return np.array([np.sqrt((audio[i : i + step] ** 2).mean()) for i in range(0, len(audio), step)]) > 0.01


def talking(audio: np.ndarray, rate: int) -> float:
    """쉬는 시간을 뺀 말하는 시간(초)."""
    return float(sounding(audio, rate).sum()) * FRAME


def split(audio: np.ndarray, rate: int, lines: list[str], speed: float = 1.0) -> list[np.ndarray] | None:
    """쉬는 곳 중에서 문장 길이의 비율과 가장 잘 맞고 오래 쉬는 곳을 골라 나눈다. 맞지 않으면 None."""
    step, loud = int(FRAME * rate), sounding(audio, rate)
    on = np.flatnonzero(loud)
    if len(on) < 2:
        return None
    gaps = [(a + 1, b) for a, b in zip(on[:-1], on[1:]) if (b - a - 1) * FRAME >= 0.15]
    need = len(lines) - 1
    if len(gaps) < need:
        return None
    # 말하는 시간만 세어 각 문장이 끝날 곳을 어림한다.
    talk = np.cumsum(loud) / loud.sum()
    ends = np.cumsum([syllables(t) for t in lines])[:-1] / sum(syllables(t) for t in lines)
    inf = float("inf")
    cost = [[inf] * len(gaps) for _ in range(need)]
    back = [[-1] * len(gaps) for _ in range(need)]
    for k in range(need):
        for g, (a, b) in enumerate(gaps):
            here = abs(talk[a] - ends[k]) * len(lines) * 3 - min((b - a) * FRAME, 1.0)
            if k == 0:
                cost[k][g] = here
            else:
                best = min(range(g), key=lambda p: cost[k - 1][p], default=-1)
                if best >= 0 and cost[k - 1][best] < inf:
                    cost[k][g], back[k][g] = cost[k - 1][best] + here, best
    cuts: list[int] = []
    if need:
        g = min(range(len(gaps)), key=lambda p: cost[-1][p])
        if cost[-1][g] == inf:
            return None
        for k in range(need - 1, -1, -1):
            cuts.append((gaps[g][0] + gaps[g][1]) // 2 * step)
            g = back[k][g]
    edges = [0, *reversed(cuts), len(audio)]
    pieces = [audio[a:b] for a, b in zip(edges[:-1], edges[1:])]
    for piece, text, a, b in zip(pieces, lines, edges[:-1], edges[1:]):
        if not natural(loud[a // step : b // step].sum() * FRAME, text, speed):
            return None
    return pieces


def record(lines_file: Path, out_dir: Path, rate: int, read: Callable[[list[str]], list[np.ndarray]]) -> None:
    """문구 파일을 몇 문장씩 묶어 `read`로 읽고, 문장마다 0.wav, 1.wav …로 저장한다. 빈 문구는 건너뛴다."""
    every = [clean(line) for line in json.loads(lines_file.read_text(encoding="utf-8"))]
    ids = [i for i, line in enumerate(every) if syllables(line) > 1 or any(c.isalnum() for c in line)]
    lines = [every[i] for i in ids]
    for group in groups(lines):
        for k, piece in zip(group, read([lines[k] for k in group])):
            if not len(piece) or np.abs(piece).max() < 0.02:
                sys.exit(f"{ids[k] + 1}번째 문장을 읽지 못했습니다")
            with wave.open(str(out_dir / f"{ids[k]}.wav"), "wb") as f:
                f.setnchannels(1)
                f.setsampwidth(2)
                f.setframerate(rate)
                f.writeframes((np.clip(piece, -1, 1) * 32767).astype("<i2").tobytes())

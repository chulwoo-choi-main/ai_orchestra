"""광고 문구를 Supertonic 3의 고른 목소리로 읽는다. 이 맥 안에서만 실행한다.

사용법: python voice.py 모델폴더 문구.json 저장폴더 목소리(F1~F5, M1~M5) 빠르기
문구.json은 문자열 배열이다. 저장폴더에 0.wav, 1.wav …를 만든다. 빈 문구는 건너뛴다.
억양이 이어지도록 몇 문장씩 한 번에 읽은 뒤, 문장 사이의 쉬는 곳에서 나눈다.
"""
import json
import os
import re
import sys
import wave
from pathlib import Path

import numpy as np
from supertonic import TTS

# 앱이 settings.env의 값을 환경 변수로 넘긴다.
STEPS = int(os.environ["VOICE_STEPS"])
VOICE, SPEED = sys.argv[4], float(sys.argv[5])
SEEDS = (11, 12, 13)
# 한 번에 읽는 양. 이 모델은 한국어를 120자까지만 이어 읽는다.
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


def natural(seconds: float, text: str) -> bool:
    return 2.5 < syllables(text) / max(seconds, 0.01) / SPEED < 9


def split(audio: np.ndarray, rate: int, lines: list[str]) -> list[np.ndarray] | None:
    """쉬는 곳 중에서 문장 길이의 비율과 가장 잘 맞고 오래 쉬는 곳을 골라 나눈다. 맞지 않으면 None."""
    step = int(FRAME * rate)
    loud = np.array([np.sqrt((audio[i : i + step] ** 2).mean()) for i in range(0, len(audio), step)]) > 0.01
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
        if not natural(loud[a // step : b // step].sum() * FRAME, text):
            return None
    return pieces


def main() -> None:
    model_dir, lines_file, out_dir = map(Path, sys.argv[1:4])
    every = [clean(line) for line in json.loads(lines_file.read_text(encoding="utf-8"))]
    ids = [i for i, line in enumerate(every) if syllables(line) > 1 or any(c.isalnum() for c in line)]
    lines = [every[i] for i in ids]
    if not lines:
        return
    model = TTS(model_dir=model_dir, auto_download=False)
    style, rate = model.get_voice_style(VOICE), model.sample_rate

    def read(text: str, seed: int) -> np.ndarray:
        np.random.seed(seed)
        audio, _ = model.synthesize(text, voice_style=style, total_steps=STEPS, speed=SPEED, lang="ko")
        return np.asarray(audio, dtype=np.float32).reshape(-1)

    pieces: dict[int, np.ndarray] = {}
    for group in groups(lines):
        part = [lines[k] for k in group]
        cut = next((c for c in (split(read(" ".join(part), seed), rate, part) for seed in SEEDS) if c), None)
        print(f"{len(part)}문장 {'이어 읽음' if cut else '따로 읽음'}", flush=True)
        # 나눌 곳을 찾지 못하면 문장마다 따로 읽는다.
        for k, piece in zip(group, cut or [read(line, SEEDS[0]) for line in part]):
            if not len(piece) or np.abs(piece).max() < 0.02:
                sys.exit(f"{ids[k] + 1}번째 문장을 읽지 못했습니다")
            pieces[ids[k]] = piece
    for i, piece in pieces.items():
        with wave.open(str(out_dir / f"{i}.wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(rate)
            f.writeframes((np.clip(piece, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()

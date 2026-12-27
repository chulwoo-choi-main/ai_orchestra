"""광고 문구를 소희(Qwen3-TTS) 목소리로 읽는다.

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

STYLE = (
    "TV 광고 성우처럼 밝고 세련된 젊은 여성의 목소리로, 자신감 있고 생동감 있게 말한다. "
    "핵심 단어에 힘을 주고, 쉼표에서 짧게 끊어 리듬을 살리고, 문장 끝은 또렷하고 산뜻하게 마무리한다."
)


def main() -> None:
    model_dir, lines_file, out_dir = map(Path, sys.argv[1:4])
    style = sys.argv[4] if len(sys.argv) > 4 else STYLE
    model = load_model(model_dir)
    for i, line in enumerate(json.loads(lines_file.read_text(encoding="utf-8"))):
        line = line.strip()
        if not line:
            continue
        # 1초가 12.5토큰이다. 글자 수에 비해 지나치게 길면 잘못 읽은 것이므로 다시 만든다.
        limit = 2.5 + len(line) * 0.32
        best = None
        for attempt in range(3):
            mx.random.seed(7 + attempt)
            parts = [
                np.array(r.audio, dtype=np.float32).reshape(-1)
                for r in model.generate_custom_voice(
                    text=line, speaker="Sohee", language="Korean", instruct=style,
                    temperature=0.8, max_tokens=int(limit * 12.5) + 1,
                )
            ]
            audio = np.concatenate(parts) if parts else np.zeros(0, dtype=np.float32)
            seconds = len(audio) / model.sample_rate
            if len(line) * 0.06 < seconds < limit - 0.1 and np.abs(audio).max() > 0.02:
                best = audio
                break
        if best is None:
            sys.exit(f"{i + 1}번째 문장을 읽지 못했습니다")
        with wave.open(str(out_dir / f"{i}.wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(model.sample_rate)
            f.writeframes((np.clip(best, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()

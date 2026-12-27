# 셀러 스튜디오

상품 사진으로 숏폼 영상과 상세페이지를 만드는 맥용 앱이다. 기획서는 `plans/seller-studio-plan.md`에 있다.

## 실행

`dist/셀러 스튜디오.app`을 더블클릭한다. 결과는 Orchestra의 `results/숏폼`과 `results/상세페이지`에 나뉘어 저장된다. `results/`는 Git에 올라가지 않는다.

코덱스(`codex`)와 안티그래비티(`agy`)가 설치되고 로그인되어 있어야 한다. 둘 다 없으면 [AI 없이 만들기]만 쓸 수 있다.

숏폼 음성은 Qwen3-TTS의 소희 목소리를 쓴다. 애플 실리콘 맥에서 처음 한 번 설치한다(약 4GB). 설치하지 않으면 음성 안내를 끄고 만들 수 있다.

```bash
./install-voice.sh
```

설치 위치는 `~/Library/Application Support/SellerStudio/voice`이고, 지우려면 이 폴더를 삭제한다.

## 다시 빌드

Xcode가 필요하다. `dist/`는 Git에 올라가지 않으므로 새로 내려받았을 때는 빌드해야 한다.

```bash
./build.sh
```

## 코드 구성

| 파일 | 하는 일 |
| --- | --- |
| `Studio.swift` | 비슷한 상품 비교, 연출 이미지 기획·생성·검사 |
| `CopyWriter.swift` | 문구 작성, 적지 않은 사실 찾기, AI 없이 만드는 기본 문구 |
| `ShortsRenderer.swift`, `Audio.swift` | 영상, 음성, 배경음악 |
| `tools/voice.py` | 광고 문구를 소희 목소리로 읽기. 말투 지시도 여기에 있다 |
| `DetailRenderer.swift` | 상세페이지 HTML과 이미지 |
| `Maker.swift`, `Core.swift`, `Tool.swift` | 저장, 자료형과 색, 외부 프로그램 실행 |
| `AppModel.swift`, `Views.swift` | 앱 상태와 화면 |
| `CommandLineTool.swift` | 화면 없이 실행하는 `--cli` 방식 |

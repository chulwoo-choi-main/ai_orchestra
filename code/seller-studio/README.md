# 셀러 스튜디오

상품 사진으로 숏폼 영상과 상세페이지를 만드는 맥용 앱이다. 기획서는 `plans/seller-studio-plan.md`에 있다.

## 실행

`dist/셀러 스튜디오.app`을 더블클릭한다. 결과는 Orchestra의 `results/숏폼`과 `results/상세페이지`에 나뉘어 저장된다. `results/`는 Git에 올라가지 않는다.

코덱스(`codex`), 클로드(`claude` 또는 클로드 앱), 안티그래비티(`agy`) 중 하나 이상이 설치되고 로그인되어 있어야 한다. 앞의 AI가 한도에 걸리면 다음 AI가 이어받는다. 모두 쓸 수 없으면 [AI 없이 만들기]만 쓸 수 있다.

숏폼 음성은 Supertonic 3의 여성 목소리 F1을 쓴다. 애플 실리콘 맥에서 처음 한 번 설치한다(약 0.6GB). 설치하지 않으면 음성 안내를 끄고 만들 수 있다. 라이선스에 따라 영상과 업로드 문구에 AI 음성이라고 표시한다.

```bash
./install-voice.sh
```

설치 위치는 `~/Library/Application Support/SellerStudio/voice-supertonic`이고, 지우려면 이 폴더를 삭제한다.

이미지는 이 맥에서 FLUX.2 klein 4B로 만든다. 메모리 16GB 이상인 애플 실리콘 맥에서 처음 한 번 설치한다(약 6GB). 설치하지 않으면 안티그래비티로 만들며, 안티그래비티에는 사용 한도가 있다.

```bash
./install-image.sh
```

설치 위치는 `~/Library/Application Support/SellerStudio/image`이다.

## 다시 빌드

Xcode가 필요하다. `dist/`는 Git에 올라가지 않으므로 새로 내려받았을 때는 빌드해야 한다.

```bash
./build.sh
```

## 코드 구성

| 파일 | 하는 일 |
| --- | --- |
| `Studio.swift` | 비슷한 상품 비교, 이미지 모델이 없을 때의 이미지 생성 |
| `Assistant.swift` | 코덱스, 클로드, 안티그래비티를 차례로 부르기 |
| `CopyWriter.swift` | 문구 작성, 적지 않은 사실 찾기, AI 없이 만드는 기본 문구 |
| `ShortsRenderer.swift`, `Audio.swift` | 상품마다 다른 영상, 음성, 배경음악 |
| `tools/voice.py` | 광고 문구를 F1 목소리로 읽고 장면별로 나누기 |
| `ImageEngine.swift`, `tools/image.py` | 이 맥에 설치한 모델로 이미지 만들기 |
| `DetailPage.swift` | 상품마다 다른 상세페이지의 구성과 HTML |
| `SizeChart.swift` | 상품 둘레에 화살표를 그리는 치수 그림 |
| `Illustrator.swift` | 숏폼 장면과 상세페이지 설명에 맞는 이미지 생성·검사 |
| `DetailRenderer.swift` | 상세페이지 HTML을 이미지로 저장 |
| `Maker.swift`, `Core.swift`, `Tool.swift` | 저장, 자료형과 색, 외부 프로그램 실행 |
| `AppModel.swift`, `Views.swift` | 앱 상태와 화면 |
| `CommandLineTool.swift` | 화면 없이 실행하는 `--cli` 방식 |

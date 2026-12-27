# 셀러 스튜디오

상품 사진으로 숏폼 영상과 상세페이지를 만드는 맥용 앱이다. 기획서는 `plans/seller-studio-plan.md`에 있다.

## 실행

`dist/셀러 스튜디오.app`을 더블클릭한다. 결과는 Orchestra의 `results/숏폼`과 `results/상세페이지`에 나뉘어 저장된다. `results/`는 Git에 올라가지 않는다.

코덱스(`codex`)와 안티그래비티(`agy`)가 설치되고 로그인되어 있어야 한다. 둘 다 없으면 [AI 없이 만들기]만 쓸 수 있다.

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
| `DetailRenderer.swift` | 상세페이지 HTML과 이미지 |
| `Maker.swift`, `Core.swift`, `Tool.swift` | 저장, 자료형과 색, 외부 프로그램 실행 |
| `AppModel.swift`, `Views.swift` | 앱 상태와 화면 |
| `CommandLineTool.swift` | 화면 없이 실행하는 `--cli` 방식 |

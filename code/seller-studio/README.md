# 셀러 스튜디오

상품 사진으로 숏폼 영상, 상세페이지, 새 제품 이미지를 만드는 맥용 앱이다. 판매 중인 상품을 찾아 이미지와 링크도 보여 준다. 기획서는 `plans/seller-studio-plan.md`에 있다.

## 실행

`dist/셀러 스튜디오.app`을 더블클릭한다. 결과는 Orchestra의 `results/숏폼`, `results/상세페이지`, `results/제품 이미지`에 나뉘어 저장된다. 캡컷용 파일은 `results/캡컷`에 저장된다. 검사에서 떨어진 이미지는 까닭과 함께 `results/failedImage`에 모이고, 다음에 장면을 정할 때 참고한다. `results/`는 Git에 올라가지 않는다.

코덱스(`codex`), 클로드(`claude` 또는 클로드 앱), 안티그래비티(`agy`) 중 하나 이상이 설치되고 로그인되어 있어야 한다. 앞의 AI가 한도에 걸리면 다음 AI가 이어받는다. 모두 쓸 수 없으면 [AI 없이 만들기]만 쓸 수 있다. 이때는 상품명을 적어야 한다.

올린 사진과 상품 정보는 `~/Library/Application Support/SellerStudio/draft`에 저장해 앱을 다시 켜도 남는다. 다른 상품을 만들 때는 [모두 비우기]를 누른다.

숏폼 음성은 말하듯 자연스러운 목소리 8개(여자 4개, 남자 4개) 중에서 고른다. 모두 VoxCPM2가 읽는다. 처음 값은 `settings.env`의 `VOICE_NAME`(F1)이다. 미리 듣기 소리는 `tools/voices`에 있고, 음성 모델이나 기본 빠르기를 바꾸면 앱 실행 파일에 `--cli voices --out tools/voices`를 붙여 다시 만든다. 목소리마다 기준 소리가 `tools/voices/reference`에 있다. 메모리 16GB 이상인 애플 실리콘 맥에서 처음 한 번 설치한다(약 4GB). 설치하지 않으면 음성 안내를 끄고 만들 수 있다. 라이선스에 따라 영상과 업로드 문구에 AI 음성이라고 표시한다.

```bash
./install-voice.sh
```

설치 위치는 `~/Library/Application Support/SellerStudio/voice-natural`이고, 지우려면 이 폴더를 삭제한다.

이미지는 이 맥에서 FLUX.2 klein 4B로 만든다. 메모리 16GB 이상인 애플 실리콘 맥에서 처음 한 번 설치한다(약 6GB). 설치하지 않으면 안티그래비티로 만들며, 안티그래비티에는 사용 한도가 있다.

```bash
./install-image.sh
```

설치 위치는 `~/Library/Application Support/SellerStudio/image`이다.

숏폼 장면은 이 맥에서 LTX-Video 2B로 움직이게 한다. 메모리 16GB 이상인 애플 실리콘 맥에서 처음 한 번 설치한다(약 10GB). 설치하지 않으면 멈춘 사진으로 만든다. 라이선스에 따라 업로드 문구에 AI로 만든 영상이라고 표시한다. 영상 화면에는 표시하지 않으므로 올릴 때 이 문구를 지우지 않는다.

숏폼 결과에서 [캡컷에서 편집]을 누르면 글씨 없는 장면 영상, 음성, 배경음악, 자막을 `results/캡컷`에 숏폼과 같은 이름의 폴더로 저장하고 캡컷을 연다. 여는 앱은 `settings.env`의 `CAPCUT_ID`로 정한다.

사진을 넘기는 대신 사람이 상품을 쓰는 모습으로 숏폼을 만들려면 [사람이 쓰는 영상]을 켠다. 이미지 모델과 동영상 모델이 모두 있어야 한다.

숏폼을 빨리 만들려면 [빠르게 만들기]를 켠다. 새 이미지 수(`FAST_IMAGES`)는 `settings.env`에 있다.

```bash
./install-video.sh
```

설치 위치는 `~/Library/Application Support/SellerStudio/video`이다.

## 다른 맥에 설치하기

`dist/셀러 스튜디오 설치.pkg` 하나만 옮겨서 더블클릭한다. 만드는 방법은 다음과 같다.

```bash
./package.sh
```

설치 파일에는 앱만 들어 있다(약 3MB). 설치를 마치면 앱이 열리고, 빠진 것을 하나씩 인터넷에서 받아 설치한다. 모두 약 22GB이고 작은 것부터 받는다.

| 항목 | 설치하는 곳 | 스크립트 |
| --- | --- | --- |
| 프리텐다드 폰트 4종 | `~/Library/Fonts` | `install-fonts.sh` |
| 클로드, 코덱스, 안티그래비티 | 공식 설치 프로그램이 정한 곳(`~/.local/bin`) | `install-ai.sh` |
| 음성, 이미지, 동영상 모델 | `~/Library/Application Support/SellerStudio` | `install-voice.sh`, `install-image.sh`, `install-video.sh` |

- 필요한 맥: 애플 실리콘(M1 이상), macOS 14 이상, 저장 공간 약 25GB. 메모리가 16GB보다 작으면 음성, 이미지, 동영상 모델은 설치하지 않는다.
- 이미 있는 것은 건너뛴다. 멈추거나 앱을 꺼도 다음에 이어서 받는다. 왼쪽 아래 [필요한 것 설치]로 창을 다시 연다.
- AI 로그인은 설치 창의 [로그인]을 눌러 사용자가 직접 한다. 한 곳만 해도 된다.
- 결과는 홈 폴더의 `셀러스튜디오`에 저장된다.
- 캡컷은 자동으로 설치하지 않는다. [캡컷에서 편집]을 쓰려면 직접 설치한다.
- 애플 개발자 인증서로 서명하지 않아서, 인터넷이나 에어드롭으로 옮기면 맥이 처음에 막는다. 한 번 열어 본 뒤 [시스템 설정] > [개인정보 보호 및 보안]에서 [그래도 열기]를 누른다.

## 다시 빌드

Xcode가 필요하다. `dist/`는 Git에 올라가지 않으므로 새로 내려받았을 때는 빌드해야 한다.

```bash
./build.sh
```

## 설정 바꾸기

바꿀 수 있는 값은 모두 `settings.env` 한 파일에 있다. 저장 위치, AI 모델과 프로그램 위치, 기다리는 시간, 이미지, 동영상, 음성 설정을 적는다. 앱(`Support/Settings.swift`), 설치 스크립트, 이미지·동영상·음성 엔진이 같은 파일을 읽는다.

1. `settings.env`에서 값을 바꾼다. 값마다 설명이 적혀 있다.
2. `./build.sh`로 다시 빌드한다. 빠지거나 잘못 적은 값이 있으면 어느 값인지 알려 주고 멈추며, 전에 만든 앱은 그대로 남는다.
3. 모델이나 설치 위치를 바꿨으면 `install-image.sh`, `install-video.sh`, `install-voice.sh`도 다시 실행한다.

비밀번호나 API 키는 적지 않는다. AI에게 보내는 지시문과 디자인 수치(글자 크기, 여백, 영상 크기)는 서로 맞물려 있어 각 코드 안에 둔다.

값을 새로 만들 때는 `settings.env`에 한 줄, `Support/Settings.swift`에 한 줄을 더하고 `check()`에도 넣는다.

`dist`의 앱을 바꾸지 않고 시험용 앱만 만들려면 `./build.sh --check 폴더`를 쓴다.

전에 생긴 오류가 다시 생기지 않는지는 `./test.sh`로 확인한다(1분쯤). AI와 이미지 모델은 쓰지 않는다. 확인할 것은 `tests`에서 주제가 맞는 파일에 더한다. 새 파일을 만들면 `tests/main.swift`에도 한 줄을 적는다.

## 코드 구성

`Sources` 안을 역할별 폴더로 나눴다. 모두 한 앱으로 함께 컴파일하므로, 파일을 새로 만들면 `build.sh`가 알아서 넣는다. 파일 이름은 폴더가 달라도 겹치면 안 된다.

폴더에는 위아래 순서가 있다. 위쪽 폴더만 아래쪽 폴더의 코드를 부르고, 같은 층의 폴더끼리는 서로 부르지 않는다. 그래야 한 곳을 고칠 때 살펴볼 곳이 위쪽으로만 한정된다. `./test.sh`가 이 순서를 확인하고, 어긋나면 어느 파일이 무엇을 불렀는지 알려 준다. 여러 폴더가 함께 쓰는 것은 더 아래쪽 폴더로 옮긴다. 순서는 `tools/check-layers.py`에 적혀 있고, 폴더를 새로 만들면 여기에도 넣는다.

```text
Start
Views
Setup
App
Market · Reference · Images · Shorts · Detail
Writing
Cutout
AI
Model
Support
```

| 폴더 | 하는 일 | 파일 |
| --- | --- | --- |
| `Start` | 앱 시작 | `main` |
| | 화면 없이 실행하는 `--cli` | `CommandLineTool`(명령 목록), `Arguments`(적은 값 읽기), `CommandJobs`(숏폼과 상세페이지 만들기), `CommandTrials`(기능 하나만 해 보기) |
| `App` | 상태, 만드는 순서 | `AppModel`(화면이 보여 주는 상태만), `MakingRun`(만들기 한 번의 진행, 시간, 멈춤과 실패), `Maker`(파일로 저장하기), `ProductFinder`(상품 찾기 상태), `UsageBoard`(남은 사용량 상태) |
| | 버튼을 눌렀을 때 하는 일 | `PhotoActions`(사진), `QuitGuard`(만드는 중에 끄기 전에 묻기), `DraftStore`(사진과 상품 정보를 저장해 다시 켜도 이어 쓰기), `CleanActions`(이물질), `ReferenceActions`(참고영상), `MakeShorts`, `MakeDetail`, `EditDetail`(상세페이지 편집 열기와 저장, 전에 만든 페이지 열기), `EditTexts`(상세페이지 글자 고치기와 새 글자 넣기), `MakeShoot`(제품 이미지), `CapCut`(캡컷에서 편집), `MakeCopy`(숏폼과 상세페이지가 함께 쓰는 순서) |
| `Views` | 화면 | `ContentView`(전체 배치), `Sidebar`(왼쪽 정보), `PageEditor`(상세페이지 편집), `TextEditPanel`(글자의 크기, 색상, 폰트 고치는 칸), `FontPicker`(설치된 폰트를 찾아 고르는 목록), `WordsField`(한글이 끊기지 않게 글을 적는 칸), `PageScroll`(상세페이지 스크롤), `PastPages`(전에 만든 페이지 목록), `PhotoThumbnail`, `UsagePanel`(AI 토큰 잔여량), `CleanPanel`(이물질 지우기와 원본 비교), `ShortsTab`·`DetailTab`(설정과 버튼), `ShortsResult`·`DetailResult`(결과와 문구 고치기), `VoicePicker`(목소리 고르기), `ReferenceBar`(참고영상 칸), `PrepPanel`(연출 이미지, 비교), `ResultViews`(영상과 페이지 미리보기), `ProgressViews`(진행 상황과 걸린 시간), `CommonViews`(함께 쓰는 부품) |
| `Views/ProductImage` | 제품 이미지 만들기 탭 | `ProductImageTab`(전체 배치), `FindSection`(상품 찾기), `UploadSection`(사진), `FilterSection`(필터), `ShootResults`(결과), `SaveViews`(다운로드 버튼) |
| `Model` | 자료형 | `ProductInfo`, `Photo`, `Asset`, `Shot`(만들 이미지 하나), `ShortsCopy`, `DetailCopy`, `ShortsLayout`·`DetailLayout`(장면과 구역의 구성 이름), `LivePerson`(사람이 쓰는 영상에 나오는 사람), `ReferenceOutline`(참고영상에서 읽은 구성), `MarketReport`, `ProductStudy`(찾은 사실과 강점), `DesignHistory`, `ShootFilter`(제품 이미지 필터), `ShootPerson`(제품 이미지에 나올 사람의 나이, 행동) |
| `AI` | AI 부르기 | `Assistant`(차례와 이어받기), `Codex`, `Claude`, `Antigravity`, `LocalAI`(이 맥의 AI가 설치됐는지와 오늘 만든 수), `Usage`(남은 사용량)와 AI마다 읽는 법 `CodexUsage`, `ClaudeUsage`, `AntigravityUsage` |
| `Market` | 비슷한 상품과 유튜브 영상 비교, 판매 중인 상품 찾기 | `MarketCompare`(비교), `WebSearch`(웹 검색), `MarketStore`(비교 결과를 저장해 다시 쓰기), `ProductResearch`(공식 페이지와 포장에서 사실 찾기), `PageShot`(상품 페이지를 그림으로 담기), `ProductSearch`(상품 찾기), `ShopPage`(상품 페이지 열기), `ShopPageReader`(이름, 가격, 이미지 주소 읽기), `ShopImage`(이미지 받기), `Robots`(robots.txt 확인) |
| `Cutout` | 사진에서 상품 떼어 내기 | `ProductCut`(상품만 온전하게 오리고 후보 만들기), `CutFinder`(상품과 사람이 있는 곳 찾기. 흰 배경은 바탕색을 따라, 나머지는 맥의 기능으로 찾는다), `CutTidy`(틈에 남은 배경과 옆 물건의 조각 지우기), `BackdropGuess`(가린 자리의 배경색 미루어 알기), `CutGrid`(가림판을 칸마다 살피기), `StageCut`(첫 화면에 세울 상품), `SizeMeasure`(사진에 맞는 치수인지 재기) |
| `Writing` | 문구 | `SellingCopy`(숏폼과 상세페이지 문구가 함께 갖춘 것), `CopyWriter`(공통 지시문), `Storyboard`(숏폼 구성안), `ShortsPrompt`·`DetailPrompt`(AI에 보내는 지시문과 답 형식), `ShortsWriter`·`DetailWriter`(답 받기), `DetailPlan`(이야기 순서와 모양 뽑기), `DetailFormat`(페이지 양식 8가지와 고르는 규칙), `DetailTidy`(상세페이지 답 다듬기), `LiveScenes`(사람이 쓰는 장면의 자세와 자리), `CopyCheck`(다듬기와 사실 확인의 순서), `Polish`·`PolishPrompt`(말투 다듬기), `StillWords`(먹거나 쓰는 장면의 말을 그림에 맞추기), `FactCheck`(사실 대조), `ClaimScan`(적지 않은 숫자와 표현 찾기), `HealthFood`(건강기능식품 광고 규정), `Dosage`(적지 않은 섭취 횟수 빼기), `SpokenStyle`(음성의 말투), `LivePrompt`(사람이 쓰는 영상의 지시문), `TextCleanup`, `BasicCopy`(AI 없이 만들기), `PhotoUse`(등록한 사진을 빠짐없이 넣기) |
| `Images` | 이미지 만들기 | `Illustrator`(전체 순서), `PhotoShoot`(필터로 제품 이미지 만들기), `FeatureShoot`(필터 없이 특징을 살린 장면 정하기), `LookReader`(사진에서 상품 모습 읽기), `ProductLook`(읽은 모습), `FoodPeople`(영양 상품의 먹는 장면에 사람 넣기), `ScenePlan`(장면 미리 검토), `ShotPainter`(그리기와 검사 순서), `ShotDrawing`(장면 하나 그리기), `CutCheck`(오린 후보를 그리기 전에 사진과 견주어 고르기), `ProductLight`(모델이 그린 상품에서 빛을 읽어 사진 속 글자에 입히기), `Plane`(점마다의 밝기 계산), `SceneLight`(새 장소의 밝기에 상품 맞추기), `PrintedProduct`(오린 상품을 새 배경에 얹고 그림자와 빛 맞추기, 부분을 잘라 키우기), `StandingProduct`(위에서 찍은 컵을 먼저 세워 그리기), `LiveEnding`(사람이 동작을 마친 모습 그리기), `ShotFallback`(그리지 않고 채우기), `ImageCheck`(검사), `FailedImages`(떨어진 이미지 기록), `ImageEngine`(이 맥의 모델), `ImagePrompt`(모델에 보내는 말), `ImagePhotos`(모델에 넣을 사진 자르기), `AntigravityImages`(모델이 없을 때) |
| | 이물질과 워터마크 지우기 | `PhotoCleaner`(순서), `CleanFind`(찾기), `CleanErase`(지우기), `CleanCheck`(확인), `CleanStore`(저장) |
| `Reference` | 숏폼 참고영상 | `ReferenceVideo`(장면이 바뀌는 때 찾기, 화면 뽑기), `OutlineReader`(장면마다 구성 읽기) |
| `Shorts` | 영상 만들기 | `ShortsRenderer`(시작점), `Reel`(장면 순서와 길이), `ReelMotion`(장면에 동영상 넣기), `SceneBuilder`(장면 구성마다 사진과 글자 놓기), `SceneTypes`(자료형), `Footage`(사진과 동영상을 이어 주기), `ShortsText`(글자), `ShortsFrame`(프레임 그리기), `ShortsFile`(파일 쓰기), `EditParts`(편집 앱용으로 나누어 저장) |
| | 사진을 동영상으로 | `Motion`(순서), `MotionBatch`(엔진에 맡기기), `MotionCheck`(검사), `MotionIntruder`(없던 것이 끼어든 장면 찾기), `MotionText`(움직임 설명), `Smoother`(매끄럽게) |
| | 소리 | `Audio`(섞기와 저장), `VoiceRecorder`(광고 음성), `Music`(배경음악), `VoicePreview`(미리 듣기) |
| `Detail` | 상세페이지 | `DetailPage`(구역 순서), `FormatStyle`(양식마다의 CSS), `PageCut`(만든 페이지에서 영역을 잘라 내고 고친 구역 붙이기), `PageSave`(편집한 페이지 저장과 되돌리기), `TextSheet`(페이지의 글자를 찾아 고치고 다시 그리기), `PageText`(글자의 모양과 자리), `PageRecord`(편집 기록), `PastPage`(결과 폴더에 있는 전에 만든 페이지), `DetailSections`(사진이 있는 구역), `DetailTextSections`(글만 있는 구역), `DetailParts`(제목, 본문, 사진), `DetailPalette`(색), `DetailStyle`(CSS), `HTMLText`(글과 사진을 HTML로), `DetailRenderer`(이미지로 저장), `SizeChart`(치수 그림) |
| `Setup` | 처음 설치 | `SetupItem`(설치할 것과 설치됐는지), `Installer`(차례로 설치, 멈추기, 이어받기), `SetupView`(설치 창과 AI 로그인) |
| `Support` | 함께 쓰는 도구 | `Settings`, `WorkLog`(단계마다 시작하고 끝난 때), `Voice`(목소리 목록), `WebSheet`(HTML을 열고 그림으로 바꾸기), `Tool`(외부 프로그램 실행), `Output`(저장 이름), `Downloads`(다운로드 폴더에 저장), `AppFolder`(앱이 기억하는 파일의 자리), `ImageTools`(열기, 크기, 저장), `ImageCrop`(상품에 맞춰 자르기), `KeepArea`(자를 때 남길 자리 찾기), `ImageMeasure`(밝기와 색 재기), `ImageColor`(색 맞추기), `Box`(사진 속 자리), `RGB`, `Clock`(시간 쓰기), `AppError`, `CommandLog`(`--cli`로 시험할 때 남기는 기록) |

자주 하는 일은 이 파일에서 고친다.

| 바꿀 것 | 파일 |
| --- | --- |
| 숏폼 문구와 장면을 정하는 지시문 | `Writing/ShortsPrompt`, 구성안은 `Writing/Storyboard` |
| 상세페이지의 이야기 순서와 무작위로 뽑는 모양 | `Writing/DetailPlan`, 모양을 그리는 곳은 `Detail/DetailStyle` |
| 상세페이지 양식 넣기와 고치기 | `Writing/DetailFormat`(쓰는 때와 첫 화면), `Detail/FormatStyle`(CSS) |
| 상품을 찾아 사실을 고르는 기준 | `Market/ProductResearch` |
| 상세페이지 문구를 정하는 지시문 | `Writing/DetailPrompt` |
| 상세페이지에 새 구역 모양 넣기 | `Model/DetailLayout`(이름과 사진 비율), `Detail/DetailSections`나 `Detail/DetailTextSections`(HTML), `Detail/DetailStyle`(CSS), `Writing/DetailPrompt`(쓰는 때) |
| 등록한 사진을 나누는 규칙, 한 장면에 이을 사진 수 | `Writing/PhotoUse` |
| 장면이 움직이는 모습, 동영상 검사 기준 | 움직임은 `Writing/ShortsPrompt`의 motions, 사람이 있는 장면의 움직임은 `Shorts/MotionText`, 검사는 `Shorts/MotionCheck`, 길이는 `Shorts/Motion` |
| 동영상 화질과 속도 | `settings.env`의 `VIDEO_PIXELS`, `VIDEO_PEOPLE_PIXELS`(사람이 나오는 장면), `VIDEO_STEPS` |
| 비교 결과를 다시 쓰는 날수 | `settings.env`의 `MARKET_KEEP_DAYS` |
| 사진에서 지울 것과 지우지 않을 것, 확인 기준 | `Images/CleanFind`, `Images/CleanCheck` |
| 캡컷에 넘기는 파일 | `Shorts/EditParts`(나누어 저장), `App/CapCut`(캡컷 열기) |
| 숏폼에 새 장면 구성 넣기 | `Shorts/SceneBuilder`(배치), `Model/ShortsLayout`(이름과 사진 비율), `Writing/ShortsPrompt`(쓰는 때) |
| 건강기능식품에 쓸 수 없는 말, 표에 넣는 내용, 판매자 안내 | `Writing/HealthFood` |
| 이미지 검사 기준 | `Images/ImageCheck`, 통과 점수는 `settings.env` |
| 다시 그리는 횟수와 순서 | `Images/ShotPainter`, 한 번에 다시 그리는 장수는 `settings.env`의 `REDRAWS` |
| 화면에 나오는 단계의 이름, 새 단계 넣기 | 그 일을 하는 곳을 `WorkLog.step("이름") { … }`으로 감싼다 |
| 제품 이미지 필터 넣기, 이름과 장면 바꾸기 | `Model/ShootFilter` (넣으면 화면에도 저절로 나온다). 사람의 나이별 모습과 행동은 `Model/ShootPerson` |
| 글자가 인쇄된 상품의 자리, 크기, 그림자 | `Images/PrintedProduct`, 합성한 티가 나거나 글자가 어긋나면 `Images/ProductLight`, 상품이 찢기면 `Cutout/ProductCut`, 배경이나 다른 물건이 딸려 오면 `Cutout/CutTidy`, 오린 것을 잘못 고르면 `Images/CutCheck`, 사람을 그리는 횟수는 `settings.env`의 `IMAGE_PEOPLE_STEPS`, 어떤 상품이 해당하는지는 `Images/LookReader`의 `printed`, 글자가 없어도 오려 쓰는 상품은 `standing`과 `Images/ShotPainter`의 `pinned`, 장면 바꾸기는 `Images/ScenePlan`의 `restage`, 그리는 동안 상품 자리를 고정하는 것은 `tools/image.py`의 `Keeper` |
| 제품 이미지의 최대 장수와 크기 | `settings.env`의 `SHOOT_MAX`, `SHOOT_SIZE` |
| 링크만 보여 줄 쇼핑몰, 상품마다 보여 줄 이미지 수 | `settings.env`의 `LINK_ONLY_SHOPS`, `SHOP_IMAGES` |
| 옅은 색 상품의 색 맞추기 | `Support/ImageColor`의 `matched` |

앱 밖에서 도는 엔진은 `tools/image.py`(이미지), `tools/video.py`(동영상), `tools/voice.py`(음성)다. 음성을 문장별로 녹음하고 길이를 확인하는 일은 `tools/voice_lines.py`에 있다. 설정은 앱이 환경 변수로 넘긴다.

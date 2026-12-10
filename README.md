# SignTalk

AI 기반 수어 지문자 학습 플랫폼

## 캡스톤디자인 졸업 논문

📖 **[졸업논문](https://online.fliphtml5.com/cheringring/zbld/)**

## 졸업작품결과보고서 개인
📖 **[결과보고서](https://online.fliphtml5.com/cheringring/floj/)**

## 전국공학대전 제출

📄 **[과제 보고서 다운로드](/image/대구대학교_굿빠이_과제보고서.pdf)**


## 프로젝트 소개 및 시연 영상

<table>
<tr>
<td width="50%" align="center">

### 학교 전용

[![SignTalk 시연영상](https://img.youtube.com/vi/2KltbP_Fdjo/maxresdefault.jpg)](https://youtu.be/2KltbP_Fdjo)

[YouTube에서 보기](https://youtu.be/2KltbP_Fdjo)

</td>
<td width="50%" align="center">

### 전국 공학 대전 전용

[![SignTalk 시연영상](https://img.youtube.com/vi/jxjoV5boe1Y/maxresdefault.jpg)](https://youtu.be/fxAtTC6NCo0?si=EvG0_MpjZRwICpfw)


[YouTube에서 보기](https://youtu.be/jxjoV5boe1Y)

</td>
</tr>
</table>

---


## 목차
- [프로젝트 구조](#프로젝트-구조)
- [가상환경 설정](#가상환경-설정)
- [패키지 설치](#패키지-설치)
- [백엔드 실행](#백엔드-실행)
- [프론트엔드 실행](#프론트엔드-실행)
- [Git 사용법](#git-사용법)
- [해야 할 일: 인식 성능과 공공기관 대응](#해야-할-일-인식-성능과-공공기관-대응)

---

## 프로젝트 구조

```
SignTalk/
├── myproject/          # Flask 백엔드
├── front/              # Flutter 프론트엔드
└── ksl_model_train/    # 수어 모델 학습
```

---

## 가상환경 설정

### macOS / Linux

#### Bash 셸
```bash
# 가상환경 생성
python3.12 -m venv signtalk_env

# 가상환경 활성화
source signtalk_env/bin/activate

# 가상환경 비활성화
deactivate
```

#### Fish 셸
```fish
# 가상환경 생성
python3 -m venv signtalk_env

# 가상환경 활성화
source signtalk_env/bin/activate.fish

# 가상환경 비활성화
deactivate
```

#### Zsh 셸
```zsh
# 가상환경 생성
python3.12 -m venv signtalk_env

# 가상환경 활성화
source signtalk_env/bin/activate

# 가상환경 비활성화
deactivate
```

### Windows

#### CMD
```cmd
# 가상환경 생성
python -m venv signtalk_env

# 가상환경 활성화
signtalk_env\Scripts\activate.bat

# 가상환경 비활성화
deactivate
```

#### PowerShell
```powershell
# 가상환경 생성
python -m venv signtalk_env

# 가상환경 활성화
signtalk_env\Scripts\Activate.ps1

# 가상환경 비활성화
deactivate
```

#### Git Bash
```bash
# 가상환경 생성
python -m venv signtalk_env

# 가상환경 활성화
source signtalk_env/Scripts/activate

# 가상환경 비활성화
deactivate
```

---

## 패키지 설치

### 백엔드 패키지 설치 (Python)

#### macOS / Linux
```bash
# 가상환경 활성화 후
cd myproject
pip install -r requirements.txt
```

#### Windows
```cmd
# 가상환경 활성화 후
cd myproject
pip install -r requirements.txt
```

### 프론트엔드 패키지 설치 (Flutter)

#### 모든 OS 공통
```bash
cd front
flutter pub get
```

---

## 백엔드 실행

### macOS / Linux

```bash
# 1. 가상환경 활성화 (위 섹션 참고)
source signtalk_env/bin/activate

# 2. 의존성 설치
cd myproject
pip install -r requirements.txt

# 3. 데이터베이스 테이블 생성
python create_tables.py

# 4. 서버 실행
python app.py
# 또는 디버그 모드
python debug_server.py
```

### Windows

```cmd
# 1. 가상환경 활성화 (위 섹션 참고)
signtalk_env\Scripts\activate.bat

# 2. 의존성 설치
cd myproject
pip install -r requirements.txt

# 3. 데이터베이스 테이블 생성
python create_tables.py

# 4. 서버 실행
python app.py
# 또는 디버그 모드
python debug_server.py
```

---

## 프론트엔드 실행

### 사전 요구사항
- Flutter SDK 설치 필요: https://flutter.dev/docs/get-started/install

### macOS

```bash
# 1. 프론트엔드 디렉토리로 이동
cd front

# 2. 의존성 설치
flutter pub get

# 3. 의존성 업데이트 확인 (선택사항)
flutter pub outdated

# 4. 실행
# macOS 앱으로 실행
flutter run -d macos

# Chrome 브라우저로 실행
flutter run -d chrome

# iOS 시뮬레이터로 실행
flutter run -d ios

# Android 에뮬레이터로 실행
flutter emulators --launch Pixel_7
flutter run
```

### Linux

```bash
# 1. 프론트엔드 디렉토리로 이동
cd front

# 2. 의존성 설치
flutter pub get

# 3. 실행
# Linux 앱으로 실행
flutter run -d linux

# Chrome 브라우저로 실행
flutter run -d chrome

# Android 에뮬레이터로 실행
flutter emulators --launch Pixel_7
flutter run emulator-5554
```

### Windows

```cmd
# 1. 프론트엔드 디렉토리로 이동
cd front

# 2. 의존성 설치
flutter pub get

# 3. 실행
# Windows 앱으로 실행
flutter run -d windows

# Chrome 브라우저로 실행
flutter run -d chrome

# Android 에뮬레이터로 실행
flutter emulators --launch Pixel_7
flutter run
```

### 핫 리로드
앱이 실행 중일 때 터미널에서 `r` 키를 누르면 핫 리로드됩니다.

---

## Git 사용법

### 특정 브랜치의 폴더 가져오기

```bash
# 1. 원격 브랜치 정보 가져오기
git fetch origin 브랜치명

# 2. 특정 폴더만 체크아웃
git checkout origin/브랜치명 -- 폴더명/
```

예시:
```bash
git fetch origin feature/new-feature
git checkout origin/feature/new-feature -- myproject/
```

---

## 개발 환경

- Python: 3.12+
- Flutter: 3.9.2+
- Flask: 3.1.2
- TensorFlow: 2.19.1

---

## 문제 해결

### Python 가상환경이 활성화되지 않을 때
- macOS/Linux: `which python`으로 경로 확인
- Windows: `where python`으로 경로 확인

### Flutter 명령어가 인식되지 않을 때
```bash
flutter doctor
```
위 명령어로 Flutter 설치 상태를 확인하세요.

### 포트 충돌 시
백엔드 기본 포트를 변경하려면 `myproject/app.py` 또는 `myproject/config.py`를 수정하세요.

---

## 해야 할 일: 인식 성능과 공공기관 대응

> 2026-12-10 코드 점검 결과. 쌍자음(ㄲ·ㄸ·ㅃ·ㅆ·ㅉ)·복합모음(ㅘ·ㅙ·ㅝ·ㅞ)과 여러 글자를 이어서 칠 때 인식이 잘 안 되는 문제를 조사했다. 모델 크기보다 **입력값과 판정 로직의 문제가 더 크다**. 아래 수치는 코드와 모델 파일에서 확인한 것이고, 실제 인식률은 아직 재지 않았다.

### 원인 (코드에서 확인됨)

1. **시퀀스 모델에 움직임 값이 항상 0으로 들어간다** — [`myproject/api/recognition.py`](myproject/api/recognition.py) 300–325행
   - 첫 번째 반복문이 이전 좌표(`prev_xy`)를 현재 좌표로 바꾼 뒤, 두 번째 반복문이 그 값으로 dx·dy를 계산해서 늘 0이 된다.
   - 녹화 스크립트([`ksl_model_train/capture_sequence.py`](ksl_model_train/capture_sequence.py) 173–194행)는 제대로 계산했다. 학습 통계의 dx·dy 표준편차가 0.03–0.08이다. 입력 10개 중 4개가 학습 때와 다르다.
2. **프레임 간격이 학습 때와 다르다**
   - 학습: 20fps로 16프레임(약 0.8초) 녹화.
   - 앱: 학습 화면은 0.2초마다(5fps, [`front/lib/main.dart`](front/lib/main.dart) `_startSequenceAnalysis`), 퀴즈는 1.5초마다(`_startRecognitionPolling`) 프레임을 보낸다. 같은 동작이 모델에는 4배, 30배 느리게 보인다.
3. **시퀀스 모델이 손목·검지 끝 2점만 본다** — `recognition.py` 295행
   - ㄲ·ㄸ·ㅃ·ㅆ·ㅉ는 움직임이 비슷하고 손 모양이 다른데, 손 모양 정보(나머지 19개 관절)가 없다. 다시 학습해야 고칠 수 있다.
4. **ㄲ·ㄸ 학습 데이터가 적다** — `ksl_model_train/data_seq/`
   - ㄲ 15개, ㄸ 20개. 나머지는 35–51개다.
5. **퀴즈·단어 속 쌍자음은 다른 규칙으로 판정해서 거의 잡히지 않는다** — [`myproject/app.py`](myproject/app.py) 169–187행
   - "같은 자음이 0.5–3초 간격으로 두 번"이면 쌍자음으로 본다.
   - 그런데 0.15초 뒤 다음 판정에서 바로 ㄱ으로 돌아가고, 앱은 1.5초마다 보므로 ㄲ을 거의 보지 못한다.
   - 손을 계속 들고 있으면 0.15초마다 타이머가 다시 시작돼 판정되지 않는다.
6. **연속 글자 판정**
   - 1.5초마다 한 번 보므로 빨리 친 글자를 놓친다.
   - 글자가 바뀌는 순간을 감지하지 않아, 같은 자모가 연달아 나오는 단어(예: "강아지"의 ㅇ·ㅇ)는 한 번 들고 있어도 두 개로 센다(`main.dart` `_checkJamoSequence`).
7. **일반 자모 모델이 손 위치에 민감하다** — `app.py` 147행
   - 화면 기준 좌표를 그대로 쓴다. 손목 기준 변환, 손 크기 맞춤, 깊이(z), 왼손잡이 대응이 없다.
8. **학습 보고서의 정확도(시퀀스 100%, 자모 99.7%)는 실제 성능이 아니다** — [`ksl_model_train/train_model.py`](ksl_model_train/train_model.py), [`train_sequence_model.py`](ksl_model_train/train_sequence_model.py)
   - 데이터를 변형해 5배로 늘린 **뒤에** 학습용·검증용을 나눈다. 검증 데이터에 학습 데이터의 변형 사본이 섞인다.
   - 녹화한 사람이 몇 명인지 기록이 없다. 같은 사람·같은 세션 데이터로만 쟀을 가능성이 크다.

### 1단계: 코드 수정과 측정 (다시 학습하지 않음, 며칠)

> 2026-12-10 코드 수정. 실시간 인식은 새 파일 [`myproject/api/live_recognizer.py`](myproject/api/live_recognizer.py)에 모았다. 서버 영상 루프와 평가 스크립트가 같은 코드를 쓴다. 판정 임계값은 학습 데이터 통계로 잡은 시작값이고, 평가 세트로 다시 맞춰야 한다.

- [x] `recognition.py` dx·dy 계산 버그 수정(녹화 스크립트와 같은 순서로 계산)
  - 같은 버그가 있던 [`ksl_model_train/predict_sequence.py`](ksl_model_train/predict_sequence.py)도 고쳤다.
  - 녹화 CSV 30개의 dx·dy·spd_sum을 좌표만으로 똑같이 다시 만드는지 테스트로 확인했다.
- [x] 시퀀스 판정용 프레임을 학습과 같은 20fps로 보내기 → 서버가 스트림 프레임을 직접 쌓는 방식으로 했다
  - 카메라 프레임에서 20fps로 표본을 뽑아 16프레임 창을 만든다. 창의 첫 프레임 dx·dy는 녹화 때처럼 0이다.
  - 시퀀스 모델을 `tf.function`으로 감싸 한 번 예측에 걸리는 시간을 약 250ms에서 약 4ms로 줄였다. 그대로 두면 20fps 판정이 안 된다.
  - 카메라가 20fps보다 느리면 모든 프레임을 쓴다. 실제 표본 속도는 `/api/recognition/current` 응답의 `sample_fps`로 볼 수 있다.
- [x] 퀴즈·단어 속 쌍자음·복합모음도 시퀀스 모델로 판정하고, `app.py`의 "같은 자음 두 번" 규칙 제거
  - 손이 거의 움직이지 않으면 시퀀스 판정을 하지 않는다. 시퀀스 모델에는 "정지" 분류가 없어서다.
  - 시퀀스 모델은 손목·검지 끝만 보므로, 같은 창 동안 정적 모델이 본 손 모양으로 후보를 고른다(ㄲ이면 ㄱ 모양, ㅘ이면 ㅗ·ㅏ 모양). 쌍자음은 손 모양 근거가 없으면 받지 않는다. `USE_SHAPE_HINT`, `DOUBLE_NEEDS_SHAPE`로 끌 수 있다.
- [x] 1.5초 간격 확인을 0.1–0.2초 간격으로 줄이기 → 150ms 폴링
  - SSE 대신 폴링으로 했다. Flutter 웹의 `http` 패키지는 응답을 스트리밍으로 읽지 못한다.
  - 앱은 서버가 확정한 글자(`commits`)를 `since` 이후 것만 받아 가므로, 폴링 사이에 친 글자도 놓치지 않는다.
- [x] 글자 경계 감지: 같은 글자가 여러 프레임 동안 안정되면 확정하고, 손을 바꾸거나 내리기 전에는 같은 글자를 다시 받지 않기
  - 손을 멈춘 채 같은 글자가 0.35초 이어지면 확정한다.
  - 손을 0.25초 이상 내리거나, 글자가 아닌 손 모양을 0.5초 이상 하거나, 다른 글자를 확정하면 같은 글자를 다시 받는다. "강아지"의 ㅇ·ㅇ은 손을 한 번 내렸다 다시 들어야 두 번 센다.
  - 쌍자음·복합모음을 확정하면 구성 자모(ㄲ의 ㄱ, ㅘ의 ㅗ·ㅏ)도 같이 막는다. 그래서 ㄲ 뒤에 ㄱ이 덤으로 붙지 않는다.
  - 학습·퀴즈·단어 퀴즈 모두 확정 글자로 정답을 판정한다. 학습 화면의 정확도·피드백도 같은 응답(`?target=`)으로 받는다.
- [ ] 평가 세트 만들기: 학습에 쓰지 않은 **다른 사람**이 친 영상에서 손 관절 좌표를 뽑아, 글자별 정확도와 헷갈리는 짝(혼동 행렬)을 표로 남기기. 수정 전후를 같은 세트로 비교한다.
  - [x] 평가 스크립트: [`ksl_model_train/evaluate_recognition.py`](ksl_model_train/evaluate_recognition.py). 수정 전(예전 서버 규칙 + 1.5초 폴링)과 수정 후를 같은 영상으로 비교하고 `summary.md`·혼동 행렬 CSV를 만든다.
  - [ ] 다른 사람 영상 모으기와 측정. **영상이 아직 없어서 수정 전후 실제 인식률은 재지 못했다.** 영상을 `ksl_model_train/eval_videos/<글자>/<사람ID>_<번호>.mp4`로 넣고 아래처럼 실행한다. 영상과 좌표 폴더는 `.gitignore`에 넣었다.
  - [ ] 측정 결과로 `live_recognizer.py` 상단 임계값 맞추기

```bash
# 평가 (myproject 가상환경에서)
cd ksl_model_train
python evaluate_recognition.py extract   # 영상 → 손 관절 좌표
python evaluate_recognition.py run       # 수정 전·후 비교 → eval_results/<시각>/summary.md

# 실시간 인식·디바이스 프레임 단위 테스트 (모델 없이 돈다)
cd myproject
python test/test_live_recognizer.py -v
python test/test_device_frames.py -v

# 프레임 줄이기 테스트 (Flutter)
cd front
flutter test test/services/device_frame_packer_test.dart
```

1단계에서 추가로 고친 것
- [x] **ㄲ을 하려던 사람을 ㄱ으로 받던 문제**
  - 쌍자음·복합모음의 첫 모양(ㄱ·ㄷ·ㅂ·ㅅ·ㅈ·ㅗ·ㅜ)은 바로 확정하지 않고 보류한다.
  - 보류한 채 0.5초 더 멈춰 있거나 손을 내리면 그 글자로 확정한다. 그래서 이 7글자는 확정까지 약 0.85초 걸린다(다른 글자는 0.35초).
  - 보류 중에 움직여서 ㄲ이 인식되면 ㄱ은 버리고 ㄲ만 확정한다.
  - 0.4초 넘게 움직였는데 ㄲ으로 인식되지 않으면 ㄱ도 받지 않는다(실패한 ㄲ 시도). 손을 내렸다 다시 들면 다시 받는다.
  - 보류한 ㅗ 다음에 ㅏ가 멈춰 보이면 ㅘ로 합친다(ㅗ+ㅐ=ㅙ, ㅜ+ㅓ=ㅝ, ㅜ+ㅔ=ㅞ). 단어 퀴즈는 복합모음을 쪼개지 않으므로 ㅗ 바로 뒤에 ㅏ가 오는 경우는 ㅘ뿐이다.
- [x] **디바이스 카메라 모드(iOS 실기기)**
  - 2초마다 사진을 찍던 방식을 카메라 이미지 스트림으로 바꿨다. 20fps로 솎아 가로 240px로 줄이고 150ms마다 묶어 `/api/recognition/frames/ksl`로 보낸다([`front/lib/services/device_frame_packer.dart`](front/lib/services/device_frame_packer.dart)).
  - 서버는 기기마다 MediaPipe와 인식기를 따로 두고, 서버 카메라 스트림과 같은 방식으로 쌍자음·복합모음과 글자 확정을 처리한다([`myproject/api/device_frames.py`](myproject/api/device_frames.py)). 응답 모양도 같아서 앱의 정답 판정 코드를 같이 쓴다.
  - [ ] **실기기 확인 필요**: 프레임 회전·좌우 반전은 `sensorOrientation`으로 정했지만 아이폰에서 아직 확인하지 않았다. 서버 로그의 `📱 디바이스 프레임 … 손목이 아래:` 줄을 본다. 손을 세웠는데 `False`면 회전이 틀린 것이다. ㅏ·ㅓ처럼 방향만 다른 글자가 바뀌어 나오면 좌우 반전이 틀린 것이다. 서버 환경 변수 `DEVICE_CAMERA_ROTATION`(0/90/180/270)·`DEVICE_CAMERA_MIRROR`(true/false)로 고칠 수 있다.
  - [ ] 240px 프레임에서 MediaPipe가 손을 잘 찾는지, 와이파이로 초당 약 1.7MB를 보내도 밀리지 않는지 실기기로 확인 필요. 응답의 `sample_fps`가 20에 가까워야 한다.

### 2단계: 다시 학습 (몇 주)

- [ ] 학습 스크립트에서 학습용·검증용을 먼저 나누고, 변형 데이터는 학습용에만 만들기. 검증은 사람 단위로 나누기(학습에 쓴 사람은 검증에서 빼기)
- [ ] 입력 특징: 21개 관절 전부, 손목 기준 좌표, 손 크기로 맞춤, 깊이(z), 왼손·오른손 정보
- [ ] 40자를 시간 순서를 보는 모델 하나로 묶고 "전환 중" 상태도 학습시키기(글자 경계 판정이 쉬워진다)
- [ ] 데이터 늘리기: ㄲ·ㄸ부터 보충하고, 나이·손 크기·왼손잡이가 다양한 여러 사람으로 녹화하기
- [ ] 휴대폰·브라우저 안에서 돌릴 수 있게 TFLite로 내보내기(`export_tflite.py`, `export_sequence_tflite.py`가 이미 있다)
- [ ] 공개 데이터 검토: AI Hub 등 공개 수어 데이터에 지문자가 들어 있는지와 이용 조건 확인

### 공공기관 배포 전에 필요한 것

- [ ] **여러 사람이 쓸 수 있는 구조로 바꾸기**
  - 지금은 서버가 서버에 달린 카메라를 열고(`app.py` 88행), 인식 결과를 전역 변수 하나에 둔다(`app.py` 63행). 여러 사람이 동시에 쓰면 결과가 섞인다.
  - 사용자 기기에서 손 관절 좌표를 뽑는 구조로 바꾼다.
- [ ] **개인정보**
  - 매 프레임을 임시 파일로 저장하는 코드(`app.py` 135행)를 없앤다.
  - 영상은 기기 밖으로 보내지 않고, 보내더라도 관절 좌표만 보낸다.
  - 학습용 영상을 모을 때는 촬영 동의, 보관·파기 기준, 가명처리가 필요하다.
- [ ] **보안**
  - 비밀키 기본값을 없애고 환경 변수가 없으면 서버가 시작되지 않게 한다([`myproject/config.py`](myproject/config.py) 6·9행).
  - CORS 허용 출처를 제한한다.
  - 로그아웃 토큰 목록을 메모리가 아닌 저장소에 둔다.
  - 공공기관 소스코드 보안약점 진단을 대비한다.
- [ ] **수어 감수**: 농인 당사자·수어통역사의 동작 감수와 학습 데이터 녹화 참여
- [ ] **접근성**: 한국형 웹 콘텐츠 접근성 지침(KWCAG) 체크리스트 점검(UI 리디자인 9단계에서 같이 한다. [`docs/ui-redesign.md`](docs/ui-redesign.md) 참고)
- [ ] **AI 관련 법·지침**: AI 기본법상 고영향 AI 해당 여부와 기관별 AI 도입 지침은 담당 부서 확인이 필요하다

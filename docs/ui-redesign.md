# SignTalk 프론트엔드 UI/UX 리디자인 계획

> 작성일 2026-12-09. 문서의 줄 번호(예: `main.dart:1458`)는 커밋 `b4a89c4` 기준이며, 코드를 고치면 달라진다.
>
> 진행 상황: **1–7단계 완료**(토큰·테마, 공통 위젯, 하드코딩 치환 2026-12-09, 카메라 인식 화면·학습 화면과 내비게이션·퀴즈와 결과·스플래시/인증/마이페이지 2026-12-10). 다음은 8단계(반응형 2단·접근성 마감). Flutter 3.35.7(lockfile과 같은 계열)로 `flutter analyze` 결과 오류 0건(원래 있던 warning 2건만 남음)이고, `flutter test` 48건이 모두 통과했다. Before 스크린샷은 생략하기로 했다(2026-12-09 결정). 원래 UI가 필요하면 커밋 `b4a89c4`(태그 `ui-before`)를 체크아웃한다.

## Context
- 대상: `front/` (Flutter). 백엔드 `myproject/`(Flask)는 수정하지 않는다.
- 목적: 공모전 출품을 앞두고 **기능은 그대로, UI/UX만** 무드("듀오링고의 친근함 + 토스의 간결함 + 공공기관도 안심할 안정감")에 맞게 다시 디자인한다.
- 실제 기능 범위: KSL 지문자 40자(정적 31, 동적 9) 학습(5레벨), 퀴즈 4종(낱말/초급/중급/고급), 진행도, 마이페이지. 번역·통역 연결 기능은 **코드에 없다**.
- 플랫폼: 모바일 세로와 웹·태블릿 가로를 **동등하게** 지원한다(2026-12-09 결정). 폭에 따라 1단과 2단을 전환한다.
- 원칙: `_SignTalkHomePageState`의 상태·서비스 호출·타이머 로직은 건드리지 않는다. `_build*` 메서드를 파라미터를 받는 위젯으로 바꾸는 것만 한다.

---

## 1. 현재 UI 문제점 (근거는 `front/lib` 기준)

**구조**
- 앱 전체가 `main.dart`(4,884줄)의 State 하나에 있고, bool 플래그 3개(`showQuizResult`/`isQuizStarted`/`isLearningMode`)로 화면을 바꾼다(1447–1588). 라우트·탭바·뒤로가기 구조가 없다.
- 학습·퀴즈 모두 한 페이지 스크롤 안에 헤더 → 세그먼트 → 카메라(고정 높이 200px, 1458/1575) → 결과 → 진행도 → 하단 설명 순으로 쌓인다. 핵심인 카메라가 작고, 화면 아래 정보는 스크롤해야 보인다.

**디자인 시스템 부재**
- ThemeData는 `primarySwatch: Colors.blue`와 Noto Sans(KR 아님)뿐이다(34–37). colorScheme·컴포넌트 테마·`Theme.of` 사용이 없다.
- 하드코딩된 색이 `Color(0x…)` 171곳, `Colors.*` 86곳이다. Chakra 계열 회색(718096·2D3748)과 Tailwind 계열 회색(6B7280·9CA3AF)이 섞여 있다. 브랜드 그라데이션 시작색도 화면마다 다르다(`6B73FF` vs `4299E1`).
- 글자 크기는 하드코딩 83곳(8–72pt), EdgeInsets 21종, radius 10종이다. 버튼 높이도 50과 56이 섞여 있다(auth 597 vs splash 75).
- 폰트는 google_fonts로 런타임에 받아 온다. 오프라인 시연장에서는 기본 폰트로 떨어질 위험이 있다.

**접근성** (모든 파일에서 확인됨)
- `Semantics`·`tooltip`·`HapticFeedback`·textScale 대응이 **0건**이다.
- 대비 미달: `CBD5E0` 텍스트(약 1.5:1, 2921/3373), `9CA3AF` 텍스트를 8–12pt로 쓴 곳(약 2.5:1), 주황 배경 위 흰 글씨(약 2.2:1, 1538/2184), `10B981` 위 흰 글씨(약 2.5:1, 4097).
- 11pt 미만 글자가 9곳 있다("n/5 프레임" 8–9pt, 피드백 문구 9pt 등).
- 48px 미만 터치 영역: 스트림 닫기 약 32px(2154), 레벨 버튼 32px(3321), "초기화" 칩 약 20px(3249), 스킵 pill 약 34px(2201), 탭·중단/스킵 약 42px. GestureDetector 9곳에는 리플과 포커스 표시가 없다.
- 색으로만 구분되는 피드백: 퀴즈 타이머가 빨간색으로만 바뀌고, 자모 칩은 **완료와 현재 상태가 같은 색**이다(4840/4843).

**피드백과 상태 표시**
- 오답에는 아무 반응이 없다(4807–4809). 시간 초과 시에도 안내 없이 다음 문제로 넘어간다(1318).
- 카메라 권한 거부(641)나 서버 미발견(2450)일 때 로그만 남기고, 화면에는 스피너가 계속 돈다. 에러 상태 화면이 없다.
- SnackBar 약 28곳이 제각각이다. 색(green/orange/red/10B981/E53E3E)이 다르고, 이모지가 섞여 있으며, "백엔드에서 N개 문제를 불러왔습니다" 같은 개발용 문구가 사용자에게 보인다(4693).

**학습 맥락**
- 학습 화면에 **목표 글자가 텍스트로 나오지 않는다**. SnackBar에만 뜬다(1142/1283).
- 참고 이미지는 카메라 위 80×80 오버레이로만 나오고(2086), 디바이스 카메라 경로(iOS)에서는 아예 보이지 않는다.
- 인식 글자의 신뢰도는 표시하지 않는다. 손 모양 정확도 %만 작게 보인다.

**문구와 일관성**
- 정답 카드에 "퀴즈 완료"라는 라벨이 붙는다(4082). 결과 화면은 "평균 시간"이라고 쓰고 총 시간을 보여 준다(3778). "가족을 다지고"는 오타로 보인다(4413).
- 회원가입 폼이 `SizedBox(height: 500)` 안에 있어 잘릴 수 있다(auth 127).
- 반응형 처리가 없다: `MediaQuery`·`LayoutBuilder`·`SafeArea`가 없다.

---

## 2. 디자인 시스템 제안

### 컬러 토큰 (1단계에서 대비 검증 후 확정, 코드는 `front/lib/theme/app_colors.dart`)
| 역할 | 토큰 | 값 | 용도 |
|---|---|---|---|
| Primary(틸 블루) | primary50 / 100 / 500 / **600** / 700 | `#ECF7F9` / `#CDEBF0` / `#1B8FA6` / **`#0E7490`** / `#0B5C73` | 600은 기본 버튼과 링크(흰 글씨 5.36:1), 700은 눌림 상태, 50·100은 선택 배경. 500은 채움·아이콘 전용(흰 글씨 3.80:1이라 글씨 배경으로 쓰지 않음) |
| Accent(따뜻한 살구) | accent100 / 500 / 700 | `#FFF0E8` / `#FF8A5B` / `#C2410C` | 500은 채움 전용(**글씨는 남색**), 700은 흰 배경 위 강조 글씨. 레벨 배지·연속 학습·축하 |
| Ink(텍스트) | ink900 / 700 / 500 | `#13293D` / `#334155` / `#5B6B7C` | 제목 / 본문 / 보조 텍스트(5.47:1, **이보다 연한 회색은 텍스트에 쓰지 않음**) |
| Surface | bg / surface / border / borderStrong / disabled | `#F6F8FA` / `#FFFFFF` / `#E2E8EE` / `#7B8B9C` / `#CBD5DD` | border는 카드 구분선(장식), borderStrong은 입력창 등 컴포넌트 외곽선(3:1 이상), disabled는 테두리·아이콘에만 쓴다 |
| Success | fg / bg | `#15803D` / `#EDF8F1` | 정답, 완료 |
| Warning | fg / bg | `#B45309` / `#FEF6E9` | 다시 시도, 시간 임박 |
| Error | fg / bg | `#C62828` / `#FDECEC` | 실패, 권한 거부, 연결 끊김 |
| Camera scrim | — | 검정 60% | 영상 위에 올리는 칩과 라벨의 배경 |
| Gradient | gradientStart → gradientEnd | `#127F94` → `#0B5C73` | 스플래시·레벨 완료 전용 |

- 상태색은 항상 **아이콘 + 텍스트 + 색** 세 가지로 쓴다(✓ 정답 / ! 다시 / ✕ 오류 / ⏱ 시간).
- 그라데이션은 스플래시와 레벨 완료 화면에서만 `gradientStart → primary700`으로 쓴다. 나머지는 단색이다. 시작색은 primary500 대신 조금 어두운 `#127F94`를 써서 흰 글씨가 전 구간에서 4.5:1 이상이 되게 했다.

#### 대비 검증 (1단계, WCAG 2.x 상대 휘도 공식으로 계산)
처음 제안값에서 기준에 못 미친 5곳을 고쳤다.

| 조합 | 처음 값 → 결과 | 확정 값 → 결과 |
|---|---|---|
| 흰 글씨 / 그라데이션 시작색 | primary500 `#1B8FA6` 3.80 ✕ | 별도 토큰 `#127F94` 4.68 |
| accent700 글씨 / accent100 | `#FFE9DF` 4.43 ✕ | `#FFF0E8` 4.66 |
| success fg / success bg | `#E8F6EE` 4.50(경계값) | `#EDF8F1` 4.61 |
| warning fg / warning bg | `#FEF3E2` 4.58(여유 적음) | `#FEF6E9` 4.68 |
| 입력창 외곽선 / bg | border `#E2E8EE` 1.23 ✕ | 새 토큰 borderStrong `#7B8B9C` 3.28(흰 배경 3.49) |

기준을 통과한 나머지 조합(본문 4.5:1, 비텍스트 3:1):

| 글씨(앞) / 배경 | 대비 |
|---|---|
| 흰색 / primary600 · primary700 | 5.36 · 7.52 |
| primary600 / surface · bg | 5.36 · 5.03 |
| primary700 / primary50 · primary100 | 6.89 · 5.99 |
| ink900 · ink700 · ink500 / surface | 14.87 · 10.35 · 5.47 |
| ink500 / bg · primary50 | 5.14 · 5.01 |
| ink900 / accent500 · accent100 | 6.40 · 13.37 |
| accent700 / surface | 5.18 |
| success · warning · error fg / surface | 5.02 · 5.02 · 5.62 |
| error fg / error bg | 4.92 |
| 흰색 / success fg · error fg · ink900(SnackBar) | 5.02 · 5.62 · 14.87 |
| 흰색 / 카메라 scrim(흰 영상 위 최악, `#666666`) | 5.74 |
| primary600 포커스 링 / surface(비텍스트) | 5.36 |

### 타이포 (Pretendard를 로컬에 번들, google_fonts 제거)
- `pubspec.yaml`의 `fonts:`에 Pretendard 400/500/600/700을 넣는다. OFL 라이선스라 번들해도 된다.

| 스타일 | 크기/행간 | 굵기 | 용도 |
|---|---|---|---|
| glyph | 96 / 72 | 700 | 학습 목표 자모 / 퀴즈 문제 |
| headline | 28/36 | 700 | 화면 제목 |
| title | 22/30 | 600 | 카드 제목 |
| titleSm | 18/26 | 600 | 섹션 제목 |
| body | 16/24 | 400 | 본문(기본) |
| bodySm | 14/22 | 400 | 보조 설명 |
| label | 14/20 | 600 | 버튼, 칩 |
| caption | 13/18 | 500 | **최소 크기. 13pt 미만은 쓰지 않는다** |

- 텍스트 크기 200%(textScale 2.0)에서도 레이아웃이 깨지지 않아야 한다. 고정 높이 박스는 없앤다.

### 간격·형태·모션
- 간격: 4pt 그리드(4·8·12·16·20·24·32·40). 화면 좌우 여백은 모바일 20, 가로 24–32.
- Radius: 칩 8, 버튼·입력 12, 카드 16, 시트·히어로 24, pill은 999.
- 그림자: 2단계(card, raised)만 쓴다. 하드코딩된 `0x0A000000` 등은 토큰으로 바꾼다.
- 터치: 최소 48×48. 주 버튼은 높이 56, 보조 버튼은 48.
- 모션: 150ms / 250ms. `MediaQuery.disableAnimations`가 켜져 있으면 애니메이션을 생략한다.
- 반응형: compact(<600) 1단 / medium(600–839) 1단에 넓은 카드 / expanded(≥840) 2단 + NavigationRail.

### 컴포넌트
- **새 파일** `front/lib/theme/`:
  - `app_colors.dart`, `app_typography.dart`, `app_spacing.dart`
  - `app_theme.dart`: `ThemeData(useMaterial3)`, colorScheme, 버튼·입력·카드·칩·SnackBar·Dialog·NavigationBar 테마, 상태색용 `ThemeExtension`
- **새 파일** `front/lib/widgets/`:
  - `AppCard`
  - 버튼(테마로 처리)
  - `StatusBanner`: 아이콘·텍스트·색
  - `AppFeedback.success/warn/error/info(context, msg)`: SnackBar + `HapticFeedback` + `SemanticsService.announce`. 흩어진 SnackBar를 이것으로 통일한다.
  - `ProgressBarLabeled`
  - `LevelTile`: 완료 ✓ / 진행 중 ▶ / 잠김 🔒을 아이콘과 텍스트로 표시
  - `JamoChip`: 완료(success 채움 + ✓) / 현재(primary 외곽선 + 굵게) / 대기(중립)
  - `SegmentedTabs`
  - `CameraFrame`: 상태 off / loading / live / permissionDenied / serverUnreachable
  - `EmptyState` / `ErrorState`
  - `TimerRing`: 숫자, 링, "n초 남음" 텍스트
- **청각장애 사용자 전제**: 소리에 기대는 피드백은 만들지 않는다. 시각 피드백이 먼저이고 진동은 보조다(웹에서는 no-op).

---

## 3. 화면별 개선안

### A. 카메라 인식 화면 (학습·퀴즈 공통, 임팩트 가장 큼)
- **레이아웃**
  - 카메라를 고정 200px에서 히어로 영역으로 키운다. 세로 화면에서는 3:4 비율로 화면 높이의 약 55%를 차지한다.
  - 가로 ≥840에서는 좌측 60%에 카메라, 우측에 목표·피드백 패널을 둔다.
- **목표 카드**: 목표 자모를 glyph(96) 텍스트로 보여 주고, 참고 이미지를 카메라 옆 카드로 크게 둔다(80×80 오버레이 대신). iOS 디바이스 카메라 경로에도 같은 카드를 표시한다. 동적 자모(ㄲ·ㅘ 등, `isSequenceSign`)에는 "움직이는 수어" 배지를 단다.
- **영상 위 오버레이**(가장자리에만 배치)
  - 손 위치 가이드(코너 브래킷)
  - 상태 칩: `hand_detected`에 따라 "손이 보여요 ✓" / "손을 화면 안에 넣어 주세요"
  - 연결 상태 칩: ● 실시간 / 연결 중 / 끊김
  - 서버 스트림에는 백엔드가 `putText`로 텍스트를 이미 찍어 넣는다(app.py). 앱 오버레이가 이 텍스트와 겹치지 않도록 하단 영역은 비워 둔다.
- **결과 영역**
  - 인식 중: 스피너 + "인식 중"
  - 일치: ✓ success + "정확해요"
  - 불일치: ! warning + "조금 더 정확하게"
  - 손 정확도: 라벨이 붙은 막대 + % + 피드백 문구(14pt)
  - 버퍼: "n/5 프레임"(8pt)을 "동작 수집 중 n/5" 링(13pt 이상)으로 바꾼다.
- **에러·빈 상태**
  - 권한 거부: 설명 + "설정 열기"
  - 서버 미연결: "연결할 수 없어요" + "다시 시도"(기존 초기화 함수를 다시 호출)
  - 카메라 꺼짐: 일러스트 + 주 버튼 "카메라 켜기"
  - 사용자 테스트에서 나온 "어두우면 인식률 저하" 의견을 반영해 조명 팁 칩을 둔다.
- **하단 액션바**(56px): "건너뛰기"(보조 버튼), "카메라 끄기"(48px 아이콘 + tooltip). 닫기와 스킵 터치 영역은 48px 이상으로 키운다.

### B. 학습 화면
- **내비게이션**: 상단 세그먼트를 하단 NavigationBar(학습 / 퀴즈 / 내 정보)로 바꾼다. 가로 화면에서는 NavigationRail을 쓴다. 기존 플래그를 그대로 매핑하고, 내 정보는 기존처럼 `MyPageScreen`을 push한다.
- **학습 홈(레벨 맵)**
  - 5레벨 `LevelTile`을 세로로 둔다. 현재 레벨은 강조하고, 잠금·완료는 아이콘과 텍스트로 표시한다.
  - 상단 요약 카드: "레벨 2 · 18/40 완료"와 주 버튼 "이어서 학습하기"
  - "초기화"는 작은 칩에서 메뉴 안의 위험 액션(확인 다이얼로그)으로 옮긴다.
- **레슨 진행**: 상단 진행 바("레벨 2 · 3/8")와 닫기 → 3-A의 카메라 화면 순서로 둔다. 한 글자를 완료하면 ✓ 애니메이션 + 진동 + "다음 글자: ㅂ" 배너를 띄운다. SnackBar 대신 화면 안에서 보여 준다.
- **레벨 완료 다이얼로그**: 축하 시트로 바꾼다(accent 배지, 획득 점수, 다음 레벨 버튼).
- **비로그인**: `_buildDefaultProgress`를 "로그인하면 진행도가 저장돼요" 빈 상태 카드로 바꾼다.

### C. 영상 플레이어 화면
- **현재 앱에는 재생용 영상 플레이어가 없다.** 영상은 서버 MJPEG 실시간 스트림(`MjpegView`, 2079)과 iOS `CameraPreview`뿐이고, 시범 영상 파일도 없다. 그래서 이 항목은 **실시간 스트림 뷰어**를 개선하는 것으로 해석한다.
  - 비율을 유지한다(contain + 레터박스). 높이를 고정하지 않는다.
  - LIVE / 연결 중 / 끊김 칩과 "다시 연결" 버튼을 둔다.
  - 확대 토글을 둔다. 전체 화면에 가깝게 키우는 레이아웃 전환일 뿐이다.
  - 스트림이 끊기면 마지막 상태 대신 `ErrorState`를 보여 준다.
- **참고 패널**: 현재 jpg를 쓰는 "시범" 카드로 만든다. 나중에 시범 영상을 넣을 수 있도록 같은 카드 슬롯을 남겨 둔다.
- 시범 영상 재생(`video_player` + 영상 자산)은 **기능 추가라 이번 범위 밖**이다. 백엔드 피드백 문구 "참고 영상을 다시 확인하세요"와도 어긋나니, 공모전 임팩트를 위해 넣을지는 따로 결정한다.

### D. 퀴즈·결과 (같은 시스템 적용)
- 문제 카드: glyph 72, `JamoChip`으로 상태를 구분하고, `TimerRing`을 붙인다. 5초 이하에서는 warning 색 + "5초 남음" 텍스트 + 진동 1회.
- 정답: ✓ + "정답이에요" + 진동. 라벨 "퀴즈 완료" 오기를 고친다.
- 시간 초과: "시간 초과 · 정답은 ㅁ" 배너를 1.5초 보여 준 뒤 넘어간다. 기존 전환 로직과 타이밍은 그대로다.
- 오답: 인식 결과를 계속 폴링하므로 에러로 띄우지 않는다. "아직 인식되지 않았어요"라는 은은한 상태 표시만 한다.
- 결과: S–D 등급 배지(accent), 통계 3칸, "평균 시간" 라벨을 실제 값에 맞게 고친다.
- 중단 버튼: 빨강 채움 대신 보조 버튼 + 확인 다이얼로그로 바꾼다. 스킵은 주황 채움 + 흰 글씨(대비 미달) 대신 primary 외곽선 버튼으로 바꾼다.

### E. 스플래시·인증·마이페이지
- 공통 헤더와 그라데이션을 하나로 통일한다. 버튼은 56px 하나로 맞춘다.
- 회원가입 폼: 고정 높이 500을 없애고 스크롤되게 한다. "중복확인"은 입력 높이에 맞춘다. 닉네임 오류는 키 입력마다 SnackBar 대신 필드 아래 문구로 보여 준다.
- 마이페이지: 카드 3개를 `AppCard`로 바꾸고, 탭 accent를 하나로 통일한다. 통계 라벨 10pt를 13pt로 올린다.
- `web/index.html`: title·description을 "SignTalk"로 바꾸고 `lang="ko"`를 추가한다.

---

## 4. 작업 순서 제안
0. **사전 점검** (반나절) — ✅ 완료(스크린샷 제외)
   - ✅ 웹 실행 점검: `main.dart:621`의 `Platform.isAndroid`는 `try/catch` 안에 있어, 웹에서는 서버 스트림 모드로 넘어간다. 서비스 파일 3곳(`auth_service`, `curriculum_service`, `recognition_service`)은 `kIsWeb`을 먼저 확인한다. 수정은 필요 없다. 코드를 읽고 판단한 것이라, 실제 웹 실행으로 다시 확인해야 한다.
   - ✅ Pretendard 1.3.9(OFL) 400/500/600/700을 `front/assets/fonts/`에 넣고 `pubspec.yaml`에 등록했다(커밋 `b4a89c4`). 화면 적용은 1단계에서 한다.
   - ➖ **Before 스크린샷**은 생략한다(2026-12-09 결정). 원래 UI는 태그 `ui-before`(= `b4a89c4`)로 언제든 띄울 수 있다.
1. **토큰·테마** (1일) — ✅ 완료(analyze 통과)
   - ✅ `lib/theme/`에 4개 파일을 만들었다. `app_colors.dart`(위 표), `app_typography.dart`(Pretendard, TextTheme 매핑), `app_spacing.dart`(간격·radius·그림자·크기·모션·반응형 구간), `app_theme.dart`(colorScheme, 컴포넌트 테마, 상태색 `AppStatusColors` ThemeExtension, `context.status`).
   - ✅ `SignTalkApp`의 ThemeData를 `AppTheme.light()`로 바꿨다. `main.dart`에서 바꾼 곳은 이 부분과 import 한 줄뿐이다.
   - TextTheme 매핑: `bodyMedium`(일반 `Text`의 기본값)을 body 16/24로 두었다. 그래서 크기를 지정하지 않은 `Text`는 14pt에서 16pt로 커진다. 표에 없는 슬롯은 가까운 스타일로 채웠다(예: `labelSmall` 11 → caption 13).
   - 웹·데스크톱에서도 모바일과 같은 크기가 나오도록 `visualDensity: standard`, `materialTapTargetSize: padded`로 고정했다. Flutter 기본값은 데스크톱에서 compact·shrinkWrap이다.
   - 입력창 테마는 `filled`를 켜지 않았다. 마이페이지 닉네임 입력처럼 `filled`를 지정하지 않고 테두리만 바꿔 쓰는 곳이 있어서다. `contentPadding`도 바꾸지 않았다. 높이 500으로 고정된 회원가입 폼이 더 잘리지 않게 하기 위해서다.
   - 이 단계에서 **바뀌지 않는 것**: 하드코딩된 색·크기(3단계에서 치환). `GoogleFonts.notoSans(...)`를 직접 쓰는 39곳(main 1, auth_selection 4, my_page 31, splash 3)은 계속 Noto Sans를 런타임에 받아 온다. 그래서 `google_fonts` 의존성은 3단계가 끝날 때 뺀다.
   - ⬜ 실제 앱 실행 확인(`flutter run -d chrome`): 크기가 14 → 16으로 커진 `Text`가 고정 높이 박스(카메라 200px, 레벨 버튼 32px 등)에서 넘치지 않는지 본다. 주 버튼 최소 높이 56이 레이아웃을 밀어내지 않는지, SnackBar가 floating으로 바뀌어 하단 버튼을 가리지 않는지도 본다.
2. **공통 위젯** (1일) — ✅ 완료(analyze 통과, 위젯 테스트 7건 통과)
   - ✅ `lib/widgets/`에 만들었다. `widgets/widgets.dart` 하나를 import하면 모두 쓸 수 있다. 화면에 붙이는 일은 4–7단계에서 한다. 이 단계에서는 기존 화면 코드를 고치지 않았다.

     | 파일 | 위젯 | 요점 |
     |---|---|---|
     | `app_status.dart` | `AppStatus`, `AppStatusStyle` | success/warning/error/info별 색·아이콘·스크린 리더용 이름. 아래 위젯들이 공유한다 |
     | `app_feedback.dart` | `AppFeedback.success/warn/error/info`, `AppHaptics` | SnackBar(상태색 배경 + 아이콘 + 문구, 이전 것은 닫음), 진동, 스크린 리더 안내. 오류는 6초, 나머지는 3초 동안 보인다. `actionLabel`을 넘기면 버튼이 붙는다 |
     | `app_card.dart` | `AppCard` | 흰 배경·반경 16·테두리·card 그림자. `onTap`을 주면 리플과 포커스 표시가 생긴다(GestureDetector 대체용) |
     | `status_banner.dart` | `StatusBanner` | 화면 안 배너. liveRegion이라 내용이 바뀌면 스크린 리더가 읽는다 |
     | `progress_bar_labeled.dart` | `ProgressBarLabeled` | 라벨 + 값("82%" 또는 "3/8") + 막대. 스크린 리더는 한 덩어리로 읽는다 |
     | `level_tile.dart` | `LevelTile`, `LevelState` | 완료 ✓ / 진행 중 ▶ / 잠김 🔒을 아이콘과 글자로 표시. 진행 중은 primary 외곽선 2px로 강조한다 |
     | `jamo_chip.dart` | `JamoChip`, `JamoState` | 완료(success 채움 + ✓) / 현재(primary 외곽선 2px + 굵게) / 대기. 48×48 이상. 스크린 리더는 "ㄱ, 완료"처럼 읽는다 |
     | `segmented_tabs.dart` | `SegmentedTabs` | 칸마다 48px 이상. 선택 상태를 스크린 리더에 알린다 |
     | `state_views.dart` | `EmptyState`, `ErrorState` | 아이콘 + 제목 + 설명 + 주 버튼. 높이가 정해진 영역 안에서도 넘치지 않게 스크롤된다 |
     | `camera_frame.dart` | `CameraFrame`, `CameraFrameState`, `CameraChip` | off / loading / live / permissionDenied / serverUnreachable 상태별 화면. live에서는 영상 + 손 위치 가이드(모서리 브래킷) + overlay를 그린다. 상태 판단과 카메라 초기화는 하지 않고, 호출하는 쪽이 상태와 콜백을 넘긴다 |
     | `timer_ring.dart` | `TimerRing` | 숫자 + 링 + "n초 남음". 5초 이하는 warning 색 + ⏱ 아이콘. 경계를 넘는 순간에만 진동 1회 + 스크린 리더 안내. 타이머는 돌리지 않는다 |

   - 스크린 리더 안내: SnackBar는 liveRegion이라 Android·웹에서는 스크린 리더가 자동으로 읽는다. 그래서 `AppFeedback`은 iOS에서만 `SemanticsService.announce`를 직접 부른다. 두 번 읽히지 않게 하기 위해서다. `announce`는 최신 Flutter에서 deprecated 표시가 붙을 수 있다. 최소 버전 3.35에서 확실히 있는 API라 이것을 쓰고, 해당 줄에 `ignore`를 달았다.
   - ✅ 테스트 `test/widgets/common_widgets_test.dart`를 추가했다. 위젯을 모아 대비(`textContrastGuideline`), 터치 영역(`androidTapTargetGuideline`), 라벨(`labeledTapTargetGuideline`)을 검사한다. JamoChip 상태 라벨, TimerRing 경고 전환, CameraFrame 복구 버튼, AppFeedback 표시도 확인한다. 7건 모두 통과했다(Flutter 3.35.7).
3. **하드코딩 치환** (1일) — ✅ 완료(2026-12-09)
   - 화면 5개(스플래시, 인증 선택, 로그인·회원가입, 마이페이지, 메인)의 하드코딩 hex 색, `Colors.*`, 글자 크기, BoxShadow를 토큰으로 바꿨다. 화면마다 커밋했다. 남은 것은 `Colors.white`(흰 글씨·아이콘)와 `Colors.transparent`뿐이다.
   - `GoogleFonts.notoSans(...)` 39곳을 `TextStyle(...)`로 바꿔 테마의 Pretendard를 상속하게 했다. `pubspec.yaml`에서 `google_fonts`를 뺐고, lockfile에서는 `google_fonts`와 `crypto`가 빠졌다. 이제 런타임에 글꼴을 내려받지 않는다.
   - 색 매핑(요약): 파랑 계열(`4299E1`·`3B82F6`·`2196F3`·`6B73FF`)과 보라 단색(`9F7AEA`) → primary600 / `3182CE`·`6366F1` → primary700 / `8B5CF6` → accent700 / `2D3748`·`1F2937` → ink900 / `4A5568` → ink700 / `718096`·`6B7280`·`9CA3AF`·`CBD5E0` → ink500(연한 회색 글씨 제거) / `E2E8F0`·`E5E7EB`·`grey[200]` → border / `F0F0F0`·`F5F5F7`·`F7FAFC`·`F8FAFC`·`FAFAFA` → bg / 초록 → successFg, 빨강 → errorFg, 주황 → warningFg(주황 위 흰 글씨 2.2:1 → 5.02:1). 10% 투명 변형은 각 bg 토큰으로 바꿨다. 브랜드 그라데이션 두 종류(`6B73FF→9F7AEA`, `4299E1→9F7AEA`)는 `gradientStart → gradientEnd` 하나로 통일했다. 카메라 위 검정 반투명은 cameraScrim으로, 그라데이션 위 `white70` 글씨는 흰색으로 바꿨다(대비).
   - 글자 크기 매핑: 8–13 → caption 13, 14 → bodySm, 16 → body, 18·20 → titleSm 18, 24 → title 22, 32 → headline 28, 48 → display 48(로고 전용, 표 밖 토큰), 72 → glyphSm. 가까운 쪽 중 **작은 쪽**을 골랐다. 20pt였던 곳 중에 넘침 때문에 일부러 줄인 흔적(main 3923)이 있어서다.
   - BoxShadow 하나짜리 목록 18곳은 blurRadius 16 이상이면 `AppShadows.raised`, 아니면 `AppShadows.card`로 바꿨다. 남은 `withOpacity`는 `withValues(alpha:)`로 바꿨다(deprecated API).
   - 회귀 확인: `test/widget_test.dart`를 화면 스모크 테스트로 교체했다. 7개 화면 상태 × 폭 360/768/1280 = 21건에서 레이아웃 넘침을 검사한다. 테스트에는 실제 Pretendard를 불러와 실제 글자 폭으로 잰다. 치환 전 기준선 21건 통과, 치환 후 21건 통과. 치환 중 한 곳에서 회귀가 났다(마이페이지 레벨 카드, 12 → 13pt로 360폭에서 4.5px 넘침). 그 자리에서 `Expanded`로 줄바꿈되게 고쳤다.
   - analyze: 오류 0, warning 3(원래 있던 미사용 코드), info 263 → 221.
   - **이후 단계로 넘긴 것**
     - 회원가입 입력창이 테두리를 `border`(대비 1.23:1)로 직접 지정해 테마의 borderStrong을 덮어쓴다. 7단계에서 직접 지정을 지운다.
     - 그라데이션이 아직 main 10곳, 인증 4곳, 마이페이지 2곳에 있다. 문서 원칙(스플래시·레벨 완료만)에 맞게 5–7단계에서 단색으로 바꾼다.
     - 통계 카드의 범주 색 6종(파랑·남색·보라·초록·주황·빨강)이 primary600/700·accent700·상태색으로 모였다. 상태색이 상태가 아닌 범주 구분에 쓰이는 곳이 있어, 6·7단계 카드 재구성 때 정리한다.
     - main.dart와 auth_screen.dart는 원래 `dart format` 형식이 아니라 포맷하지 않았다. 그래서 일부 줄이 80자를 넘는다. 마이페이지는 원래 포맷돼 있어 포맷을 적용했다.
     - 스모크 테스트는 textScale 1.0만 본다. 2.0은 8단계에서 본다.
4. **카메라 인식 화면** (1.5일) — ✅ 완료(2026-12-10, 실제 카메라 영상으로는 아직 확인하지 않음)
   - 카메라 영역: 고정 200px을 없애고 `CameraFrame` 히어로로 바꿨다. 폭 600 미만은 3:4, 그 이상은 4:3이고, 화면 높이의 55%를 넘지 않는다. 영상은 비율을 유지한다(MJPEG `BoxFit.contain`, CameraPreview는 자체 비율). 학습·퀴즈가 같은 `_buildCameraArea()`를 쓴다.
   - 상태 연결: `_cameraFrameState`가 off / loading / live / permissionDenied / serverUnreachable / unavailable을 정한다. 플래그 3개(`_cameraPermissionDenied`, `_deviceCameraFailed`, `_streamUnreachable`)를 새로 두었다. 서버 URL을 하나도 찾지 못하면 스피너 대신 "연결할 수 없어요 + 다시 시도"가 나온다. 권한 거부는 "설정 열기"(`openAppSettings`)로 이어진다. 카메라 초기화 실패용 상태 `unavailable`을 `CameraFrame`에 추가했다. "다시 시도"는 기존 초기화 함수(`_findWorkingStreamUrl`, `_initializeDeviceCamera`)를 다시 부른다.
   - 영상 위 오버레이(`CameraLiveOverlay`): 왼쪽 위에 "● 실시간" 칩과 손 감지 칩(`hand_detected`, 학습 중 분석 결과가 있을 때만), 오른쪽 위에 카메라 끄기 버튼(48px, tooltip)을 둔다. 하단은 백엔드 `putText` 자리라 비워 둔다. KSL 칩은 뺐다(언어가 KSL 고정이라 정보가 없다).
   - 목표 카드(`TargetCard`): glyph 96 + 참고 이미지 128px 카드 + 동적 자모 "움직이는 수어" 배지. 80×80 오버레이를 대신하고, 디바이스 카메라 경로에서도 보인다.
   - 결과 패널(`RecognitionPanel`): 인식 중 / 정확해요(✓) / 조금 더 정확하게(!) / 인식했어요(목표 없음) + 손 모양 정확도 막대(`ProgressBarLabeled`) + 피드백 14pt + "동작 수집 중 n/5" 링(48px). 진행도(`_buildProgressDisplay`)는 패널 아래에 그대로 붙였다. `_buildLearningModeRecognition`·`_buildNormalRecognition`·`_buildHandAnalysisResult`·`_getAccuracyColor`는 지웠다.
   - 학습 화면 순서: 목표 카드 → 카메라 → 액션바("건너뛰기" 보조 버튼) → 결과 패널. 폭 840 이상은 왼쪽 60% 카메라, 오른쪽에 목표 카드·결과 패널(8단계 예정분 중 학습 화면만 먼저 했다).
   - 계획과 다른 점: 카메라 끄기를 하단 액션바가 아니라 영상 오른쪽 위에 두었다. 퀴즈의 중단·스킵 줄은 6단계에서 바꾸므로, 두 화면이 같은 위치의 끄기 버튼을 쓰게 하려는 것이다.
   - 테스트: `test/widgets/camera_screen_widgets_test.dart` 8건(대비·터치·라벨 가이드라인 3건, 위젯 동작 5건). 화면 스모크 테스트 21건도 통과했다.
   - 남은 것: 스트림이 열린 뒤 서버가 끊기면 여전히 `MjpegView`의 기본 화면이 나온다(끊김 감지는 하지 않음). 조명 팁 칩은 넣지 않았다.
5. **학습 화면 + 내비게이션** (1.5일) — ✅ 완료(2026-12-10, 레벨 완료 시트는 화면으로 확인하지 않음)
   - 내비게이션: 상단 "학습 모드 / 퀴즈 모드" 세그먼트(`_buildModeSelector`)를 지우고 하단 `NavigationBar`(학습 / 퀴즈 / 내 정보)로 바꿨다. 폭 840 이상은 왼쪽 `NavigationRail`이다. 기존 `isLearningMode` 플래그를 그대로 쓴다. 학습 탭을 누를 때의 퀴즈 상태 정리는 `_selectLearningTab()`으로 옮겼다. "내 정보"는 로그인했으면 `MyPageScreen`, 아니면 `AuthScreen`을 push한다.
   - 학습 탭은 두 화면을 오간다(`_inLesson`). 학습 홈(레벨 맵)과 레슨 진행이다.
   - 학습 홈: 요약 카드("레벨 2 · 18/40 완료", 전체 진행도 막대, 주 버튼 "학습 시작하기 / 이어서 학습하기 / 레벨 1부터 복습하기")와 `LevelTile` 5개. 완료한 레벨을 누르면 복습, 진행 중 레벨을 누르면 이어서 학습한다. 비로그인이면 카드 문구가 "로그인하면 진행도가 저장돼요"가 되고 "로그인" 보조 버튼이 붙는다. 로그인 없이도 학습은 된다(기존 동작).
   - 진도 초기화: 빨간 칩을 없애고 요약 카드의 ⋮ 메뉴 안으로 옮겼다. 기존 확인 다이얼로그를 거친다.
   - 레슨 진행: 상단에 닫기(48px, tooltip "레슨 닫기") + "레벨 2 · 3/8" 진행 바, 그 아래 4단계의 카메라 화면. 닫으면 카메라와 시퀀스 분석을 멈추고 레벨 맵으로 돌아간다. 학습 세션 시작과 시퀀스 분석 시작은 학습 탭을 누를 때가 아니라 레슨에 들어갈 때(`_enterLesson`) 한다.
   - 한 글자 완료: SnackBar 대신 화면 안 `StatusBanner`("정답이에요 · 다음 글자: ㅂ", 3초) + 진동. 나타날 때 살짝 커지며 페이드인한다(애니메이션 끄기 설정을 따른다).
   - 레벨 완료 시트: 전체 완료 다이얼로그를 바텀 시트로 바꾸고, 레벨 경계를 넘을 때도 띄운다. accent 배지, "총 점수 n점", "레벨 n+1 시작하기" / "레벨 맵으로"(전체 완료면 "퀴즈 풀러 가기"). 시트가 떠 있는 동안에는 진도 체크를 멈춘다.
   - 기존 동작에서 바뀐 것: 복습을 마치면 퀴즈 탭으로 넘어가던 것을 레벨 맵으로 돌아가 시트를 띄우게 했다. 복습 시작 SnackBar는 진행 바의 "레벨 n 복습" 표시로 대신했다. 계획의 "획득 점수"는 레벨별 점수 데이터가 없어 총 점수로 보여 준다.
   - 결과 패널 아래에 붙어 있던 진행도 카드(`_buildProgressDisplay`·`_buildProgressInfo`·`_buildLevelButtons`·`_buildDefaultProgress`)는 지웠다. 진도 불러오기 트리거는 학습 홈으로 옮겼다.
   - 넓은 화면 레슨: 카메라가 높이 제한으로 열보다 좁아질 때 "건너뛰기"가 카메라 오른쪽 끝에 맞도록 카메라 폭으로 묶었다.
   - 테스트: 화면 스모크 테스트에 "Home 레슨"(×3폭)을 추가했다. "Home 퀴즈"는 이제 하단 내비게이션을 실제로 누른다. 39건 통과.
   - 참고(고치지 않음): `levelStructure`의 레벨 4·5(4개·7개)와 `learningSequence`의 주석(6개·5개)이 다르다. 레벨 계산은 `levelStructure` 크기를 쓰고 두 목록의 순서가 같아 결과는 맞는다.
6. **퀴즈·결과** (1일) — ✅ 완료(2026-12-10, 정답 화면은 실제 인식으로 확인하지 않음)
   - 진행 카드: "중급 퀴즈 · 1/5" 진행 막대(`ProgressBarLabeled`) + `TimerRing`(25초, 순차 퀴즈 30초). 5초 이하에서 warning 색 + ⏱ + "n초 남음" + 진동 1회(TimerRing이 처리).
   - 문제 카드: 문제 글자 glyphSm(72, 넘치면 축소), 자모 진행은 `JamoChip`(완료 ✓ / 현재 외곽선 / 대기). 카메라가 켜져 있으면 "아직 인식되지 않았어요 · 지금 인식: ㄴ"을 은은하게 보여 준다(오답을 에러로 띄우지 않음).
   - 정답: 카드가 success 배경 + 외곽선 2px로 바뀌고 ✓ + "정답이에요" + "다음 문제로 넘어가요" + 진동. 잘못 붙어 있던 "퀴즈 완료" 라벨과 "🎉"을 지웠다. 정답을 맞히면 타이머를 멈춘다(기존에는 정답 표시 2초 동안 타이머가 0이 되면 다음 문제로 두 번 넘어갈 수 있었다).
   - 시간 초과: 바로 넘어가던 것을 `StatusBanner`(warning, "시간 초과 · 정답은 각") 1.5초 + 진동 후 넘어가게 했다. 배너가 떠 있는 동안에는 정답 체크와 건너뛰기를 받지 않는다. 다음 문제로 넘어가는 로직(`_nextQuestion`)은 그대로다.
   - 버튼: 빨강 채움 "퀴즈 중단" → 보조 버튼 "그만하기" + 확인 다이얼로그("지금까지 푼 결과는 저장되지 않아요"). 주황 채움 "스킵" → primary 외곽선 "건너뛰기". 건너뛰기는 서버 응답을 기다리는 사이 시간 초과·정답으로 넘어갔으면 두 번 넘기지 않는다.
   - 결과: 등급 배지(accent, 정확도 90 이상 S / 80 A / 70 B / 60 C / 그 아래 D), 통계 3칸(정답 n/전체, 정확도, 소요 시간). "평균 시간" 라벨은 실제 값이 전체 소요 시간이라 "소요 시간"으로 고쳤다. "오답 수"는 건너뛴 문제를 포함하므로 "오답·건너뜀"으로 고쳤다. 통계 카드의 범주 색(초록·파랑·주황)은 없앴다.
   - 퀴즈 고르기: 그라데이션 헤더를 일반 제목("퀴즈 고르기")으로, 카드를 `AppCard`(리플·포커스) + 같은 색 배지로 바꿨다. 난이도별 범주 색(초록·파랑·빨강)은 없앴다.
   - SnackBar 정리: "백엔드에서 n개 문제를 불러왔습니다"(개발용) 삭제, 서버 실패 안내는 `AppFeedback.info`("서버에 연결하지 못해 기본 문제로 시작해요"), 자모 하나 맞힘 SnackBar는 진동으로 대신(칩 ✓와 안내 문구가 바뀜), 건너뛰기 안내는 `AppFeedback.info`.
   - 테스트: 화면 스모크 테스트에 "Home 퀴즈 진행"(×3폭) 추가. 42건 통과.
   - 남은 것: 순차 퀴즈(`_checkSequentialAnswer`)의 SnackBar는 진입 경로(`_startSequentialQuiz`)가 쓰이지 않아 그대로 두었다. 퀴즈 화면은 넓은 화면에서도 1단이다(8단계).
7. **스플래시·인증·마이페이지** (1일) — ✅ 완료(2026-12-10)
   - 그라데이션 정리: 앱 안에 남은 그라데이션은 스플래시(`BrandScaffold`)와 레벨 완료 시트뿐이다. 메인 헤더의 사용자 버튼은 primary50 배경 + primary 외곽선 칩(48px, tooltip "내 정보 메뉴", 긴 닉네임은 말줄임), 로그인 버튼은 단색 `FilledButton`(48px)으로 바꿨다. 헤더 안이라 주 버튼 56 대신 터치 최소 48을 쓴다.
   - 마이페이지: 카드 3개를 `AppCard`로 바꿨다. 프로필은 흰 카드 + primary50 원형 아바타, 닉네임 옆 수정 `IconButton`(48px, tooltip "닉네임 수정"). 학습 진도는 "현재 레벨 / 총 점수" 두 칸 + 레벨 설명(전체 폭) + `ProgressBarLabeled`("0/40 · 0%"). 넓은 화면에서는 본문 폭을 720으로 묶었다.
   - 탭: 직접 만든 primary 채움 탭 두 개를 `SegmentedTabs`("레벨별 진도 / 퀴즈 통계")로 바꿔 accent를 하나로 맞췄다. 탭 이름 "퀴즈모드 통계"는 "퀴즈 통계"로 줄였다.
   - 레벨 줄: 상태를 글자 칩(완료 / 진행 중 / 시작 전)으로도 보여 주고, 완료면 번호 자리에 ✓를 둔다. 진행 막대는 `ProgressBarLabeled`("완료한 글자 · 복습 n회", "3/8"). 항상 빈 집합이던 스킵 개수 표시는 지웠다.
   - 퀴즈 통계 카드: 난이도별 범주 색(남색·초록·주황·빨강)을 없애고 primary 하나로 맞췄다. 상태색이 범주 구분에 쓰이던 곳이 이것으로 모두 없어졌다. 통계 라벨은 13pt, 값은 labelLarge 굵게다.
   - 닉네임 수정: 입력 오류(빈 값, 2–10자 밖)는 SnackBar 대신 입력창 아래 `errorText`로 보여 주고, 입력하면 지운다. 취소·저장은 56px 두 칸. 성공은 `AppFeedback.success`, 실패는 `AppFeedback.error`. 토큰이 없을 때 아무 반응이 없던 것을 "로그인이 풀렸어요" 안내로 바꿨다. 저장은 여전히 로컬에서만 한다(백엔드 API 없음, 기존과 같음). 쓰이지 않던 `_generateTestDataIfNeeded`는 지웠다.
   - SnackBar 정리: 로그아웃 → `AppFeedback.info`("로그아웃했어요"), 학습 건너뛰기 → `AppFeedback.info`("건너뛰었어요 · 다음 글자로 넘어가요"), 마이페이지 4곳 → 위 내용. 남은 SnackBar는 쓰이지 않는 순차 퀴즈 경로 한 곳뿐이다.
   - 인증·스플래시: 계획 항목(고정 높이 500 제거, 닉네임 오류 필드 아래 표시, "중복확인" 56px, 입력창 테두리 직접 지정 제거)은 앞 단계에서 이미 반영돼 있어 확인만 했다. `web/index.html`도 이미 `lang="ko"`, title "SignTalk"다.
   - 테스트: 화면 스모크 테스트에 "MyPage 퀴즈 통계", "MyPage 닉네임 수정"(×3폭, 오류 문구 표시 확인)을 추가했다. 48건 통과.
8. **반응형 2단 + 접근성 마감** (1일): Semantics 라벨, 48px, 대비, textScale 2.0, 포커스 순서.
9. **검증과 After 스크린샷** (반나절).

합계는 약 9–10일이다. 1~3단계만 해도 화면 전체가 새 무드로 정돈되므로, 일정이 촉박하면 1–4단계를 최소 범위로 잡는다.

---

## 검증
- `flutter analyze` 경고 0건(신규 기준)
- `flutter run -d chrome`(서버 스트림 경로) / Android 에뮬레이터(서버 스트림) / iOS 실기기(디바이스 카메라 경로)
- 폭 360 / 768 / 1280에서 레이아웃 확인, textScale 2.0, 애니메이션 끄기 설정
- 상태 시나리오: 카메라 꺼짐, 로딩, 권한 거부, 서버 중단, 학습 정답, 레벨 완료, 퀴즈 정답·시간 초과·중단, 결과 화면, 비로그인
- 대비: 토큰 조합별 비율을 계산해 표로 남긴다(본문 4.5:1, 큰 글씨·아이콘 3:1 이상). Flutter `meetsGuideline(textContrastGuideline)`, `androidTapTargetGuideline` 위젯 테스트
- ✅ `test/widget_test.dart`는 존재하지 않는 문자열을 기대해 실패하던 테스트였다. 화면 스모크 테스트(폭별 레이아웃 넘침 검사)로 바꿨다(3단계).
- 기능 회귀: Before/After를 같은 시나리오로 비교한다. 서비스 파일(`lib/services/*`)에 diff가 없는지 확인한다.

## 범위 밖 (참고로만 기록)
- 시범 영상 플레이어 추가
- 백엔드 영상에 찍히는 텍스트 제거
- 미사용 서비스와 데드 코드 정리(`_buildRecognitionHistory`, `progress_service_fixed.dart` 등)
- 퀴즈 문항 수 불일치(마이페이지 5 vs 서비스 10)
- 회원가입 더미 이메일

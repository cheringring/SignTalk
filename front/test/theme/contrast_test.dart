// 색 토큰 조합의 WCAG 대비를 계산으로 확인한다.
//
// 화면 테스트의 textContrastGuideline은 렌더링된 픽셀을 표본으로 쓰는데,
// 획이 가는 한글과 진행 막대가 같은 의미 노드에 묶인 곳에서 실제보다 훨씬
// 낮은 값(예: ink500/흰색 5.47 → 2.05)을 낸다. 그래서 화면에서 실제로 쓰는
// 글씨/배경 조합을 여기서 계산으로 고정한다. 조합을 새로 쓰면 이 목록에 넣는다.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front/theme/app_theme.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

const _white = Colors.white;

/// (이름, 글씨, 배경). 본문 기준 4.5:1.
const _textPairs = <(String, Color, Color)>[
  ('흰색 / primary600 (주 버튼)', _white, AppColors.primary600),
  ('흰색 / primary700 (눌림)', _white, AppColors.primary700),
  ('흰색 / gradientStart (스플래시·레벨 완료)', _white, AppColors.gradientStart),
  ('primary600 / surface (외곽선 버튼·링크)', AppColors.primary600, AppColors.surface),
  ('primary600 / bg', AppColors.primary600, AppColors.bg),
  ('primary700 / surface (선택 탭)', AppColors.primary700, AppColors.surface),
  ('primary700 / bg', AppColors.primary700, AppColors.bg),
  (
    'primary700 / primary50 (헤더 칩·진행 중)',
    AppColors.primary700,
    AppColors.primary50,
  ),
  ('primary700 / primary100', AppColors.primary700, AppColors.primary100),
  ('ink900 / surface (제목)', AppColors.ink900, AppColors.surface),
  ('ink900 / bg', AppColors.ink900, AppColors.bg),
  ('ink700 / surface (본문)', AppColors.ink700, AppColors.surface),
  ('ink700 / bg', AppColors.ink700, AppColors.bg),
  ('ink500 / surface (보조)', AppColors.ink500, AppColors.surface),
  ('ink500 / bg (선택 안 된 탭·시작 전 칩)', AppColors.ink500, AppColors.bg),
  ('ink500 / primary50', AppColors.ink500, AppColors.primary50),
  ('ink900 / accent500 (등급 배지)', AppColors.ink900, AppColors.accent500),
  ('ink900 / accent100 (목표 카드)', AppColors.ink900, AppColors.accent100),
  ('accent700 / surface', AppColors.accent700, AppColors.surface),
  ('accent700 / accent100', AppColors.accent700, AppColors.accent100),
  ('successFg / surface', AppColors.successFg, AppColors.surface),
  (
    'successFg / successBg (완료 칩·정답 카드)',
    AppColors.successFg,
    AppColors.successBg,
  ),
  ('warningFg / surface', AppColors.warningFg, AppColors.surface),
  (
    'warningFg / warningBg (시간 초과 배너)',
    AppColors.warningFg,
    AppColors.warningBg,
  ),
  ('errorFg / surface (입력 오류 문구)', AppColors.errorFg, AppColors.surface),
  ('errorFg / errorBg', AppColors.errorFg, AppColors.errorBg),
  ('흰색 / successFg (SnackBar)', _white, AppColors.successFg),
  ('흰색 / warningFg (SnackBar)', _white, AppColors.warningFg),
  ('흰색 / errorFg (SnackBar)', _white, AppColors.errorFg),
  ('흰색 / ink900 (SnackBar)', _white, AppColors.ink900),
];

/// (이름, 앞, 뒤). 컴포넌트 외곽선·아이콘 기준 3:1.
const _nonTextPairs = <(String, Color, Color)>[
  (
    'borderStrong / surface (입력창 외곽선)',
    AppColors.borderStrong,
    AppColors.surface,
  ),
  ('borderStrong / bg', AppColors.borderStrong, AppColors.bg),
  (
    'primary600 / surface (포커스 링·진행 막대)',
    AppColors.primary600,
    AppColors.surface,
  ),
  (
    'primary600 / primary50 (진행 중 레벨 외곽선)',
    AppColors.primary600,
    AppColors.primary50,
  ),
];

void main() {
  group('글씨 대비 4.5:1 이상', () {
    for (final (name, fg, bg) in _textPairs) {
      test(name, () {
        final ratio = _contrast(fg, bg);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '$name = ${ratio.toStringAsFixed(2)}',
        );
      });
    }
  });

  group('비텍스트 대비 3:1 이상', () {
    for (final (name, fg, bg) in _nonTextPairs) {
      test(name, () {
        final ratio = _contrast(fg, bg);
        expect(
          ratio,
          greaterThanOrEqualTo(3.0),
          reason: '$name = ${ratio.toStringAsFixed(2)}',
        );
      });
    }
  });

  test('상태색 확장이 토큰과 같은 색을 쓴다', () {
    const s = AppStatusColors.light;
    expect(s.success, AppColors.successFg);
    expect(s.successContainer, AppColors.successBg);
  });
}

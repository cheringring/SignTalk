import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 글자 크기 토큰(pt). const 문맥(`const TextStyle(...)`)에서도 쓸 수 있다.
/// 가능하면 [AppTypography]의 스타일이나 `Theme.of(context).textTheme`을 쓰고,
/// 기존 TextStyle의 크기만 바꿀 때 이것을 쓴다.
abstract final class AppTextSize {
  static const glyph = 96.0;
  static const glyphSm = 72.0;

  /// 스플래시·인증 선택 화면의 로고 글자 전용. 디자인 표 밖의 크기다.
  static const display = 48.0;
  static const headline = 28.0;
  static const title = 22.0;
  static const titleSm = 18.0;
  static const body = 16.0;
  static const bodySm = 14.0;
  static const label = 14.0;

  /// 최소 크기. 13pt 미만은 쓰지 않는다.
  static const caption = 13.0;
}

/// SignTalk 타이포 토큰. 폰트는 앱에 번들한 Pretendard(pubspec.yaml)다.
///
/// 최소 크기는 [caption](13pt)이다. 13pt 미만은 쓰지 않는다.
/// 행간은 디자인 표의 "크기/행간"을 height 배수로 옮긴 값이다.
abstract final class AppTypography {
  static const fontFamily = 'Pretendard';

  static TextStyle _style(
    double size,
    double lineHeight,
    FontWeight weight,
    Color color, {
    double letterSpacing = 0,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  /// 학습 목표 자모(96pt).
  static final glyph =
      _style(96, 112, FontWeight.w700, AppColors.ink900, letterSpacing: -1);

  /// 퀴즈 문제 자모(72pt).
  static final glyphSm =
      _style(72, 84, FontWeight.w700, AppColors.ink900, letterSpacing: -1);

  /// 화면 제목.
  static final headline =
      _style(28, 36, FontWeight.w700, AppColors.ink900, letterSpacing: -0.3);

  /// 카드 제목.
  static final title =
      _style(22, 30, FontWeight.w600, AppColors.ink900, letterSpacing: -0.2);

  /// 섹션 제목.
  static final titleSm = _style(18, 26, FontWeight.w600, AppColors.ink900);

  /// 본문(기본).
  static final body = _style(16, 24, FontWeight.w400, AppColors.ink700);

  /// 보조 설명.
  static final bodySm = _style(14, 22, FontWeight.w400, AppColors.ink500);

  /// 버튼, 칩.
  static final label = _style(14, 20, FontWeight.w600, AppColors.ink900);

  /// 최소 크기.
  static final caption = _style(13, 18, FontWeight.w500, AppColors.ink500);

  /// Material TextTheme 매핑.
  ///
  /// Material 위젯이 쓰는 슬롯을 디자인 스타일에 연결한다. 표에 없는
  /// 슬롯은 가까운 스타일로 채워, 기본 위젯에서 표 밖의 크기가 나오지 않게 한다.
  /// 일반 [Text]의 기본 스타일은 bodyMedium이므로 body(16)로 둔다.
  static TextTheme get textTheme => TextTheme(
        displayLarge: glyph,
        displayMedium: glyphSm,
        displaySmall: headline,
        headlineLarge: headline,
        headlineMedium: headline,
        headlineSmall: title, // Dialog 제목
        titleLarge: title, // AppBar 제목
        titleMedium: titleSm,
        titleSmall: label,
        bodyLarge: body, // TextField 입력, ListTile
        bodyMedium: body, // Text 기본
        bodySmall: bodySm, // 입력 helper·error
        labelLarge: label, // 버튼
        labelMedium: caption, // NavigationBar 라벨
        labelSmall: caption,
      );
}

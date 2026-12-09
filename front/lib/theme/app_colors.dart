import 'package:flutter/material.dart';

/// SignTalk 컬러 토큰.
///
/// 값은 docs/ui-redesign.md 2장 표를 따르며, 1단계에서 WCAG 대비를 계산해
/// 확정했다(결과는 docs/ui-redesign.md "대비 검증" 표).
///
/// 규칙
/// - 텍스트에는 [ink500]보다 연한 회색을 쓰지 않는다.
/// - [accent500]·[primary500]은 채움·아이콘 전용이다. 그 위 글씨는
///   accent500이면 [ink900], primary500이면 쓰지 않는다(흰 글씨 3.8:1).
/// - [disabled]·[border]는 테두리·구분선에만 쓴다.
/// - 상태색은 아이콘 + 텍스트 + 색을 함께 쓴다.
abstract final class AppColors {
  // Primary (틸 블루)
  static const primary50 = Color(0xFFECF7F9);
  static const primary100 = Color(0xFFCDEBF0);
  static const primary500 = Color(0xFF1B8FA6);
  static const primary600 = Color(0xFF0E7490); // 기본 버튼·링크, 흰 글씨 5.36:1
  static const primary700 = Color(0xFF0B5C73); // 눌림

  // Accent (따뜻한 살구)
  static const accent100 = Color(0xFFFFF0E8);
  static const accent500 = Color(0xFFFF8A5B); // 채움 전용, 글씨는 ink900
  static const accent700 = Color(0xFFC2410C); // 흰 배경 위 강조 글씨

  // Ink (텍스트)
  static const ink900 = Color(0xFF13293D); // 제목
  static const ink700 = Color(0xFF334155); // 본문
  static const ink500 = Color(0xFF5B6B7C); // 보조 텍스트(최소 대비)

  // Surface
  static const bg = Color(0xFFF6F8FA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE2E8EE); // 카드 구분선(장식)
  static const borderStrong = Color(0xFF7B8B9C); // 입력창 등 컴포넌트 외곽선(3:1 이상)
  static const disabled = Color(0xFFCBD5DD); // 테두리·아이콘 전용

  // Status
  static const successFg = Color(0xFF15803D);
  static const successBg = Color(0xFFEDF8F1);
  static const warningFg = Color(0xFFB45309);
  static const warningBg = Color(0xFFFEF6E9);
  static const errorFg = Color(0xFFC62828);
  static const errorBg = Color(0xFFFDECEC);

  /// 그림자 색(ink900 10%). 그림자는 가능하면 AppShadows를 쓴다.
  static const shadow = Color(0x1A13293D);

  /// 카메라 영상 위 칩·라벨 배경(검정 60%).
  static const cameraScrim = Color(0x99000000);

  /// 스플래시·레벨 완료 화면 전용 그라데이션.
  /// 시작색은 primary500보다 조금 어둡게 잡아 흰 글씨가 전 구간 4.5:1 이상이다.
  static const gradientStart = Color(0xFF127F94);
  static const gradientEnd = primary700;
  static const brandGradient = LinearGradient(
    colors: [gradientStart, gradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

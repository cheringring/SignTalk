import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 간격 토큰(4pt 그리드).
abstract final class AppSpacing {
  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x5 = 20.0;
  static const x6 = 24.0;
  static const x8 = 32.0;
  static const x10 = 40.0;

  /// 화면 좌우 여백: 모바일 20, 가로 24–32.
  static double screenHorizontal(BuildContext context) {
    return switch (AppBreakpoints.of(context)) {
      WindowSize.compact => x5,
      WindowSize.medium => x6,
      WindowSize.expanded => x8,
    };
  }
}

/// 모서리 반경 토큰.
abstract final class AppRadius {
  static const chip = 8.0;
  static const button = 12.0;
  static const input = 12.0;
  static const card = 16.0;
  static const sheet = 24.0;
  static const pill = 999.0;

  static const chipAll = BorderRadius.all(Radius.circular(chip));
  static const buttonAll = BorderRadius.all(Radius.circular(button));
  static const inputAll = BorderRadius.all(Radius.circular(input));
  static const cardAll = BorderRadius.all(Radius.circular(card));
  static const sheetTop = BorderRadius.vertical(top: Radius.circular(sheet));
  static const pillAll = BorderRadius.all(Radius.circular(pill));
}

/// 그림자 토큰. card·raised 2단계만 쓴다.
abstract final class AppShadows {
  static const card = [
    BoxShadow(color: Color(0x0F13293D), blurRadius: 8, offset: Offset(0, 2)),
  ];
  static const raised = [
    BoxShadow(color: AppColors.shadow, blurRadius: 24, offset: Offset(0, 8)),
  ];
}

/// 크기 토큰.
abstract final class AppSizes {
  /// 최소 터치 영역.
  static const minTouch = 48.0;

  /// 주 버튼 높이.
  static const buttonPrimary = 56.0;

  /// 보조 버튼 높이.
  static const buttonSecondary = 48.0;
}

/// 모션 토큰.
abstract final class AppMotion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const curve = Curves.easeOutCubic;

  /// 시스템에서 애니메이션 끄기가 켜져 있으면 [Duration.zero]를 돌려준다.
  static Duration of(BuildContext context, Duration duration) {
    final disabled = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return disabled ? Duration.zero : duration;
  }
}

/// 반응형 폭 구간.
enum WindowSize { compact, medium, expanded }

abstract final class AppBreakpoints {
  /// 이 폭 미만은 compact(1단).
  static const medium = 600.0;

  /// 이 폭 이상은 expanded(2단 + NavigationRail).
  static const expanded = 840.0;

  static WindowSize fromWidth(double width) {
    if (width >= expanded) return WindowSize.expanded;
    if (width >= medium) return WindowSize.medium;
    return WindowSize.compact;
  }

  static WindowSize of(BuildContext context) {
    return fromWidth(MediaQuery.sizeOf(context).width);
  }
}

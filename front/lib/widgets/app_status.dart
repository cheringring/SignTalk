import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 상태 종류. 상태는 항상 아이콘 + 텍스트 + 색으로 함께 보여 준다.
enum AppStatus { success, warning, error, info }

/// [AppStatus]별 색과 아이콘.
@immutable
class AppStatusStyle {
  const AppStatusStyle({
    required this.foreground,
    required this.accent,
    required this.background,
    required this.icon,
    required this.semanticLabel,
  });

  /// 배경 위 글씨 색(4.5:1 이상).
  final Color foreground;

  /// 아이콘·테두리 색.
  final Color accent;

  /// 배경 색.
  final Color background;

  final IconData icon;

  /// 스크린 리더가 아이콘 대신 읽는 말("오류" 등).
  final String semanticLabel;

  static AppStatusStyle of(BuildContext context, AppStatus status) {
    final s = context.status;
    return switch (status) {
      AppStatus.success => AppStatusStyle(
          foreground: s.onSuccessContainer,
          accent: s.success,
          background: s.successContainer,
          icon: Icons.check_circle_rounded,
          semanticLabel: '성공',
        ),
      AppStatus.warning => AppStatusStyle(
          foreground: s.onWarningContainer,
          accent: s.warning,
          background: s.warningContainer,
          icon: Icons.error_rounded,
          semanticLabel: '주의',
        ),
      AppStatus.error => AppStatusStyle(
          foreground: s.onErrorContainer,
          accent: s.error,
          background: s.errorContainer,
          icon: Icons.cancel_rounded,
          semanticLabel: '오류',
        ),
      AppStatus.info => const AppStatusStyle(
          foreground: AppColors.primary700,
          accent: AppColors.primary600,
          background: AppColors.primary50,
          icon: Icons.info_rounded,
          semanticLabel: '안내',
        ),
    };
  }
}

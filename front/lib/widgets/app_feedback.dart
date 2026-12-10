import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'app_status.dart';

/// 진동 피드백. 청각장애 사용자를 전제로 하므로 소리는 쓰지 않는다.
/// 진동은 시각 피드백을 돕는 보조 수단이다.
abstract final class AppHaptics {
  static void forStatus(AppStatus status) {
    switch (status) {
      case AppStatus.success:
        HapticFeedback.lightImpact();
      case AppStatus.warning:
        HapticFeedback.mediumImpact();
      case AppStatus.error:
        HapticFeedback.heavyImpact();
      case AppStatus.info:
        break;
    }
  }
}

/// 앱 전체의 SnackBar 피드백. 흩어진 SnackBar를 이것으로 통일한다.
///
/// 한 번 호출하면 세 가지를 한다.
/// 1. 상태색 배경 + 아이콘 + 문구로 SnackBar를 띄운다(이전 SnackBar는 닫는다).
/// 2. 상태에 맞는 진동을 준다.
/// 3. 스크린 리더에 문구를 알린다.
///
/// 사용자에게 보이는 문구만 넘긴다. 개발용 문구는 넘기지 않는다.
abstract final class AppFeedback {
  static void success(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      show(context, AppStatus.success, message,
          actionLabel: actionLabel, onAction: onAction);

  static void warn(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      show(context, AppStatus.warning, message,
          actionLabel: actionLabel, onAction: onAction);

  static void error(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      show(context, AppStatus.error, message,
          actionLabel: actionLabel, onAction: onAction);

  static void info(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      show(context, AppStatus.info, message,
          actionLabel: actionLabel, onAction: onAction);

  static void show(
    BuildContext context,
    AppStatus status,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    final style = AppStatusStyle.of(context, status);
    final textTheme = Theme.of(context).textTheme;

    AppHaptics.forStatus(status);

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  style.icon,
                  color: style.accent,
                  size: 24,
                  semanticLabel: style.semanticLabel,
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Text(
                    message,
                    style: textTheme.bodyMedium?.copyWith(
                      color: style.foreground,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: style.background,
            // 넓은 화면에서는 창 전체로 늘어나지 않게 폭을 묶는다(가운데 정렬).
            width: AppBreakpoints.of(context) == WindowSize.expanded
                ? 560
                : null,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.buttonAll,
              side: BorderSide(color: style.accent),
            ),
            duration: duration ??
                (status == AppStatus.error
                    ? const Duration(seconds: 6)
                    : const Duration(seconds: 3)),
            action: actionLabel != null && onAction != null
                ? SnackBarAction(
                    label: actionLabel,
                    onPressed: onAction,
                    textColor: style.foreground,
                  )
                : null,
          ),
        );
    }

    // SnackBar는 liveRegion이라 Android·웹에서는 스크린 리더가 알아서 읽는다.
    // iOS는 liveRegion을 지원하지 않으므로 직접 알린다. SnackBar를 띄우지
    // 못한 경우에도 알린다.
    final readByLiveRegion =
        kIsWeb || defaultTargetPlatform == TargetPlatform.android;
    if (messenger == null || !readByLiveRegion) {
      announce(context, '${style.semanticLabel}. $message');
    }
  }

  /// 스크린 리더에 문구를 알린다(화면에는 아무것도 띄우지 않는다).
  static void announce(BuildContext context, String message) {
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
    // Flutter 3.35 이후 버전에서는 sendAnnouncement로 바뀌며 deprecated
    // 표시가 붙을 수 있다. 최소 지원 버전(3.35)에서 확실히 있는 API를 쓴다.
    // ignore: deprecated_member_use
    SemanticsService.announce(message, direction);
  }
}

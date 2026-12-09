import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 빈 상태. 예: 카메라 꺼짐, "로그인하면 진행도가 저장돼요".
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return _StateView(
      icon: icon,
      iconColor: AppColors.primary600,
      iconBackground: AppColors.primary50,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      liveRegion: false,
    );
  }
}

/// 오류 상태. 예: 카메라 권한 거부, 서버 미연결.
///
/// 화면에 나타나면 스크린 리더가 제목과 설명을 읽는다.
/// 스피너를 계속 돌리는 대신 이 화면과 복구 버튼을 보여 준다.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    this.icon = Icons.error_outline_rounded,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final status = context.status;
    return _StateView(
      icon: icon,
      iconColor: status.error,
      iconBackground: status.errorContainer,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      liveRegion: true,
    );
  }
}

class _StateView extends StatelessWidget {
  const _StateView({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.liveRegion,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    // 높이가 정해진 영역(카메라 프레임 등)에 들어가도 글자를 키웠을 때
    // 넘치지 않도록 스크롤을 둔다.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.x6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                container: true,
                liveRegion: liveRegion,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: iconBackground,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 36, color: iconColor),
                    ),
                    const SizedBox(height: AppSpacing.x4),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium,
                    ),
                    if (message != null) ...[
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        message!,
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacing.x6),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

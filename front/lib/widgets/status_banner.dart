import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_status.dart';

/// 화면 안에 붙는 상태 배너(아이콘 + 텍스트 + 색).
///
/// SnackBar 대신 화면 흐름 안에서 결과를 보여 줄 때 쓴다
/// (예: "다음 글자: ㅂ", "시간 초과 · 정답은 ㅁ").
/// liveRegion이라 내용이 바뀌면 스크린 리더가 읽는다.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.status,
    required this.message,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  final AppStatus status;
  final String message;
  final String? title;

  /// 기본 상태 아이콘 대신 쓸 아이콘(예: 시간 초과의 timer).
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final style = AppStatusStyle.of(context, status);
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x4,
          vertical: AppSpacing.x3,
        ),
        decoration: BoxDecoration(
          color: style.background,
          borderRadius: AppRadius.buttonAll,
          border: Border.all(color: style.accent),
        ),
        child: Row(
          children: [
            Icon(
              icon ?? style.icon,
              color: style.accent,
              size: 24,
              semanticLabel: style.semanticLabel,
            ),
            const SizedBox(width: AppSpacing.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title != null)
                    Text(
                      title!,
                      style: textTheme.labelLarge?.copyWith(
                        color: style.foreground,
                      ),
                    ),
                  Text(
                    message,
                    style: textTheme.bodyMedium?.copyWith(
                      color: style.foreground,
                    ),
                  ),
                ],
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: AppSpacing.x2),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(foregroundColor: style.foreground),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

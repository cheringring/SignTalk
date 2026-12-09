import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum JamoState { done, current, pending }

/// 자모 한 글자 칩.
///
/// 완료와 현재를 색만으로 구분하지 않는다.
/// - 완료: success 채움 + ✓ 아이콘
/// - 현재: primary 외곽선(2px) + 연한 배경 + 굵은 글씨
/// - 대기: 흰 배경 + 연한 테두리
class JamoChip extends StatelessWidget {
  const JamoChip({
    super.key,
    required this.jamo,
    required this.state,
    this.onTap,
  });

  final String jamo;
  final JamoState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = context.status;

    final (
      Color bg,
      Color fg,
      Color borderColor,
      double borderWidth,
      String stateText,
    ) = switch (state) {
      JamoState.done => (
          status.success,
          status.onSuccess,
          status.success,
          1.0,
          '완료',
        ),
      JamoState.current => (
          AppColors.primary50,
          AppColors.primary700,
          AppColors.primary600,
          2.0,
          '현재',
        ),
      JamoState.pending => (
          AppColors.surface,
          AppColors.ink700,
          AppColors.border,
          1.0,
          '대기',
        ),
    };

    final shape = RoundedRectangleBorder(
      borderRadius: AppRadius.chipAll,
      side: BorderSide(color: borderColor, width: borderWidth),
    );

    return Semantics(
      label: '$jamo, $stateText',
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        constraints: const BoxConstraints(
          minWidth: AppSizes.minTouch,
          minHeight: AppSizes.minTouch,
        ),
        decoration: ShapeDecoration(color: bg, shape: shape),
        child: Material(
          type: MaterialType.transparency,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.x3,
                vertical: AppSpacing.x2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (state == JamoState.done) ...[
                    Icon(Icons.check_rounded, size: 16, color: fg),
                    const SizedBox(width: AppSpacing.x1),
                  ],
                  Text(
                    jamo,
                    style: textTheme.titleMedium?.copyWith(
                      color: fg,
                      fontWeight: state == JamoState.current
                          ? FontWeight.w700
                          : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

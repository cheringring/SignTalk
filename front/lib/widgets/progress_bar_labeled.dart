import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 라벨이 붙은 진행 막대. 예: "손 모양 정확도 · 82%", "레벨 2 · 3/8".
///
/// 스크린 리더는 "라벨, 값" 하나로 읽는다.
class ProgressBarLabeled extends StatelessWidget {
  const ProgressBarLabeled({
    super.key,
    required this.label,
    required this.value,
    this.valueLabel,
    this.color,
  });

  final String label;

  /// 0.0–1.0. 범위를 벗어나면 잘라 낸다.
  final double value;

  /// 오른쪽에 보일 값 문구. 없으면 백분율("82%")을 쓴다.
  final String? valueLabel;

  /// 막대 색. 기본은 primary600.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final clamped = value.clamp(0.0, 1.0).toDouble();
    final trailing = valueLabel ?? '${(clamped * 100).round()}%';

    return Semantics(
      label: label,
      value: trailing,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.ink700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Text(trailing, style: textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: AppSpacing.x2),
            ClipRRect(
              borderRadius: AppRadius.pillAll,
              child: LinearProgressIndicator(
                value: clamped,
                minHeight: 8,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

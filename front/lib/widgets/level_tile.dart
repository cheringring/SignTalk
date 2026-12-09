import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_card.dart';

enum LevelState { completed, inProgress, locked }

/// 학습 홈(레벨 맵)의 레벨 한 칸.
///
/// 상태는 아이콘과 텍스트로 함께 보여 준다(완료 ✓ / 진행 중 ▶ / 잠김 🔒).
/// 진행 중 레벨은 primary 외곽선과 연한 배경으로 강조한다.
class LevelTile extends StatelessWidget {
  const LevelTile({
    super.key,
    required this.level,
    required this.title,
    required this.state,
    this.progressLabel,
    this.progress,
    this.onTap,
  });

  final int level;
  final String title;
  final LevelState state;

  /// 진행 문구. 예: "3/8".
  final String? progressLabel;

  /// 0.0–1.0. 진행 중일 때만 막대로 보여 준다.
  final double? progress;

  /// 잠긴 레벨에서는 무시한다.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = context.status;
    final tappable = state != LevelState.locked && onTap != null;

    final (IconData icon, String stateText, Color stateColor) = switch (state) {
      LevelState.completed => (
          Icons.check_circle_rounded,
          '완료',
          status.success,
        ),
      LevelState.inProgress => (
          Icons.play_circle_fill_rounded,
          '진행 중',
          AppColors.primary700,
        ),
      LevelState.locked => (Icons.lock_rounded, '잠김', AppColors.ink500),
    };

    final (Color badgeBg, Color badgeFg) = switch (state) {
      LevelState.completed => (status.successContainer, status.success),
      LevelState.inProgress => (AppColors.primary600, Colors.white),
      LevelState.locked => (AppColors.bg, AppColors.ink500),
    };

    final current = state == LevelState.inProgress;

    return MergeSemantics(
      child: Semantics(
        button: tappable,
        enabled: state != LevelState.locked,
        child: AppCard(
          onTap: tappable ? onTap : null,
          padding: const EdgeInsets.all(AppSpacing.x4),
          color: current ? AppColors.primary50 : null,
          borderColor: current ? AppColors.primary600 : null,
          borderWidth: current ? 2 : 1,
          child: Row(
            children: [
              Container(
                width: AppSizes.minTouch,
                height: AppSizes.minTouch,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                ),
                child: ExcludeSemantics(
                  child: Text(
                    '$level',
                    style: textTheme.titleMedium?.copyWith(color: badgeFg),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.x4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('레벨 $level', style: textTheme.labelSmall),
                    Text(title, style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.x1),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.x1,
                      children: [
                        Icon(icon, size: 16, color: stateColor),
                        Text(
                          progressLabel == null
                              ? stateText
                              : '$stateText · $progressLabel',
                          style: textTheme.labelSmall?.copyWith(
                            color: stateColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (current && progress != null) ...[
                      const SizedBox(height: AppSpacing.x2),
                      ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: AppRadius.pillAll,
                          child: LinearProgressIndicator(
                            value: progress!.clamp(0.0, 1.0).toDouble(),
                            minHeight: 6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (tappable)
                const Icon(Icons.chevron_right_rounded, color: AppColors.ink500),
            ],
          ),
        ),
      ),
    );
  }
}

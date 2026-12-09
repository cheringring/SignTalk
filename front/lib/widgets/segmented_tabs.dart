import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 2–4개 항목 중 하나를 고르는 세그먼트 컨트롤.
///
/// 각 칸은 48px 이상이며, 선택된 칸은 흰 배경 + primary 글씨로 표시한다.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.icons,
  }) : assert(icons == null || icons.length == labels.length);

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// 라벨 앞에 붙일 아이콘. 주면 [labels]와 개수가 같아야 한다.
  final List<IconData>? icons;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final duration = AppMotion.of(context, AppMotion.fast);
    const innerRadius = BorderRadius.all(Radius.circular(AppRadius.chip));

    return Container(
      padding: const EdgeInsets.all(AppSpacing.x1),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: AppRadius.buttonAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                selected: i == selectedIndex,
                inMutuallyExclusiveGroup: true,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: BoxDecoration(
                    color: i == selectedIndex
                        ? AppColors.surface
                        : Colors.transparent,
                    borderRadius: innerRadius,
                    boxShadow: i == selectedIndex ? AppShadows.card : null,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: innerRadius,
                      onTap: () => onChanged(i),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: AppSizes.minTouch,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.x2,
                            vertical: AppSpacing.x2,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (icons != null) ...[
                                Icon(
                                  icons![i],
                                  size: 20,
                                  color: i == selectedIndex
                                      ? AppColors.primary700
                                      : AppColors.ink500,
                                ),
                                const SizedBox(width: AppSpacing.x2),
                              ],
                              Flexible(
                                child: Text(
                                  labels[i],
                                  textAlign: TextAlign.center,
                                  style: textTheme.labelLarge?.copyWith(
                                    color: i == selectedIndex
                                        ? AppColors.primary700
                                        : AppColors.ink500,
                                    fontWeight: i == selectedIndex
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

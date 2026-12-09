import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_feedback.dart';
import 'app_status.dart';

/// 퀴즈 남은 시간 링. 숫자 + 링 + "n초 남음" 텍스트를 함께 보여 준다.
///
/// [warningThreshold] 이하가 되면 warning 색과 ⏱ 아이콘으로 바뀌고,
/// 그 경계를 넘는 순간에 진동 1회 + 스크린 리더 안내를 한 번만 한다.
/// 타이머 자체는 돌리지 않는다. 호출하는 쪽이 [remaining]을 갱신한다.
class TimerRing extends StatefulWidget {
  const TimerRing({
    super.key,
    required this.remaining,
    required this.total,
    this.warningThreshold = 5,
    this.size = 64,
    this.showLabel = true,
  });

  final int remaining;
  final int total;
  final int warningThreshold;
  final double size;
  final bool showLabel;

  @override
  State<TimerRing> createState() => _TimerRingState();
}

class _TimerRingState extends State<TimerRing> {
  @override
  void didUpdateWidget(covariant TimerRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    final threshold = widget.warningThreshold;
    final crossed =
        oldWidget.remaining > threshold && widget.remaining <= threshold;
    if (crossed && widget.remaining > 0) {
      AppHaptics.forStatus(AppStatus.warning);
      AppFeedback.announce(context, '${widget.remaining}초 남았어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final warningColor = context.status.warning;
    final remaining = widget.remaining < 0 ? 0 : widget.remaining;
    final warning = remaining <= widget.warningThreshold;
    final ringColor = warning ? warningColor : AppColors.primary600;
    final fraction = widget.total <= 0
        ? 0.0
        : (remaining / widget.total).clamp(0.0, 1.0).toDouble();
    final label = '$remaining초 남음';

    return Semantics(
      label: '남은 시간',
      value: label,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: widget.size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: fraction),
                    duration: AppMotion.of(context, AppMotion.normal),
                    builder: (context, value, _) => CircularProgressIndicator(
                      value: value,
                      strokeWidth: 6,
                      color: ringColor,
                      backgroundColor: AppColors.border,
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.x3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$remaining',
                          style: textTheme.titleLarge?.copyWith(
                            color: warning ? warningColor : AppColors.ink900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.showLabel) ...[
              const SizedBox(height: AppSpacing.x1),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (warning) ...[
                    Icon(Icons.timer_outlined, size: 16, color: warningColor),
                    const SizedBox(width: AppSpacing.x1),
                  ],
                  Text(
                    label,
                    style: textTheme.labelSmall?.copyWith(
                      color: warning ? warningColor : AppColors.ink500,
                      fontWeight: warning ? FontWeight.w600 : null,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

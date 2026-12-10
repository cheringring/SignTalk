import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_card.dart';
import 'app_status.dart';
import 'progress_bar_labeled.dart';

/// 인식 결과 상태.
enum RecognitionStatus {
  /// 카메라가 꺼져 있다.
  idle,

  /// 카메라는 켜졌지만 아직 인식된 글자가 없다.
  recognizing,

  /// 인식된 글자가 목표와 같다.
  match,

  /// 인식된 글자가 목표와 다르다.
  mismatch,

  /// 글자를 인식했지만 비교할 목표가 없다(학습을 모두 마친 경우 등).
  recognized,
}

/// 인식 결과 패널. 상태 판단은 하지 않고 호출하는 쪽이 값을 넘긴다.
///
/// - 상태 줄: 인식 중(스피너) / 정확해요(✓ success) / 조금 더 정확하게(! warning)
/// - 분석 줄: 동작 수집 링("동작 수집 중 n/5") 또는 손 모양 정확도 막대 + 피드백
/// - [footer]: 진행도 등 아래에 붙일 위젯
class RecognitionPanel extends StatelessWidget {
  const RecognitionPanel({
    super.key,
    required this.status,
    this.recognized = '',
    this.target,
    this.accuracy,
    this.feedback,
    this.collectedFrames,
    this.requiredFrames = 5,
    this.isAnalyzing = false,
    this.footer,
  });

  final RecognitionStatus status;
  final String recognized;
  final String? target;

  /// 손 모양 정확도(0–100). null이면 막대를 숨긴다.
  final double? accuracy;
  final String? feedback;

  /// 동적 수어 프레임 수집 중이면 지금까지 모은 프레임 수. null이면 수집 중이 아니다.
  final int? collectedFrames;
  final int requiredFrames;
  final bool isAnalyzing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final analysis = _buildAnalysis(context);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('인식 결과', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.x4),
          Semantics(
            container: true,
            liveRegion: true,
            child: _buildStatusRow(context),
          ),
          if (analysis != null) ...[
            const SizedBox(height: AppSpacing.x4),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.x4),
            analysis,
          ],
          if (footer != null) ...[
            const SizedBox(height: AppSpacing.x5),
            footer!,
          ],
        ],
      ),
    );
  }

  Widget _buildStatusRow(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    final (Widget leading, String title, String? subtitle) = switch (status) {
      RecognitionStatus.idle => (
          _StatusIcon(style: AppStatusStyle.of(context, AppStatus.info)),
          '카메라를 켜면 인식을 시작해요',
          null,
        ),
      RecognitionStatus.recognizing => (
          const SizedBox.square(
            dimension: 40,
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.x2),
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          ),
          '인식 중',
          '카메라 앞에서 손 모양을 보여 주세요',
        ),
      RecognitionStatus.match => (
          _StatusIcon(style: AppStatusStyle.of(context, AppStatus.success)),
          '정확해요',
          '인식: $recognized',
        ),
      RecognitionStatus.mismatch => (
          _StatusIcon(style: AppStatusStyle.of(context, AppStatus.warning)),
          '조금 더 정확하게',
          target == null ? '인식: $recognized' : '인식: $recognized · 목표: $target',
        ),
      RecognitionStatus.recognized => (
          _StatusIcon(style: AppStatusStyle.of(context, AppStatus.info)),
          '인식했어요',
          '인식: $recognized',
        ),
    };

    return Row(
      children: [
        leading,
        const SizedBox(width: AppSpacing.x3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textTheme.titleSmall),
              if (subtitle != null)
                Text(subtitle, style: textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }

  Widget? _buildAnalysis(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (collectedFrames != null) {
      final n = collectedFrames!.clamp(0, requiredFrames);
      return Semantics(
        label: '동작 수집 중',
        value: '$n/$requiredFrames',
        child: ExcludeSemantics(
          child: Row(
            children: [
              SizedBox.square(
                dimension: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: n / requiredFrames,
                        strokeWidth: 4,
                        backgroundColor: AppColors.border,
                      ),
                    ),
                    Text('$n', style: textTheme.labelLarge),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.x3),
              Expanded(
                child: Text(
                  '동작 수집 중 $n/$requiredFrames',
                  style: textTheme.bodySmall?.copyWith(color: AppColors.ink700),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (accuracy != null) {
      final value = accuracy!.clamp(0, 100).toDouble();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProgressBarLabeled(
            label: '손 모양 정확도',
            value: value / 100,
            valueLabel: '${value.toStringAsFixed(1)}%',
            color: _accuracyColor(context, value),
          ),
          if (feedback != null && feedback!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.x2),
            Text(
              feedback!,
              style: textTheme.bodySmall?.copyWith(color: AppColors.ink700),
            ),
          ],
        ],
      );
    }

    if (isAnalyzing) {
      return Row(
        children: [
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacing.x2),
          Text('손 모양을 분석하고 있어요', style: textTheme.bodySmall),
        ],
      );
    }

    return null;
  }

  static Color _accuracyColor(BuildContext context, double accuracy) {
    final s = context.status;
    if (accuracy >= 90) return s.success;
    if (accuracy >= 80) return AppColors.primary600;
    if (accuracy >= 70) return s.warning;
    return s.error;
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.style});

  final AppStatusStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: style.background, shape: BoxShape.circle),
      child: Icon(
        style.icon,
        color: style.accent,
        semanticLabel: style.semanticLabel,
      ),
    );
  }
}

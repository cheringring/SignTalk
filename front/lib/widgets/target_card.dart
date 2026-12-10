import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_card.dart';

/// 학습 목표 카드. 목표 자모(glyph)와 참고 이미지를 나란히 보여 준다.
///
/// 카메라 위 80×80 오버레이를 대신한다. 서버 스트림·디바이스 카메라 경로 모두
/// 같은 카드를 쓴다. 동적 자모(ㄲ·ㅘ 등)는 [isSequence]로 "움직이는 수어"
/// 배지를 단다.
class TargetCard extends StatelessWidget {
  const TargetCard({
    super.key,
    required this.glyph,
    this.imagePath,
    this.isSequence = false,
    this.caption = '이 글자를 따라 해 보세요',
  });

  final String glyph;

  /// 참고 이미지 asset 경로. null이거나 비어 있으면 숨긴다.
  final String? imagePath;
  final bool isSequence;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasImage = imagePath != null && imagePath!.isNotEmpty;

    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: '목표 글자 $glyph${isSequence ? ', 움직이는 수어' : ''}',
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(caption, style: textTheme.bodySmall),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(glyph, style: textTheme.displayLarge),
                    ),
                    if (isSequence) const _SequenceBadge(),
                  ],
                ),
              ),
            ),
          ),
          if (hasImage) ...[
            const SizedBox(width: AppSpacing.x4),
            _ReferenceImage(path: imagePath!),
          ],
        ],
      ),
    );
  }
}

class _SequenceBadge extends StatelessWidget {
  const _SequenceBadge();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.accent100,
        borderRadius: AppRadius.pillAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3,
          vertical: AppSpacing.x1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.swipe_rounded, size: 16, color: AppColors.accent700),
            const SizedBox(width: AppSpacing.x1),
            Flexible(
              child: Text(
                '움직이는 수어',
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: AppColors.accent700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReferenceImage extends StatelessWidget {
  const _ReferenceImage({required this.path});

  final String path;

  static const _size = 128.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: '참고 손 모양 이미지',
      child: ClipRRect(
        borderRadius: AppRadius.buttonAll,
        child: Container(
          width: _size,
          height: _size,
          color: AppColors.bg,
          child: Image.asset(
            path,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => const Center(
              child: Icon(
                Icons.image_not_supported_outlined,
                color: AppColors.ink500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

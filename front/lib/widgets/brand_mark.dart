import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// SignTalk 마크: 남색 라운드 사각형 + "S" 모노그램 + 살구색 점.
///
/// - [inverse]: 어두운 배경 위에 쓰는 흰 마크.
/// - [fullBleed]: 앱 아이콘용. 모서리 없이 꽉 찬 정사각형이고, 점을 안쪽으로
///   당겨 iOS·Android 마스크(둥근 모서리·원형)에 잘리지 않게 한다.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 40,
    this.inverse = false,
    this.fullBleed = false,
  });

  final double size;
  final bool inverse;
  final bool fullBleed;

  @override
  Widget build(BuildContext context) {
    final background = inverse ? Colors.white : AppColors.ink900;
    final foreground = inverse ? AppColors.ink900 : Colors.white;
    final dot = size * (fullBleed ? 0.1 : 0.17);
    final dotInset = size * (fullBleed ? 0.27 : 0.13);
    final letter = size * (fullBleed ? 0.48 : 0.56);

    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: fullBleed ? null : BorderRadius.circular(size * 0.3),
          ),
          child: Stack(
            children: [
              Center(
                child: Text(
                  'S',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: letter,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: foreground,
                    // Material 밖(아이콘 렌더링 등)에서도 디버그 밑줄이 생기지 않게.
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              Positioned(
                top: dotInset,
                right: dotInset,
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: const BoxDecoration(
                    color: AppColors.accent500,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 마크 + "SignTalk" 워드마크.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.markSize = 36, this.inverse = false});

  final double markSize;
  final bool inverse;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'SignTalk',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: markSize, inverse: inverse),
          SizedBox(width: markSize * 0.33),
          Text(
            'SignTalk',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: markSize * 0.56,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: inverse ? Colors.white : AppColors.ink900,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

/// 남색 브랜드 배경 위의 은은한 동심원 장식 + 살구색 점 하나.
/// 부모 Stack 안에 Positioned로 놓아 쓴다.
class BrandRings extends StatelessWidget {
  const BrandRings({super.key, this.size = 560});

  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.square(size),
        painter: const _RingsPainter(),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 1; i <= 5; i++) {
      paint.color = Colors.white.withValues(alpha: 0.09 - i * 0.012);
      canvas.drawCircle(center, size.width / 2 * i / 5, paint);
    }
    canvas.drawCircle(
      center + Offset(-size.width * 0.2, -size.width * 0.2),
      5,
      Paint()..color = AppColors.accent500,
    );
  }

  @override
  bool shouldRepaint(covariant _RingsPainter oldDelegate) => false;
}

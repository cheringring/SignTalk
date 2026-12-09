import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'brand_mark.dart';

/// 남색 브랜드 배경 화면(스플래시·인증 선택). 가운데에 마크·워드마크·설명을,
/// 아래에 버튼을 둔다.
class BrandScaffold extends StatelessWidget {
  const BrandScaffold({
    super.key,
    required this.message,
    required this.actions,
  });

  /// 워드마크 아래 설명 문구.
  final String message;

  /// 아래쪽 버튼들(위에서 아래 순서).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: AppColors.ink900,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -size.shortestSide * 0.35,
            bottom: -size.shortestSide * 0.35,
            child: BrandRings(size: size.shortestSide * 1.2),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, viewport) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.x6,
                  vertical: AppSpacing.x8,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (viewport.maxHeight - 2 * AppSpacing.x8).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        const Spacer(flex: 3),
                        const BrandMark(size: 88, inverse: true),
                        const SizedBox(height: AppSpacing.x6),
                        Text(
                          'SignTalk',
                          style: textTheme.displaySmall?.copyWith(
                            color: Colors.white,
                            fontSize: 40,
                            height: 1.2,
                            letterSpacing: -1,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.x3),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyLarge?.copyWith(
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                        const Spacer(flex: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < actions.length; i++) ...[
                                if (i > 0)
                                  const SizedBox(height: AppSpacing.x3),
                                actions[i],
                              ],
                            ],
                          ),
                        ),
                        const Spacer(),
                      ],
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

/// 남색 배경 위 주 버튼(흰 채움 + 남색 글씨).
class BrandPrimaryButton extends StatelessWidget {
  const BrandPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.ink900,
        overlayColor: AppColors.ink900,
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
      child: Text(label),
    );
  }
}

/// 남색 배경 위 보조 버튼(흰 외곽선 + 흰 글씨).
class BrandSecondaryButton extends StatelessWidget {
  const BrandSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size(64, AppSizes.buttonPrimary),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
      child: Text(label),
    );
  }
}

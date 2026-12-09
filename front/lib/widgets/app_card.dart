import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 기본 카드. 흰 배경, 반경 16, 연한 테두리, card 그림자.
///
/// [onTap]을 주면 리플과 포커스 표시가 생긴다(GestureDetector 대신 이것을 쓴다).
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.x5),
    this.onTap,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.raised = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// 배경색. 기본은 surface(흰색).
  final Color? color;

  /// 테두리 색. 기본은 border.
  final Color? borderColor;
  final double borderWidth;

  /// true면 raised 그림자(떠 있는 카드)를 쓴다.
  final bool raised;

  @override
  Widget build(BuildContext context) {
    Widget content = Padding(padding: padding, child: child);
    if (onTap != null) {
      content = InkWell(
        onTap: onTap,
        borderRadius: AppRadius.cardAll,
        child: content,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.cardAll,
        boxShadow: raised ? AppShadows.raised : AppShadows.card,
      ),
      child: Material(
        color: color ?? AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide(
            color: borderColor ?? AppColors.border,
            width: borderWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

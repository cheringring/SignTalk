import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'state_views.dart';

enum CameraFrameState {
  off,
  loading,
  live,
  permissionDenied,
  serverUnreachable,

  /// 기기에서 카메라를 찾지 못했거나 초기화에 실패했다.
  unavailable,
}

/// 카메라 영상 영역의 틀. 상태별 화면을 한곳에서 그린다.
///
/// - off: 빈 상태 + "카메라 켜기"
/// - loading: 스피너 + 안내 문구
/// - live: [child](MjpegView·CameraPreview)를 비율 유지로 채우고 손 위치 가이드와
///   [overlay]를 얹는다
/// - permissionDenied: 오류 상태 + "설정 열기"
/// - serverUnreachable: 오류 상태 + "다시 시도"
/// - unavailable: 오류 상태 + "다시 시도"
///
/// 상태 판단과 카메라 초기화는 하지 않는다. 호출하는 쪽이 상태와 콜백을 넘긴다.
class CameraFrame extends StatelessWidget {
  const CameraFrame({
    super.key,
    required this.state,
    this.child,
    this.overlay,
    this.aspectRatio = 3 / 4,
    this.showHandGuide = true,
    this.onTurnOn,
    this.onRetry,
    this.onOpenSettings,
    this.loadingMessage = '카메라를 준비하고 있어요',
  });

  final CameraFrameState state;

  /// live 상태에서 보여 줄 영상 위젯.
  final Widget? child;

  /// live 상태에서 영상 위에 얹을 위젯(상태 칩 등). 가장자리에만 배치한다.
  /// 서버 스트림에는 백엔드가 하단에 텍스트를 찍으므로 하단은 비워 둔다.
  final Widget? overlay;

  /// 너비 / 높이. 세로 화면 기본은 3:4.
  final double aspectRatio;
  final bool showHandGuide;
  final VoidCallback? onTurnOn;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenSettings;
  final String loadingMessage;

  @override
  Widget build(BuildContext context) {
    final live = state == CameraFrameState.live;

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.sheet)),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: live ? Colors.black : AppColors.surface,
            borderRadius:
                const BorderRadius.all(Radius.circular(AppRadius.sheet)),
            border: live ? null : Border.all(color: AppColors.border),
          ),
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            child: KeyedSubtree(
              key: ValueKey(state),
              child: _buildContent(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    switch (state) {
      case CameraFrameState.off:
        return EmptyState(
          icon: Icons.videocam_off_outlined,
          title: '카메라가 꺼져 있어요',
          message: '카메라를 켜면 손 모양 인식을 시작해요',
          actionLabel: '카메라 켜기',
          onAction: onTurnOn,
        );
      case CameraFrameState.loading:
        return Center(
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: AppSpacing.x4),
                Text(
                  loadingMessage,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
      case CameraFrameState.live:
        return Stack(
          fit: StackFit.expand,
          children: [
            // Center로 감싸 영상 위젯이 자기 비율(CameraPreview의
            // AspectRatio, MjpegView의 fit)을 지키며 레터박스로 들어가게 한다.
            if (child != null) Center(child: child),
            if (showHandGuide)
              const IgnorePointer(
                child: CustomPaint(painter: _CornerGuidePainter()),
              ),
            if (overlay != null) overlay!,
          ],
        );
      case CameraFrameState.permissionDenied:
        return ErrorState(
          icon: Icons.no_photography_outlined,
          title: '카메라 권한이 필요해요',
          message: '설정에서 SignTalk의 카메라 접근을 허용해 주세요',
          actionLabel: '설정 열기',
          onAction: onOpenSettings,
        );
      case CameraFrameState.serverUnreachable:
        return ErrorState(
          icon: Icons.cloud_off_outlined,
          title: '연결할 수 없어요',
          message: '인식 서버에 연결하지 못했어요. 네트워크를 확인한 뒤 다시 시도해 주세요',
          actionLabel: '다시 시도',
          onAction: onRetry,
        );
      case CameraFrameState.unavailable:
        return ErrorState(
          icon: Icons.videocam_off_outlined,
          title: '카메라를 쓸 수 없어요',
          message: '다른 앱이 카메라를 쓰고 있지 않은지 확인한 뒤 다시 시도해 주세요',
          actionLabel: '다시 시도',
          onAction: onRetry,
        );
    }
  }
}

/// live 상태의 영상 위 오버레이. [CameraFrame.overlay]에 넘긴다.
///
/// - 왼쪽 위: 연결 상태 칩("● 실시간")과 손 감지 칩
/// - 오른쪽 위: 카메라 끄기 버튼(48px, tooltip)
///
/// 서버 스트림은 백엔드가 영상 하단에 글자를 찍으므로 하단은 비워 둔다.
class CameraLiveOverlay extends StatelessWidget {
  const CameraLiveOverlay({
    super.key,
    this.connectionLabel = '실시간',
    this.handDetected,
    this.onTurnOff,
  });

  final String connectionLabel;

  /// 손 감지 여부. null이면 칩을 숨긴다(분석 결과가 아직 없을 때).
  final bool? handDetected;
  final VoidCallback? onTurnOff;

  @override
  Widget build(BuildContext context) {
    const edge = AppSpacing.x3;
    return Stack(
      children: [
        Positioned(
          top: edge,
          left: edge,
          // 오른쪽 버튼과 겹치지 않게 비운다.
          right: edge + AppSizes.minTouch + AppSpacing.x2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CameraChip(
                label: connectionLabel,
                dotColor: AppColors.successFg,
              ),
              if (handDetected != null) ...[
                const SizedBox(height: AppSpacing.x2),
                CameraChip(
                  label: handDetected! ? '손이 보여요' : '손을 화면 안에 넣어 주세요',
                  icon: handDetected!
                      ? Icons.check_rounded
                      : Icons.back_hand_outlined,
                ),
              ],
            ],
          ),
        ),
        if (onTurnOff != null)
          Positioned(
            top: edge,
            right: edge,
            child: Material(
              color: AppColors.cameraScrim,
              shape: const CircleBorder(),
              child: IconButton(
                onPressed: onTurnOff,
                tooltip: '카메라 끄기',
                icon: const Icon(Icons.videocam_off_rounded),
                color: Colors.white,
                constraints: const BoxConstraints.tightFor(
                  width: AppSizes.minTouch,
                  height: AppSizes.minTouch,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 카메라 영상 위 칩(검정 60% 배경 + 흰 글씨). 예: "● 실시간", "손이 보여요 ✓".
class CameraChip extends StatelessWidget {
  const CameraChip({
    super.key,
    required this.label,
    this.icon,
    this.dotColor,
  });

  final String label;
  final IconData? icon;

  /// 라벨 앞의 점 색(연결 상태 등). 의미는 [label]이 전달하고 점은 보조다.
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.cameraScrim,
        borderRadius: AppRadius.pillAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3,
          vertical: AppSpacing.x2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.x2),
            ],
            if (icon != null) ...[
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: AppSpacing.x1),
            ],
            Flexible(
              child: Text(
                label,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 손 위치 가이드(네 모서리 브래킷).
class _CornerGuidePainter extends CustomPainter {
  const _CornerGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    // 위쪽은 오버레이 칩 두 줄(연결·손 감지)과 끄기 버튼 아래에서 시작한다.
    const side = 32.0;
    const top = 104.0;
    const length = 32.0;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.7)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // 프레임이 너무 낮으면(가이드가 뒤집힐 만큼) 그리지 않는다.
    if (size.height < top + side + length * 2 ||
        size.width < side * 2 + length * 2) {
      return;
    }

    const l = side;
    const t = top;
    final r = size.width - side;
    final b = size.height - side;

    final path = Path()
      // 왼쪽 위
      ..moveTo(l, t + length)
      ..lineTo(l, t)
      ..lineTo(l + length, t)
      // 오른쪽 위
      ..moveTo(r - length, t)
      ..lineTo(r, t)
      ..lineTo(r, t + length)
      // 오른쪽 아래
      ..moveTo(r, b - length)
      ..lineTo(r, b)
      ..lineTo(r - length, b)
      // 왼쪽 아래
      ..moveTo(l + length, b)
      ..lineTo(l, b)
      ..lineTo(l, b - length);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CornerGuidePainter oldDelegate) => false;
}

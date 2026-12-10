// 4단계(카메라 인식 화면) 위젯 테스트: TargetCard, RecognitionPanel,
// CameraLiveOverlay, CameraFrame.unavailable.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front/theme/app_theme.dart';
import 'package:front/widgets/widgets.dart';

Widget _wrap(Widget child, {double width = 360}) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(child: SizedBox(width: width, child: child)),
      ),
    ),
  );
}

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('접근성 기준(대비 4.5:1, 터치 48px, 라벨)', () {
    final gallery = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TargetCard(glyph: 'ㄲ', isSequence: true),
        const SizedBox(height: 16),
        const RecognitionPanel(
          status: RecognitionStatus.match,
          recognized: 'ㄱ',
          target: 'ㄱ',
          accuracy: 92.4,
          feedback: '손가락 각도가 아주 좋아요',
        ),
        const SizedBox(height: 16),
        const RecognitionPanel(
          status: RecognitionStatus.mismatch,
          recognized: 'ㄴ',
          target: 'ㄱ',
          collectedFrames: 3,
        ),
        const SizedBox(height: 16),
        // 실제 영상 대신 검정 배경 위에 오버레이를 얹는다.
        SizedBox(
          height: 200,
          child: ColoredBox(
            color: Colors.black,
            child: CameraLiveOverlay(handDetected: false, onTurnOff: () {}),
          ),
        ),
      ],
    );

    for (final (name, guideline) in [
      ('textContrastGuideline', textContrastGuideline),
      ('androidTapTargetGuideline', androidTapTargetGuideline),
      ('labeledTapTargetGuideline', labeledTapTargetGuideline),
    ]) {
      testWidgets(name, (tester) async {
        _useTallSurface(tester);
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(_wrap(gallery));
        await expectLater(tester, meetsGuideline(guideline));
        handle.dispose();
      });
    }
  });

  testWidgets('TargetCard는 목표 글자와 동적 수어 배지를 보여 준다', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(const TargetCard(glyph: 'ㅘ', isSequence: true)));
    expect(find.text('ㅘ'), findsOneWidget);
    expect(find.text('움직이는 수어'), findsOneWidget);
    expect(find.bySemanticsLabel('목표 글자 ㅘ, 움직이는 수어'), findsOneWidget);

    await tester.pumpWidget(_wrap(const TargetCard(glyph: 'ㄱ')));
    expect(find.text('움직이는 수어'), findsNothing);
    handle.dispose();
  });

  testWidgets('RecognitionPanel은 상태를 아이콘과 문구로 구분한다', (tester) async {
    Future<void> show(RecognitionPanel panel) async {
      await tester.pumpWidget(_wrap(panel));
    }

    await show(const RecognitionPanel(status: RecognitionStatus.idle));
    expect(find.text('카메라를 켜면 인식을 시작해요'), findsOneWidget);

    await show(const RecognitionPanel(status: RecognitionStatus.recognizing));
    expect(find.text('인식 중'), findsOneWidget);

    await show(const RecognitionPanel(
      status: RecognitionStatus.match,
      recognized: 'ㄱ',
      target: 'ㄱ',
    ));
    expect(find.text('정확해요'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await show(const RecognitionPanel(
      status: RecognitionStatus.mismatch,
      recognized: 'ㄴ',
      target: 'ㄱ',
    ));
    expect(find.text('조금 더 정확하게'), findsOneWidget);
    expect(find.text('인식: ㄴ · 목표: ㄱ'), findsOneWidget);
    expect(find.byIcon(Icons.error_rounded), findsOneWidget);
  });

  testWidgets('RecognitionPanel 분석 줄: 수집 링이 정확도보다 우선한다', (tester) async {
    await tester.pumpWidget(_wrap(const RecognitionPanel(
      status: RecognitionStatus.recognizing,
      collectedFrames: 7, // 5를 넘으면 5로 자른다
      accuracy: 80,
    )));
    expect(find.text('동작 수집 중 5/5'), findsOneWidget);
    expect(find.text('손 모양 정확도'), findsNothing);

    await tester.pumpWidget(_wrap(const RecognitionPanel(
      status: RecognitionStatus.match,
      recognized: 'ㄱ',
      target: 'ㄱ',
      accuracy: 82.46,
      feedback: '좋아요',
    )));
    expect(find.text('손 모양 정확도'), findsOneWidget);
    expect(find.text('82.5%'), findsOneWidget);
    expect(find.text('좋아요'), findsOneWidget);
  });

  testWidgets('CameraLiveOverlay: 손 감지 칩과 카메라 끄기 버튼', (tester) async {
    var turnedOff = 0;
    Widget overlay(bool? hand) => _wrap(SizedBox(
          height: 300,
          child: CameraLiveOverlay(
            handDetected: hand,
            onTurnOff: () => turnedOff++,
          ),
        ));

    await tester.pumpWidget(overlay(null));
    expect(find.text('실시간'), findsOneWidget);
    expect(find.text('손이 보여요'), findsNothing);
    expect(find.text('손을 화면 안에 넣어 주세요'), findsNothing);

    await tester.pumpWidget(overlay(true));
    expect(find.text('손이 보여요'), findsOneWidget);

    await tester.pumpWidget(overlay(false));
    expect(find.text('손을 화면 안에 넣어 주세요'), findsOneWidget);

    await tester.tap(find.byTooltip('카메라 끄기'));
    expect(turnedOff, 1);
    expect(
      tester.getSize(find.byType(IconButton)),
      const Size(AppSizes.minTouch, AppSizes.minTouch),
    );
  });

  testWidgets('CameraFrame.unavailable은 다시 시도 버튼을 보여 준다', (tester) async {
    var retried = 0;
    await tester.pumpWidget(_wrap(CameraFrame(
      state: CameraFrameState.unavailable,
      onRetry: () => retried++,
    )));
    expect(find.text('카메라를 쓸 수 없어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    expect(retried, 1);
  });
}

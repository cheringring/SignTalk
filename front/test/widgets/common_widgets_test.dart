import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front/theme/app_theme.dart';
import 'package:front/widgets/widgets.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    ),
  );
}

/// 가이드라인 검사는 화면 안의 위젯만 본다. 갤러리 전체가 들어가게 키운다.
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
        const StatusBanner(status: AppStatus.success, message: '정확해요'),
        const SizedBox(height: 8),
        const StatusBanner(status: AppStatus.warning, message: '조금 더 정확하게'),
        const SizedBox(height: 8),
        StatusBanner(
          status: AppStatus.error,
          message: '연결이 끊겼어요',
          actionLabel: '다시 시도',
          onAction: () {},
        ),
        const SizedBox(height: 8),
        const StatusBanner(status: AppStatus.info, message: '다음 글자: ㅂ'),
        const SizedBox(height: 16),
        const ProgressBarLabeled(label: '손 모양 정확도', value: 0.82),
        const SizedBox(height: 16),
        LevelTile(
          level: 1,
          title: '기초 자음',
          state: LevelState.completed,
          progressLabel: '8/8',
          onTap: () {},
        ),
        const SizedBox(height: 8),
        LevelTile(
          level: 2,
          title: '쌍자음',
          state: LevelState.inProgress,
          progressLabel: '3/8',
          progress: 3 / 8,
          onTap: () {},
        ),
        const SizedBox(height: 8),
        const LevelTile(level: 3, title: '모음', state: LevelState.locked),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            JamoChip(jamo: 'ㄱ', state: JamoState.done, onTap: () {}),
            JamoChip(jamo: 'ㄴ', state: JamoState.current, onTap: () {}),
            JamoChip(jamo: 'ㄷ', state: JamoState.pending, onTap: () {}),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedTabs(
          labels: const ['학습', '퀴즈'],
          selectedIndex: 0,
          onChanged: (_) {},
        ),
        const SizedBox(height: 16),
        const AppCard(child: Text('카드 본문')),
        const SizedBox(height: 16),
        const Center(child: TimerRing(remaining: 12, total: 25)),
      ],
    );

    testWidgets('textContrastGuideline', (tester) async {
      _useTallSurface(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(gallery));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('androidTapTargetGuideline', (tester) async {
      _useTallSurface(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(gallery));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('labeledTapTargetGuideline', (tester) async {
      _useTallSurface(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(gallery));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  testWidgets('JamoChip은 상태를 글자로도 알린다', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(const Wrap(children: [
      JamoChip(jamo: 'ㄱ', state: JamoState.done),
      JamoChip(jamo: 'ㄴ', state: JamoState.current),
    ])));
    expect(find.bySemanticsLabel('ㄱ, 완료'), findsOneWidget);
    expect(find.bySemanticsLabel('ㄴ, 현재'), findsOneWidget);
    // 완료는 색 외에 ✓ 아이콘으로도 구분한다.
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    handle.dispose();
  });

  testWidgets('TimerRing은 경고 구간에서 문구와 아이콘이 바뀐다', (tester) async {
    await tester.pumpWidget(_wrap(const TimerRing(remaining: 10, total: 25)));
    expect(find.text('10초 남음'), findsOneWidget);
    expect(find.byIcon(Icons.timer_outlined), findsNothing);

    await tester.pumpWidget(_wrap(const TimerRing(remaining: 5, total: 25)));
    await tester.pumpAndSettle();
    expect(find.text('5초 남음'), findsOneWidget);
    expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
  });

  testWidgets('CameraFrame은 상태별 화면과 복구 버튼을 보여 준다', (tester) async {
    // 모바일 폭(360)에서 3:4 프레임은 480 높이라 800×600 화면 안에 들어온다.
    Widget mobile(Widget child) =>
        _wrap(Center(child: SizedBox(width: 360, child: child)));

    var retried = 0;
    await tester.pumpWidget(mobile(CameraFrame(
      state: CameraFrameState.serverUnreachable,
      onRetry: () => retried++,
    )));
    expect(find.text('연결할 수 없어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    expect(retried, 1);

    await tester.pumpWidget(mobile(CameraFrame(
      state: CameraFrameState.off,
      onTurnOn: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('카메라 켜기'), findsOneWidget);
  });

  testWidgets('AppFeedback은 아이콘과 문구가 있는 SnackBar를 띄운다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => AppFeedback.error(context, '카메라를 열 수 없어요'),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pump();
    expect(find.text('카메라를 열 수 없어요'), findsOneWidget);
    expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
  });
}

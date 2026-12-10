// 화면 스모크 테스트: 주요 화면을 폭 360 / 768 / 1280에서 띄워
// 레이아웃 넘침(RenderFlex overflow 등)이 없는지 확인한다.
//
// 네트워크는 테스트 환경에서 모두 실패(400)하므로, 서버 응답이 없는
// 상태(비로그인·로딩 실패)의 화면을 본다.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front/main.dart';
import 'package:front/providers/auth_provider.dart';
import 'package:front/screens/auth_screen.dart';
import 'package:front/screens/auth_selection_screen.dart';
import 'package:front/screens/my_page_screen.dart';
import 'package:front/screens/splash_screen.dart';
import 'package:front/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _widths = [360.0, 768.0, 1280.0];

/// 화면 이름 → 위젯과, 띄운 뒤 할 조작(선택).
final _screens = <String, (Widget, Future<void> Function(WidgetTester)?)>{
  'Splash': (const SplashScreen(), null),
  'AuthSelection': (const AuthSelectionScreen(), null),
  'Auth 로그인': (const AuthScreen(), null),
  'Auth 회원가입': (
    const AuthScreen(),
    (t) async {
      await t.tap(find.text('회원가입').first);
      await t.pumpAndSettle();
    },
  ),
  'Home 학습': (const SignTalkHomePage(), null),
  'Home 레슨': (
    const SignTalkHomePage(),
    (t) async {
      await t.tap(find.text('학습 시작하기'));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byTooltip('레슨 닫기'), findsOneWidget);
    },
  ),
  'Home 퀴즈': (
    const SignTalkHomePage(),
    (t) async {
      final tab = find.text('퀴즈');
      if (tab.evaluate().isNotEmpty) {
        await t.tap(tab.first, warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 600));
      }
    },
  ),
  'Home 퀴즈 진행': (
    const SignTalkHomePage(),
    (t) async {
      await t.tap(find.text('퀴즈').first);
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.text('낱말퀴즈'));
      // 서버가 없으면 로컬 문제로 시작한다
      await t.pump(const Duration(seconds: 2));
      expect(find.text('건너뛰기'), findsOneWidget);
    },
  ),
  'MyPage': (const MyPageScreen(), null),
  'MyPage 퀴즈 통계': (
    const MyPageScreen(),
    (t) async {
      // 글자 200%에서는 탭이 화면 아래로 밀려나므로 먼저 스크롤한다.
      await t.ensureVisible(find.text('퀴즈 통계'));
      await t.pump();
      await t.tap(find.text('퀴즈 통계'));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('낱말퀴즈'), findsOneWidget);
    },
  ),
  'MyPage 닉네임 수정': (
    const MyPageScreen(),
    (t) async {
      await t.tap(find.byTooltip('닉네임 수정'));
      await t.pump(const Duration(milliseconds: 600));
      await t.enterText(find.byType(TextField), 'a');
      await t.tap(find.text('저장'));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('닉네임은 2–10자로 입력해 주세요'), findsOneWidget);
    },
  ),
};

Future<List<String>> _layoutErrors(
  WidgetTester tester,
  Widget screen,
  double width,
  Future<void> Function(WidgetTester)? act, {
  double textScale = 1.0,
  Future<void> Function(WidgetTester)? check,
}) async {
  final errors = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    if (text.contains('overflowed') ||
        text.contains('RenderBox was not laid out') ||
        text.contains('unbounded')) {
      // 원인 위젯의 소스 위치("…/my_page_screen.dart:123:15")를 함께 남긴다.
      final where = RegExp(
        r'lib/[\w/]+\.dart:\d+:\d+',
      ).firstMatch(details.toString())?.group(0);
      errors.add('${text.split('\n').first} @ ${where ?? '?'}');
    }
    // 그 밖의 오류(네트워크 실패 등)는 이 테스트의 관심사가 아니다.
  };

  try {
    tester.view.physicalSize = Size(width, width < 600 ? 780 : 900);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          theme: AppTheme.light(),
          debugShowCheckedModeBanner: false,
          // 시스템 글자 크기 설정(textScale)을 흉내 낸다.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    if (act != null) await act(tester);
    await tester.pump(const Duration(milliseconds: 600));
    if (check != null) await check(tester);

    // 화면을 내려 타이머·컨트롤러를 정리한다.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  } finally {
    FlutterError.onError = previous;
    tester.view.reset();
  }
  return errors;
}

/// 테스트 기본 폰트는 모든 글자를 1em 정사각형으로 그려 영문 폭이 실제보다
/// 훨씬 넓다. 앱에 번들한 Pretendard를 불러와 실제 폭으로 잰다.
Future<void> _loadPretendard() async {
  final loader = FontLoader(AppTypography.fontFamily);
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.otf'));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadPretendard);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: name, value: (screen, act)) in _screens.entries) {
    for (final width in _widths) {
      testWidgets('$name @${width.toInt()} 레이아웃 넘침 없음', (tester) async {
        final errors = await _layoutErrors(tester, screen, width, act);
        expect(errors, isEmpty, reason: errors.toSet().join('\n'));
      });
    }
  }

  // 글자 크기 200%: 가장 좁은 폭과 가장 넓은 폭에서 본다.
  for (final MapEntry(key: name, value: (screen, act)) in _screens.entries) {
    for (final width in [360.0, 1280.0]) {
      testWidgets('$name @${width.toInt()} 글자 200% 넘침 없음', (tester) async {
        final errors = await _layoutErrors(
          tester,
          screen,
          width,
          act,
          textScale: 2.0,
        );
        expect(errors, isEmpty, reason: errors.toSet().join('\n'));
      });
    }
  }

  // 접근성 가이드라인: 터치 영역 48px, 버튼 라벨.
  // 글자 대비는 픽셀 표본이 한글에서 부정확해 test/theme/contrast_test.dart에서
  // 토큰 조합을 계산으로 확인한다.
  for (final MapEntry(key: name, value: (screen, act)) in _screens.entries) {
    testWidgets('$name @360 접근성 가이드라인', (tester) async {
      final semantics = tester.ensureSemantics();
      await _layoutErrors(
        tester,
        screen,
        360,
        act,
        check: (t) async {
          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        },
      );
      semantics.dispose();
    });
  }
}

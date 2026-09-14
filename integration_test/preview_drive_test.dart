// App Store 프리뷰 녹화용 드라이버.
//
// 왜 있나: App Store 프리뷰는 **실제로 동작하는 앱 화면 녹화**여야 한다.
// 정지 스크린샷을 이어 붙인 몽타주는 2.3.4 "self-promotional ad" 로 리젝난다
// (1.0.3, 2026-09-14). 그래서 사람이 손으로 찍는 대신 이 드라이버가 4개 로케일에서
// 똑같은 플레이를 재현하고, 그 위를 `simctl io recordVideo` 로 녹화한다.
//
// 실행: scripts/record_app_preview.sh <locale> <udid> <out_dir>
//
// 두 가지 함정이 있다:
//  1. 이 화면들에는 1초마다 도는 카운트다운 타이머가 있다. `pumpAndSettle` 은
//     영원히 안 끝나므로 쓰지 않는다 — 전부 `pump(Duration)` 으로 실시간을 흘린다.
//  2. `tester.tap` 은 쓰지 않는다. LiveTestWidgetsFlutterBinding 이 포인터 위치에
//     **마젠타 십자선**을 그리는데, 그게 녹화에 그대로 찍힌다. 콜백을 직접 부른다.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import 'package:samguk_master/main.dart' as app;
import 'package:samguk_master/viewmodels/quiz_viewmodel.dart';
import 'package:samguk_master/views/game_play_view.dart';

/// 실시간을 그대로 흘려보낸다. 프레임을 계속 그려야 녹화에 애니메이션이 남는다.
Future<void> hold(WidgetTester tester, int ms) async {
  const step = Duration(milliseconds: 100);
  for (var elapsed = 0; elapsed < ms; elapsed += step.inMilliseconds) {
    await tester.pump(step);
  }
}

/// 버튼의 onPressed 를 직접 부른다 — 포인터 십자선 없이 같은 결과를 얻는다.
bool press(WidgetTester tester, Finder finder) {
  if (finder.evaluate().isEmpty) return false;
  final widget = tester.widget(finder.first);
  final VoidCallback? callback = switch (widget) {
    ElevatedButton(:final onPressed) => onPressed,
    OutlinedButton(:final onPressed) => onPressed,
    TextButton(:final onPressed) => onPressed,
    IconButton(:final onPressed) => onPressed,
    _ => null,
  };
  if (callback == null) return false;
  callback();
  return true;
}

QuizViewModel _vm(WidgetTester tester) => Provider.of<QuizViewModel>(
  tester.element(find.byType(GamePlayView)),
  listen: false,
);

/// 현재 문항의 정답 보기를 누른다. 프리뷰는 잘 풀리는 판을 보여줘야 하므로
/// 일부러 정답을 고른다 — 데모 점수는 랭킹에 제출되지 않는다(자동화 빌드 가드).
Future<bool> answerCorrectly(WidgetTester tester, {int thinkMs = 1400}) async {
  final vm = _vm(tester);
  final question = vm.currentQuestion;
  if (question == null || vm.isGameOver) return false;

  // 사람이 읽는 시간. 이게 없으면 영상이 기계처럼 보인다.
  await hold(tester, thinkMs);

  final label = find.textContaining('${question.answerIndex + 1}. ');
  if (label.evaluate().isEmpty) return false;
  final button = find.ancestor(of: label.first, matching: find.byType(ElevatedButton));
  if (!press(tester, button)) return false;
  await tester.pump();

  // 정답 피드백 + 해설이 보이는 구간.
  await hold(tester, 1800);
  return true;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app preview playthrough', (tester) async {
    app.main();
    await tester.pump(const Duration(seconds: 1));
    await hold(tester, 3500); // 홈 화면 — 계급 + 정복 진행도 패널이 보이는 구간

    // ── 일반 플레이 ───────────────────────────────────────────────
    // 문제은행 로딩·프로필 로딩이 끝날 때까지 기다린다. 고정 대기로 잡으면
    // 시뮬레이터 속도에 따라 붙었다 떨어졌다 한다.
    final startButton = find.byType(ElevatedButton);
    for (var waited = 0; waited < 15000 && startButton.evaluate().isEmpty;
        waited += 500) {
      await hold(tester, 500);
    }
    if (startButton.evaluate().isEmpty) {
      // 무엇이 떠 있는지 남긴다 — 화면 없이 실패하면 원인을 못 찾는다.
      final texts = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .where((t) => t != null && t.trim().isNotEmpty)
          .take(30)
          .join(' | ');
      fail('홈에 시작 버튼이 없다. 화면의 텍스트: $texts');
    }
    expect(press(tester, startButton), isTrue, reason: '전쟁 시작 버튼이 눌려야 한다');
    await tester.pump();
    await hold(tester, 1200); // 화면 전환 + 첫 문항 등장

    for (var i = 0; i < 4; i++) {
      if (!await answerCorrectly(tester)) break;
    }

    await hold(tester, 1200); // 콤보/점수가 올라간 상태를 보여주는 구간

    // ── 홈으로 돌아와 정복도가 올라간 것을 보여준다 ────────────────
    // AppBar 의 뒤로가기를 누른다. `Navigator.of(...).pop()` 을 테스트에서 직접
    // 부르면 앱이 죽는다(실측: 그 지점에서 앱이 사라지고 드라이버가 10분 넘게 멈췄다).
    final backIcon = find.descendant(
      of: find.byType(BackButton),
      matching: find.byType(IconButton),
    );
    expect(press(tester, backIcon), isTrue, reason: '뒤로가기 버튼이 있어야 한다');
    await tester.pump();
    await hold(tester, 2000);

    // ── 데일리 챌린지 ────────────────────────────────────────────
    final daily = find.byType(OutlinedButton);
    if (press(tester, daily)) {
      await tester.pump();
      await hold(tester, 1200);
      await answerCorrectly(tester, thinkMs: 1600);
      await hold(tester, 1200);
    }

    await hold(tester, 800); // 녹화 꼬리 여유분
  });
}

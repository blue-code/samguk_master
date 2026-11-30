import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:samguk_master/services/review_policy.dart';
import 'package:samguk_master/services/review_prompt.dart';

/// AppCommonSkill 12-review-prompt.md 의 ReviewPolicyTests.swift 11개를 Dart 로 옮긴 것 + 앱 설정 확인.
void main() {
  // 로컬 시간대 기준(같은 날 판정이 기기 달력을 쓰므로).
  final start = DateTime(2027, 1, 15, 8);
  const day = Duration(days: 1);
  const policy = ReviewPolicy(minCoreActions: 3);

  ReviewUsage ready({
    int launchDays = 3,
    int coreActions = 3,
    DateTime? lastRequestedAt,
    String? lastRequestedVersion,
  }) =>
      ReviewUsage(
        firstLaunch: start,
        launchDays: launchDays,
        lastLaunch: start,
        coreActions: coreActions,
        lastRequestedAt: lastRequestedAt,
        lastRequestedVersion: lastRequestedVersion,
      );

  final due = start.add(day * 3);

  group('충분한 사용', () {
    test('조건을 모두 채우면 묻는다', () {
      expect(policy.shouldRequest(ready(), version: '1.2.0', now: due), isTrue);
    });
    test('설치 후 3일 전에는 묻지 않는다', () {
      expect(
          policy.shouldRequest(ready(),
              version: '1.2.0', now: due.subtract(const Duration(seconds: 1))),
          isFalse);
    });
    test('서로 다른 날 3회 실행이 필요하다', () {
      expect(policy.shouldRequest(ready(launchDays: 2), version: '1.2.0', now: due),
          isFalse);
    });
    test('핵심 행동 N회가 필요하다', () {
      expect(
          policy.shouldRequest(ready(coreActions: 2), version: '1.2.0', now: due),
          isFalse);
    });
    test('첫 실행 기록이 없으면 묻지 않는다', () {
      expect(
          policy.shouldRequest(const ReviewUsage(launchDays: 99, coreActions: 99),
              version: '1.2.0', now: due),
          isFalse);
    });
  });

  group('쿨다운', () {
    test('버전당 1회', () {
      final asked = ready(
          lastRequestedVersion: '1.2.0',
          lastRequestedAt: start.subtract(day * 400));
      expect(policy.shouldRequest(asked, version: '1.2.0', now: due), isFalse);
    });
    test('새 버전이어도 120일을 기다린다', () {
      final asked = ready(lastRequestedVersion: '1.2.0', lastRequestedAt: due);
      expect(
          policy.shouldRequest(asked, version: '1.3.0', now: due.add(day * 119)),
          isFalse);
      expect(
          policy.shouldRequest(asked, version: '1.3.0', now: due.add(day * 120)),
          isTrue);
    });
  });

  group('추적기', () {
    test('같은 날 실행은 1회로 센다', () {
      var now = start;
      final t = ReviewTracker(
          policy: policy,
          initial: const ReviewUsage(),
          clock: () => now,
          save: (_) {});
      t.recordLaunch();
      now = start.add(const Duration(hours: 1));
      t.recordLaunch();
      expect(t.usage.launchDays, 1);
      expect(t.usage.firstLaunch, start);
      now = start.add(day);
      t.recordLaunch();
      expect(t.usage.launchDays, 2);
      expect(t.usage.firstLaunch, start);
    });

    test('한 번 묻고 저장한다, 같은 버전에서 두 번은 없다', () {
      var now = start;
      final saved = <ReviewUsage>[];
      final t = ReviewTracker(
          policy: policy,
          initial: const ReviewUsage(),
          clock: () => now,
          save: saved.add);
      for (var d = 0; d < 3; d++) {
        now = start.add(day * d);
        t.recordLaunch();
        t.recordCoreAction();
      }
      expect(t.takeTurn(version: '1.0.1'), isFalse); // 아직 설치 후 2일
      now = start.add(day * 3);
      expect(t.takeTurn(version: '1.0.1'), isTrue);
      expect(t.usage.lastRequestedVersion, '1.0.1');
      expect(t.usage.lastRequestedAt, now);
      expect(t.takeTurn(version: '1.0.1'), isFalse);
      expect(saved.last, t.usage);
    });

    test('바뀐 게 없으면 저장하지 않는다', () {
      var writes = 0;
      final t = ReviewTracker(
          policy: policy,
          initial: ready(),
          clock: () => start,
          save: (_) => writes++);
      t.recordLaunch(); // 같은 날 재실행
      t.takeTurn(version: '1.0.0'); // 설치 당일 — 조건 미달
      expect(writes, 0);
    });

    test('기록은 JSON 왕복 후 같다', () {
      final u = ready(lastRequestedAt: start, lastRequestedVersion: '2.0');
      final back = ReviewUsage.fromJson(
          jsonDecode(jsonEncode(u.toJson())) as Map<String, dynamic>);
      expect(back, u);
    });
  });

  group('앱 설정', () {
    test('ASC 앱 ID 와 N', () {
      expect(ReviewPrompt.appStoreId, '6762790807');
      expect(ReviewPrompt.policy.minCoreActions, 3);
      expect(ReviewPrompt.writeReviewUrl.toString(),
          'https://apps.apple.com/app/id6762790807?action=write-review');
    });
    test('flutter test 호스트에서는 꺼진다', () {
      expect(ReviewPrompt.isDisabled, isTrue);
    });
  });
}

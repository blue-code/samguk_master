import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feedback_link.dart';
import 'review_policy.dart';

/// 별점 요청 호출 래퍼 — AppCommonSkill 12-review-prompt.md 의 ReviewPrompt.swift 를 Flutter 로 옮긴 것.
///
/// 정책은 [ReviewPolicy]/[ReviewTracker] 가 정하고, 여기는
/// ① SharedPreferences 저장 ② 테스트·스크린샷 실행에서 끄기 ③ 시스템 API 호출(in_app_review)
/// ④ "리뷰 쓰기" 링크만 한다.
///
/// 성공 순간(이 앱): 정답 10/15 이상으로 끝낸 판의 결과 화면. N = 3.
/// iOS 16+ 에서 in_app_review 는 `AppStore.requestReview(in:)` 를 부른다.
class ReviewPrompt {
  ReviewPrompt._();

  /// ASC 앱 ID (Three Kingdoms Quiz: Trivia).
  static const String appStoreId = '6762790807';

  /// N = 핵심 행동(잘 끝낸 판) 횟수. 게임 기본값 3 (12-review-prompt.md §3).
  static const ReviewPolicy policy = ReviewPolicy(minCoreActions: 3);

  /// 스크린샷·앱 프리뷰 녹화(scripts/capture_store_sources.sh, record_app_preview.sh)가 넘기는
  /// dart-define. 하나라도 켜져 있으면 기록도 요청도 하지 않는다.
  static const bool _screenshotRun =
      bool.fromEnvironment('SS_HIDE_ADS') ||
          bool.fromEnvironment('SS_START_IN_GAME') ||
          bool.fromEnvironment('SS_SHOW_RESULT') ||
          String.fromEnvironment('SS_LOCALE') != '' ||
          String.fromEnvironment('SS_HERO') != '' ||
          String.fromEnvironment('SS_IAP_PRICE') != '';

  static const String _key = 'review.usage.v1';

  /// 스크린샷 실행이거나 `flutter test` 호스트면 끈다.
  static bool get isDisabled {
    if (_screenshotRun) return true;
    if (kIsWeb) return true;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return true;
    } catch (_) {}
    return false;
  }

  static ReviewTracker? _tracker;
  static Future<ReviewTracker>? _loading;

  /// 이번 실행에서 "나쁜 순간"이 있었으면 true — 남은 실행 동안 묻지 않는다.
  static bool _suppressedThisSession = false;

  /// 버전당 1회 규칙의 키. App Store 버전(= Fastfile APP_VERSION) 상수를 공유한다.
  static String get currentVersion => FeedbackLink.appVersion;

  static Future<ReviewTracker> _getTracker() {
    final t = _tracker;
    if (t != null) return Future.value(t);
    return _loading ??= () async {
      final prefs = await SharedPreferences.getInstance();
      var initial = const ReviewUsage();
      final raw = prefs.getString(_key);
      if (raw != null) {
        try {
          initial = ReviewUsage.fromJson(
              jsonDecode(raw) as Map<String, dynamic>);
        } catch (_) {}
      }
      final tracker = ReviewTracker(
        policy: policy,
        initial: initial,
        clock: DateTime.now,
        save: (u) => prefs.setString(_key, jsonEncode(u.toJson())),
      );
      _tracker = tracker;
      return tracker;
    }();
  }

  // ─── 기록 ──────────────────────────────────

  /// 앱 수명 동안 유지(참조가 사라지면 콜백이 멈춘다).
  static AppLifecycleListener? _lifecycleListener;

  /// main() 에서 한 번: 지금 실행을 세고, 이후 전경 복귀(resumed)마다 센다.
  static void startTrackingLaunches() {
    appBecameActive();
    _lifecycleListener ??= AppLifecycleListener(onResume: appBecameActive);
  }

  /// 앱이 전경으로 올 때(시작 + resumed). 같은 날은 한 번만 센다.
  static Future<void> appBecameActive() async {
    if (isDisabled) return;
    (await _getTracker()).recordLaunch();
  }

  /// 오류·구매 실패 직후 — 이번 실행에서는 더 묻지 않는다.
  static void suppressForThisSession() => _suppressedThisSession = true;

  // ─── 요청 ──────────────────────────────────

  /// 성공 순간: 핵심 행동 1회를 기록하고, 조건이 되면 [delay] 뒤 묻는다.
  /// [canPresent] 는 지연 후 "지금 화면 위에 다른 시트·다이얼로그·광고가 없나"를 확인한다.
  static Future<void> succeeded({
    required bool Function() canPresent,
    Duration delay = const Duration(seconds: 1),
  }) async {
    if (isDisabled) return;
    final tracker = await _getTracker();
    tracker.recordCoreAction();
    if (_suppressedThisSession) return;
    await Future.delayed(delay);
    if (_suppressedThisSession || !canPresent()) return;
    if (!tracker.takeTurn(version: currentVersion)) return;
    try {
      final review = InAppReview.instance;
      if (await review.isAvailable()) await review.requestReview();
    } catch (e) {
      debugPrint('requestReview failed: $e');
    }
  }

  // ─── "리뷰 쓰기" (항상 보이는 버튼 — 조건·쿨다운 없음) ──────────

  static Uri get writeReviewUrl =>
      Uri.parse('https://apps.apple.com/app/id$appStoreId?action=write-review');

  /// iOS: App Store 리뷰 작성 화면. Android: Play 스토어 앱 페이지.
  static Future<void> openWriteReview() async {
    try {
      await InAppReview.instance.openStoreListing(appStoreId: appStoreId);
    } catch (e) {
      debugPrint('openStoreListing failed: $e');
    }
  }
}

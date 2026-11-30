# 2026-11-30 · 1.0.5 앱 안 별점 요청 (AppCommonSkill 12-review-prompt.md)

- 별점 요청: **성공 순간 = 정답 10/15 이상으로 끝낸 판의 결과 화면이 뜬 뒤**, N = 3, 12-review-prompt 기본값(설치 ≥3일 · 서로 다른 날 ≥3회 실행 · 버전당 1회 · 120일).
  - 이 게임엔 패배가 없어 "잘 끝낸 판"을 승리로 본다. 스테이지 정복 연출은 플레이 도중이라 고르지 않았다.
  - 전면 광고를 거쳐 온 결과 화면(3분 이내), 광고·시트가 덮고 있을 때는 묻지 않는다(핵심 행동은 센다).
  - 구매 실패·취소 직후에는 그 실행에서 묻지 않는다.
- 구현: `lib/services/review_policy.dart`(순수 정책, Swift 템플릿 이식) · `lib/services/review_prompt.dart`(in_app_review — iOS 16+ `AppStore.requestReview(in:)`).
  기록은 SharedPreferences `review.usage.v1`(JSON, 기기 로컬, 네트워크 없음).
- 스크린샷/프리뷰 dart-define(`SS_*`)과 `flutter test` 에서는 기록·요청 모두 꺼진다.
- 홈 AppBar(이 앱의 설정 자리)에 "리뷰 쓰기" 아이콘 — 피드백 보내기 옆, 4개 언어.
- 테스트: `test/review_policy_test.dart` (템플릿 11개 + 앱 설정 2개).

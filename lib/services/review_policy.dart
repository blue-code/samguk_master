// 앱 안 별점 요청 정책 — AppCommonSkill 12-review-prompt.md 의 ReviewPolicy.swift 를 Dart 로 옮긴 것.
//
// 이 파일은 순수 Dart 다(Flutter·플러그인·SharedPreferences 를 모른다). 시계·달력·저장은 주입.
// 앱마다 바꾸는 값은 `ReviewPolicy(minCoreActions:)` 하나뿐 — 나머지 기본값(3일·3회·120일)은 플레이북 공통.

/// 이 기기에만 남는 사용 기록. 횟수·날짜·버전 문자열뿐 — 사용자 콘텐츠·식별자 없음, 네트워크로 나가지 않는다.
class ReviewUsage {
  /// 첫 실행 시각. 기존 사용자는 "이 기능이 들어간 버전을 처음 연 때"가 된다(의도한 동작).
  final DateTime? firstLaunch;

  /// 서로 다른 날(사용자 달력 기준)에 실행한 횟수.
  final int launchDays;

  /// 마지막으로 실행을 센 시각 — 같은 날 여러 번 열어도 1회로 세기 위해.
  final DateTime? lastLaunch;

  /// 핵심 행동(성공 1회) 누적 횟수.
  final int coreActions;

  /// 마지막으로 별점 요청을 한 시각 / 그때의 앱 버전.
  final DateTime? lastRequestedAt;
  final String? lastRequestedVersion;

  const ReviewUsage({
    this.firstLaunch,
    this.launchDays = 0,
    this.lastLaunch,
    this.coreActions = 0,
    this.lastRequestedAt,
    this.lastRequestedVersion,
  });

  ReviewUsage copyWith({
    DateTime? firstLaunch,
    int? launchDays,
    DateTime? lastLaunch,
    int? coreActions,
    DateTime? lastRequestedAt,
    String? lastRequestedVersion,
  }) {
    return ReviewUsage(
      firstLaunch: firstLaunch ?? this.firstLaunch,
      launchDays: launchDays ?? this.launchDays,
      lastLaunch: lastLaunch ?? this.lastLaunch,
      coreActions: coreActions ?? this.coreActions,
      lastRequestedAt: lastRequestedAt ?? this.lastRequestedAt,
      lastRequestedVersion: lastRequestedVersion ?? this.lastRequestedVersion,
    );
  }

  Map<String, dynamic> toJson() => {
        if (firstLaunch != null)
          'firstLaunch': firstLaunch!.toUtc().toIso8601String(),
        'launchDays': launchDays,
        if (lastLaunch != null)
          'lastLaunch': lastLaunch!.toUtc().toIso8601String(),
        'coreActions': coreActions,
        if (lastRequestedAt != null)
          'lastRequestedAt': lastRequestedAt!.toUtc().toIso8601String(),
        if (lastRequestedVersion != null)
          'lastRequestedVersion': lastRequestedVersion,
      };

  factory ReviewUsage.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) {
      final v = json[key];
      return v is String ? DateTime.tryParse(v) : null;
    }

    return ReviewUsage(
      firstLaunch: date('firstLaunch'),
      launchDays: (json['launchDays'] as num?)?.toInt() ?? 0,
      lastLaunch: date('lastLaunch'),
      coreActions: (json['coreActions'] as num?)?.toInt() ?? 0,
      lastRequestedAt: date('lastRequestedAt'),
      lastRequestedVersion: json['lastRequestedVersion'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReviewUsage &&
      _sameInstant(other.firstLaunch, firstLaunch) &&
      other.launchDays == launchDays &&
      _sameInstant(other.lastLaunch, lastLaunch) &&
      other.coreActions == coreActions &&
      _sameInstant(other.lastRequestedAt, lastRequestedAt) &&
      other.lastRequestedVersion == lastRequestedVersion;

  @override
  int get hashCode => Object.hash(
        firstLaunch?.millisecondsSinceEpoch,
        launchDays,
        lastLaunch?.millisecondsSinceEpoch,
        coreActions,
        lastRequestedAt?.millisecondsSinceEpoch,
        lastRequestedVersion,
      );

  static bool _sameInstant(DateTime? a, DateTime? b) =>
      a == null ? b == null : (b != null && a.isAtSameMomentAs(b));

  @override
  String toString() => 'ReviewUsage(${toJson()})';
}

/// 언제 물어도 되는가 — 순수 함수. 공식(12-review-prompt.md §2):
/// (설치 후 ≥3일 AND 서로 다른 날 ≥3회 실행 AND 핵심 행동 ≥N회)
/// AND (이번 버전에서 아직 안 물음 AND 마지막 요청 후 ≥120일).
/// "성공 순간 직후 · 다른 모달 없음"은 호출 위치가 보장한다.
class ReviewPolicy {
  final int minCoreActions;
  final int minDaysSinceInstall;
  final int minLaunchDays;
  final int cooldownDays;

  const ReviewPolicy({
    required this.minCoreActions,
    this.minDaysSinceInstall = 3,
    this.minLaunchDays = 3,
    this.cooldownDays = 120,
  });

  bool shouldRequest(ReviewUsage usage,
      {required String version, required DateTime now}) {
    final first = usage.firstLaunch;
    if (first == null) return false;
    if (now.difference(first) < Duration(days: minDaysSinceInstall)) {
      return false;
    }
    if (usage.launchDays < minLaunchDays) return false;
    if (usage.coreActions < minCoreActions) return false;
    if (usage.lastRequestedVersion == version) return false;
    final last = usage.lastRequestedAt;
    if (last != null && now.difference(last) < Duration(days: cooldownDays)) {
      return false;
    }
    return true;
  }
}

/// 기록을 바꾸고 바뀔 때마다 저장한다. 시계·저장은 주입 — 테스트에 SharedPreferences 가 필요 없다.
class ReviewTracker {
  final ReviewPolicy policy;
  ReviewUsage _usage;
  final DateTime Function() _clock;
  final void Function(ReviewUsage) _save;

  ReviewTracker({
    required this.policy,
    required ReviewUsage initial,
    required DateTime Function() clock,
    required void Function(ReviewUsage) save,
  })  : _usage = initial,
        _clock = clock,
        _save = save;

  ReviewUsage get usage => _usage;

  /// 앱이 전경으로 올 때마다 부른다. 같은 날(기기 로컬 달력)은 한 번만 센다.
  void recordLaunch() {
    final now = _clock();
    _update((u) {
      var next = u.firstLaunch == null ? u.copyWith(firstLaunch: now) : u;
      final last = next.lastLaunch;
      if (last != null && _sameDay(last, now)) return next;
      return next.copyWith(launchDays: next.launchDays + 1, lastLaunch: now);
    });
  }

  /// 핵심 행동 1회 성공. 실패·취소는 세지 않는다.
  void recordCoreAction() =>
      _update((u) => u.copyWith(coreActions: u.coreActions + 1));

  /// 지금 물어도 되면 요청했다고 기록하고 true. 호출자는 true 일 때만 시스템 별점 창을 부른다.
  /// (시스템이 실제로 안 띄워도 "요청함"으로 센다.)
  bool takeTurn({required String version}) {
    final now = _clock();
    if (!policy.shouldRequest(_usage, version: version, now: now)) {
      return false;
    }
    _update((u) =>
        u.copyWith(lastRequestedAt: now, lastRequestedVersion: version));
    return true;
  }

  void _update(ReviewUsage Function(ReviewUsage) change) {
    final before = _usage;
    _usage = change(_usage);
    if (_usage != before) _save(_usage);
  }

  /// 같은 날 판정은 각 시각을 기기 로컬 시간대로 본다(시계가 UTC 로 줘도 동일하게 동작).
  static bool _sameDay(DateTime a, DateTime b) {
    final la = a.toLocal(), lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }
}

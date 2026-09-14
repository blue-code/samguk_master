#!/usr/bin/env bash
# App Store 프리뷰 원본 녹화 (로케일 1개).
#
# 프리뷰는 실제 동작 화면 녹화여야 한다 — 정지 스크린샷 몽타주는 2.3.4 리젝(1.0.3).
# integration_test 드라이버가 앱을 몰고, 그 위를 simctl 이 녹화한다.
#
# 사용: scripts/record_app_preview.sh <locale> <udid> <out_dir>
#   locale: ko | en | ja | zh
set -euo pipefail

LOCALE="${1:?locale required (ko|en|ja|zh)}"
UDID="${2:?simulator udid required}"
OUT_DIR="${3:?output dir required}"

case "$LOCALE" in
  ko) HERO='조자룡'; COUNTRY=KR ;;
  en) HERO='Zhao Yun'; COUNTRY=US ;;
  ja) HERO='趙雲'; COUNTRY=JP ;;
  zh) HERO='趙雲'; COUNTRY=CN ;;
  *) echo "unknown locale: $LOCALE" >&2; exit 1 ;;
esac

mkdir -p "$OUT_DIR"
RAW="$OUT_DIR/raw-$LOCALE.mov"
LOG="$OUT_DIR/drive-$LOCALE.log"
rm -f "$RAW" "$LOG"

# 부팅 보장 — 꺼져 있으면 install 이 "Unable to lookup in current state: Shutdown" 로 죽는다.
if ! xcrun simctl list devices | grep -q "$UDID.*(Booted)"; then
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b >/dev/null
fi

flutter test integration_test/preview_drive_test.dart -d "$UDID" \
  --dart-define=SS_LOCALE="$LOCALE" \
  --dart-define=SS_HERO="$HERO" \
  --dart-define=SS_COUNTRY="$COUNTRY" \
  --dart-define=SS_HIDE_ADS=true > "$LOG" 2>&1 &
DRIVE_PID=$!

# 빌드가 끝나고 **테스트 본문이 시작될 때** 녹화를 켠다. 빌드 중에 켜면
# springboard 만 30초 넘게 찍혀서 나중에 잘라내야 한다.
for _ in $(seq 1 600); do
  grep -q "app preview playthrough" "$LOG" 2>/dev/null && break
  kill -0 "$DRIVE_PID" 2>/dev/null || break
  sleep 0.5
done

# 상태바를 고정한다 — 실제 시각/배터리가 찍히면 프리뷰가 지저분하다.
# **녹화 직전에** 건다: 빌드/설치 단계에서 걸어 두면 실측상 풀려 있었다.
xcrun simctl status_bar "$UDID" override \
  --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true

xcrun simctl io "$UDID" recordVideo --codec h264 --force "$RAW" &
REC_PID=$!

# 드라이버가 끝나기를 기다리되 **상한을 둔다.** 앱이 도중에 죽으면 flutter test 는
# VM service 를 기다리며 영영 안 끝나고, 그동안 녹화가 계속 커진다(실측: 10분/119MB).
# 플레이 스크립트는 30초 안쪽이므로 60초면 충분하다.
for _ in $(seq 1 120); do
  kill -0 "$DRIVE_PID" 2>/dev/null || break
  sleep 0.5
done
kill -0 "$DRIVE_PID" 2>/dev/null && { echo "WARN: 드라이버가 60s 안에 안 끝났다 — 강제 종료" >&2; kill -9 "$DRIVE_PID" 2>/dev/null || true; }
wait "$DRIVE_PID" 2>/dev/null || true   # teardown 의 audioplayers 경고로 비0 종료한다 — 영상과 무관
sleep 0.5
kill -INT "$REC_PID" 2>/dev/null || true
wait "$REC_PID" 2>/dev/null || true

xcrun simctl status_bar "$UDID" clear || true

echo "raw: $RAW"
ffprobe -v error -show_entries format=duration -show_entries stream=width,height \
  -of default=nw=1 "$RAW"

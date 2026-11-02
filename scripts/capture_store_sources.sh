#!/usr/bin/env bash
# Store screenshot sources (raw captures) for screenshots v2 — iPhone 6.9" + iPhone Duo inner/outer.
#
# Uses the existing DEBUG dart-define hooks in home_view.dart:
#   SS_HIDE_ADS (home), SS_START_IN_GAME (quiz), SS_SHOW_RESULT (demo result).
# Locale / hero / country are seeded straight into NSUserDefaults (shared_preferences keys are
# prefixed "flutter."), so one build per screen covers all four languages.
#
# Xcode 27.1 notes: Flutter's simulator build is run through xcodebuild with the arm64-only
# simulator setting in ios/Flutter/*.xcconfig (Xcode 27 lipo rejects multi-arch -verify_arch).
#
# Usage: scripts/capture_store_sources.sh <iphone_udid> <duo_udid>
set -euo pipefail
cd "$(dirname "$0")/.."
PHONE="${1:?iPhone 6.9 sim udid}"; DUO="${2:?iPhone Duo sim udid}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Volumes/SSD/Applications/Xcode.app/Contents/Developer}"
FLUTTER="env -u GEM_HOME -u GEM_PATH -u RUBYOPT -u RUBYLIB -u BUNDLE_BIN_PATH -u BUNDLE_GEMFILE PATH=/Volumes/SSD/DEV_SSD/flutter-sdk/bin:$PATH flutter"
BID=com.kent.quiz.samgukMaster
APP=build/ios/iphonesimulator/Runner.app
OUT_PHONE=fastlane/screenshots/_source_iPhone69
OUT_DUO=scripts/duo_captures
TMP="$(mktemp -d)"

hero() { case $1 in ko) echo '조자룡';; en) echo 'Zhao Yun';; ja|zh) echo '趙雲';; esac; }
country() { case $1 in ko) echo KR;; en) echo US;; ja) echo JP;; zh) echo CN;; esac; }

for dev in "$PHONE" "$DUO"; do
  xcrun simctl status_bar "$dev" override --time "9:41" --dataNetwork wifi --wifiMode active \
    --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true
done

for screen in home game result; do
  case $screen in
    home)   defs=(--dart-define=SS_HIDE_ADS=true) ;;
    game)   defs=(--dart-define=SS_HIDE_ADS=true --dart-define=SS_START_IN_GAME=true) ;;
    result) defs=(--dart-define=SS_HIDE_ADS=true --dart-define=SS_SHOW_RESULT=true) ;;
  esac
  $FLUTTER build ios --simulator --debug "${defs[@]}" >/dev/null 2>&1
  for dev in "$PHONE" "$DUO"; do
    xcrun simctl install "$dev" "$APP"
  done
  for lang in ko en ja zh; do
    mkdir -p "$OUT_PHONE/$lang" "$OUT_DUO/$lang"
    for dev in "$PHONE" "$DUO"; do
      xcrun simctl terminate "$dev" "$BID" 2>/dev/null || true
      # Write into the app container's plist — `defaults write <bundle id>` from spawn lands in the
      # sim-global domain and the app never sees it.
      prefs="$(xcrun simctl get_app_container "$dev" "$BID" data)/Library/Preferences/$BID"
      xcrun simctl spawn "$dev" defaults write "$prefs" flutter.samguk_locale -string "$lang"
      xcrun simctl spawn "$dev" defaults write "$prefs" flutter.samguk_hero_name -string "$(hero $lang)"
      xcrun simctl spawn "$dev" defaults write "$prefs" flutter.samguk_country_code -string "$(country $lang)"
      xcrun simctl launch "$dev" "$BID" >/dev/null
    done
    sleep 9
    # simctl may not write to external volumes directly (EPERM) — capture to a temp dir, then move.
    xcrun simctl io "$PHONE" screenshot "$TMP/p.png" >/dev/null 2>&1 && mv "$TMP/p.png" "$OUT_PHONE/$lang/$screen.png"
    xcrun simctl io "$DUO" screenshot --display=3 "$TMP/d.png" >/dev/null 2>&1 && mv "$TMP/d.png" "$OUT_DUO/$lang/$screen.png"
    echo "captured $screen/$lang"
  done
done

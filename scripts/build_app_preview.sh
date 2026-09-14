#!/usr/bin/env bash
# 녹화 원본(raw-<locale>.mov) → App Store 프리뷰 규격 mp4.
#
# 규격(05-aso-screenshots-preview-marketing.md, 2026-09 기준):
#   886x1920 (6.9"/6.5" 공용) · 15~30s · H.264 High ≤L4.0 · ≤30fps · ≤500MB
#   스테레오 AAC — **무음이어도 오디오 트랙이 없으면 업로드가 MOV_RESAVE_STEREO 로 FAILED**
#
# 사용: scripts/build_app_preview.sh <raw.mov> <out.mp4>
set -euo pipefail

RAW="${1:?raw mov required}"
OUT="${2:?output mp4 required}"

# 앞머리에 붙는 테스트 하네스의 검은 "Test starting..." 구간을 잘라낸다.
# 길이가 실행마다 달라서 고정값으로 못 자른다 — 화면이 밝아지는 첫 지점을 찾는다.
# blackdetect 로 **맨 앞(1초 이내)에서 시작하는 검은 구간**의 끝을 찾는다.
# 정확히 0.0 으로 시작하지 않는다 — 녹화 시작 시점이 실행마다 조금씩 달라
# 직전 화면이 0.3초쯤 먼저 찍힌다(실측: ko 0.00, en 0.29).
START=$(ffmpeg -v info -i "$RAW" -vf "blackdetect=d=0.3:pix_th=0.12" -an -f null - 2>&1 \
        | awk 'match($0, /black_start:[0-9.]+/) {
                 s = substr($0, RSTART+12, RLENGTH-12)+0
                 if (s <= 1.0 && match($0, /black_end:[0-9.]+/)) {
                   print substr($0, RSTART+10, RLENGTH-10); exit
                 }
               }')
START="${START:-0}"
echo "trim start = ${START}s"

# 끝은 30초 상한을 넘지 않게 자른다(규격 상한). 원본이 짧으면 그대로 쓴다.
DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$RAW")
LEN=$(awk -v d="$DUR" -v s="$START" 'BEGIN{l=d-s-0.3; if(l>29.5) l=29.5; printf "%.2f", l}')
echo "length = ${LEN}s"

# 1320x2868 → 886x1920: 폭을 맞추면 높이가 1925 가 되므로 가운데서 5px 를 잘라낸다.
ffmpeg -v error -y \
  -ss "$START" -t "$LEN" -i "$RAW" \
  -f lavfi -t "$LEN" -i anullsrc=channel_layout=stereo:sample_rate=44100 \
  -vf "scale=886:-2,crop=886:1920,fps=30,format=yuv420p" \
  -c:v libx264 -profile:v high -level:v 4.0 -b:v 11M -maxrate 12M -bufsize 24M \
  -c:a aac -b:a 256k -ar 44100 -ac 2 \
  -movflags +faststart -shortest \
  "$OUT"

echo "--- $OUT ---"
ffprobe -v error -show_entries format=duration,size \
  -show_entries stream=codec_name,profile,level,width,height,r_frame_rate,channels,sample_rate \
  -of default=nw=1 "$OUT"

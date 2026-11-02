#!/usr/bin/env python3
"""Three Kingdoms Quiz — App Store screenshots v2: big hook headline + real screen card.

Why v2: the appdesk diagnosis (2026-11-02) showed impression → page view 1.4% against a portfolio
median of 5.3%. The v1 shots were raw captures with no copy, so the search result showed a dark home
screen and nothing about why to tap. v2 leads with a live question and a hook line per frame.

Inputs  (scripts/capture_store_sources.sh, gitignored)
  iPhone : fastlane/screenshots/_source_iPhone69/<lang>/<screen>.png   (1320×2868)
  Duo    : scripts/duo_captures/<lang>/<screen>.png                    (2853×2007, inner display)
Outputs
  fastlane/screenshots/<locale>/0N_<scene>.png              iPhone 6.9"
  fastlane/screenshots/<locale>/iPhone Duo-0N_<scene>.png   iPhone Duo inner

Run: python3 scripts/make_store_screenshots.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHOTS = ROOT / "fastlane" / "screenshots"
SRC_PHONE = SHOTS / "_source_iPhone69"
SRC_DUO = ROOT / "scripts" / "duo_captures"

LOCALES = {"ko": "ko", "en": "en-US", "ja": "ja", "zh": "zh-Hans"}

TOP = (92, 30, 18)        # ember red (home sky)
DEEP = (20, 9, 7)          # near-black lacquer
WHITE = (255, 255, 255)
MINT = (236, 206, 160)     # parchment sub line
STONE_HI = (246, 196, 64)  # imperial gold pill under the last headline line

FONTS = {
    "ko": ("/System/Library/Fonts/AppleSDGothicNeo.ttc", 6, "/System/Library/Fonts/AppleSDGothicNeo.ttc", 2),
    "en": ("/System/Library/Fonts/AppleSDGothicNeo.ttc", 6, "/System/Library/Fonts/AppleSDGothicNeo.ttc", 2),
    "ja": ("/System/Library/Fonts/ヒラギノ角ゴシック W7.ttc", 0, "/System/Library/Fonts/ヒラギノ角ゴシック W4.ttc", 0),
    "zh": ("/System/Library/Fonts/STHeiti Medium.ttc", 0, "/System/Library/Fonts/STHeiti Light.ttc", 0),
}

# (scene, source stem, {lang: ([headline lines], sub)}) — claims match the shipped app:
# 474 questions (assets/data/questions.json), 15 s timer, explanation per question, rank ladder
# soldier → emperor (app_strings rank*), 3 conquest stages, daily challenge, global ranking.
FRAMES = [
    ("game", "game", {
        "ko": (["삼국지 좀 안다면", "15초 안에 맞혀봐"], "정사·연의 474문항, 문제마다 해설"),
        "en": (["Know the", "Three Kingdoms?"], "474 questions · 15 seconds each"),
        "ja": (["三国志ファンなら", "15秒で答えて"], "正史と演義から474問・全問解説つき"),
        "zh": (["自认三国迷？", "15秒内答出来"], "正史与演义474题，每题附解析"),
    }),
    ("result", "result", {
        "ko": (["일개 보병에서", "천하통일 황제까지"], "점수로 오르는 계급 · 글로벌 랭킹"),
        "en": (["From foot soldier", "to emperor"], "Climb the ranks · Global leaderboard"),
        "ja": (["一兵卒から", "天下統一の皇帝へ"], "スコアで階級アップ・世界ランキング"),
        "zh": (["从普通士兵", "到天下统一帝"], "凭分数晋升 · 全球排行榜"),
    }),
    ("home", "home", {
        "ko": (["3단계 정복전,", "매일 새 도전"], "오늘의 도전 · 한·영·일·중 4개 언어"),
        "en": (["Conquer 3 stages,", "a new daily challenge"], "Daily Challenge · 4 languages"),
        "ja": (["3段階を制覇、", "毎日の新チャレンジ"], "今日のチャレンジ・4言語対応"),
        "zh": (["征服三大阶段，", "每日新挑战"], "每日挑战 · 支持4种语言"),
    }),
]
DUO_SCENES = ["game", "result", "home"]


def font(lang: str, sub: bool, size: int) -> ImageFont.FreeTypeFont:
    p, i, sp, si = FONTS[lang]
    return ImageFont.truetype(sp if sub else p, size, index=si if sub else i)


def gradient(w: int, h: int, horizontal: bool = False) -> Image.Image:
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    n = w if horizontal else h
    for k in range(n):
        t = k / max(1, n - 1)
        c = tuple(int(TOP[j] + (DEEP[j] - TOP[j]) * t) for j in range(3))
        if horizontal:
            d.line([(k, 0), (k, h)], fill=c)
        else:
            d.line([(0, k), (w, k)], fill=c)
    return img


def paste_card(canvas: Image.Image, card: Image.Image, x: int, y: int, radius: int) -> None:
    mask = Image.new("L", card.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, card.width - 1, card.height - 1), radius, fill=255)
    shadow = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(shadow).rounded_rectangle((x, y + 30, x + card.width, y + card.height + 30), radius, fill=120)
    shadow = shadow.filter(ImageFilter.GaussianBlur(45))
    canvas.paste(Image.new("RGB", canvas.size, (8, 24, 20)), (0, 0), shadow)
    canvas.paste(card, (x, y), mask)


def fit_size(d: ImageDraw.ImageDraw, lang: str, lines: list[str], start: int, max_w: int) -> tuple[int, ImageFont.FreeTypeFont]:
    size = start
    f = font(lang, False, size)
    while max(d.textlength(l, font=f) for l in lines) > max_w and size > 60:
        size -= 4
        f = font(lang, False, size)
    return size, f


def draw_headline(d: ImageDraw.ImageDraw, lang: str, lines: list[str], sub: str,
                  x: int, y: int, max_w: int, start: int, center: bool) -> int:
    size, f = fit_size(d, lang, lines, start, max_w)
    for idx, line in enumerate(lines):
        tw = d.textlength(line, font=f)
        lx = x + (max_w - tw) / 2 if center else x
        if idx == len(lines) - 1:
            top = d.textbbox((lx, y), line, font=f)
            d.rounded_rectangle((lx - 28, top[1] - 22, lx + tw + 28, top[3] + 26), 26, fill=STONE_HI)
            d.text((lx, y), line, font=f, fill=DEEP)
        else:
            d.text((lx, y), line, font=f, fill=WHITE)
        y += int(size * 1.32)
    sf = font(lang, True, int(size * 0.44))
    y += int(size * 0.18)
    tw = d.textlength(sub, font=sf)
    while tw > max_w and sf.size > 30:
        sf = font(lang, True, sf.size - 2)
        tw = d.textlength(sub, font=sf)
    d.text((x + (max_w - tw) / 2 if center else x, y), sub, font=sf, fill=MINT)
    return y + int(sf.size * 1.4)


def phone(lang: str, n: int, scene: str, stem: str, copy: tuple[list[str], str]) -> Path:
    W, H = 1320, 2868
    canvas = gradient(W, H)
    d = ImageDraw.Draw(canvas)
    bottom = draw_headline(d, lang, copy[0], copy[1], 90, 170, W - 180, 124, center=True)
    src = Image.open(SRC_PHONE / lang / f"{stem}.png").convert("RGB")
    cw = 1140
    card = src.resize((cw, int(src.height * cw / src.width)), Image.LANCZOS)
    paste_card(canvas, card, (W - cw) // 2, max(bottom + 60, 640), 72)
    out = SHOTS / LOCALES[lang] / f"0{n}_{scene}.png"
    canvas.save(out)
    return out


def duo(lang: str, n: int, scene: str, copy: tuple[list[str], str]) -> Path:
    W, H = 2853, 2007
    canvas = gradient(W, H, horizontal=True)
    d = ImageDraw.Draw(canvas)
    src = Image.open(SRC_DUO / lang / f"{scene}.png").convert("RGB")
    # The inner capture carries the system status strip on the right (~x ≥ 2600); keep the app area.
    app = src.crop((0, 0, 2600, src.height))
    ch = 1120
    card = app.resize((int(app.width * ch / app.height), ch), Image.LANCZOS)
    cx = W - card.width - 110
    paste_card(canvas, card, cx, (H - ch) // 2, 60)
    col_w = cx - 120 - 90
    # vertically centre the text block next to the card
    tmp = ImageDraw.Draw(Image.new("RGB", (10, 10)))
    size, _ = fit_size(tmp, lang, copy[0], 150, col_w)
    block = int(size * 1.32) * len(copy[0]) + int(size * 0.18) + int(size * 0.44 * 1.4)
    draw_headline(d, lang, copy[0], copy[1], 120, (H - block) // 2, col_w, 150, center=False)
    out = SHOTS / LOCALES[lang] / f"iPhone Duo-0{n}_{scene}.png"
    canvas.save(out)
    return out


def main() -> None:
    for lang in LOCALES:
        for n, (scene, stem, copy) in enumerate(FRAMES, 1):
            print(" ", phone(lang, n, scene, stem, copy[lang]).relative_to(ROOT))
        frames = {s: c for s, _, c in FRAMES}
        for n, scene in enumerate(DUO_SCENES, 1):
            if (SRC_DUO / lang / f"{scene}.png").exists():
                print(" ", duo(lang, n, scene, frames[scene][lang]).relative_to(ROOT))


if __name__ == "__main__":
    main()

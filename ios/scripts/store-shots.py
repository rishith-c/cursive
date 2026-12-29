#!/usr/bin/env python3
"""Turn raw iPhone screenshots into App Store pictures (1320 x 2868, RGB).

Use: store-shots.py IN_DIR OUT_DIR     (IN_DIR holds the pages CursiveUITests/StoreShots.swift took, by name)
"""
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

W, H = 1320, 2868
PAPER, INK = (254, 254, 251), (11, 12, 14)
MARGIN = 96
TEXT_W = W - 2 * MARGIN          # the screenshot is this wide too (85%), so both share one edge
CAP_TOP = 188                    # top of the capitals
SHOT_TOP = 600                   # low enough that the bottom corners fall off the canvas
RADIUS = 110
TRACK, LEADING = -0.04, 1.1      # both in em
FONT = Path(__file__).resolve().parent.parent / "Cursive/Resources/Fonts/Manrope.ttf"

# The pages in the App Store's order, each with the line above it. Line breaks are chosen by hand so they follow the sense
# of the sentence.
PAGES = [
    ("home", "Know which morning\nis worth it"),
    ("place", "See the best hour\nbefore you go"),
    ("search", "Find your next\nplace outdoors"),
    ("map", "See the way up\nin 3D"),
    ("live", "Follow your way\nas you go"),
    ("friends", "Bring friends.\nThey join free"),
    ("badges", "Badges for\nreal outings"),
]


def font(size):
    f = ImageFont.truetype(str(FONT), size, layout_engine=ImageFont.Layout.RAQM)
    f.set_variation_by_axes([700])
    return f


def positions(f, line):
    """x of each glyph: the font's own kerning, plus tracking."""
    kw = {"features": ["-liga"]}
    return [f.getlength(line[: i + 1], **kw) - f.getlength(c, **kw) + i * TRACK * f.size
            for i, c in enumerate(line)]


def line_width(f, line):
    return positions(f, line)[-1] + f.getbbox(line[-1])[2]


def headline_size():
    """One size for the whole set: the largest at which every line fits."""
    lines = [line for _, h in PAGES for line in h.split("\n")]
    size = 140
    while any(line_width(font(size), line) > TEXT_W for line in lines):
        size -= 1
    return size


def squircle(w, h, r, scale=4):
    """Mask with continuous (iPhone-like) corners, drawn large and scaled down."""
    e, n = 1.528 * r * scale, 3.26     # curve reach and superellipse power
    W4, H4 = w * scale, h * scale
    curve = []                          # top-left corner, from the left edge to the top edge
    for i in range(97):
        u = i / 96
        v = (1 - (1 - u) ** n) ** (1 / n)
        curve.append((e * (1 - (1 - u)), e * (1 - v)))
    # Sample both ways so the steep ends of the curve stay smooth.
    curve = sorted(set(curve + [(y, x) for x, y in curve]), key=lambda p: (p[0], -p[1]))
    pts = (curve
           + [(W4 - x, y) for x, y in reversed(curve)]
           + [(W4 - x, H4 - y) for x, y in curve]
           + [(x, H4 - y) for x, y in reversed(curve)])
    mask = Image.new("L", (W4, H4), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)
    return mask.resize((w, h), Image.LANCZOS)


def render(shot, headline, size):
    canvas = Image.new("RGB", (W, H), PAPER)

    shot = shot.convert("RGB")
    h = round(shot.height * TEXT_W / shot.width)
    shot = shot.resize((TEXT_W, h), Image.LANCZOS)
    mask = squircle(TEXT_W, h, RADIUS)

    shadow = Image.new("L", (W, H), 0)
    shadow.paste(mask.point(lambda a: a * 20 // 255), (MARGIN, SHOT_TOP + 18))
    canvas.paste(INK, (0, 0), shadow.filter(ImageFilter.GaussianBlur(36)))

    canvas.paste(shot, (MARGIN, SHOT_TOP), mask)

    # 2 px hairline just inside the edge, ink at 10%.
    inner = Image.new("L", mask.size, 0)
    inner.paste(squircle(TEXT_W - 4, h - 4, RADIUS - 2), (2, 2))
    ring = ImageChops.subtract(mask, inner).point(lambda a: a * 26 // 255)
    canvas.paste(INK, (MARGIN, SHOT_TOP), ring)

    f = font(size)
    draw = ImageDraw.Draw(canvas)
    baseline = CAP_TOP - f.getbbox("H", anchor="ls")[1]
    for line in headline.split("\n"):
        # Pull the first glyph's side bearing back so the ink sits on the margin.
        left = MARGIN - f.getbbox(line[0])[0]
        for x, c in zip(positions(f, line), line):
            draw.text((left + x, baseline), c, font=f, fill=INK, anchor="ls")
        descent = baseline + f.getbbox(line, anchor="ls")[3]
        assert descent < SHOT_TOP - 80, f"headline too close to screenshot: {line!r}"
        baseline += round(LEADING * size)
    return canvas


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    if not src.is_dir():
        sys.exit(f"not a folder: {src}")
    if src.resolve() == out.resolve():
        sys.exit("OUT_DIR must differ from IN_DIR, or the raw shots would be overwritten")
    out.mkdir(parents=True, exist_ok=True)
    size = headline_size()
    made = 0
    for n, (page, headline) in enumerate(PAGES, 1):
        path = src / f"{page}.png"
        if not path.exists():
            print(f"{page}.png: missing, skipped")
            continue
        with Image.open(path) as shot:
            if SHOT_TOP + shot.height * TEXT_W / shot.width < H + 1.528 * RADIUS:
                print(f"{page}.png: warning, {shot.width}x{shot.height} is too short to run off the bottom cleanly")
            render(shot, headline, size).save(out / f"{n}.png")
        with Image.open(out / f"{n}.png") as done:
            assert done.size == (W, H) and done.mode == "RGB", (done.size, done.mode)
            widest = max(line_width(font(size), line) for line in headline.split("\n"))
            print(f"{n}.png: {done.width}x{done.height} {done.mode}, headline {size} px, widest line {widest:.0f}/{TEXT_W}")
        made += 1
    if not made:
        sys.exit("no pictures found: " + ", ".join(f"{page}.png" for page, _ in PAGES))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Generate the rEFInd boot-menu theme for the ONYX ONE / ONYX dual boot.

Outputs (default: files/usr/share/onyx-bootmenu/theme/):
  self.png            256x256 tile for this system  (ONYX ONE)
  other.png           256x256 tile for the other OS (ONYX)
  selection_big.png   256x256 highlight drawn behind the selected tile
  selection_small.png 64x64 highlight for the small tool icons
  background.png      1920x1080 backdrop (scaled to fill the screen)
  font.png            rEFInd bitmap font (monospace, ASCII 32-126 + 1 fallback glyph)

Bring your own branding:
  tools/make-boot-theme.py \\
      --display-font MyBrand-Bold.ttf --mono-font MyBrandMono.ttf \\
      --self-logo onyx-one-logo.png --other-logo onyx-logo.png \\
      --accent '#7c5cff'
Logos may be any size PNG with transparency; they are fitted above the name.
rEFInd can only render MONOSPACED bitmap fonts for its own text, so the brand
font is baked into the tiles and --mono-font is used for the countdown text.

Requires Pillow (pip install pillow / pacman -S python-pillow).
"""
import argparse
import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

TILE = 256
BG = (11, 13, 16)          # onyx black
SURFACE = (24, 27, 33)
TEXT = (236, 238, 242)
MUTED = (140, 146, 158)


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def find_font(candidates):
    for c in candidates:
        if c and os.path.exists(c):
            return c
    raise SystemExit(f"No font found; pass one explicitly (tried: {candidates})")


def fit_text(draw, text, font_path, max_w, start_size):
    size = start_size
    while size > 8:
        f = ImageFont.truetype(font_path, size)
        if draw.textlength(text, font=f) <= max_w:
            return f
        size -= 1
    return ImageFont.truetype(font_path, 8)


def gem(size, accent):
    """Faceted onyx gem mark (used when no logo is supplied)."""
    s = size
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = s / 2
    top, girdle, bottom = s * 0.12, s * 0.40, s * 0.92
    left, right = s * 0.10, s * 0.90
    tl, tr = s * 0.30, s * 0.70
    crown = [(tl, top), (tr, top), (right, girdle), (left, girdle)]
    pav_l = [(left, girdle), (cx, girdle), (cx, bottom)]
    pav_r = [(cx, girdle), (right, girdle), (cx, bottom)]
    d.polygon(crown, fill=(46, 50, 60, 255))
    d.polygon(pav_l, fill=(30, 33, 40, 255))
    d.polygon(pav_r, fill=(18, 20, 25, 255))
    # facet lines
    lw = max(2, s // 40)
    edge = accent + (255,)
    d.line(crown + [crown[0]], fill=edge, width=lw, joint="curve")
    d.line([(left, girdle), (cx, bottom), (right, girdle)], fill=edge, width=lw, joint="curve")
    d.line([(tl, top), (cx * 0.85, girdle), (cx, bottom)], fill=edge, width=max(1, lw // 2))
    d.line([(tr, top), (cx * 1.15, girdle), (cx, bottom)], fill=edge, width=max(1, lw // 2))
    return im


def tile(name, sub, display_font, accent, logo=None, highlight_word=None):
    """Transparent 256x256 tile: logo/mark + wordmark + small subtitle."""
    scale = 4  # supersample for smooth edges
    S = TILE * scale
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pad = 18 * scale
    d.rounded_rectangle([pad, pad, S - pad, S - pad], radius=36 * scale, fill=SURFACE + (235,))

    mark_box = int(S * 0.38)
    if logo:
        lg = Image.open(logo).convert("RGBA")
        lg.thumbnail((mark_box, mark_box), Image.LANCZOS)
    else:
        lg = gem(mark_box, accent)
    im.alpha_composite(lg, (int((S - lg.width) / 2), int(S * 0.13 + (mark_box - lg.height) / 2)))

    max_w = S - 2 * pad - 56 * scale
    f = fit_text(d, name, display_font, max_w, 38 * scale)
    y = int(S * 0.585)
    total = d.textlength(name, font=f)
    x = (S - total) / 2
    if highlight_word and highlight_word in name:
        before, _, after = name.partition(highlight_word)
        d.text((x, y), before, font=f, fill=TEXT)
        x += d.textlength(before, font=f)
        d.text((x, y), highlight_word, font=f, fill=accent)
        x += d.textlength(highlight_word, font=f)
        d.text((x, y), after, font=f, fill=TEXT)
    else:
        d.text((x, y), name, font=f, fill=TEXT)
    if sub:
        fs = ImageFont.truetype(display_font, 15 * scale)
        spaced = " ".join(sub.upper())
        w = d.textlength(spaced, font=fs)
        d.text(((S - w) / 2, int(S * 0.775)), spaced, font=fs, fill=MUTED)
    return im.resize((TILE, TILE), Image.LANCZOS)


def selection(size, accent, radius):
    scale = 4
    S = size * scale
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    inset = int(S * 0.05)
    gd.rounded_rectangle([inset, inset, S - inset, S - inset], radius=radius * scale,
                         outline=accent + (200,), width=int(S * 0.03))
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.02))
    im.alpha_composite(glow)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([inset, inset, S - inset, S - inset], radius=radius * scale,
                        outline=accent + (255,), width=max(2, int(S * 0.012)))
    return im.resize((size, size), Image.LANCZOS)


def background(accent):
    W, H = 1920, 1080
    im = Image.new("RGB", (W, H), BG)
    # soft radial accent glow behind the tiles
    glow = Image.new("L", (W, H), 0)
    gd = ImageDraw.Draw(glow)
    rx, ry = 700, 420
    gd.ellipse([W / 2 - rx, H / 2 - ry, W / 2 + rx, H / 2 + ry], fill=60)
    glow = glow.filter(ImageFilter.GaussianBlur(220))
    tint = Image.new("RGB", (W, H), tuple(int(c * 0.5) for c in accent))
    return Image.composite(tint, im, glow)


def bitmap_font(mono_font, height):
    """rEFInd font: one row of 96 equal cells (ASCII 32..126 + fallback glyph)."""
    f = ImageFont.truetype(mono_font, int(height * 0.78))
    cell = math.ceil(f.getlength("M"))
    chars = [chr(c) for c in range(32, 127)] + ["?"]
    im = Image.new("RGBA", (cell * len(chars), height), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    asc, desc = f.getmetrics()
    y = (height - (asc + desc)) // 2
    for i, ch in enumerate(chars):
        d.text((i * cell, y), ch, font=f, fill=(230, 232, 236, 255))
    return im


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--self-name", default="ONYX ONE")
    ap.add_argument("--self-sub", default="Cloud gaming")
    ap.add_argument("--other-name", default="ONYX")
    ap.add_argument("--other-sub", default="TV")
    ap.add_argument("--self-logo")
    ap.add_argument("--other-logo")
    ap.add_argument("--display-font")
    ap.add_argument("--mono-font")
    ap.add_argument("--accent", default="#7c5cff")
    ap.add_argument("--font-height", type=int, default=28)
    ap.add_argument("--out", default=os.path.join(here, "..", "files/usr/share/onyx-bootmenu/theme"))
    a = ap.parse_args()

    display = find_font([a.display_font,
                         "/usr/share/fonts/opentype/inter/InterDisplay-SemiBold.otf",
                         "/usr/share/fonts/inter/InterDisplay-SemiBold.otf",
                         "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
                         "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"])
    mono = find_font([a.mono_font,
                      "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf",
                      "/usr/share/fonts/TTF/DejaVuSansMono-Bold.ttf"])
    accent = hex_rgb(a.accent)
    os.makedirs(a.out, exist_ok=True)

    tile(a.self_name, a.self_sub, display, accent, a.self_logo, highlight_word="ONE").save(os.path.join(a.out, "self.png"))
    tile(a.other_name, a.other_sub, display, accent, a.other_logo).save(os.path.join(a.out, "other.png"))
    selection(TILE, accent, 36).save(os.path.join(a.out, "selection_big.png"))
    selection(64, accent, 12).save(os.path.join(a.out, "selection_small.png"))
    background(accent).save(os.path.join(a.out, "background.png"), optimize=True)
    bitmap_font(mono, a.font_height).save(os.path.join(a.out, "font.png"))

    # Preview of the whole screen (not installed; handy for README / review)
    prev = background(accent).convert("RGBA")
    s = Image.open(os.path.join(a.out, "self.png"))
    o = Image.open(os.path.join(a.out, "other.png"))
    sel = Image.open(os.path.join(a.out, "selection_big.png"))
    gap, y = 80, 1080 // 2 - TILE // 2 - 60
    x1 = 1920 // 2 - TILE - gap // 2
    x2 = 1920 // 2 + gap // 2
    prev.alpha_composite(sel, (x1, y))
    prev.alpha_composite(s, (x1, y))
    prev.alpha_composite(o, (x2, y))
    fnt = ImageFont.truetype(mono, 24)
    msg = "Automatic boot in 5 seconds..."
    dd = ImageDraw.Draw(prev)
    dd.text(((1920 - dd.textlength(msg, font=fnt)) / 2, y + TILE + 70), msg, font=fnt, fill=MUTED)
    docs = os.path.join(here, "..", "docs")
    os.makedirs(docs, exist_ok=True)
    prev.convert("RGB").save(os.path.join(docs, "boot-menu-preview.png"))
    print("theme written to", os.path.abspath(a.out))


if __name__ == "__main__":
    main()

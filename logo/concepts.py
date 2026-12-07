#!/usr/bin/env python3
"""Draws alternative Grablin icon concepts into logo/concepts/ and a contact sheet.
Run from the project folder:  python3 logo/concepts.py"""
import os, sys
sys.path.insert(0, "logo")
from PIL import Image, ImageDraw, ImageFont
from make_icon import S, K, rounded_gradient, ImageFilter

WHITE = (255, 255, 255, 255)

def base(top, bottom):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([int(v * K) for v in (100, 118, 924, 942)], int(185 * K), fill=(0, 0, 0, 90))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(int(14 * K))))
    g, m, pos = rounded_gradient((100, 100, 924, 924), 185, top, bottom)
    img.paste(g, pos, m)
    return img, ImageDraw.Draw(img), m, pos

def ell(d, cx, cy, rx, ry, fill):
    d.ellipse([(cx - rx) * K, (cy - ry) * K, (cx + rx) * K, (cy + ry) * K], fill=fill)

def corners(d, color, t=46, l=150, m=205):
    t, l, m = t * K, l * K, m * K
    lo, hi = m, S - m
    for (cx, cy, sx, sy) in ((lo, lo, 1, 1), (hi, lo, -1, 1), (lo, hi, 1, -1), (hi, hi, -1, -1)):
        d.line([(cx + sx * l, cy), (cx, cy), (cx, cy + sy * l)], fill=color, width=int(t), joint="curve")
        for p in ((cx + sx * l, cy), (cx, cy + sy * l), (cx, cy)):
            d.ellipse([p[0] - t / 2, p[1] - t / 2, p[0] + t / 2, p[1] + t / 2], fill=color)

def a_blob():
    # a friendly green blob creature, no frame
    img, d, m, pos = base((120, 120, 255), (70, 50, 200))
    d.rounded_rectangle([int(v * K) for v in (232, 300, 792, 800)], int(230 * K), fill=(130, 240, 150, 255))
    d.ellipse([280 * K, 220 * K, 450 * K, 390 * K], fill=(130, 240, 150, 255))
    d.ellipse([574 * K, 220 * K, 744 * K, 390 * K], fill=(130, 240, 150, 255))
    for cx in (390, 634):
        ell(d, cx, 520, 72, 92, WHITE); ell(d, cx + 10, 535, 36, 48, (20, 40, 30, 255))
    d.arc([420 * K, 560 * K, 604 * K, 720 * K], 20, 160, fill=(20, 40, 30, 255), width=int(24 * K))
    return img

def b_peek():
    # dark tile, two eyes peeking over the bottom edge, small corners above
    img, d, m, pos = base((52, 52, 62), (22, 22, 28))
    corners(d, (255, 255, 255, 70), t=34, l=110, m=215)
    for cx in (402, 622):
        ell(d, cx, 560, 92, 118, (120, 235, 140, 255))
        ell(d, cx + 14, 570, 40, 56, (12, 30, 20, 255))
        ell(d, cx - 20, 530, 16, 20, WHITE)
    d.rectangle([100 * K, 660 * K, 924 * K, 924 * K], fill=(0, 0, 0, 0))
    # cover with the tile colour to hide the lower half of eyes
    cover = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(cover).rectangle([100 * K, 655 * K, 924 * K, 924 * K], fill=(255, 255, 255, 255))
    g, mm, p = rounded_gradient((100, 655, 924, 924), 0, (30, 30, 38), (22, 22, 28))
    clip = Image.new("L", (S, S), 0); clip.paste(m, pos)
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0)); layer.paste(g, (p[0], p[1]))
    inner = Image.new("L", (S, S), 0); ImageDraw.Draw(inner).rectangle([100 * K, 655 * K, 924 * K, 924 * K], fill=255)
    from PIL import ImageChops
    layer.putalpha(ImageChops.multiply(clip, inner))
    img.alpha_composite(layer)
    return img

def c_lens():
    # one big eye as camera lens inside the capture frame
    img, d, m, pos = base((60, 220, 140), (20, 140, 90))
    corners(d, WHITE)
    ell(d, 512, 512, 190, 190, WHITE)
    ell(d, 512, 512, 128, 128, (18, 55, 40, 255))
    ell(d, 512, 512, 70, 70, (6, 20, 14, 255))
    ell(d, 470, 470, 26, 26, WHITE)
    return img

def d_neon():
    # dark tile, glowing green eyes inside bright corners
    img, d, m, pos = base((30, 34, 44), (12, 14, 20))
    corners(d, (90, 240, 140, 255))
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
    for cx in (402, 622):
        ell(gd, cx, 512, 86, 118, (90, 240, 140, 200))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(int(40 * K))))
    d = ImageDraw.Draw(img)
    for cx in (402, 622):
        ell(d, cx, 512, 66, 98, (150, 255, 180, 255))
    return img

def e_g():
    # a G made from one capture corner pair, with one eye dot
    img, d, m, pos = base((255, 170, 70), (240, 90, 60))
    t = 64 * K
    d.arc([230 * K, 230 * K, 794 * K, 794 * K], 40, 320, fill=WHITE, width=int(t))
    d.line([(512 * K, 540 * K), (770 * K, 540 * K)], fill=WHITE, width=int(t))
    ell(d, 512, 400, 56, 56, WHITE)
    return img

def f_ghost():
    # round blob with eyes in a thin viewfinder, mint on dark teal
    img, d, m, pos = base((40, 110, 120), (14, 56, 70))
    corners(d, (170, 255, 230, 255), t=40, l=130)
    d.rounded_rectangle([int(v * K) for v in (300, 330, 724, 720)], int(190 * K), fill=(170, 255, 230, 255))
    for cx in (420, 604):
        ell(d, cx, 480, 40, 58, (14, 56, 70, 255))
    d.arc([440 * K, 520 * K, 584 * K, 620 * K], 20, 160, fill=(14, 56, 70, 255), width=int(18 * K))
    return img

CONCEPTS = [("A Blob", a_blob), ("B Peek", b_peek), ("C Lens", c_lens), ("D Neon", d_neon), ("E G", e_g), ("F Mint", f_ghost)]

if __name__ == "__main__":
    os.makedirs("logo/concepts", exist_ok=True)
    sheet = Image.new("RGB", (3 * 360, 2 * 400), (30, 30, 34))
    font = ImageFont.load_default()
    for i, (name, fn) in enumerate(CONCEPTS):
        im = fn().resize((1024, 1024), Image.LANCZOS)
        im.save(f"logo/concepts/{name[0]}.png")
        small = im.resize((320, 320), Image.LANCZOS)
        x, y = (i % 3) * 360 + 20, (i // 3) * 400 + 20
        sheet.paste(small, (x, y), small)
        ImageDraw.Draw(sheet).text((x + 100, y + 335), name, fill=(235, 235, 235), font=font)
    sheet.save("logo/concepts/sheet.png")
    print("ok")

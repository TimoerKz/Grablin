import sys
sys.path.insert(0, "logo")
from PIL import Image, ImageDraw, ImageFilter
from concepts import base, corners, ell, S, K, WHITE
from make_icon import icns

def variant(eye, glow, corner=WHITE, top=(255, 170, 70), bottom=(240, 90, 60), cdim=None):
    img, d, m, pos = base(top, bottom)
    corners(d, corner)
    g = Image.new("RGBA", (S, S), (0, 0, 0, 0)); gd = ImageDraw.Draw(g)
    for cx in (402, 622):
        ell(gd, cx, 512, 86, 118, glow)
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(int(40 * K))))
    d = ImageDraw.Draw(img)
    for cx in (402, 622):
        ell(d, cx, 512, 66, 98, eye)
    return img

def draw():
    return variant((255, 255, 255, 255), (255, 240, 200, 230))

if __name__ == "__main__":
    vs = [("1", variant((255, 255, 255, 255), (255, 240, 200, 230))),
          ("2", variant((40, 20, 20, 255), (255, 255, 255, 160))),
          ("3", variant((255, 250, 205, 255), (255, 255, 255, 255), top=(255, 150, 60), bottom=(225, 70, 70)))]
    sheet = Image.new("RGB", (3 * 360, 360), (30, 30, 34))
    for i, (n, im) in enumerate(vs):
        im = im.resize((1024, 1024), Image.LANCZOS)
        im.save(f"logo/concepts/orange{n}.png")
        s = im.resize((320, 320), Image.LANCZOS); sheet.paste(s, (i * 360 + 20, 20), s)
    sheet.save("logo/concepts/orange_sheet.png")

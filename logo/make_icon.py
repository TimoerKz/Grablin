#!/usr/bin/env python3
"""Draws the Grablin app icon (capture corners with two eyes) and writes Grablin.icns.
Needs Pillow:  pip3 install pillow
Run from the project folder:  python3 logo/make_icon.py
"""
import io, struct
from PIL import Image, ImageDraw, ImageFilter

S = 4096                       # work at 4x, scale down at the end
K = S / 1024

def rounded_gradient(box, radius, top, bottom):
    x0, y0, x1, y1 = [int(v * K) for v in box]
    grad = Image.new("RGB", (1, y1 - y0))
    for y in range(y1 - y0):
        t = y / max(1, y1 - y0 - 1)
        grad.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    grad = grad.resize((x1 - x0, y1 - y0))
    mask = Image.new("L", (x1 - x0, y1 - y0), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, x1 - x0 - 1, y1 - y0 - 1), int(radius * K), fill=255)
    return grad, mask, (x0, y0)

def draw():
    # orange tile, white capture corners, two dark eyes with a soft glow (see logo/orange.py)
    from orange import variant
    return variant((40, 20, 20, 255), (255, 255, 255, 160))

def icns(master):
    entries = []
    for kind, px in (("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128), ("ic08", 256), ("ic09", 512), ("ic10", 1024),
                     ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512)):
        buf = io.BytesIO()
        master.resize((px, px), Image.LANCZOS).save(buf, "PNG")
        entries.append((kind, buf.getvalue()))
    body = b"".join(k.encode() + struct.pack(">I", len(data) + 8) + data for k, data in entries)
    return b"icns" + struct.pack(">I", len(body) + 8) + body

if __name__ == "__main__":
    master = draw().resize((1024, 1024), Image.LANCZOS)
    master.save("logo/Grablin-1024.png")
    open("Grablin.icns", "wb").write(icns(master))
    print("wrote Grablin.icns and logo/Grablin-1024.png")

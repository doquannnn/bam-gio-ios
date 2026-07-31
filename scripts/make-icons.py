from PIL import Image, ImageDraw
import math, pathlib

OUT = pathlib.Path(__file__).resolve().parent.parent / "public"
OUT.mkdir(exist_ok=True)

S = 2048  # vẽ lớn rồi thu nhỏ để mượt (anti-alias)
BG_IN = (18, 23, 31)
BG_OUT = (10, 12, 16)
GREEN = (52, 211, 153)
RING_BG = (255, 255, 255, 22)


def radial_bg(size):
    img = Image.new("RGB", (size, size), BG_OUT)
    px = img.load()
    c = size / 2
    maxd = c * 1.25
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - c, y - c * 0.78) / maxd
            d = min(1.0, d)
            t = d ** 1.15
            px[x, y] = (
                int(BG_IN[0] + (BG_OUT[0] - BG_IN[0]) * t),
                int(BG_IN[1] + (BG_OUT[1] - BG_IN[1]) * t),
                int(BG_IN[2] + (BG_OUT[2] - BG_IN[2]) * t),
            )
    return img


def dumbbell(d, cx, cy, scale, color):
    """Tạ tay đơn giản, cân đối."""
    bar_w = 300 * scale
    bar_h = 74 * scale
    plate_w = 92 * scale
    plate_h = 210 * scale
    cap_w = 46 * scale
    cap_h = 122 * scale
    r = 26 * scale
    # thanh giữa
    d.rounded_rectangle([cx - bar_w / 2, cy - bar_h / 2, cx + bar_w / 2, cy + bar_h / 2],
                        radius=bar_h / 2, fill=color)
    for sgn in (-1, 1):
        x = cx + sgn * (bar_w / 2 + plate_w / 2 - 6 * scale)
        d.rounded_rectangle([x - plate_w / 2, cy - plate_h / 2, x + plate_w / 2, cy + plate_h / 2],
                            radius=r, fill=color)
        x2 = cx + sgn * (bar_w / 2 + plate_w + cap_w / 2 + 8 * scale)
        d.rounded_rectangle([x2 - cap_w / 2, cy - cap_h / 2, x2 + cap_w / 2, cy + cap_h / 2],
                            radius=cap_w / 2, fill=color)


def build(inset_ratio, out_size, filename, transparent_bg=False):
    """inset_ratio: phần trăm bán kính dùng cho hình (maskable cần nhỏ hơn)."""
    path = OUT / filename
    if transparent_bg:
        base = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    else:
        base = radial_bg(S).convert("RGBA")

    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    cx = cy = S / 2
    R = S * 0.5 * inset_ratio          # bán kính vòng tiến độ
    w = S * 0.055                      # độ dày vòng

    box = [cx - R, cy - R, cx + R, cy + R]
    # vòng nền
    d.arc(box, 0, 360, fill=RING_BG, width=int(w))
    # cung tiến độ ~74%, bắt đầu từ đỉnh
    d.arc(box, -90, -90 + 268, fill=GREEN + (255,), width=int(w))
    # đầu cung tròn
    for ang in (-90, -90 + 268):
        a = math.radians(ang)
        ex, ey = cx + R * math.cos(a), cy + R * math.sin(a)
        d.ellipse([ex - w / 2, ey - w / 2, ex + w / 2, ey + w / 2], fill=GREEN + (255,))

    dumbbell(d, cx, cy, S / 2048 * inset_ratio * 1.02, (250, 250, 250, 255))

    base.alpha_composite(layer)
    img = base.resize((out_size, out_size), Image.LANCZOS)
    if transparent_bg:
        img.save(path)
    else:
        img.convert("RGB").save(path)
    print("wrote", path, out_size)


build(0.78, 180, "icon-180.png")
build(0.78, 192, "icon-192.png")
build(0.78, 512, "icon-512.png")
build(0.58, 512, "icon-maskable-512.png")   # thu nhỏ để lọt safe-zone khi bị crop
build(0.78, 32, "favicon-32.png")

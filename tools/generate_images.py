"""Генератори расмҳои маҳсулот барои SHUMAN.

Расмҳои либосро (футболка, курта, шим, куртка, худи, свитер, кепка)
бо рангҳои гуногун месозад ва дар src/assets/products/ нигоҳ медорад.

Истифода:  python tools/generate_images.py
Баъдтар метавонед ба ҷои ин расмҳо аксҳои воқеии маҳсулотро гузоред
(ҳамон номи файлро истифода баред).
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "src" / "assets" / "products"
S = 2  # supersampling
SIZE = 800

COLORS = {
    "black": "#1d1d1f",
    "white": "#f2f1ec",
    "green": "#1f4d36",
    "beige": "#cbb593",
    "navy": "#1f2a44",
    "grey": "#8a8d91",
    "brown": "#6b4a33",
    "olive": "#5d6342",
    "burgundy": "#6e2433",
}

BG = (240, 236, 226)


def hex2rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def shade(c, f):
    if f < 1:
        return tuple(max(0, int(v * f)) for v in c)
    return tuple(min(255, int(v + (255 - v) * (f - 1))) for v in c)


def P(points):
    k = SIZE * S / 1000
    return [(x * k, y * k) for x, y in points]


def B(box):
    k = SIZE * S / 1000
    return [v * k for v in box]


def W(w):
    return max(1, int(w * SIZE * S / 1000))


# --- garments --------------------------------------------------------------

def tshirt(d, c):
    dk, dk2 = shade(c, 0.82), shade(c, 0.7)
    d.polygon(P([(300, 230), (410, 185), (590, 185), (700, 230), (830, 380), (740, 450),
                 (680, 405), (680, 820), (320, 820), (320, 405), (260, 450), (170, 380)]), fill=c)
    d.polygon(P([(170, 380), (260, 450), (275, 430), (190, 362)]), fill=dk)
    d.polygon(P([(830, 380), (740, 450), (725, 430), (810, 362)]), fill=dk)
    d.ellipse(B([425, 160, 575, 255]), fill=dk2)
    d.arc(B([418, 150, 582, 265]), 0, 180, fill=dk, width=W(14))
    d.line(P([(320, 800), (680, 800)]), fill=dk, width=W(4))


def long_body(d, c, neck=True):
    dk = shade(c, 0.82)
    d.polygon(P([(300, 240), (410, 200), (590, 200), (700, 240), (800, 420), (850, 790),
                 (770, 805), (700, 480), (690, 840), (310, 840), (300, 480), (230, 805),
                 (150, 790), (200, 420)]), fill=c)
    # cuffs + hem
    d.polygon(P([(150, 790), (230, 805), (225, 840), (148, 826)]), fill=dk)
    d.polygon(P([(850, 790), (770, 805), (775, 840), (852, 826)]), fill=dk)
    d.rectangle(B([310, 810, 690, 850]), fill=dk)
    for x in range(330, 690, 22):
        d.line(P([(x, 812), (x, 848)]), fill=shade(c, 0.72), width=W(2))
    d.line(P([(300, 480), (310, 300)]), fill=dk, width=W(3))
    d.line(P([(700, 480), (690, 300)]), fill=dk, width=W(3))
    if neck:
        d.ellipse(B([425, 170, 575, 265]), fill=shade(c, 0.68))
        d.arc(B([418, 160, 582, 275]), 0, 180, fill=dk, width=W(16))


def sweater(d, c):
    long_body(d, c)
    dk = shade(c, 0.86)
    for y in range(330, 780, 60):  # knit texture
        d.line(P([(330, y), (670, y)]), fill=dk, width=W(2))


def hoodie(d, c):
    dk, dk2 = shade(c, 0.8), shade(c, 0.62)
    d.ellipse(B([375, 100, 625, 330]), fill=dk)
    long_body(d, c, neck=False)
    d.ellipse(B([432, 165, 568, 300]), fill=dk2)
    d.polygon(P([(380, 610), (620, 610), (655, 765), (345, 765)]), fill=shade(c, 0.9))
    d.line(P([(380, 610), (345, 765)]), fill=dk, width=W(4))
    d.line(P([(620, 610), (655, 765)]), fill=dk, width=W(4))
    d.line(P([(470, 290), (465, 430)]), fill=shade(c, 1.35), width=W(7))
    d.line(P([(530, 290), (535, 430)]), fill=shade(c, 1.35), width=W(7))


def shirt(d, c):
    long_body(d, c, neck=False)
    dk = shade(c, 0.78)
    light = shade(c, 1.12)
    d.polygon(P([(410, 200), (500, 300), (430, 300), (385, 230)]), fill=light, outline=dk)
    d.polygon(P([(590, 200), (500, 300), (570, 300), (615, 230)]), fill=light, outline=dk)
    d.line(P([(500, 300), (500, 810)]), fill=dk, width=W(4))
    for y in range(340, 800, 75):
        d.ellipse(B([492, y - 8, 508, y + 8]), fill=shade(c, 0.6))
    d.rectangle(B([560, 360, 640, 440]), outline=dk, width=W(3))


def jacket(d, c):
    long_body(d, c, neck=False)
    dk, dk2 = shade(c, 0.72), shade(c, 0.55)
    d.rectangle(B([405, 175, 595, 235]), fill=dk)
    d.line(P([(500, 235), (500, 840)]), fill=dk2, width=W(8))
    d.line(P([(500, 235), (500, 840)]), fill=(200, 196, 186), width=W(2))
    d.line(P([(360, 600), (420, 700)]), fill=dk2, width=W(6))
    d.line(P([(640, 600), (580, 700)]), fill=dk2, width=W(6))
    d.line(P([(330, 380), (450, 380)]), fill=dk, width=W(3))
    d.line(P([(550, 380), (670, 380)]), fill=dk, width=W(3))


def pants(d, c):
    dk, dk2 = shade(c, 0.8), shade(c, 0.65)
    d.polygon(P([(355, 200), (645, 200), (680, 870), (530, 870), (500, 360),
                 (470, 870), (320, 870)]), fill=c)
    d.rectangle(B([352, 150, 648, 205]), fill=dk)
    for x in (400, 480, 560, 620):
        d.rectangle(B([x, 145, x + 12, 210]), fill=dk2)
    d.line(P([(500, 205), (500, 340)]), fill=dk2, width=W(4))
    d.arc(B([300, 160, 440, 330]), 300, 30, fill=dk2, width=W(4))
    d.arc(B([560, 160, 700, 330]), 150, 240, fill=dk2, width=W(4))
    d.line(P([(400, 400), (395, 860)]), fill=dk, width=W(2))
    d.line(P([(600, 400), (605, 860)]), fill=dk, width=W(2))
    d.rectangle(B([320, 845, 470, 870]), fill=dk)
    d.rectangle(B([530, 845, 680, 870]), fill=dk)


def cap(d, c):
    dk, dk2 = shade(c, 0.78), shade(c, 0.6)
    d.ellipse(B([540, 520, 860, 610]), fill=dk2)
    d.pieslice(B([250, 300, 700, 750]), 180, 360, fill=c)
    d.rectangle(B([250, 520, 700, 560]), fill=dk)
    for a in (400, 475, 550):
        d.line(P([(475, 300), (a, 525)]), fill=dk, width=W(3))
    d.ellipse(B([460, 290, 490, 315]), fill=dk2)


GARMENTS = {
    "tshirt": tshirt,
    "hoodie": hoodie,
    "sweater": sweater,
    "shirt": shirt,
    "jacket": jacket,
    "pants": pants,
    "cap": cap,
}


def render(garment, color_key):
    big = SIZE * S
    img = Image.new("RGB", (big, big), BG)
    # soft floor shadow
    sh = Image.new("L", (big, big), 0)
    ImageDraw.Draw(sh).ellipse(B([230, 860, 770, 930]), fill=90)
    sh = sh.filter(ImageFilter.GaussianBlur(W(25)))
    img.paste(shade(BG, 0.82), (0, 0), sh)

    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    GARMENTS[garment](ImageDraw.Draw(layer), hex2rgb(COLORS[color_key]))
    # lighting: soft light from top-left
    light = Image.linear_gradient("L").rotate(35, expand=False).resize((big, big))
    alpha = layer.getchannel("A")
    hi = Image.new("RGBA", (big, big), (255, 255, 255, 0))
    hi.putalpha(Image.eval(light, lambda v: int((255 - v) * 0.10)))
    lo = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    lo.putalpha(Image.eval(light, lambda v: int(v * 0.16)))
    lit = Image.alpha_composite(Image.alpha_composite(layer, hi), lo)
    lit.putalpha(alpha)
    img.paste(lit, (0, 0), lit)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    from shop.data import PRODUCTS  # noqa: E402

    needed = sorted({(p["garment"], c) for p in PRODUCTS for c in p["colors"]})
    OUT.mkdir(parents=True, exist_ok=True)
    for garment, color in needed:
        path = OUT / f"{garment}_{color}.jpg"
        # 600 px — барои телефон кофӣ ва зуд бор мешавад
        render(garment, color).resize((600, 600)).save(path, quality=82, optimize=True, progressive=True)
        print("✓", path.name)


if __name__ == "__main__":
    import sys

    sys.path.insert(0, str(ROOT / "src"))
    main()

"""Расмҳои баннерҳои SHUMAN (ҷашнҳо, фаслҳо, тахфифҳо) — ҳамаашон бо код кашида мешаванд.

Иҷро: python tools/banner_art.py  →  flutter_app/assets/banners/<id>.jpg (1200×750)

Композитсия (мисли баннерҳои мағозаҳои люкс): тарафи чап ором ва торик — барои матн (матнро барнома
менависад, бо се забон); тарафи рост — тасвири ҷашн бо нур, соя ва нақшҳои сӯзанӣ (офтоб, гули лола,
анор), дар болои ҳама — донаи нарми плёнка.
"""
import math
import os
import random
import sys

import cairocffi as cairo
from PIL import Image, ImageChops, ImageFilter

W, H = 1200, 750
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "flutter_app", "assets", "banners")


# ----------------------------------------------------------------- асосҳо
def hexrgb(h, a=1.0):
    h = h.lstrip("#")
    return (int(h[0:2], 16) / 255, int(h[2:4], 16) / 255, int(h[4:6], 16) / 255, a)


def new_layer():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    c = cairo.Context(s)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return s, c


def to_pil(surface):
    surface.flush()
    buf = bytes(surface.get_data())
    # cairo — premultiplied BGRA (little-endian) → PIL RGBA
    return Image.frombuffer("RGBa", (W, H), buf, "raw", "BGRa", 0, 1).convert("RGBA")


def draw(fn):
    """fn(ctx) — қабати нав бо тасвир → PIL RGBA."""
    s, c = new_layer()
    fn(c)
    return to_pil(s)


def glow(layer, radius, strength=1.0, color=None):
    """Нури нарм аз шакли қабат."""
    a = layer.split()[3]
    g = a.filter(ImageFilter.GaussianBlur(radius))
    if strength != 1.0:
        g = g.point(lambda v: min(255, int(v * strength)))
    if color is None:
        base = layer.filter(ImageFilter.GaussianBlur(radius))
        base.putalpha(g)
        return base
    col = Image.new("RGBA", (W, H), tuple(int(x * 255) for x in color[:3]) + (0,))
    col.putalpha(g)
    return col


def shadow(layer, radius=18, dx=0, dy=14, opacity=0.55):
    a = layer.split()[3].filter(ImageFilter.GaussianBlur(radius)).point(lambda v: int(v * opacity))
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sh.putalpha(a)
    return ImageChops.offset(sh, dx, dy)


def over(base, top):
    return Image.alpha_composite(base, top)


def lin(c, x0, y0, x1, y1, stops):
    g = cairo.LinearGradient(x0, y0, x1, y1)
    for off, col in stops:
        g.add_color_stop_rgba(off, *col)
    return g


def rad(c, x, y, r0, r1, stops):
    g = cairo.RadialGradient(x, y, r0, x, y, r1)
    for off, col in stops:
        g.add_color_stop_rgba(off, *col)
    return g


# ----------------------------------------------------------------- замина
def background(c1, c2, glow_at=(0.75, 0.45), glow_col=None, glow_r=520):
    def f(c):
        c.set_source(lin(c, 0, 0, W, H, [(0, hexrgb(c1)), (1, hexrgb(c2))]))
        c.paint()
        if glow_col:
            gx, gy = glow_at[0] * W, glow_at[1] * H
            c.set_source(rad(c, gx, gy, 0, glow_r, [(0, hexrgb(glow_col, 0.55)), (0.55, hexrgb(glow_col, 0.16)),
                                                  (1, hexrgb(glow_col, 0))]))
            c.paint()
    return draw(f)


def rosette(c, x, y, r, petals=8, col=(1, 1, 1, 0.08), width=1.6):
    """Гули сӯзанӣ (офтоб/косагул): ҳалқаҳо ва гулбаргҳо."""
    c.set_line_width(width)
    c.set_source_rgba(*col)
    c.arc(x, y, r, 0, 2 * math.pi)
    c.stroke()
    c.arc(x, y, r * 0.42, 0, 2 * math.pi)
    c.stroke()
    for i in range(petals):
        a = 2 * math.pi * i / petals
        c.save()
        c.translate(x, y)
        c.rotate(a)
        c.move_to(0, -r * 0.45)
        c.curve_to(r * 0.28, -r * 0.62, r * 0.18, -r * 0.92, 0, -r * 0.98)
        c.curve_to(-r * 0.18, -r * 0.92, -r * 0.28, -r * 0.62, 0, -r * 0.45)
        c.stroke()
        c.restore()
    for i in range(petals * 2):
        a = 2 * math.pi * (i + 0.5) / (petals * 2)
        c.arc(x + math.cos(a) * r * 1.12, y + math.sin(a) * r * 1.12, r * 0.04, 0, 2 * math.pi)
        c.fill()


def suzani_pattern(col=(1, 1, 1, 0.06), step=230, r=72, seed=1):
    """Нақши сӯзанӣ дар тамоми замина (хеле нарм)."""
    def f(c):
        for row, y in enumerate(range(-60, H + 120, int(step * 0.86))):
            off = step / 2 if row % 2 else 0
            for x in range(-60, W + 120, step):
                rosette(c, x + off, y, r, col=col)
    return draw(f)


def ikat_pattern(colors, seed=3, alpha=0.07):
    """Нақши атлас/адрас: рахҳои амудии «ларзон»."""
    rnd = random.Random(seed)

    def f(c):
        x = 0
        while x < W:
            w = rnd.choice([18, 26, 34, 48])
            col = hexrgb(rnd.choice(colors), alpha)
            c.set_source_rgba(*col)
            for y in range(0, H, 22):
                j = rnd.uniform(-5, 5)
                c.rectangle(x + j, y, w, 22)
            c.fill()
            x += w + rnd.choice([6, 10, 14])
    return draw(f)


def bokeh(n, col, rmin=4, rmax=26, region=(0.45, 1.0, 0.0, 1.0), seed=7, alpha=(0.08, 0.35)):
    rnd = random.Random(seed)

    def f(c):
        for _ in range(n):
            x = rnd.uniform(region[0] * W, region[1] * W)
            y = rnd.uniform(region[2] * H, region[3] * H)
            r = rnd.uniform(rmin, rmax)
            a = rnd.uniform(*alpha)
            c.set_source(rad(c, x, y, 0, r, [(0, hexrgb(col, a)), (0.7, hexrgb(col, a * 0.6)), (1, hexrgb(col, 0))]))
            c.arc(x, y, r, 0, 2 * math.pi)
            c.fill()
    return draw(f)


def sparkles(n, col="#FFE7B0", region=(0.45, 1.0, 0.05, 0.95), seed=11, smax=12):
    rnd = random.Random(seed)

    def f(c):
        for _ in range(n):
            x = rnd.uniform(region[0] * W, region[1] * W)
            y = rnd.uniform(region[2] * H, region[3] * H)
            s = rnd.uniform(3, smax)
            c.set_source_rgba(*hexrgb(col, rnd.uniform(0.4, 0.95)))
            c.move_to(x, y - s)
            c.curve_to(x + s * 0.12, y - s * 0.12, x + s * 0.12, y - s * 0.12, x + s, y)
            c.curve_to(x + s * 0.12, y + s * 0.12, x + s * 0.12, y + s * 0.12, x, y + s)
            c.curve_to(x - s * 0.12, y + s * 0.12, x - s * 0.12, y + s * 0.12, x - s, y)
            c.curve_to(x - s * 0.12, y - s * 0.12, x - s * 0.12, y - s * 0.12, x, y - s)
            c.fill()
    return draw(f)


def scrim(strength=0.62, until=0.62):
    """Тарафи чап торик — матн ҳамеша хонда мешавад."""
    def f(c):
        c.set_source(lin(c, 0, 0, W * until, 0, [(0, (0.03, 0.025, 0.02, strength)), (0.55, (0.03, 0.025, 0.02, strength * 0.55)),
                                                (1, (0.03, 0.025, 0.02, 0))]))
        c.paint()
        # винетка
        c.set_source(rad(c, W * 0.55, H * 0.5, H * 0.35, W * 0.78, [(0, (0, 0, 0, 0)), (1, (0, 0, 0, 0.45))]))
        c.paint()
    return draw(f)


def grain(img, amount=3.2, seed=5):
    """Донаи нарми плёнка (ҳар пиксел алоҳида) — градиент бе «зинаҳо»."""
    import numpy as np
    rng = np.random.default_rng(seed)
    arr = np.asarray(img.convert("RGB")).astype(np.float32)
    n = rng.normal(0, amount, (H, W, 1)).astype(np.float32)
    return Image.fromarray(np.clip(arr + n, 0, 255).astype(np.uint8), "RGB")


def compose(layers, art_layers=(), shadow_layers=(), glow_layers=()):
    """layers — замина; art_layers — тасвир (бо соя ва нур)."""
    img = layers[0]
    for L in layers[1:]:
        img = over(img, L)
    for L, (rad_, strength, col) in glow_layers:
        img = over(img, glow(L, rad_, strength, col))
    for L in shadow_layers:
        img = over(img, shadow(L))
    for L in art_layers:
        img = over(img, L)
    return img


# ----------------------------------------------------------------- шаклҳо
def petal_path(c, x, y, w, h, rot=0):
    c.save()
    c.translate(x, y)
    c.rotate(rot)
    c.move_to(0, 0)
    c.curve_to(w * 0.9, -h * 0.15, w * 0.7, -h * 0.85, 0, -h)
    c.curve_to(-w * 0.7, -h * 0.85, -w * 0.9, -h * 0.15, 0, 0)
    c.restore()


def tulip(c, x, y, s, col="#D8343A", col2="#8E1420", stem_len=260, lean=0.0):
    """Лола: се гулбарг бо градиент, поя ва барг."""
    # поя
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_source(lin(c, x, y, x, y + stem_len, [(0, hexrgb("#5E8C3A")), (1, hexrgb("#2F5320"))]))
    c.set_line_width(7 * s)
    c.move_to(x, y + 10 * s)
    c.curve_to(x + lean * 60, y + stem_len * 0.4, x - lean * 40, y + stem_len * 0.7, x - lean * 20, y + stem_len)
    c.stroke()
    # барг
    for side in (-1, 1):
        lx = x - lean * 25 + side * 6
        ly = y + stem_len * 0.62
        c.save()
        c.translate(lx, ly)
        c.rotate(side * 0.55 + lean * 0.2)
        c.move_to(0, 0)
        c.curve_to(side * 34 * s, -40 * s, side * 30 * s, -120 * s, side * 6 * s, -170 * s)
        c.curve_to(side * 4 * s, -110 * s, side * 2 * s, -50 * s, 0, 0)
        c.set_source(lin(c, 0, 0, side * 30 * s, -170 * s, [(0, hexrgb("#3E6E2C")), (1, hexrgb("#79A84E"))]))
        c.fill()
        c.restore()
    # гулбаргҳо
    c.save()
    c.translate(x, y)
    c.rotate(lean * 0.25)
    for dx, rot, shade in ((-22, -0.32, 0.85), (22, 0.32, 0.85), (0, 0, 1.0)):
        petal_path(c, dx * s, 18 * s, 44 * s, 118 * s, rot)
        g = lin(c, 0, -110 * s, 0, 20 * s, [(0, hexrgb(col)), (1, hexrgb(col2))])
        c.set_source(g)
        c.fill_preserve()
        c.set_source_rgba(1, 1, 1, 0.10 * shade)
        c.set_line_width(1.5)
        c.stroke()
    # нур дар гулбарг
    c.set_source(rad(c, -8 * s, -60 * s, 0, 40 * s, [(0, (1, 1, 1, 0.25)), (1, (1, 1, 1, 0))]))
    c.arc(-8 * s, -60 * s, 40 * s, 0, 2 * math.pi)
    c.fill()
    c.restore()


def pomegranate(c, x, y, r, cut=False):
    """Анор: тан бо градиент, тоҷ, нур; [cut] — нимкарда бо донаҳо."""
    if not cut:
        c.set_source(rad(c, x - r * 0.35, y - r * 0.4, r * 0.1, r * 1.25,
                         [(0, hexrgb("#F2585A")), (0.45, hexrgb("#B8202D")), (1, hexrgb("#5A0D16"))]))
        c.arc(x, y, r, 0, 2 * math.pi)
        c.fill()
        # тоҷ
        c.move_to(x - r * 0.28, y - r * 0.9)
        for i in range(6):
            a = -math.pi / 2 + (i - 2.5) * 0.28
            tx, ty = x + math.cos(a) * r * 1.28, y + math.sin(a) * r * 1.28
            c.line_to(tx, ty)
            c.line_to(x + (i - 2) * r * 0.11, y - r * 0.98)
        c.line_to(x + r * 0.28, y - r * 0.9)
        c.close_path()
        c.set_source(lin(c, x, y - r * 1.3, x, y - r * 0.8, [(0, hexrgb("#7A1220")), (1, hexrgb("#A41E2C"))]))
        c.fill()
        c.set_source(rad(c, x - r * 0.45, y - r * 0.45, 0, r * 0.5, [(0, (1, 1, 1, 0.35)), (1, (1, 1, 1, 0))]))
        c.arc(x - r * 0.45, y - r * 0.45, r * 0.5, 0, 2 * math.pi)
        c.fill()
    else:
        c.set_source(rad(c, x, y, r * 0.2, r, [(0, hexrgb("#F6E4C8")), (1, hexrgb("#E8C9A0"))]))
        c.arc(x, y, r, 0, 2 * math.pi)
        c.fill()
        c.set_source_rgba(*hexrgb("#9E1A28"))
        c.set_line_width(r * 0.09)
        c.arc(x, y, r * 0.96, 0, 2 * math.pi)
        c.stroke()
        rnd = random.Random(int(x + y))
        for _ in range(int(r * 1.5)):
            a = rnd.uniform(0, 2 * math.pi)
            d = math.sqrt(rnd.uniform(0, 1)) * r * 0.82
            sx, sy = x + math.cos(a) * d, y + math.sin(a) * d
            sr = rnd.uniform(r * 0.05, r * 0.08)
            c.set_source(rad(c, sx - sr * 0.3, sy - sr * 0.3, 0, sr, [(0, hexrgb("#FF6A78")), (1, hexrgb("#A0101F"))]))
            c.arc(sx, sy, sr, 0, 2 * math.pi)
            c.fill()


def leaf(c, x, y, l, rot, col="#C8792A", col2="#7A3B12", vein=True):
    c.save()
    c.translate(x, y)
    c.rotate(rot)
    c.move_to(0, 0)
    c.curve_to(l * 0.35, -l * 0.18, l * 0.75, -l * 0.18, l, 0)
    c.curve_to(l * 0.75, l * 0.18, l * 0.35, l * 0.18, 0, 0)
    c.set_source(lin(c, 0, 0, l, 0, [(0, hexrgb(col2)), (1, hexrgb(col))]))
    c.fill()
    if vein:
        c.set_source_rgba(1, 1, 1, 0.22)
        c.set_line_width(1.6)
        c.move_to(l * 0.05, 0)
        c.line_to(l * 0.95, 0)
        c.stroke()
    c.restore()


def star(c, x, y, r, points=5, inner=0.45, rot=-math.pi / 2):
    for i in range(points * 2):
        rr = r if i % 2 == 0 else r * inner
        a = rot + math.pi * i / points
        (c.move_to if i == 0 else c.line_to)(x + math.cos(a) * rr, y + math.sin(a) * rr)
    c.close_path()


def gold(c, x0, y0, x1, y1):
    return lin(c, x0, y0, x1, y1, [(0, hexrgb("#FFF1C9")), (0.35, hexrgb("#E2B66A")), (0.7, hexrgb("#A87A35")),
                                   (1, hexrgb("#F3D38E"))])


def crescent(c, x, y, r, col=None):
    c.save()
    c.arc(x, y, r, 0, 2 * math.pi)
    c.arc_negative(x + r * 0.38, y - r * 0.18, r * 0.86, 2 * math.pi, 0)
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    c.set_source(col or gold(c, x - r, y - r, x + r, y + r))
    c.fill()
    c.restore()


def lantern(c, x, y, s, light="#FFC46B"):
    """Фонуси шарқӣ: гунбаз, ҷисми шишагин бо нур, ҳалқа."""
    gw, bh = 70 * s, 120 * s
    # занҷир
    c.set_source_rgba(0.85, 0.68, 0.38, 0.9)
    c.set_line_width(2.2 * s)
    c.move_to(x, y - 230 * s)
    c.line_to(x, y - bh / 2 - 44 * s)
    c.stroke()
    c.arc(x, y - bh / 2 - 50 * s, 7 * s, 0, 2 * math.pi)
    c.stroke()
    # нур
    c.set_source(rad(c, x, y, 0, 160 * s, [(0, hexrgb(light, 0.55)), (1, hexrgb(light, 0))]))
    c.arc(x, y, 160 * s, 0, 2 * math.pi)
    c.fill()
    # шиша
    c.move_to(x - gw * 0.5, y - bh * 0.5)
    c.line_to(x + gw * 0.5, y - bh * 0.5)
    c.line_to(x + gw * 0.62, y + bh * 0.25)
    c.line_to(x, y + bh * 0.62)
    c.line_to(x - gw * 0.62, y + bh * 0.25)
    c.close_path()
    c.set_source(rad(c, x, y, 0, gw, [(0, hexrgb("#FFF4CF")), (0.5, hexrgb(light)), (1, hexrgb("#C2752A"))]))
    c.fill_preserve()
    c.set_source(gold(c, x - gw, y, x + gw, y))
    c.set_line_width(3.2 * s)
    c.stroke()
    # нақши тиреза
    c.set_line_width(1.6 * s)
    c.move_to(x, y - bh * 0.5)
    c.line_to(x, y + bh * 0.62)
    c.move_to(x - gw * 0.56, y)
    c.line_to(x + gw * 0.56, y)
    c.stroke()
    # гунбаз
    c.move_to(x - gw * 0.62, y - bh * 0.5)
    c.curve_to(x - gw * 0.5, y - bh * 0.95, x + gw * 0.5, y - bh * 0.95, x + gw * 0.62, y - bh * 0.5)
    c.close_path()
    c.set_source(gold(c, x - gw, y - bh, x + gw, y - bh * 0.5))
    c.fill()
    c.move_to(x, y - bh * 0.86)
    c.line_to(x, y - bh * 0.5 - 48 * s)
    c.stroke()
    # поён
    c.arc(x, y + bh * 0.66, 6 * s, 0, 2 * math.pi)
    c.fill()


def mosque(c, x, y, s, col=(0.05, 0.05, 0.1, 0.92)):
    """Силуэти масҷид: гунбази калон, ду манора."""
    c.set_source_rgba(*col)
    c.rectangle(x - 170 * s, y - 120 * s, 340 * s, 120 * s)
    c.fill()
    c.move_to(x - 120 * s, y - 120 * s)
    c.curve_to(x - 120 * s, y - 250 * s, x + 120 * s, y - 250 * s, x + 120 * s, y - 120 * s)
    c.fill()
    c.move_to(x, y - 300 * s)
    c.line_to(x, y - 222 * s)
    c.set_line_width(4 * s)
    c.stroke()
    for mx in (-215, 215):
        c.rectangle(x + mx * s - 16 * s, y - 330 * s, 32 * s, 330 * s)
        c.fill()
        c.move_to(x + mx * s - 22 * s, y - 330 * s)
        c.line_to(x + mx * s, y - 392 * s)
        c.line_to(x + mx * s + 22 * s, y - 330 * s)
        c.fill()
        c.rectangle(x + mx * s - 24 * s, y - 250 * s, 48 * s, 9 * s)
        c.fill()
    for wx in (-80, -30, 30, 80):
        c.set_source_rgba(1.0, 0.78, 0.42, 0.85)
        c.move_to(x + wx * s - 11 * s, y - 20 * s)
        c.line_to(x + wx * s - 11 * s, y - 62 * s)
        c.curve_to(x + wx * s - 11 * s, y - 78 * s, x + wx * s + 11 * s, y - 78 * s, x + wx * s + 11 * s, y - 62 * s)
        c.line_to(x + wx * s + 11 * s, y - 20 * s)
        c.fill()
        c.set_source_rgba(*col)


def flame(c, x, y, w, h, cols=("#FFF2B3", "#FFB547", "#E8541E", "#8E1A0E")):
    """Аланга: чор қабат бо градиент."""
    for i, (sc, col) in enumerate(zip((1.0, 0.78, 0.55, 0.32), reversed(cols))):
        ww, hh = w * sc, h * (0.95 if i == 0 else sc + 0.05)
        c.move_to(x, y)
        c.curve_to(x - ww * 0.75, y - hh * 0.05, x - ww * 0.55, y - hh * 0.55, x - ww * 0.12, y - hh * 0.78)
        c.curve_to(x - ww * 0.05, y - hh * 0.55, x + ww * 0.2, y - hh * 0.62, x + ww * 0.02, y - hh)
        c.curve_to(x + ww * 0.55, y - hh * 0.7, x + ww * 0.75, y - hh * 0.25, x, y)
        c.set_source(lin(c, x, y, x, y - hh, [(0, hexrgb(col, 0.95)), (1, hexrgb(col, 0.75))]))
        c.fill()


def snowflake(c, x, y, r, col=(1, 1, 1, 0.9), width=2.4):
    c.set_source_rgba(*col)
    c.set_line_width(width)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    for i in range(6):
        a = math.pi / 3 * i
        ex, ey = x + math.cos(a) * r, y + math.sin(a) * r
        c.move_to(x, y)
        c.line_to(ex, ey)
        for k in (0.45, 0.7):
            bx, by = x + math.cos(a) * r * k, y + math.sin(a) * r * k
            for d in (-0.6, 0.6):
                c.move_to(bx, by)
                c.line_to(bx + math.cos(a + d) * r * 0.28, by + math.sin(a + d) * r * 0.28)
    c.stroke()


def mountains(c, base_y, peaks, col_top, col_bottom, snow=True):
    """Кӯҳҳо (Помир) бо барф."""
    c.move_to(0, H)
    c.line_to(0, base_y)
    for px, py in peaks:
        c.line_to(px, py)
    c.line_to(W, base_y)
    c.line_to(W, H)
    c.close_path()
    c.set_source(lin(c, 0, min(p[1] for p in peaks), 0, H, [(0, hexrgb(col_top)), (1, hexrgb(col_bottom))]))
    c.fill()
    if snow:
        for i in range(1, len(peaks) - 1):
            px, py = peaks[i]
            if peaks[i - 1][1] > py and peaks[i + 1][1] > py:
                l, r = peaks[i - 1], peaks[i + 1]
                t = 0.22
                c.move_to(px, py)
                c.line_to(px + (l[0] - px) * t, py + (l[1] - py) * t)
                c.line_to(px + (l[0] - px) * t * 0.55, py + (l[1] - py) * t * 0.9)
                c.line_to(px, py + (l[1] - py) * t * 0.7)
                c.line_to(px + (r[0] - px) * t * 0.6, py + (r[1] - py) * t * 0.95)
                c.line_to(px + (r[0] - px) * t, py + (r[1] - py) * t)
                c.close_path()
                c.set_source_rgba(0.97, 0.97, 1, 0.92)
                c.fill()


def gift_box(c, x, y, s, box="#7A1E2B", box2="#3E0D15"):
    bw, bh = 220 * s, 170 * s
    c.rectangle(x - bw / 2, y - bh, bw, bh)
    c.set_source(lin(c, x - bw / 2, 0, x + bw / 2, 0, [(0, hexrgb(box2)), (0.5, hexrgb(box)), (1, hexrgb(box2))]))
    c.fill()
    c.rectangle(x - bw * 0.56, y - bh - 44 * s, bw * 1.12, 48 * s)
    c.set_source(lin(c, x - bw / 2, 0, x + bw / 2, 0, [(0, hexrgb(box)), (0.5, hexrgb("#9B2A3A")), (1, hexrgb(box))]))
    c.fill()
    g = gold(c, x - 20 * s, y - bh, x + 20 * s, y)
    c.set_source(g)
    c.rectangle(x - 16 * s, y - bh - 44 * s, 32 * s, bh + 44 * s)
    c.fill()
    c.set_source(gold(c, x - bw / 2, y - bh - 20 * s, x + bw / 2, y - bh - 20 * s))
    c.rectangle(x - bw * 0.56, y - bh - 26 * s, bw * 1.12, 16 * s)
    c.fill()
    # гиреҳ
    for side in (-1, 1):
        c.move_to(x, y - bh - 46 * s)
        c.curve_to(x + side * 110 * s, y - bh - 150 * s, x + side * 140 * s, y - bh - 40 * s, x, y - bh - 46 * s)
        c.set_source(gold(c, x, y - bh - 140 * s, x + side * 120 * s, y - bh))
        c.fill()
        c.move_to(x, y - bh - 46 * s)
        c.curve_to(x + side * 40 * s, y - bh - 20 * s, x + side * 70 * s, y - bh + 30 * s, x + side * 60 * s, y - bh + 60 * s)
        c.set_line_width(14 * s)
        c.set_source(gold(c, x, y - bh, x + side * 60 * s, y - bh + 60 * s))
        c.stroke()
    c.arc(x, y - bh - 46 * s, 20 * s, 0, 2 * math.pi)
    c.set_source(gold(c, x - 20 * s, y - bh - 66 * s, x + 20 * s, y - bh - 26 * s))
    c.fill()


def shopping_bag(c, x, y, s, col="#C9A063", col2="#8A6431", rot=0.0):
    c.save()
    c.translate(x, y)
    c.rotate(rot)
    bw, bh = 200 * s, 230 * s
    c.move_to(-bw / 2, -bh)
    c.line_to(bw / 2, -bh)
    c.line_to(bw / 2 + 10 * s, 0)
    c.line_to(-bw / 2 - 10 * s, 0)
    c.close_path()
    c.set_source(lin(c, -bw / 2, 0, bw / 2, 0, [(0, hexrgb(col2)), (0.6, hexrgb(col)), (1, hexrgb(col2))]))
    c.fill()
    c.set_line_width(11 * s)
    c.set_source_rgba(0.15, 0.1, 0.06, 0.9)
    c.arc(0, -bh, 52 * s, math.pi, 2 * math.pi)
    c.stroke()
    c.set_source_rgba(1, 1, 1, 0.12)
    c.rectangle(-bw / 2, -bh, bw, 18 * s)
    c.fill()
    c.restore()


def price_tag(c, x, y, s, rot=-0.25, col="#E9C98B"):
    c.save()
    c.translate(x, y)
    c.rotate(rot)
    tw, th = 260 * s, 140 * s
    c.move_to(-tw / 2, -th / 2)
    c.line_to(tw / 2 - 40 * s, -th / 2)
    c.line_to(tw / 2, 0)
    c.line_to(tw / 2 - 40 * s, th / 2)
    c.line_to(-tw / 2, th / 2)
    c.close_path()
    c.set_source(gold(c, -tw / 2, -th / 2, tw / 2, th / 2))
    c.fill()
    c.arc(tw / 2 - 44 * s, 0, 12 * s, 0, 2 * math.pi)
    c.set_source_rgba(0.1, 0.06, 0.04, 0.9)
    c.fill()
    # %
    c.set_source_rgba(0.25, 0.08, 0.06, 0.95)
    c.set_line_width(14 * s)
    c.move_to(-50 * s, 44 * s)
    c.line_to(30 * s, -44 * s)
    c.stroke()
    for px, py in ((-52 * s, -26 * s), (32 * s, 26 * s)):
        c.arc(px, py, 20 * s, 0, 2 * math.pi)
        c.set_line_width(11 * s)
        c.stroke()
    c.restore()


def hanger_with_jacket(c, x, y, s, col="#2A2F3A", col2="#14171E", lapel="#3A4150"):
    """Овезак бо пиҷак — коллексияи нав."""
    c.set_line_width(6 * s)
    c.set_source(gold(c, x - 140 * s, y, x + 140 * s, y))
    c.arc(x, y - 40 * s, 18 * s, math.pi, 2.2 * math.pi)
    c.stroke()
    c.move_to(x, y - 22 * s)
    c.line_to(x - 150 * s, y + 40 * s)
    c.line_to(x + 150 * s, y + 40 * s)
    c.close_path()
    c.stroke()
    # пиҷак
    c.move_to(x - 150 * s, y + 46 * s)
    c.curve_to(x - 175 * s, y + 160 * s, x - 165 * s, y + 330 * s, x - 150 * s, y + 420 * s)
    c.line_to(x + 150 * s, y + 420 * s)
    c.curve_to(x + 165 * s, y + 330 * s, x + 175 * s, y + 160 * s, x + 150 * s, y + 46 * s)
    c.line_to(x + 40 * s, y + 30 * s)
    c.line_to(x, y + 230 * s)
    c.line_to(x - 40 * s, y + 30 * s)
    c.close_path()
    c.set_source(lin(c, x - 170 * s, 0, x + 170 * s, 0, [(0, hexrgb(col2)), (0.45, hexrgb(col)), (1, hexrgb(col2))]))
    c.fill()
    # камзулча ва ҷома
    c.move_to(x - 40 * s, y + 30 * s)
    c.line_to(x, y + 230 * s)
    c.line_to(x + 40 * s, y + 30 * s)
    c.close_path()
    c.set_source_rgba(*hexrgb("#EDE6DA"))
    c.fill()
    c.move_to(x - 10 * s, y + 60 * s)
    c.line_to(x + 10 * s, y + 60 * s)
    c.line_to(x + 16 * s, y + 200 * s)
    c.line_to(x, y + 225 * s)
    c.line_to(x - 16 * s, y + 200 * s)
    c.close_path()
    c.set_source_rgba(*hexrgb("#8E1E2C"))
    c.fill()
    for side in (-1, 1):
        c.move_to(x + side * 40 * s, y + 30 * s)
        c.line_to(x + side * 78 * s, y + 120 * s)
        c.line_to(x + side * 22 * s, y + 175 * s)
        c.line_to(x + side * 4 * s, y + 228 * s)
        c.close_path()
        c.set_source_rgba(*hexrgb(lapel))
        c.fill()
    for by in (270, 330):
        c.arc(x + 12 * s, y + by * s, 7 * s, 0, 2 * math.pi)
        c.set_source(gold(c, x, y + by * s - 7, x + 20, y + by * s + 7))
        c.fill()
    c.rectangle(x + 70 * s, y + 140 * s, 52 * s, 6 * s)
    c.set_source_rgba(1, 1, 1, 0.12)
    c.fill()


def truck(c, x, y, s, col="#E2B66A"):
    c.set_source(gold(c, x - 200 * s, y - 120 * s, x + 200 * s, y))
    c.rectangle(x - 220 * s, y - 150 * s, 270 * s, 150 * s)
    c.fill()
    c.move_to(x + 60 * s, y - 110 * s)
    c.line_to(x + 150 * s, y - 110 * s)
    c.line_to(x + 200 * s, y - 50 * s)
    c.line_to(x + 200 * s, y)
    c.line_to(x + 60 * s, y)
    c.close_path()
    c.fill()
    c.set_source_rgba(0.08, 0.06, 0.05, 0.85)
    c.move_to(x + 80 * s, y - 95 * s)
    c.line_to(x + 142 * s, y - 95 * s)
    c.line_to(x + 178 * s, y - 55 * s)
    c.line_to(x + 80 * s, y - 55 * s)
    c.close_path()
    c.fill()
    for wx in (-150, 130):
        c.arc(x + wx * s, y + 6 * s, 36 * s, 0, 2 * math.pi)
        c.set_source_rgba(0.08, 0.06, 0.05, 1)
        c.fill()
        c.arc(x + wx * s, y + 6 * s, 15 * s, 0, 2 * math.pi)
        c.set_source(gold(c, x + wx * s - 15, y, x + wx * s + 15, y + 12))
        c.fill()
    # логотипи S дар мошин
    c.set_source_rgba(0.1, 0.07, 0.05, 0.75)
    c.set_line_width(12 * s)
    c.move_to(x - 50 * s, y - 115 * s)
    c.line_to(x - 110 * s, y - 85 * s)
    c.line_to(x - 50 * s, y - 55 * s)
    c.line_to(x - 110 * s, y - 25 * s)
    c.stroke()
    # хатҳои суръат
    c.set_line_width(5 * s)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    for i, ly in enumerate((-120, -80, -40)):
        c.set_source_rgba(1, 0.86, 0.55, 0.55 - i * 0.12)
        c.move_to(x - 260 * s - i * 30 * s, y + ly * s)
        c.line_to(x - 360 * s - i * 50 * s, y + ly * s)
        c.stroke()


def rings(c, x, y, s):
    for dx, rot in ((-55, -0.25), (55, 0.25)):
        c.save()
        c.translate(x + dx * s, y)
        c.rotate(rot)
        c.scale(1, 0.9)
        c.set_line_width(22 * s)
        c.set_source(gold(c, -90 * s, -90 * s, 90 * s, 90 * s))
        c.arc(0, 0, 88 * s, 0, 2 * math.pi)
        c.stroke()
        c.set_line_width(4 * s)
        c.set_source_rgba(1, 1, 1, 0.45)
        c.arc(0, 0, 96 * s, math.pi * 1.1, math.pi * 1.6)
        c.stroke()
        c.restore()
    # алмос
    dx, dy = x - 55 * s - 10 * s, y - 112 * s
    c.move_to(dx - 34 * s, dy)
    c.line_to(dx - 18 * s, dy - 22 * s)
    c.line_to(dx + 18 * s, dy - 22 * s)
    c.line_to(dx + 34 * s, dy)
    c.line_to(dx, dy + 40 * s)
    c.close_path()
    c.set_source(lin(c, dx - 30, dy - 20, dx + 30, dy + 40, [(0, (0.95, 0.98, 1, 1)), (0.5, (0.62, 0.8, 0.95, 1)),
                                                            (1, (0.9, 0.95, 1, 1))]))
    c.fill()


def open_book(c, x, y, s):
    for side in (-1, 1):
        c.move_to(x, y)
        c.curve_to(x + side * 80 * s, y - 40 * s, x + side * 180 * s, y - 30 * s, x + side * 250 * s, y - 10 * s)
        c.line_to(x + side * 250 * s, y + 190 * s)
        c.curve_to(x + side * 180 * s, y + 170 * s, x + side * 80 * s, y + 175 * s, x, y + 210 * s)
        c.close_path()
        c.set_source(lin(c, x, y, x + side * 250 * s, y, [(0, hexrgb("#D9CBB2")), (1, hexrgb("#FBF5EA"))]))
        c.fill()
        c.set_source_rgba(0.45, 0.35, 0.22, 0.45)
        c.set_line_width(2.5 * s)
        for i in range(7):
            ly = y + 25 * s + i * 22 * s
            c.move_to(x + side * 40 * s, ly)
            c.line_to(x + side * 215 * s, ly - 6 * s)
            c.stroke()
    c.set_source(gold(c, x - 260 * s, y + 200 * s, x + 260 * s, y + 230 * s))
    c.move_to(x - 260 * s, y + 195 * s)
    c.curve_to(x - 150 * s, y + 185 * s, x - 60 * s, y + 200 * s, x, y + 228 * s)
    c.curve_to(x + 60 * s, y + 200 * s, x + 150 * s, y + 185 * s, x + 260 * s, y + 195 * s)
    c.line_to(x + 260 * s, y + 212 * s)
    c.curve_to(x + 150 * s, y + 202 * s, x + 60 * s, y + 216 * s, x, y + 244 * s)
    c.curve_to(x - 60 * s, y + 216 * s, x - 150 * s, y + 202 * s, x - 260 * s, y + 212 * s)
    c.close_path()
    c.fill()


def laurel(c, x, y, r, s=1.0, col="#E2B66A"):
    """Гулчанбари дафна (нимдойра)."""
    for side in (-1, 1):
        for i in range(10):
            a = math.pi / 2 + side * (0.35 + i * 0.22)
            lx, ly = x + math.cos(a) * r, y + math.sin(a) * r
            c.save()
            c.translate(lx, ly)
            c.rotate(a + side * 1.25)
            c.move_to(0, 0)
            c.curve_to(14 * s, -8 * s, 30 * s, -8 * s, 42 * s, 0)
            c.curve_to(30 * s, 8 * s, 14 * s, 8 * s, 0, 0)
            c.set_source(gold(c, 0, -8, 42 * s, 8))
            c.fill()
            c.restore()


def tajik_flag(c, x, y, w, h, wave=18):
    """Парчами Тоҷикистон: сурх-сафед-сабз, тоҷ ва 7 ситора (бо мавҷ)."""
    cols = [hexrgb("#CC1D28"), hexrgb("#F7F4EC"), hexrgb("#1E7B36")]
    hh = [h * 2 / 7, h * 3 / 7, h * 2 / 7]
    top = y
    for col, band in zip(cols, hh):
        c.move_to(x, top)
        for i in range(0, 101, 4):
            t = i / 100
            c.line_to(x + w * t, top + math.sin(t * math.pi * 2) * wave * t)
        for i in range(100, -1, -4):
            t = i / 100
            c.line_to(x + w * t, top + band + math.sin(t * math.pi * 2) * wave * t)
        c.close_path()
        c.set_source_rgba(*col)
        c.fill()
        top += band
    # тоҷ ва ситораҳо дар маркази рахи сафед
    cx, cy = x + w * 0.5, y + h * 0.5 + math.sin(0.5 * math.pi * 2) * wave * 0.5
    c.set_source_rgba(0.92, 0.72, 0.2, 1)
    cw = w * 0.07
    c.move_to(cx - cw, cy + cw * 0.45)
    c.line_to(cx - cw, cy - cw * 0.1)
    c.line_to(cx - cw * 0.5, cy + cw * 0.15)
    c.line_to(cx, cy - cw * 0.35)
    c.line_to(cx + cw * 0.5, cy + cw * 0.15)
    c.line_to(cx + cw, cy - cw * 0.1)
    c.line_to(cx + cw, cy + cw * 0.45)
    c.close_path()
    c.fill()
    for i in range(7):
        a = math.pi + math.pi * (i + 0.5) / 7
        star(c, cx + math.cos(a) * cw * 1.7, cy + 0.1 * cw + math.sin(a) * cw * 1.45, cw * 0.18)
        c.fill()
    # сояи мавҷ
    c.set_source(lin(c, x, 0, x + w, 0, [(0, (0, 0, 0, 0)), (0.25, (0, 0, 0, 0.14)), (0.5, (1, 1, 1, 0.06)),
                                         (0.75, (0, 0, 0, 0.14)), (1, (0, 0, 0, 0))]))
    c.rectangle(x, y - wave, w, h + wave * 2)
    c.fill()


def dove(c, x, y, s):
    c.set_source(lin(c, x - 120 * s, y, x + 120 * s, y, [(0, (0.92, 0.93, 0.95, 1)), (1, (1, 1, 1, 1))]))
    c.move_to(x - 120 * s, y + 20 * s)
    c.curve_to(x - 60 * s, y - 10 * s, x + 20 * s, y - 20 * s, x + 80 * s, y - 40 * s)
    c.curve_to(x + 110 * s, y - 50 * s, x + 130 * s, y - 35 * s, x + 140 * s, y - 25 * s)
    c.line_to(x + 160 * s, y - 20 * s)
    c.line_to(x + 135 * s, y - 10 * s)
    c.curve_to(x + 100 * s, y + 30 * s, x + 20 * s, y + 50 * s, x - 60 * s, y + 45 * s)
    c.line_to(x - 140 * s, y + 70 * s)
    c.line_to(x - 110 * s, y + 35 * s)
    c.close_path()
    c.fill()
    c.move_to(x - 10 * s, y - 5 * s)
    c.curve_to(x - 40 * s, y - 120 * s, x + 20 * s, y - 190 * s, x + 90 * s, y - 210 * s)
    c.curve_to(x + 70 * s, y - 140 * s, x + 60 * s, y - 60 * s, x + 40 * s, y - 25 * s)
    c.close_path()
    c.set_source(lin(c, x, y - 200 * s, x, y, [(0, (1, 1, 1, 1)), (1, (0.82, 0.85, 0.9, 1))]))
    c.fill()
    c.arc(x + 118 * s, y - 32 * s, 4 * s, 0, 2 * math.pi)
    c.set_source_rgba(0.1, 0.1, 0.12, 1)
    c.fill()
    # шохаи зайтун
    c.set_source_rgba(0.35, 0.5, 0.22, 1)
    c.set_line_width(4 * s)
    c.move_to(x + 150 * s, y - 18 * s)
    c.curve_to(x + 190 * s, y + 10 * s, x + 220 * s, y + 30 * s, x + 250 * s, y + 40 * s)
    c.stroke()
    for i in range(5):
        t = 0.2 + i * 0.17
        lx, ly = x + 150 * s + 100 * s * t, y - 18 * s + 58 * s * t
        leaf(c, lx, ly, 34 * s, -0.9 if i % 2 else 0.6, "#8DB05A", "#4E6E2C", vein=False)


def carnation(c, x, y, s, col="#D62839"):
    c.set_source_rgba(0.25, 0.42, 0.2, 1)
    c.set_line_width(5 * s)
    c.move_to(x, y)
    c.curve_to(x + 10 * s, y + 120 * s, x - 10 * s, y + 220 * s, x, y + 300 * s)
    c.stroke()
    rnd = random.Random(int(x * 3 + y))
    for i in range(26):
        a = rnd.uniform(-math.pi, 0)
        l = rnd.uniform(30, 58) * s
        c.save()
        c.translate(x, y)
        c.rotate(a + math.pi / 2)
        c.move_to(-10 * s, 0)
        c.line_to(-14 * s, -l)
        for k in range(5):
            c.line_to(-14 * s + k * 7 * s, -l - (6 * s if k % 2 else 0))
        c.line_to(10 * s, 0)
        c.close_path()
        sh = rnd.uniform(0.75, 1.0)
        r_, g_, b_, _ = hexrgb(col)
        c.set_source_rgba(r_ * sh, g_ * sh, b_ * sh, 0.95)
        c.fill()
        c.restore()


def pumpkin(c, x, y, r):
    for dx, sc, sh in ((-0.55, 0.62, 0.78), (0.55, 0.62, 0.78), (-0.28, 0.82, 0.9), (0.28, 0.82, 0.9), (0, 0.95, 1)):
        c.save()
        c.translate(x + dx * r, y)
        c.scale(sc, 1)
        c.arc(0, 0, r * 0.82, 0, 2 * math.pi)
        c.restore()
        c.set_source(rad(c, x + dx * r - r * 0.2, y - r * 0.3, r * 0.1, r, [(0, (1.0 * sh, 0.66 * sh, 0.2 * sh, 1)),
                                                                          (1, (0.65 * sh, 0.28 * sh, 0.04 * sh, 1))]))
        c.fill()
    c.set_source_rgba(0.25, 0.35, 0.15, 1)
    c.move_to(x - 10, y - r * 0.75)
    c.curve_to(x - 14, y - r * 1.1, x + 10, y - r * 1.2, x + 26, y - r * 1.15)
    c.line_to(x + 14, y - r * 0.75)
    c.close_path()
    c.fill()
    # рӯй (нур)
    c.set_source_rgba(1, 0.86, 0.4, 0.95)
    for ex in (-0.32, 0.32):
        c.move_to(x + ex * r - 18, y - r * 0.05)
        c.line_to(x + ex * r, y - r * 0.3)
        c.line_to(x + ex * r + 18, y - r * 0.05)
        c.close_path()
        c.fill()
    c.move_to(x - r * 0.45, y + r * 0.2)
    for i in range(7):
        c.line_to(x - r * 0.45 + i * r * 0.15, y + r * (0.2 if i % 2 == 0 else 0.32))
    c.curve_to(x + r * 0.3, y + r * 0.5, x - r * 0.3, y + r * 0.5, x - r * 0.45, y + r * 0.2)
    c.fill()


def bat(c, x, y, s):
    c.move_to(x, y)
    c.curve_to(x - 20 * s, y - 18 * s, x - 45 * s, y - 20 * s, x - 60 * s, y - 6 * s)
    c.curve_to(x - 48 * s, y - 2 * s, x - 44 * s, y + 6 * s, x - 40 * s, y + 10 * s)
    c.curve_to(x - 30 * s, y + 2 * s, x - 20 * s, y + 4 * s, x - 14 * s, y + 10 * s)
    c.curve_to(x - 8 * s, y + 4 * s, x - 4 * s, y + 2 * s, x, y + 6 * s)
    c.curve_to(x + 4 * s, y + 2 * s, x + 8 * s, y + 4 * s, x + 14 * s, y + 10 * s)
    c.curve_to(x + 20 * s, y + 4 * s, x + 30 * s, y + 2 * s, x + 40 * s, y + 10 * s)
    c.curve_to(x + 44 * s, y + 6 * s, x + 48 * s, y - 2 * s, x + 60 * s, y - 6 * s)
    c.curve_to(x + 45 * s, y - 20 * s, x + 20 * s, y - 18 * s, x, y)
    c.set_source_rgba(0.04, 0.03, 0.05, 0.92)
    c.fill()


def sun(c, x, y, r):
    c.set_source(rad(c, x, y, 0, r * 2.6, [(0, (1, 0.9, 0.55, 0.55)), (1, (1, 0.7, 0.3, 0))]))
    c.arc(x, y, r * 2.6, 0, 2 * math.pi)
    c.fill()
    c.set_source(rad(c, x - r * 0.2, y - r * 0.2, 0, r, [(0, hexrgb("#FFF6D6")), (0.6, hexrgb("#FFD36A")), (1, hexrgb("#F2A33A"))]))
    c.arc(x, y, r, 0, 2 * math.pi)
    c.fill()


def fir_branch(c, x, y, l, rot, col="#2E5B3A"):
    c.save()
    c.translate(x, y)
    c.rotate(rot)
    c.set_source_rgba(0.35, 0.24, 0.14, 1)
    c.set_line_width(5)
    c.move_to(0, 0)
    c.line_to(l, 0)
    c.stroke()
    for i in range(40):
        t = i / 40 * l
        for side in (-1, 1):
            c.move_to(t, 0)
            c.line_to(t + 22, side * 30 * (1 - i / 60))
            c.set_line_width(4)
            c.set_source(lin(c, t, 0, t + 22, side * 30, [(0, hexrgb(col)), (1, hexrgb("#5E9C68"))]))
            c.stroke()
    c.restore()


def ornament_ball(c, x, y, r, col="#B8202D", string_top=None):
    if string_top is not None:
        c.set_source_rgba(0.9, 0.75, 0.45, 0.8)
        c.set_line_width(2)
        c.move_to(x, string_top)
        c.line_to(x, y - r)
        c.stroke()
    c.set_source(rad(c, x - r * 0.35, y - r * 0.35, r * 0.05, r * 1.1,
                     [(0, (1, 1, 1, 0.95)), (0.2, hexrgb(col)), (1, tuple(v * 0.4 for v in hexrgb(col)[:3]) + (1,))]))
    c.arc(x, y, r, 0, 2 * math.pi)
    c.fill()
    c.rectangle(x - r * 0.22, y - r * 1.12, r * 0.44, r * 0.2)
    c.set_source(gold(c, x - r * 0.22, y - r * 1.12, x + r * 0.22, y - r * 0.92))
    c.fill()


def wheat_bowl(c, x, y, s):
    """Сабза (гандуми сабзкарда) дар коса — рамзи Наврӯз."""
    rnd = random.Random(17)
    for i in range(70):
        bx = x + rnd.uniform(-95, 95) * s
        h = rnd.uniform(110, 190) * s
        lean = rnd.uniform(-0.25, 0.25)
        c.move_to(bx, y - 20 * s)
        c.curve_to(bx + lean * 40, y - h * 0.5, bx + lean * 70, y - h * 0.8, bx + lean * 90, y - h)
        c.set_line_width(rnd.uniform(3.5, 6) * s)
        c.set_source(lin(c, bx, y, bx, y - h, [(0, hexrgb("#4C8A2E")), (1, hexrgb("#A6D96A"))]))
        c.stroke()
    # коса
    c.move_to(x - 130 * s, y - 30 * s)
    c.curve_to(x - 120 * s, y + 70 * s, x + 120 * s, y + 70 * s, x + 130 * s, y - 30 * s)
    c.close_path()
    c.set_source(lin(c, x - 130 * s, y, x + 130 * s, y, [(0, hexrgb("#16496E")), (0.5, hexrgb("#2D7FB5")), (1, hexrgb("#123A58"))]))
    c.fill()
    # нақши коса (ислимӣ)
    c.set_source_rgba(1, 1, 1, 0.85)
    c.set_line_width(2.4 * s)
    for i in range(6):
        px = x - 90 * s + i * 36 * s
        c.arc(px, y + 8 * s, 9 * s, 0, 2 * math.pi)
        c.stroke()
    c.set_source(gold(c, x - 130 * s, y - 34 * s, x + 130 * s, y - 24 * s))
    c.rectangle(x - 132 * s, y - 36 * s, 264 * s, 9 * s)
    c.fill()
    # ленти сурх
    c.set_source_rgba(0.78, 0.12, 0.18, 1)
    c.rectangle(x - 116 * s, y - 70 * s, 232 * s, 16 * s)
    c.fill()


def fireworks(c, x, y, r, col="#FFD27A", rays=26, seed=1):
    rnd = random.Random(seed)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    for i in range(rays):
        a = 2 * math.pi * i / rays + rnd.uniform(-0.05, 0.05)
        l = r * rnd.uniform(0.75, 1.0)
        c.set_source(lin(c, x, y, x + math.cos(a) * l, y + math.sin(a) * l, [(0, hexrgb(col, 0)), (1, hexrgb(col, 0.95))]))
        c.set_line_width(rnd.uniform(2, 4))
        c.move_to(x + math.cos(a) * l * 0.25, y + math.sin(a) * l * 0.25)
        c.line_to(x + math.cos(a) * l, y + math.sin(a) * l)
        c.stroke()
        c.arc(x + math.cos(a) * l, y + math.sin(a) * l, 3, 0, 2 * math.pi)
        c.set_source_rgba(*hexrgb("#FFF6E0", 0.95))
        c.fill()


def wave_lines(c, y0, col, n=6, amp=14, gap=26):
    for i in range(n):
        y = y0 + i * gap
        c.move_to(0, y)
        for x in range(0, W + 20, 20):
            c.line_to(x, y + math.sin(x / 70 + i) * amp)
        c.set_source_rgba(*hexrgb(col, 0.5 - i * 0.06))
        c.set_line_width(3)
        c.stroke()


# ----------------------------------------------------------------- баннерҳо
def finish(img, scrim_strength=0.62):
    img = over(img, scrim(scrim_strength))
    return grain(img)


def art_navruz():
    bg = background("#2A1C0C", "#7A4E1A", (0.78, 0.42), "#FFC970", 560)
    pat = suzani_pattern((1, 0.9, 0.7, 0.07))
    motif = draw(lambda c: (
        wheat_bowl(c, 960, 640, 1.05),
        tulip(c, 760, 360, 1.0, "#E23B3F", "#8E1420", 330, -0.25),
        tulip(c, 1110, 320, 1.1, "#F0545A", "#9C1624", 380, 0.3),
        tulip(c, 845, 290, 0.85, "#F7B44A", "#C46A12", 400, -0.05),
    ))
    petals = draw(lambda c: [leaf(c, x, y, l, a, "#F7C9D2", "#E58FA1", vein=False) for x, y, l, a in
                             [(680, 140, 26, 0.4), (1150, 120, 22, -0.7), (1020, 210, 18, 1.2), (720, 520, 20, -0.3),
                              (1170, 470, 24, 0.9), (900, 110, 16, 2.0)]])
    img = compose([bg, pat, bokeh(26, "#FFE3A3", seed=3)], [petals, motif], [motif], [(motif, (28, 0.9, hexrgb("#FFD27A")))])
    return finish(img)


def art_sada():
    bg = background("#140907", "#4A140B", (0.8, 0.62), "#FF7A2E", 520)
    def f(c):
        # ҳезум
        for a in (-0.35, 0.35, -0.1, 0.12):
            c.save()
            c.translate(950, 640)
            c.rotate(a)
            c.rectangle(-150, -16, 300, 32)
            c.set_source(lin(c, -150, 0, 150, 0, [(0, hexrgb("#3A2212")), (0.5, hexrgb("#6B4122")), (1, hexrgb("#2A180C"))]))
            c.fill()
            c.restore()
        flame(c, 950, 640, 250, 520)
        flame(c, 870, 650, 140, 300)
        flame(c, 1040, 650, 150, 330)
    fire = draw(f)
    sparks = sparkles(60, "#FFC266", (0.55, 1.0, 0.0, 0.8), seed=21, smax=7)
    img = compose([bg, suzani_pattern((1, 0.6, 0.3, 0.05)), bokeh(30, "#FF9A3C", seed=5)], [fire, sparks], [],
                  [(fire, (60, 1.4, hexrgb("#FF8A2A")))])
    return finish(img)


def art_mehrgon():
    bg = background("#1E070C", "#5A1420", (0.78, 0.48), "#E04A55", 520)
    def f(c):
        for x, y, l, a, col, col2 in [(700, 560, 120, -0.6, "#D9822B", "#8A3A10"), (1120, 640, 120, -2.4, "#E0A030", "#A05A10"),
                                      (1090, 170, 100, 2.6, "#C9562A", "#7A2410"), (760, 200, 100, 0.4, "#E8B347", "#9A5A12")]:
            leaf(c, x, y, l, a, col, col2)
        pomegranate(c, 900, 400, 140)
        pomegranate(c, 1055, 565, 92, cut=True)
        pomegranate(c, 770, 590, 78)
    m = draw(f)
    img = compose([bg, suzani_pattern((1, 0.75, 0.75, 0.06)), bokeh(24, "#FFB08A", seed=8)], [m], [m],
                  [(m, (34, 0.8, hexrgb("#FF7A6A")))])
    return finish(img)


def art_new_year():
    bg = background("#0B1224", "#1E3052", (0.78, 0.4), "#7FA8FF", 560)
    def f(c):
        fir_branch(c, 1220, 30, 460, 2.55)
        fir_branch(c, 1240, 210, 380, 2.85)
        ornament_ball(c, 960, 300, 62, "#B8202D", 60)
        ornament_ball(c, 1100, 400, 46, "#C9A063", 150)
        ornament_ball(c, 840, 230, 38, "#2E6E9E", 40)
        for x, y, r in ((720, 520, 34), (1030, 600, 22), (1180, 560, 28), (880, 460, 16)):
            snowflake(c, x, y, r, (1, 1, 1, 0.85))
    m = draw(f)
    fw = draw(lambda c: (fireworks(c, 760, 150, 110, "#FFD27A", seed=2), fireworks(c, 1130, 120, 80, "#9FD0FF", seed=4)))
    snow = bokeh(80, "#FFFFFF", 2, 7, (0.0, 1.0, 0.0, 1.0), seed=9, alpha=(0.25, 0.8))
    img = compose([bg, suzani_pattern((0.8, 0.9, 1, 0.05)), fw, snow], [m], [m], [(m, (24, 0.7, hexrgb("#FFE6A8")))])
    return finish(img)


def art_independence():
    bg = background("#1A0B0D", "#4E1418", (0.76, 0.4), "#FFD27A", 560)
    def f(c):
        mountains(c, 640, [(560, 640), (700, 480), (820, 560), (960, 360), (1100, 520), (1200, 430), (1260, 640)],
                  "#3A2A30", "#120A0C")
        tajik_flag(c, 700, 150, 440, 250, 22)
        c.set_source(gold(c, 690, 140, 700, 700))
        c.rectangle(688, 130, 12, 520)
        c.fill()
        c.arc(694, 126, 12, 0, 2 * math.pi)
        c.fill()
    m = draw(f)
    fw = draw(lambda c: (fireworks(c, 1150, 110, 70, "#FFD27A", seed=5), fireworks(c, 820, 90, 50, "#FFFFFF", seed=6)))
    img = compose([bg, fw, bokeh(26, "#FFE3A3", seed=12)], [m], [m], [(m, (30, 0.5, hexrgb("#FFD27A")))])
    return finish(img)


def art_flag():
    bg = background("#0E1A12", "#1F4A2B", (0.72, 0.42), "#F7F4EC", 520)
    m = draw(lambda c: (tajik_flag(c, 670, 200, 470, 280, 26),))
    pole = draw(lambda c: (c.set_source(gold(c, 650, 170, 670, 700)), c.rectangle(652, 170, 14, 560), c.fill()))
    img = compose([bg, suzani_pattern((1, 1, 1, 0.05)), bokeh(30, "#FFFFFF", seed=14)], [pole, m], [m],
                  [(m, (40, 0.6, hexrgb("#FFFFFF")))])
    return finish(img)


def art_constitution():
    bg = background("#140F0A", "#3E2C1A", (0.76, 0.48), "#E2B66A", 520)
    def f(c):
        laurel(c, 930, 400, 215, 1.3)
        open_book(c, 930, 335, 0.8)
        star(c, 930, 232, 34)
        c.set_source(gold(c, 896, 198, 964, 266))
        c.fill()
    m = draw(f)
    img = compose([bg, suzani_pattern((1, 0.9, 0.7, 0.05)), bokeh(22, "#FFE3A3", seed=15)], [m], [m],
                  [(m, (30, 0.7, hexrgb("#FFD27A")))])
    return finish(img)


def art_unity():
    bg = background("#0E1622", "#2B4A66", (0.76, 0.42), "#F7E7C0", 540)
    def f(c):
        sun(c, 1040, 280, 105)
        dove(c, 800, 500, 1.15)
    m = draw(f)
    img = compose([bg, suzani_pattern((1, 1, 1, 0.05)), bokeh(26, "#FFF1C9", seed=16)], [m], [], [(m, (26, 0.5, hexrgb("#FFFFFF")))])
    return finish(img)


def art_army():
    bg = background("#10140D", "#2E3A22", (0.76, 0.44), "#E2B66A", 520)
    def f(c):
        laurel(c, 950, 380, 220, 1.4)
        star(c, 950, 380, 150, 5, 0.42)
        c.set_source(gold(c, 800, 230, 1100, 530))
        c.fill()
        star(c, 950, 380, 150, 5, 0.42)
        c.set_source_rgba(1, 1, 1, 0.25)
        c.set_line_width(3)
        c.stroke()
    m = draw(f)
    img = compose([bg, bokeh(24, "#FFE3A3", seed=17)], [m], [m], [(m, (36, 0.8, hexrgb("#FFD27A")))])
    return finish(img)


def art_victory():
    bg = background("#1A0808", "#4E1010", (0.76, 0.44), "#FF9A6A", 520)
    def f(c):
        star(c, 1040, 280, 120, 5, 0.42)
        c.set_source(lin(c, 940, 180, 1140, 400, [(0, hexrgb("#F04A4A")), (1, hexrgb("#9A1414"))]))
        c.fill()
        for x, y, sc in ((820, 330, 1.35), (920, 380, 1.2), (740, 420, 1.15)):
            carnation(c, x, y, sc)
    m = draw(f)
    fw = draw(lambda c: fireworks(c, 1120, 130, 90, "#FFD27A", seed=8))
    img = compose([bg, fw, bokeh(22, "#FFD0A3", seed=18)], [m], [m], [(m, (30, 0.7, hexrgb("#FF7A5A")))])
    return finish(img)


def art_wedding():
    bg = background("#1C140E", "#4A3424", (0.76, 0.44), "#FFE6B8", 560)
    def f(c):
        rosette(c, 930, 380, 200, 12, (0.95, 0.8, 0.5, 0.35), 2.4)
        rosette(c, 930, 380, 130, 8, (0.95, 0.8, 0.5, 0.25), 2)
        rings(c, 930, 420, 1.05)
        for x, y, a in ((740, 210, 0.5), (1090, 590, -2.6), (1080, 170, 2.4)):
            for k in range(3):
                leaf(c, x + k * 18, y + k * 10, 70, a + k * 0.3, "#F6E8D6", "#D8BFA0", vein=False)
    m = draw(f)
    img = compose([bg, suzani_pattern((1, 0.9, 0.75, 0.05)), bokeh(40, "#FFF1D6", seed=19)], [m], [m],
                  [(m, (26, 0.6, hexrgb("#FFE6B8")))])
    return finish(img)


def art_halloween():
    bg = background("#0C0812", "#2C1530", (0.8, 0.3), "#FFB04A", 380)
    def f(c):
        c.set_source(rad(c, 1010, 200, 0, 120, [(0, hexrgb("#FFF1C9")), (1, hexrgb("#F2C46A"))]))
        c.arc(1010, 200, 108, 0, 2 * math.pi)
        c.fill()
        for x, y, s in ((840, 170, 0.9), (930, 110, 0.6), (1110, 330, 0.7)):
            bat(c, x, y, s)
        pumpkin(c, 900, 590, 120)
        pumpkin(c, 1110, 630, 80)
    m = draw(f)
    img = compose([bg, bokeh(18, "#FFB04A", seed=20)], [m], [], [(m, (40, 0.8, hexrgb("#FF9A2A")))])
    return finish(img)


def art_ramadan():
    bg = background("#080B1C", "#1C2450", (0.76, 0.3), "#7F8BFF", 520)
    def f(c):
        crescent(c, 990, 210, 104)
        star(c, 900, 150, 18)
        c.set_source(gold(c, 880, 130, 920, 170))
        c.fill()
        lantern(c, 820, 440, 1.0)
        lantern(c, 1120, 500, 0.75)
    m = draw(f)
    stars_ = sparkles(50, "#FFF1C9", (0.4, 1.0, 0.0, 0.6), seed=22, smax=6)
    img = compose([bg, suzani_pattern((0.8, 0.85, 1, 0.05)), stars_], [m], [], [(m, (34, 0.9, hexrgb("#FFC46B")))])
    return finish(img)


def art_ramadan_sale():
    bg = background("#080B1C", "#24205A", (0.76, 0.35), "#B89CFF", 520)
    def f(c):
        crescent(c, 1060, 160, 70)
        lantern(c, 1060, 470, 0.8)
        price_tag(c, 830, 420, 1.0, -0.3)
    m = draw(f)
    img = compose([bg, suzani_pattern((0.8, 0.85, 1, 0.05)), sparkles(40, "#FFF1C9", seed=23, smax=6)], [m], [m],
                  [(m, (30, 0.8, hexrgb("#FFC46B")))])
    return finish(img)


def art_eid(variant=0):
    # Иди Рамазон — шаби кабуд; Иди Қурбон — сабзи зумуррадӣ бо ду фонус
    c1, c2 = ("#0C1424", "#1F3A5A") if variant == 0 else ("#08140F", "#1C4A38")
    bg = background(c1, c2, (0.78, 0.36), "#FFD98A", 560)
    def f(c):
        mosque(c, 950, 700, 1.05, (0.04, 0.06, 0.12, 0.95) if variant == 0 else (0.03, 0.08, 0.06, 0.95))
        crescent(c, 1050, 150, 64)
        lantern(c, 760, 300, 0.7)
        if variant == 1:
            lantern(c, 1150, 340, 0.55, "#FFD98A")
    m = draw(f)
    img = compose([bg, suzani_pattern((1, 0.95, 0.8, 0.05)), sparkles(60, "#FFF1C9", (0.4, 1, 0, 0.55), seed=24 + variant, smax=6)],
                  [m], [], [(m, (30, 0.7, hexrgb("#FFD27A")))])
    return finish(img)


def art_spring():
    bg = background("#16210F", "#4C6A2E", (0.78, 0.42), "#FFE6B8", 540)
    def f(c):
        c.set_line_width(10)
        c.set_source_rgba(0.28, 0.18, 0.1, 1)
        c.move_to(1220, 90)
        c.curve_to(1060, 160, 960, 200, 780, 240)
        c.stroke()
        rnd = random.Random(31)
        for i in range(34):
            t = i / 34
            bx = 1220 - 440 * t + rnd.uniform(-30, 30)
            by = 90 + 150 * t + rnd.uniform(-60, 60)
            for k in range(5):
                petal_path(c, bx, by, 16, 26, k * 2 * math.pi / 5)
                c.set_source(lin(c, bx, by - 26, bx, by, [(0, hexrgb("#FFFFFF")), (1, hexrgb("#F6B9C8"))]))
                c.fill()
            c.arc(bx, by, 4, 0, 2 * math.pi)
            c.set_source_rgba(0.9, 0.5, 0.2, 1)
            c.fill()
        tulip(c, 900, 470, 0.9, "#E23B3F", "#8E1420", 300, -0.2)
        tulip(c, 1060, 440, 1.0, "#F7B44A", "#C46A12", 330, 0.2)
    m = draw(f)
    img = compose([bg, bokeh(30, "#FFF1C9", seed=32)], [m], [m], [(m, (20, 0.5, hexrgb("#FFFFFF")))])
    return finish(img)


def art_summer():
    bg = background("#1A2E3A", "#E39A48", (0.8, 0.35), "#FFE08A", 520)
    def f(c):
        sun(c, 1000, 260, 120)
        mountains(c, 560, [(0, 520), (220, 470), (420, 520), (600, 480), (760, 440), (900, 500), (1040, 420), (1180, 490), (1260, 460)], "#7A4A3A", "#3A2420", snow=False)
        c.set_source(lin(c, 0, 560, 0, H, [(0, hexrgb("#2E7CA6")), (1, hexrgb("#16405E"))]))
        c.rectangle(0, 560, W, 200)
        c.fill()
        wave_lines(c, 590, "#BFE8FF", 6, 8, 24)
    m = draw(f)
    img = compose([bg], [m], [], [])
    return finish(img, 0.66)


def art_autumn():
    bg = background("#1E0F07", "#6A3410", (0.78, 0.45), "#FFB15A", 540)
    def f(c):
        rnd = random.Random(41)
        for _ in range(26):
            leaf(c, rnd.uniform(620, 1220), rnd.uniform(60, 700), rnd.uniform(60, 120), rnd.uniform(0, 6.28),
                 rnd.choice(["#E8A23A", "#D9622B", "#C0392B", "#F0C35A"]), "#6A2A10")
        pomegranate(c, 980, 440, 110)
    m = draw(f)
    img = compose([bg, bokeh(24, "#FFC98A", seed=42)], [m], [m], [(m, (20, 0.5, hexrgb("#FFB15A")))])
    return finish(img)


def art_winter():
    bg = background("#0A1220", "#2A4A6E", (0.78, 0.35), "#CFE6FF", 540)
    def f(c):
        mountains(c, 640, [(540, 640), (680, 430), (800, 520), (940, 300), (1080, 480), (1180, 380), (1260, 520)],
                  "#4A6A8E", "#14243A")
        for x, y, r in ((780, 180, 46), (1120, 140, 60), (980, 230, 30)):
            snowflake(c, x, y, r, (1, 1, 1, 0.9), 3)
    m = draw(f)
    snow = bokeh(120, "#FFFFFF", 2, 6, (0.0, 1.0, 0.0, 1.0), seed=43, alpha=(0.3, 0.9))
    img = compose([bg, suzani_pattern((1, 1, 1, 0.04))], [m, snow], [], [(m, (20, 0.4, hexrgb("#FFFFFF")))])
    return finish(img)


def art_school():
    bg = background("#141018", "#3A2C40", (0.76, 0.42), "#FFD98A", 520)
    def f(c):
        for i, (col, w) in enumerate((("#7A1E2B", 360), ("#1F3A5A", 330), ("#2E5B3A", 380))):
            y = 600 - i * 70
            c.rectangle(1010 - w / 2, y - 60, w, 62)
            c.set_source(lin(c, 0, y - 60, 0, y, [(0, hexrgb(col)), (1, tuple(v * 0.6 for v in hexrgb(col)[:3]) + (1,))]))
            c.fill()
            c.rectangle(1010 - w / 2 + 10, y - 52, w - 20, 8)
            c.set_source(gold(c, 0, y - 52, 0, y - 44))
            c.fill()
        c.save()
        c.translate(820, 280)
        c.rotate(-0.6)
        c.rectangle(-20, -180, 40, 300)
        c.set_source(gold(c, -20, 0, 20, 0))
        c.fill()
        c.move_to(-20, 120)
        c.line_to(0, 180)
        c.line_to(20, 120)
        c.close_path()
        c.set_source_rgba(*hexrgb("#F1D9B0"))
        c.fill()
        c.restore()
        star(c, 1100, 220, 34)
        c.set_source(gold(c, 1070, 190, 1130, 250))
        c.fill()
    m = draw(f)
    img = compose([bg, suzani_pattern((1, 0.9, 0.7, 0.04)), bokeh(18, "#FFE3A3", seed=51)], [m], [m],
                  [(m, (22, 0.5, hexrgb("#FFD27A")))])
    return finish(img)


def art_big_sale():
    bg = background("#1C0608", "#5A0F14", (0.78, 0.44), "#FF6A5A", 520)
    def f(c):
        shopping_bag(c, 1080, 640, 1.0, "#C9A063", "#8A6431", 0.08)
        shopping_bag(c, 930, 660, 0.8, "#E8DCC8", "#B8A88E", -0.1)
        price_tag(c, 860, 300, 1.15, -0.35)
    m = draw(f)
    img = compose([bg, bokeh(30, "#FFB08A", seed=52), sparkles(26, seed=53)], [m], [m], [(m, (30, 0.7, hexrgb("#FF8A6A")))])
    return finish(img)


def art_black_friday():
    bg = background("#050505", "#1A1612", (0.78, 0.42), "#E2B66A", 460)
    def f(c):
        shopping_bag(c, 1050, 640, 1.05, "#1E1A16", "#0A0908", 0.06)
        price_tag(c, 880, 330, 1.15, -0.3)
        c.set_source(gold(c, 960, 400, 1140, 560))
        c.set_line_width(3)
        c.rectangle(960, 420, 180, 3)
        c.fill()
    m = draw(f)
    img = compose([bg, sparkles(40, "#E2B66A", seed=54, smax=9)], [m], [m], [(m, (34, 0.9, hexrgb("#E2B66A")))])
    return finish(img)


def art_new_collection():
    bg = background("#12100E", "#3A2E22", (0.74, 0.42), "#FFE6B8", 560)
    m = draw(lambda c: hanger_with_jacket(c, 950, 150, 1.12))
    img = compose([bg, suzani_pattern((1, 0.9, 0.75, 0.04)), bokeh(24, "#FFF1D6", seed=61)], [m], [m],
                  [(m, (40, 0.6, hexrgb("#FFE6B8")))])
    return finish(img)


def art_free_delivery():
    bg = background("#0F1410", "#2A3A2C", (0.78, 0.5), "#E2B66A", 520)
    def f(c):
        mountains(c, 600, [(560, 600), (720, 470), (860, 540), (1000, 420), (1140, 520), (1260, 450)], "#3A4A3C", "#151C16")
        c.set_source_rgba(0.12, 0.12, 0.12, 1)
        c.rectangle(520, 600, 760, 160)
        c.fill()
        c.set_source_rgba(1, 0.86, 0.55, 0.8)
        for x in range(560, 1260, 120):
            c.rectangle(x, 668, 60, 8)
        c.fill()
        truck(c, 940, 610, 0.85)
    m = draw(f)
    img = compose([bg, bokeh(20, "#FFE3A3", seed=62)], [m], [], [(m, (20, 0.4, hexrgb("#FFD27A")))])
    return finish(img)


def art_gift():
    bg = background("#1A0D10", "#4A1A24", (0.78, 0.48), "#FFD27A", 520)
    def f(c):
        gift_box(c, 960, 640, 1.25)
        gift_box(c, 1150, 660, 0.6, "#1F3A5A", "#0E1C2C")
    m = draw(f)
    img = compose([bg, suzani_pattern((1, 0.9, 0.75, 0.05)), bokeh(34, "#FFE3A3", seed=63), sparkles(30, seed=64)], [m], [m],
                  [(m, (30, 0.7, hexrgb("#FFD27A")))])
    return finish(img)


ARTS = {
    "navruz": art_navruz, "sada": art_sada, "mehrgon": art_mehrgon, "new_year": art_new_year,
    "independence": art_independence, "constitution": art_constitution, "flag": art_flag, "unity": art_unity,
    "army": art_army, "victory": art_victory, "wedding": art_wedding, "halloween": art_halloween,
    "ramadan": art_ramadan, "ramadan_sale": art_ramadan_sale, "eid_fitr": lambda: art_eid(0),
    "eid_adha": lambda: art_eid(1), "spring": art_spring, "summer": art_summer, "autumn": art_autumn,
    "winter": art_winter, "back_to_school": art_school, "big_sale": art_big_sale, "black_friday": art_black_friday,
    "new_collection": art_new_collection, "free_delivery": art_free_delivery, "gift": art_gift,
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1:] or list(ARTS)
    for k in only:
        img = ARTS[k]()
        img.convert("RGB").save(os.path.join(OUT, f"{k}.jpg"), quality=84, optimize=False, progressive=True)
        print("ok", k)

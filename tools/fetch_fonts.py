"""Ҳарфи Cormorant Garamond-ро (OFL) пеш аз сохтан ба src/assets/fonts зеркашӣ мекунад.

Дар GitHub Actions пеш аз `flet build` иҷро мешавад. Agar интернет набошад, сохтан қатъ намешавад:
барнома ба ҳарфи пешфарз мегузарад. Inter дар худи лоиҳа ҳаст (src/assets/fonts/Inter-Regular.otf).
"""
import os
import re
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "src", "assets", "fonts")
FONTS = {
    # файл: (оила, вазн)
    "Cormorant-SemiBold.ttf": ("Cormorant Garamond", 600),
}
TAJIK = "ӮӯҲҳҶҷҚқҒғӢӣ"


def css_url(family, weight):
    fam = family.replace(" ", "+")
    return f"https://fonts.googleapis.com/css2?family={fam}:wght@{weight}"


def fetch(url, binary=False):
    # корбар-агенти оддӣ: Google Fonts барои он TTF-и пурра медиҳад (на woff2-и тақсимшуда)
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/4.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read()
    return data if binary else data.decode("utf-8", "replace")


def check(path):
    try:
        from fontTools.ttLib import TTFont
    except ImportError:
        return "fontTools нест — санҷиш гузаронида нашуд"
    cmap = TTFont(path).getBestCmap()
    missing = [c for c in TAJIK if ord(c) not in cmap]
    return "ҳамаи ҳарфҳои тоҷикӣ ҳаст" if not missing else "намерасанд: " + "".join(missing)


def main():
    os.makedirs(OUT, exist_ok=True)
    ok = True
    for name, (family, weight) in FONTS.items():
        dst = os.path.join(OUT, name)
        try:
            css = fetch(css_url(family, weight))
            urls = re.findall(r"url\((https://[^)]+\.ttf)\)", css)
            if not urls:
                raise RuntimeError("дар CSS файли TTF ёфт нашуд")
            data = fetch(urls[0], binary=True)
            with open(dst, "wb") as fh:
                fh.write(data)
            print(f"✓ {name}: {len(data) // 1024} KB — {check(dst)}")
        except Exception as e:  # noqa: BLE001
            ok = False
            print(f"! {name}: зеркашӣ нашуд ({e}); барнома ҳарфи пешфарзро истифода мебарад", file=sys.stderr)
    return 0 if ok else 0


if __name__ == "__main__":
    sys.exit(main())

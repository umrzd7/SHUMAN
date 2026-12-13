"""Санҷиш: дар код ва саҳифаҳо ранги сабз (hue 75°–170°) намонд.

Истисно: рангҳои худи маҳсулот (data.py, catalog.json / generate_images.py — масалан куртаи сабз) ва логотипи Google.
"""
import colorsys
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIP = {"data.py", "generate_images.py", "check_no_green.py", "i18n_data.py", "catalog.json"}
HEX = re.compile(r"#([0-9A-Fa-f]{8}|[0-9A-Fa-f]{6})\b")
bad = []
for base, dirs, files in os.walk(ROOT):
    dirs[:] = [d for d in dirs if d not in (".git", "build", "__pycache__", "node_modules")]
    for f in files:
        if f in SKIP or not f.endswith((".py", ".html", ".css", ".js", ".toml", ".yml", ".json")):
            continue
        path = os.path.join(base, f)
        for n, line in enumerate(open(path, encoding="utf-8", errors="ignore"), 1):
            for m in HEX.finditer(line):
                h = m.group(1)[-6:]
                r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
                hue, light, sat = colorsys.rgb_to_hls(r, g, b)
                if 75 <= hue * 360 <= 170 and sat > 0.12 and 0.04 < light < 0.97:
                    bad.append(f"{os.path.relpath(path, ROOT)}:{n}: #{m.group(1)}")
            if re.search(r"Colors\.(GREEN|TEAL|LIGHT_GREEN|LIME)", line):
                bad.append(f"{os.path.relpath(path, ROOT)}:{n}: {line.strip()[:60]}")
if bad:
    print("Ранги сабз ёфт шуд:\n" + "\n".join(bad))
    sys.exit(1)
print("✅ Ранги сабз нест")

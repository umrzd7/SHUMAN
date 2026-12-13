"""Маълумоти барномаи Python-ро барои Flutter ба JSON табдил медиҳад (тарҷумаҳо, рангҳо, категорияҳо…).

Иҷро: python tools/export_flutter_data.py   →  flutter_app/assets/data/*.json
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

from shop import config, data, i18n_data  # noqa: E402

OUT = os.path.join(ROOT, "flutter_app", "assets", "data")
os.makedirs(OUT, exist_ok=True)


def dump(name, obj):
    with open(os.path.join(OUT, name), "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, separators=(",", ":"))


dump("i18n.json", {"tr": {k: list(v) for k, v in i18n_data.TR.items()},
                   "templates": {k: list(v) for k, v in i18n_data.TEMPLATES.items()}})
dump("catalog.json", {
    "categories": data.CATEGORIES,
    "colors": {k: {"name": v[0], "hex": v[1]} for k, v in data.COLOR_INFO.items()},
    "products": data.DEFAULT_PRODUCTS,
    "size_tops": data.SIZE_GUIDE_TOPS,
    "size_pants": data.SIZE_GUIDE_PANTS,
    "zones": config.DELIVERY_ZONES,
    "settings": config.current_settings(),
})
print("ok", sorted(os.listdir(OUT)))

"""Каталоги маҳсулот. Маҳсулоти навро ба рӯйхати PRODUCTS илова кунед.

Ҳар маҳсулот:
  id        – рамзи ягона
  name      – ном
  category  – калиди категория (CATEGORIES)
  garment   – навъи расм (tshirt, hoodie, sweater, shirt, jacket, pants, cap)
  price     – нарх (смн)
  old_price – нархи пешина (барои тахфиф) ё None
  colors    – рӯйхати рангҳо (калидҳои COLOR_INFO)
  sizes     – андозаҳо
  tags      – "new", "hit", "sale"
Расм: assets/products/<garment>_<ранг>.jpg
"""

CATEGORIES = [
    {"id": "all", "name": "Ҳама", "icon": "GRID_VIEW_ROUNDED"},
    {"id": "tshirts", "name": "Футболкаҳо", "icon": "CHECKROOM"},
    {"id": "shirts", "name": "Куртаҳо", "icon": "DRY_CLEANING"},
    {"id": "hoodies", "name": "Худиҳо", "icon": "AC_UNIT"},
    {"id": "sweaters", "name": "Свитерҳо", "icon": "WAVES"},
    {"id": "jackets", "name": "Курткаҳо", "icon": "SHIELD_MOON"},
    {"id": "pants", "name": "Шимҳо", "icon": "STRAIGHTEN"},
    {"id": "accessories", "name": "Аксессуарҳо", "icon": "STAR_OUTLINE"},
]

COLOR_INFO = {
    "black": ("Сиёҳ", "#1d1d1f"),
    "white": ("Сафед", "#f2f1ec"),
    "green": ("Сабз", "#1f4d36"),
    "beige": ("Беж", "#cbb593"),
    "navy": ("Кабуди торик", "#1f2a44"),
    "grey": ("Хокистарӣ", "#8a8d91"),
    "brown": ("Қаҳвагӣ", "#6b4a33"),
    "olive": ("Зайтунӣ", "#5d6342"),
    "burgundy": ("Бордо", "#6e2433"),
}

TOPS = ["S", "M", "L", "XL", "XXL"]
PANTS = ["29", "30", "31", "32", "33", "34", "36"]

PRODUCTS = [
    # Футболкаҳо
    {"id": "t01", "name": "Футболка Essential", "category": "tshirts", "garment": "tshirt",
     "price": 149, "old_price": None, "colors": ["black", "white", "green", "beige"], "sizes": TOPS,
     "tags": ["hit"], "rating": 4.9, "reviews": 214,
     "desc": "Пахтаи 100% (220 г/м²), дӯхти зич ва гулӯбанди мустаҳкам. Пас аз шустан шакл ва рангашро гум намекунад."},
    {"id": "t02", "name": "Футболка Oversize", "category": "tshirts", "garment": "tshirt",
     "price": 179, "old_price": 219, "colors": ["grey", "black", "olive"], "sizes": TOPS,
     "tags": ["sale"], "rating": 4.7, "reviews": 96,
     "desc": "Буриши озод бо китфи пасттар. Матои ғафс ва нарм — барои пӯшидани ҳаррӯза."},
    {"id": "t03", "name": "Футболка Heavy", "category": "tshirts", "garment": "tshirt",
     "price": 199, "old_price": None, "colors": ["navy", "brown", "white"], "sizes": TOPS,
     "tags": ["new"], "rating": 4.8, "reviews": 41,
     "desc": "Матои вазнини 280 г/м². Силуэти премиум, ки дар бадан зебо меистад."},
    # Куртаҳо
    {"id": "s01", "name": "Курта Oxford", "category": "shirts", "garment": "shirt",
     "price": 289, "old_price": None, "colors": ["white", "navy", "beige"], "sizes": TOPS,
     "tags": ["hit"], "rating": 4.8, "reviews": 132,
     "desc": "Матои классикии Oxford. Барои кор ва вохӯриҳо — бо ҷинс ва шим мувофиқ аст."},
    {"id": "s02", "name": "Курта Linen", "category": "shirts", "garment": "shirt",
     "price": 329, "old_price": 389, "colors": ["beige", "olive", "white"], "sizes": TOPS,
     "tags": ["sale"], "rating": 4.6, "reviews": 58,
     "desc": "Катони табиӣ — сабук ва нафасгир. Беҳтарин интихоб барои тобистон."},
    {"id": "s03", "name": "Курта Flannel", "category": "shirts", "garment": "shirt",
     "price": 309, "old_price": None, "colors": ["burgundy", "green", "brown"], "sizes": TOPS,
     "tags": ["new"], "rating": 4.7, "reviews": 23,
     "desc": "Фланели гарм ва нарм барои тирамоҳу зимистон."},
    # Худиҳо
    {"id": "h01", "name": "Худи Classic", "category": "hoodies", "garment": "hoodie",
     "price": 349, "old_price": None, "colors": ["black", "grey", "green"], "sizes": TOPS,
     "tags": ["hit"], "rating": 4.9, "reviews": 187,
     "desc": "Футер бо пашми дарунӣ, кисаи кенгуру ва капюшони дуқабата."},
    {"id": "h02", "name": "Худи Urban", "category": "hoodies", "garment": "hoodie",
     "price": 389, "old_price": 449, "colors": ["beige", "navy", "olive"], "sizes": TOPS,
     "tags": ["sale", "new"], "rating": 4.8, "reviews": 64,
     "desc": "Буриши oversize ва ранги ором. Барои шаҳр ва сафар."},
    # Свитерҳо
    {"id": "w01", "name": "Свитер Merino", "category": "sweaters", "garment": "sweater",
     "price": 459, "old_price": None, "colors": ["navy", "brown", "grey"], "sizes": TOPS,
     "tags": ["new"], "rating": 4.9, "reviews": 37,
     "desc": "Пашми мериноси нозук — гарм, вале сабук. Хорӣ намекунад."},
    {"id": "w02", "name": "Свитер Knit", "category": "sweaters", "garment": "sweater",
     "price": 399, "old_price": 479, "colors": ["beige", "green", "burgundy"], "sizes": TOPS,
     "tags": ["sale"], "rating": 4.7, "reviews": 51,
     "desc": "Бофтаи ғафс бо нақши рахдор. Бо курта ва бе он зебо менамояд."},
    # Курткаҳо
    {"id": "j01", "name": "Куртка Bomber", "category": "jackets", "garment": "jacket",
     "price": 699, "old_price": None, "colors": ["black", "olive", "navy"], "sizes": TOPS,
     "tags": ["hit"], "rating": 4.8, "reviews": 88,
     "desc": "Бомбери классикӣ бо замки металлӣ ва астари гарм."},
    {"id": "j02", "name": "Куртка Field", "category": "jackets", "garment": "jacket",
     "price": 799, "old_price": 949, "colors": ["beige", "brown", "green"], "sizes": TOPS,
     "tags": ["sale"], "rating": 4.7, "reviews": 34,
     "desc": "Матои обногузар, чор кисаи калон. Барои ҳавои сард ва борон."},
    {"id": "j03", "name": "Куртка Overshirt", "category": "jackets", "garment": "jacket",
     "price": 549, "old_price": None, "colors": ["grey", "black", "burgundy"], "sizes": TOPS,
     "tags": ["new"], "rating": 4.6, "reviews": 19,
     "desc": "Байни курта ва куртка — қабати иловагӣ барои мавсими гузариш."},
    # Шимҳо
    {"id": "p01", "name": "Шим Chino", "category": "pants", "garment": "pants",
     "price": 299, "old_price": None, "colors": ["beige", "navy", "olive", "black"], "sizes": PANTS,
     "tags": ["hit"], "rating": 4.8, "reviews": 156,
     "desc": "Чиноси классикӣ аз пахтаи каме чандир. Барои кор ва истироҳат."},
    {"id": "p02", "name": "Шим Cargo", "category": "pants", "garment": "pants",
     "price": 339, "old_price": 399, "colors": ["olive", "black", "grey"], "sizes": PANTS,
     "tags": ["sale"], "rating": 4.6, "reviews": 47,
     "desc": "Кисаҳои паҳлуӣ ва буриши озод. Матои мустаҳкам."},
    {"id": "p03", "name": "Шим Tailored", "category": "pants", "garment": "pants",
     "price": 389, "old_price": None, "colors": ["grey", "navy", "brown"], "sizes": PANTS,
     "tags": ["new"], "rating": 4.9, "reviews": 28,
     "desc": "Шими классикӣ бо дарзи рост. Бо костюм ва курта."},
    # Аксессуарҳо
    {"id": "a01", "name": "Кепка Logo", "category": "accessories", "garment": "cap",
     "price": 99, "old_price": None, "colors": ["black", "green", "beige", "navy"], "sizes": ["One size"],
     "tags": ["hit"], "rating": 4.8, "reviews": 73,
     "desc": "Кепкаи пахтагӣ бо логотипи SHUMAN ва тасмаи танзимшаванда."},
]

for _p in PRODUCTS:
    _p.setdefault("image_url", "")
    _p.setdefault("active", True)

DEFAULT_PRODUCTS = [dict(p) for p in PRODUCTS]
BY_ID = {p["id"]: p for p in PRODUCTS}

GARMENTS = [
    ("tshirt", "Футболка"), ("shirt", "Курта"), ("hoodie", "Худи"), ("sweater", "Свитер"),
    ("jacket", "Куртка"), ("pants", "Шим"), ("cap", "Кепка"),
]
TAGS = [("new", "Нав"), ("hit", "Хит"), ("sale", "Тахфиф")]


def _int(v, default=0):
    try:
        return int(float(v))
    except (TypeError, ValueError):
        return default


def _list(v):
    if isinstance(v, list):
        return [str(x) for x in v if str(x).strip()]
    if isinstance(v, str):
        return [x.strip() for x in v.split(",") if x.strip()]
    return []


def normalize_product(row):
    """Сатри серверро ба маҳсулоти дуруст табдил медиҳад (ё None)."""
    if not isinstance(row, dict) or not str(row.get("id", "")).strip() or not row.get("name"):
        return None
    cats = {c["id"] for c in CATEGORIES} - {"all"}
    garments = {g for g, _ in GARMENTS}
    colors = [c for c in _list(row.get("colors")) if c in COLOR_INFO] or ["black"]
    old = _int(row.get("old_price"), 0) or None
    p = {
        "id": str(row["id"]).strip(),
        "name": str(row["name"]).strip(),
        "category": row.get("category") if row.get("category") in cats else "tshirts",
        "garment": row.get("garment") if row.get("garment") in garments else "tshirt",
        "price": max(0, _int(row.get("price"))),
        "old_price": old,
        "colors": colors,
        "sizes": _list(row.get("sizes")) or ["One size"],
        "tags": [t for t in _list(row.get("tags")) if t in {"new", "hit", "sale"}],
        "rating": round(float(row.get("rating") or 5.0), 1),
        "reviews": max(0, _int(row.get("reviews"))),
        "desc": str(row.get("description", row.get("desc", "")) or ""),
        "name_ru": str(row.get("name_ru") or "").strip(),
        "name_en": str(row.get("name_en") or "").strip(),
        "desc_ru": str(row.get("description_ru", row.get("desc_ru", "")) or ""),
        "desc_en": str(row.get("description_en", row.get("desc_en", "")) or ""),
        "image_url": str(row.get("image_url") or "").strip(),
        "active": row.get("active", True) is not False,
        "sort": _int(row.get("sort"), 100),
    }
    return p


def to_row(p):
    """Маҳсулот → сатри ҷадвали сервер."""
    return {
        "id": p["id"], "name": p["name"], "category": p["category"], "garment": p["garment"],
        "price": int(p["price"]), "old_price": p.get("old_price") or None, "colors": p["colors"],
        "sizes": p["sizes"], "tags": p.get("tags", []), "rating": p.get("rating", 5.0),
        "reviews": int(p.get("reviews", 0)), "description": p.get("desc", ""),
        "name_ru": p.get("name_ru", ""), "name_en": p.get("name_en", ""),
        "description_ru": p.get("desc_ru", ""), "description_en": p.get("desc_en", ""),
        "image_url": p.get("image_url", ""), "active": p.get("active", True), "sort": int(p.get("sort", 100)),
    }


def set_products(rows):
    """Рӯйхати маҳсулотро иваз мекунад (PRODUCTS ва BY_ID ҳамон объектҳо мемонанд)."""
    items = [x for x in (normalize_product(r) for r in rows or []) if x]
    items = [x for x in items if x["active"]]
    from . import i18n

    for x in items:  # тарҷумаҳое, ки админ ворид кардааст
        i18n.register(x["name"], x.get("name_ru"), x.get("name_en"))
        i18n.register(x.get("desc", ""), x.get("desc_ru"), x.get("desc_en"))
    if not items:  # сервер холӣ — маҳсулоти пешфарз
        items = [dict(p) for p in DEFAULT_PRODUCTS]
    items.sort(key=lambda x: x.get("sort", 100))
    PRODUCTS[:] = items
    BY_ID.clear()
    BY_ID.update({p["id"]: p for p in PRODUCTS})

SIZE_GUIDE_TOPS = [
    ("S", "88–92", "46"), ("M", "96–100", "48"), ("L", "104–108", "50"),
    ("XL", "112–116", "52"), ("XXL", "120–124", "54"),
]
SIZE_GUIDE_PANTS = [
    ("29", "74"), ("30", "76"), ("31", "79"), ("32", "81"),
    ("33", "84"), ("34", "86"), ("36", "91"),
]


def image_for(product, color=None):
    if product.get("image_url"):
        return product["image_url"]
    color = color or product["colors"][0]
    return f"products/{product['garment']}_{color}.jpg"


def discount_percent(product):
    old = product.get("old_price")
    if not old or old <= product["price"]:
        return 0
    return round((old - product["price"]) * 100 / old)

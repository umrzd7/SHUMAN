"""Танзимоти мағоза.

Маълумоти тамос ва матни баннерро (расонидан ва рамзҳои тахфиф — бахшҳои алоҳидаи админ)
акнун аз ПАНЕЛИ АДМИН иваз мекунед (Профил → Панели админ).
Қиматҳои ин файл танҳо пешфарз ҳастанд — то вақте ки сервер пайваст нашудааст.
"""

# --- Сервер (Supabase) — як бор пур кунед, дастур: SUPABASE.md ---------------
SUPABASE_URL = "https://bnxsopvnvvaznaxgloua.supabase.co"
SUPABASE_ANON_KEY = "sb_publishable_86mGSTWp2xnSCRnU2Iznlg_PqxNBRD6"  # калиди кушода (publishable), бехатар
SUPABASE_BUCKET = "products"   # Storage барои аксҳо (агар SAADI CLOUD пайваст набошад)

# Саҳифае, ки пас аз воридшавӣ бо Google кушода мешавад (GitHub Pages-и шумо)
AUTH_CALLBACK_URL = "https://umrzd7.github.io/SHUMAN/auth.html"
LANG = "tg"  # забони ҷорӣ: tg / ru / en (аз i18n.set_lang иваз мешавад)

# --- SAADI CLOUD (анбори аксҳо) — ихтиёрӣ, дастур: SAADI.md --------------------
SAADI_URL = ""             # масалан "https://cloud.shuman.tj" (бояд аз интернет дастрас бошад)
SAADI_PROJECT_ID = ""      # ID-и лоиҳа дар SAADI CLOUD
SAADI_BUCKET = "shuman-products"   # bucket-и public

APP_VERSION = "2.8.3"  # ҳамон версия дар pyproject.toml
BRAND = "SHUMAN"
TAGLINE = "Либоси мардона"
CURRENCY = "смн"

# Рақам бе "+" ва фосила (фармоишҳо ба ин WhatsApp фиристода мешаванд)
WHATSAPP = ""
PHONE = ""
TELEGRAM = ""                    # номи корбар бе @
INSTAGRAM = ""
ADDRESS = "Душанбе, Тоҷикистон"
EMAIL = ""
WEBSITE = ""
WORK_HOURS = "Ҳар рӯз 09:00 – 21:00"

HERO_BADGE = "КОЛЛЕКСИЯИ ЗИМИСТОН 2026"
HERO_TITLE = "Услуби ором.\nСифати баланд."
HERO_SUBTITLE = "Либоси мардона барои ҳар рӯз — аз футболка то куртка."
ABOUT_TEXT = ("SHUMAN — бренди тоҷикии либоси мардона. Мо либоси содда, боэътимод ва "
              "бо сифати баланд месозем, ки ҳар рӯз пӯшидан мумкин аст.")

# Расонидан — манбаи ягона: ҷадвали delivery_zones дар сервер (Панели админ → Расонидан).
# Ин рӯйхат танҳо то пайваст шудан ба сервер истифода мешавад; нархи ниҳоиро ҳамеша сервер ҳисоб мекунад.
DELIVERY_ZONES = [
    {"name": "Душанбе", "fee": 20, "free_from": 500},
    *({"name": c, "fee": 45, "free_from": 0} for c in (
        "Хуҷанд", "Бохтар", "Кӯлоб", "Ҳисор", "Турсунзода", "Ваҳдат", "Истаравшан", "Панҷакент", "Хоруғ", "Дигар")),
]
CITIES = [z["name"] for z in DELIVERY_ZONES]

# Ҳадди аксари як маҳсулот (ранг + андоза) дар як фармоиш — ҳамон қоидаи сервер
MAX_QTY = 5


def set_zones(rows):
    """Минтақаҳои расониданро аз сервер мегузорад (танҳо фаъолҳо, бо тартиб)."""
    global DELIVERY_ZONES, CITIES
    zones = []
    for r in rows or []:
        try:
            if r.get("active", True) and str(r.get("name", "")).strip():
                zones.append({"name": str(r["name"]).strip(), "fee": max(0, int(r.get("fee") or 0)),
                              "free_from": max(0, int(r.get("free_from") or 0))})
        except (TypeError, ValueError, AttributeError):
            continue
    if zones:
        DELIVERY_ZONES = zones
        CITIES = [z["name"] for z in zones]


def zone_for(city):
    return next((z for z in DELIVERY_ZONES if z["name"] == city), None)


def delivery_for(city, amount):
    """Нархи расонидан барои шаҳр ва маблағ (пас аз тахфиф)."""
    z = zone_for(city)
    if z is None:
        return 0
    return 0 if z["free_from"] > 0 and amount >= z["free_from"] else z["fee"]


def free_from(city=None):
    z = zone_for(city or (CITIES[0] if CITIES else ""))
    return z["free_from"] if z else 0


PAYMENT_METHODS = [
    ("cash", "Пардохти нақд ҳангоми гирифтан"),
]

# Майдонҳое, ки аз панели админ иваз мешаванд: (калид, номи тағйирёбанда, сарлавҳа, навъ)
SETTINGS_FIELDS = [
    ("whatsapp", "WHATSAPP", "WhatsApp (рақам бе +, масалан 992901234567)", "str"),
    ("phone", "PHONE", "Телефон (барои занг)", "str"),
    ("telegram", "TELEGRAM", "Telegram (номи корбар бе @)", "str"),
    ("instagram", "INSTAGRAM", "Instagram (номи саҳифа бе @)", "str"),
    ("email", "EMAIL", "Почтаи электронӣ", "str"),
    ("website", "WEBSITE", "Сайт (https://…)", "str"),
    ("address", "ADDRESS", "Суроғаи мағоза", "str"),
    ("work_hours", "WORK_HOURS", "Вақти корӣ", "str"),
    ("hero_badge", "HERO_BADGE", "Баннер: тамға", "str"),
    ("hero_title", "HERO_TITLE", "Баннер: сарлавҳа", "text"),
    ("hero_subtitle", "HERO_SUBTITLE", "Баннер: матн", "text"),
    ("about_text", "ABOUT_TEXT", "Дар бораи мо", "text"),
]

DEFAULTS = {key: globals()[attr] for key, attr, _l, _t in SETTINGS_FIELDS}


def apply_settings(values):
    """Қиматҳоро аз сервер / кеш ба ин модул татбиқ мекунад (бо санҷиши навъ)."""
    g = globals()
    for key, attr, _label, kind in SETTINGS_FIELDS:
        if key not in values or values[key] is None:
            continue
        v = values[key]
        try:
            if kind == "int":
                v = max(0, int(float(v)))
            else:
                v = str(v)
        except (TypeError, ValueError):
            continue
        g[attr] = v


def current_settings():
    return {key: globals()[attr] for key, attr, _l, _t in SETTINGS_FIELDS}

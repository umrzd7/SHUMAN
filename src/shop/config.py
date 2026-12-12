"""Танзимоти мағоза.

Маълумоти тамос, нархи расонидан, рамзҳои тахфиф ва матни баннерро
акнун аз ПАНЕЛИ АДМИН иваз мекунед (Профил → Панели админ).
Қиматҳои ин файл танҳо пешфарз ҳастанд — то вақте ки сервер пайваст нашудааст.
"""

# --- Сервер (Supabase) — як бор пур кунед, дастур: SUPABASE.md ---------------
SUPABASE_URL = "https://bnxsopvnvvaznaxgloua.supabase.co"
SUPABASE_ANON_KEY = "sb_publishable_86mGSTWp2xnSCRnU2Iznlg_PqxNBRD6"  # калиди кушода (publishable), бехатар
SUPABASE_BUCKET = "products"   # Storage барои аксҳо (агар SAADI CLOUD пайваст набошад)

# Саҳифае, ки пас аз воридшавӣ бо Google кушода мешавад (GitHub Pages-и шумо)
AUTH_CALLBACK_URL = "https://umrzd7.github.io/SHUMAN/auth.html"

# --- SAADI CLOUD (анбори аксҳо) — ихтиёрӣ, дастур: SAADI.md --------------------
SAADI_URL = ""             # масалан "https://cloud.shuman.tj" (бояд аз интернет дастрас бошад)
SAADI_PROJECT_ID = ""      # ID-и лоиҳа дар SAADI CLOUD
SAADI_BUCKET = "shuman-products"   # bucket-и public

BRAND = "SHUMAN"
TAGLINE = "Либоси мардона"
CURRENCY = "смн"

# Рақам бе "+" ва фосила (фармоишҳо ба ин WhatsApp фиристода мешаванд)
WHATSAPP = "992000000000"
PHONE = "+992 00 000 00 00"
TELEGRAM = "shuman_tj"          # номи корбар бе @
INSTAGRAM = "shuman.tj"
ADDRESS = "Душанбе, Тоҷикистон"
WORK_HOURS = "Ҳар рӯз 09:00 – 21:00"

HERO_BADGE = "КОЛЛЕКСИЯИ ЗИМИСТОН 2026"
HERO_TITLE = "Услуби ором.\nСифати баланд."
HERO_SUBTITLE = "Либоси мардона барои ҳар рӯз — аз футболка то куртка."
ABOUT_TEXT = ("SHUMAN — бренди тоҷикии либоси мардона. Мо либоси содда, боэътимод ва "
              "бо сифати баланд месозем, ки ҳар рӯз пӯшидан мумкин аст.")

# Расонидан
FREE_DELIVERY_FROM = 500      # аз ин маблағ расонидан ройгон (Душанбе)
DELIVERY_DUSHANBE = 20
DELIVERY_REGIONS = 45

CITIES = [
    "Душанбе", "Хуҷанд", "Бохтар", "Кӯлоб", "Ҳисор", "Турсунзода",
    "Ваҳдат", "Истаравшан", "Панҷакент", "Хоруғ", "Дигар",
]

PAYMENT_METHODS = [
    ("cash", "Нақд ҳангоми гирифтан"),
    ("card", "Корт ҳангоми гирифтан"),
    ("wallet", "Алиф / ДС / Корти Милли (интиқол)"),
]

# Рамзҳои тахфиф: рамз -> фоиз
PROMO_CODES = {"SHUMAN10": 10, "WELCOME": 15}

# Майдонҳое, ки аз панели админ иваз мешаванд: (калид, номи тағйирёбанда, сарлавҳа, навъ)
SETTINGS_FIELDS = [
    ("whatsapp", "WHATSAPP", "WhatsApp (рақам бе +, масалан 992901234567)", "str"),
    ("phone", "PHONE", "Телефон (барои занг)", "str"),
    ("telegram", "TELEGRAM", "Telegram (номи корбар бе @)", "str"),
    ("instagram", "INSTAGRAM", "Instagram (номи саҳифа бе @)", "str"),
    ("address", "ADDRESS", "Суроғаи мағоза", "str"),
    ("work_hours", "WORK_HOURS", "Вақти корӣ", "str"),
    ("hero_badge", "HERO_BADGE", "Баннер: тамға", "str"),
    ("hero_title", "HERO_TITLE", "Баннер: сарлавҳа", "text"),
    ("hero_subtitle", "HERO_SUBTITLE", "Баннер: матн", "text"),
    ("about_text", "ABOUT_TEXT", "Дар бораи мо", "text"),
    ("free_delivery_from", "FREE_DELIVERY_FROM", "Расонидани ройгон аз (смн)", "int"),
    ("delivery_dushanbe", "DELIVERY_DUSHANBE", "Расонидан дар Душанбе (смн)", "int"),
    ("delivery_regions", "DELIVERY_REGIONS", "Расонидан ба вилоятҳо (смн)", "int"),
    ("promo_codes", "PROMO_CODES", "Рамзҳои тахфиф (РАМЗ=фоиз, бо вергул)", "promo"),
]

DEFAULTS = {key: globals()[attr] for key, attr, _l, _t in SETTINGS_FIELDS}


def promo_to_text(d):
    return ", ".join(f"{k}={v}" for k, v in (d or {}).items())


def text_to_promo(t):
    out = {}
    for part in (t or "").replace(";", ",").split(","):
        if "=" in part:
            k, v = part.split("=", 1)
            k = k.strip().upper()
            try:
                pct = int(float(v.strip().rstrip("%")))
            except ValueError:
                continue
            if k and 0 < pct <= 90:
                out[k] = pct
    return out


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
            elif kind == "promo":
                v = v if isinstance(v, dict) else text_to_promo(str(v))
                v = {str(k).upper(): int(p) for k, p in v.items()}
            else:
                v = str(v)
        except (TypeError, ValueError):
            continue
        g[attr] = v


def current_settings():
    return {key: globals()[attr] for key, attr, _l, _t in SETTINGS_FIELDS}

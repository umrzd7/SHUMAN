"""Шаблонҳои баннерҳои саҳифаи асосӣ: ҷашнҳои Тоҷикистон, фаслҳо ва тахфифҳо.

Админ аз ин рӯйхат шаблонро интихоб мекунад — баннер бо матн (тоҷикӣ, русӣ, англисӣ), ранг ва нақш
дар база сохта мешавад ва баъд онро таҳрир, фаъол/хомӯш ё бо сана ба нашр гузоштан мумкин аст.

Ҳар шаблон:
  id, group, style (градиент), icon (нақши хаттӣ), target (тугма ба куҷо мебарад),
  window ((моҳ, рӯз), (моҳ, рӯз)) — давраи пешниҳодшуда (None — бе сана),
  tg / ru / en: (тамға, сарлавҳа, матн, тугма)
"""
import datetime as _dt

# Градиентҳои торик дар оҳанги «Old Money» — ранги сабз нест
STYLES = {
    "cognac": ["#231A12", "#6E472B"],
    "saffron": ["#2E1F10", "#8A5A26"],
    "ember": ["#2A120E", "#7A2E1C"],
    "pomegranate": ["#2A1216", "#6E2433"],
    "frost": ["#1A1B20", "#3D4250"],
    "midnight": ["#13141E", "#2E2F4A"],
    "gold": ["#2A2016", "#6B5230"],
    "oxblood": ["#200D0D", "#5E1E1E"],
    "crimson": ["#2A1111", "#7A2424"],
    "pumpkin": ["#24140A", "#8A4A1A"],
    "sun": ["#2E2212", "#9A7432"],
    "walnut": ["#1B1713", "#3A2D20"],
}

GROUPS = [
    ("holidays", "Ҷашнҳои миллӣ ва идҳо"),
    ("religious", "Идҳои динӣ"),
    ("seasons", "Фаслҳои сол"),
    ("sales", "Тахфифҳо ва мағоза"),
]

TEMPLATES = [
    # ---------------------------------------------------------------- ҷашнҳо
    {"id": "navruz", "group": "holidays", "style": "saffron", "icon": "LOCAL_FLORIST", "target": "catalog",
     "window": ((3, 10), (3, 31)),
     "tg": ("НАВРӮЗ МУБОРАК", "Наврӯзи\nоламафрӯз", "Либоси нав барои соли нав — коллексияи баҳорӣ.", "Харид"),
     "ru": ("С НАВРУЗОМ", "Светлый\nНавруз", "Новая одежда к новому году — весенняя коллекция.", "Купить"),
     "en": ("HAPPY NAVRUZ", "Navruz\ncelebration", "New clothes for the new year — the spring collection.",
            "Shop")},
    {"id": "sada", "group": "holidays", "style": "ember", "icon": "LOCAL_FIRE_DEPARTMENT", "target": "catalog",
     "window": ((1, 25), (2, 3)),
     "tg": ("ҶАШНИ САДА", "Гармии\nСада", "Курткаҳо ва свитерҳои гарм барои охири зимистон.", "Дидан"),
     "ru": ("ПРАЗДНИК САДА", "Тепло\nСады", "Тёплые куртки и свитеры для конца зимы.", "Смотреть"),
     "en": ("SADA FESTIVAL", "The warmth\nof Sada", "Warm jackets and sweaters for late winter.", "View")},
    {"id": "mehrgon", "group": "holidays", "style": "pomegranate", "icon": "SPA", "target": "catalog",
     "window": ((9, 25), (10, 10)),
     "tg": ("МЕҲРГОН", "Ҷашни\nМеҳргон", "Ҳосили тирамоҳ — либосҳои нав бо ранги анору зард.", "Харид"),
     "ru": ("МЕХРГОН", "Праздник\nМехргон", "Осенний урожай — новинки в цветах граната и золота.", "Купить"),
     "en": ("MEHRGON", "Mehrgon\nfestival", "Autumn harvest — new pieces in pomegranate and gold.", "Shop")},
    {"id": "new_year", "group": "holidays", "style": "frost", "icon": "CELEBRATION", "target": "catalog",
     "window": ((12, 15), (1, 5)),
     "tg": ("СОЛИ НАВ", "Соли нав\nмуборак", "Тӯҳфаи беҳтарин — либоси хуб. Барои худ ва наздикон.", "Тӯҳфаҳо"),
     "ru": ("НОВЫЙ ГОД", "С Новым\nгодом", "Лучший подарок — хорошая одежда. Для себя и близких.", "Подарки"),
     "en": ("NEW YEAR", "Happy\nNew Year", "The best gift is good clothing — for you and yours.", "Gifts")},
    {"id": "independence", "group": "holidays", "style": "crimson", "icon": "FLAG", "target": "catalog",
     "window": ((9, 1), (9, 12)),
     "tg": ("9 СЕНТЯБР", "Рӯзи\nИстиқлолият", "Бо ифтихор аз Ватан — бренди тоҷикии SHUMAN.", "Дидан"),
     "ru": ("9 СЕНТЯБРЯ", "День\nНезависимости", "С гордостью за Родину — таджикский бренд SHUMAN.", "Смотреть"),
     "en": ("SEPTEMBER 9", "Independence\nDay", "Proud of our homeland — SHUMAN, a Tajik brand.", "View")},
    {"id": "constitution", "group": "holidays", "style": "walnut", "icon": "MENU_BOOK", "target": "catalog",
     "window": ((11, 1), (11, 7)),
     "tg": ("6 НОЯБР", "Рӯзи\nКонститутсия", "Табрик бо иди давлатӣ — услуби боэътимод.", "Дидан"),
     "ru": ("6 НОЯБРЯ", "День\nКонституции", "С государственным праздником — надёжный стиль.", "Смотреть"),
     "en": ("NOVEMBER 6", "Constitution\nDay", "Celebrating a national holiday with timeless style.", "View")},
    {"id": "flag", "group": "holidays", "style": "crimson", "icon": "FLAG_OUTLINED", "target": "catalog",
     "window": ((11, 20), (11, 25)),
     "tg": ("24 НОЯБР", "Рӯзи\nПарчами давлатӣ", "Ифтихори миллӣ дар ҳар ҷузъиёт.", "Дидан"),
     "ru": ("24 НОЯБРЯ", "День\nгосударственного флага", "Национальная гордость в каждой детали.", "Смотреть"),
     "en": ("NOVEMBER 24", "National\nFlag Day", "National pride in every detail.", "View")},
    {"id": "unity", "group": "holidays", "style": "gold", "icon": "HANDSHAKE", "target": "catalog",
     "window": ((6, 20), (6, 28)),
     "tg": ("27 ИЮН", "Рӯзи\nВаҳдати миллӣ", "Ваҳдат ва сулҳ — табрики самимӣ аз SHUMAN.", "Дидан"),
     "ru": ("27 ИЮНЯ", "День\nнационального единства", "Единство и мир — сердечно поздравляем.", "Смотреть"),
     "en": ("JUNE 27", "National\nUnity Day", "Unity and peace — warm wishes from SHUMAN.", "View")},
    {"id": "army", "group": "holidays", "style": "walnut", "icon": "MILITARY_TECH", "target": "catalog",
     "window": ((2, 15), (2, 24)),
     "tg": ("23 ФЕВРАЛ", "Рӯзи\nАртиши миллӣ", "Тӯҳфа барои мардони ҳақиқӣ — либоси боэътимод.", "Тӯҳфаҳо"),
     "ru": ("23 ФЕВРАЛЯ", "День\nнациональной армии", "Подарок для настоящих мужчин — надёжная одежда.",
            "Подарки"),
     "en": ("FEBRUARY 23", "National\nArmy Day", "A gift for real men — dependable clothing.", "Gifts")},
    {"id": "victory", "group": "holidays", "style": "crimson", "icon": "STARS", "target": "catalog",
     "window": ((5, 5), (5, 10)),
     "tg": ("9 МАЙ", "Рӯзи\nҒалаба", "Ёди қаҳрамонон ҳамеша бо мост.", "Дидан"),
     "ru": ("9 МАЯ", "День\nПобеды", "Память о героях всегда с нами.", "Смотреть"),
     "en": ("MAY 9", "Victory\nDay", "We will always remember the heroes.", "View")},
    {"id": "wedding", "group": "holidays", "style": "gold", "icon": "DIAMOND", "target": "cat:shirts",
     "window": ((7, 1), (9, 30)),
     "tg": ("МАВСИМИ ТӮЙ", "Барои рӯзҳои\nхотирмон", "Куртаҳо ва шимҳои классикӣ барои тӯй ва маросим.", "Дидан"),
     "ru": ("СЕЗОН СВАДЕБ", "Для особенных\nдней", "Классические рубашки и брюки для свадеб и торжеств.",
            "Смотреть"),
     "en": ("WEDDING SEASON", "For days\nto remember", "Classic shirts and trousers for weddings and events.",
            "View")},
    {"id": "halloween", "group": "holidays", "style": "pumpkin", "icon": "MASKS", "target": "catalog",
     "window": ((10, 25), (10, 31)),
     "tg": ("ҲЕЛЛОУИН", "Шаби\nҲеллоуин", "Ранги торик ва услуби ҷасур — барои шаби махсус.", "Дидан"),
     "ru": ("ХЭЛЛОУИН", "Ночь\nХэллоуина", "Тёмные тона и смелый стиль — для особой ночи.", "Смотреть"),
     "en": ("HALLOWEEN", "Halloween\nnight", "Dark tones and bold style for a special night.", "View")},
    # ----------------------------------------------------------- идҳои динӣ
    {"id": "ramadan", "group": "religious", "style": "midnight", "icon": "NIGHTLIGHT", "target": "catalog",
     "window": None,
     "tg": ("МОҲИ РАМАЗОН", "Рамазон\nмуборак", "Моҳи файзу баракат — либоси оромона барои шабҳои ифтор.",
            "Дидан"),
     "ru": ("МЕСЯЦ РАМАДАН", "Благословенный\nРамадан", "Месяц благодати — спокойная одежда для ифтаров.",
            "Смотреть"),
     "en": ("RAMADAN", "Ramadan\nMubarak", "A blessed month — calm, refined pieces for iftar evenings.",
            "View")},
    {"id": "ramadan_sale", "group": "religious", "style": "midnight", "icon": "LOCAL_OFFER", "target": "sale",
     "window": None,
     "tg": ("ТАХФИФИ РАМАЗОН", "То −20%\nдар Рамазон", "Нархҳои махсус дар тамоми моҳи шарифи Рамазон.", "Тахфифҳо"),
     "ru": ("СКИДКИ РАМАДАН", "До −20%\nв Рамадан", "Особые цены весь священный месяц Рамадан.", "Скидки"),
     "en": ("RAMADAN SALE", "Up to −20%\nfor Ramadan", "Special prices throughout the holy month.", "Sale")},
    {"id": "eid_fitr", "group": "religious", "style": "gold", "icon": "MOSQUE", "target": "catalog",
     "window": None,
     "tg": ("ИДИ РАМАЗОН", "Иди Рамазон\nмуборак", "Барои намози ид ва меҳмонӣ — либоси нав ва тоза.", "Харид"),
     "ru": ("УРАЗА-БАЙРАМ", "С праздником\nУраза-байрам", "К праздничной молитве и в гости — новая одежда.",
            "Купить"),
     "en": ("EID AL-FITR", "Eid\nMubarak", "New, fresh clothes for Eid prayer and visits.", "Shop")},
    {"id": "eid_adha", "group": "religious", "style": "gold", "icon": "MOSQUE", "target": "catalog",
     "window": None,
     "tg": ("ИДИ ҚУРБОН", "Иди Қурбон\nмуборак", "Бо ид табрик мегӯем — либоси шоиста барои рӯзи ид.", "Харид"),
     "ru": ("КУРБАН-БАЙРАМ", "С праздником\nКурбан-байрам", "Поздравляем с праздником — достойная одежда.",
            "Купить"),
     "en": ("EID AL-ADHA", "Eid al-Adha\nMubarak", "Warm Eid wishes — dignified clothing for the day.", "Shop")},
    # ------------------------------------------------------------------ фаслҳо
    {"id": "spring", "group": "seasons", "style": "saffron", "icon": "FILTER_VINTAGE", "target": "new",
     "window": ((3, 1), (5, 31)),
     "tg": ("КОЛЛЕКСИЯИ БАҲОРӢ", "Баҳори\nнав", "Матоъҳои сабук ва рангҳои гарм барои рӯзҳои офтобӣ.", "Навигариҳо"),
     "ru": ("ВЕСЕННЯЯ КОЛЛЕКЦИЯ", "Новая\nвесна", "Лёгкие ткани и тёплые оттенки для солнечных дней.", "Новинки"),
     "en": ("SPRING COLLECTION", "A new\nspring", "Light fabrics and warm tones for sunny days.", "New in")},
    {"id": "summer", "group": "seasons", "style": "sun", "icon": "WB_SUNNY", "target": "cat:tshirts",
     "window": ((6, 1), (8, 31)),
     "tg": ("ТОБИСТОН", "Тобистони\nсабук", "Футболкаҳо ва куртаҳои нафаскаш барои гармо.", "Дидан"),
     "ru": ("ЛЕТО", "Лёгкое\nлето", "Дышащие футболки и рубашки для жары.", "Смотреть"),
     "en": ("SUMMER", "Easy\nsummer", "Breathable tees and shirts for the heat.", "View")},
    {"id": "autumn", "group": "seasons", "style": "pomegranate", "icon": "PARK", "target": "cat:sweaters",
     "window": ((9, 1), (11, 30)),
     "tg": ("ТИРАМОҲ", "Тирамоҳи\nбоуслуб", "Свитерҳо ва курткаҳои сабук — қабатҳои тирамоҳӣ.", "Дидан"),
     "ru": ("ОСЕНЬ", "Стильная\nосень", "Свитеры и лёгкие куртки — осенние слои.", "Смотреть"),
     "en": ("AUTUMN", "Autumn\nin style", "Sweaters and light jackets — autumn layering.", "View")},
    {"id": "winter", "group": "seasons", "style": "frost", "icon": "AC_UNIT", "target": "cat:jackets",
     "window": ((12, 1), (2, 28)),
     "tg": ("КОЛЛЕКСИЯИ ЗИМИСТОН", "Зимистони\nгарм", "Курткаҳо ва худиҳои гарм — бароҳатӣ дар сармо.", "Дидан"),
     "ru": ("ЗИМНЯЯ КОЛЛЕКЦИЯ", "Тёплая\nзима", "Тёплые куртки и худи — комфорт в холода.", "Смотреть"),
     "en": ("WINTER COLLECTION", "A warm\nwinter", "Warm jackets and hoodies — comfort in the cold.", "View")},
    {"id": "back_to_school", "group": "seasons", "style": "walnut", "icon": "SCHOOL", "target": "cat:shirts",
     "window": ((8, 15), (9, 5)),
     "tg": ("1 СЕНТЯБР", "Мавсими\nтаҳсил", "Куртаҳо ва шимҳои классикӣ барои донишҷӯён.", "Дидан"),
     "ru": ("1 СЕНТЯБРЯ", "Учебный\nсезон", "Классические рубашки и брюки для студентов.", "Смотреть"),
     "en": ("SEPTEMBER 1", "Back to\nschool", "Classic shirts and trousers for students.", "View")},
    # ----------------------------------------------------------------- тахфифҳо
    {"id": "big_sale", "group": "sales", "style": "oxblood", "icon": "SELL", "target": "sale",
     "window": None,
     "tg": ("ТАХФИФ", "То −30%\nбарои мавсим", "Нархҳои махсус то тамом шудани захира.", "Тахфифҳо"),
     "ru": ("РАСПРОДАЖА", "До −30%\nна сезон", "Особые цены, пока товар есть в наличии.", "Скидки"),
     "en": ("SALE", "Up to −30%\nthis season", "Special prices while stock lasts.", "Sale")},
    {"id": "black_friday", "group": "sales", "style": "oxblood", "icon": "LOCAL_OFFER", "target": "sale",
     "window": ((11, 22), (11, 30)),
     "tg": ("BLACK FRIDAY", "Ҷумъаи\nсиёҳ", "Бузургтарин тахфифҳои сол — танҳо чанд рӯз.", "Тахфифҳо"),
     "ru": ("BLACK FRIDAY", "Чёрная\nпятница", "Самые большие скидки года — всего несколько дней.", "Скидки"),
     "en": ("BLACK FRIDAY", "Black\nFriday", "The biggest discounts of the year — a few days only.", "Sale")},
    {"id": "new_collection", "group": "sales", "style": "cognac", "icon": "CHECKROOM", "target": "new",
     "window": None,
     "tg": ("НАВ", "Коллексияи\nнав", "Навтарин моделҳои SHUMAN аллакай дар мағоза.", "Навигариҳо"),
     "ru": ("НОВИНКИ", "Новая\nколлекция", "Новейшие модели SHUMAN уже в магазине.", "Новинки"),
     "en": ("NEW IN", "New\ncollection", "The latest SHUMAN pieces are in store.", "New in")},
    {"id": "free_delivery", "group": "sales", "style": "walnut", "icon": "LOCAL_SHIPPING", "target": "catalog",
     "window": None,
     "tg": ("РАСОНИДАН", "Расонидани\nройгон", "Дар Душанбе ҳангоми фармоиши калон. Пардохт — ҳангоми гирифтан.",
            "Каталог"),
     "ru": ("ДОСТАВКА", "Бесплатная\nдоставка", "По Душанбе при крупном заказе. Оплата при получении.", "Каталог"),
     "en": ("DELIVERY", "Free\ndelivery", "In Dushanbe on larger orders. Pay on delivery.", "Catalog")},
    {"id": "gift", "group": "sales", "style": "gold", "icon": "CARD_GIFTCARD", "target": "catalog",
     "window": None,
     "tg": ("ТӮҲФА", "Тӯҳфа барои\nмарди азиз", "Падар, бародар ё дӯст — тӯҳфаи беҳтарин ин ҷост.", "Интихоб"),
     "ru": ("ПОДАРОК", "Подарок\nдля него", "Отцу, брату или другу — лучший подарок здесь.", "Выбрать"),
     "en": ("GIFT", "A gift\nfor him", "For a father, brother or friend — the best gift is here.", "Choose")},
]

BY_ID = {t["id"]: t for t in TEMPLATES}


def suggested_dates(t, today=None):
    """Санаҳои пешниҳодшуда дар соли ҷорӣ ё оянда: (оғоз, анҷом) ё (None, None)."""
    w = t.get("window")
    if not w:
        return None, None
    today = today or _dt.date.today()
    (m1, d1), (m2, d2) = w
    for year in (today.year, today.year + 1):
        start = _dt.date(year, m1, d1)
        end = _dt.date(year + (1 if (m2, d2) < (m1, d1) else 0), m2, d2)
        if end >= today:
            return start, end
    return None, None


def to_row(t, publish=True, scheduled=False):
    """Шаблон → сатри ҷадвали banners."""
    tg, ru, en = t["tg"], t["ru"], t["en"]
    row = {
        "kind": "campaign", "template": t["id"], "style": t["style"], "icon": t["icon"], "target": t["target"],
        "badge": tg[0], "title": tg[1], "subtitle": tg[2], "cta_label": tg[3],
        "badge_ru": ru[0], "title_ru": ru[1], "subtitle_ru": ru[2], "cta_ru": ru[3],
        "badge_en": en[0], "title_en": en[1], "subtitle_en": en[2], "cta_en": en[3],
        "position": "home_top", "priority": 100, "status": "published" if publish else "draft", "active": True,
    }
    if scheduled:
        s, e = suggested_dates(t)
        if s:
            row["starts_at"] = f"{s.isoformat()}T00:00:00+05:00"
            row["ends_at"] = f"{e.isoformat()}T23:59:00+05:00"
    return row


def is_live(row, now=None):
    """Баннер ҳоло ба мизоҷон нишон дода мешавад?"""
    if row.get("status") != "published" or row.get("active") is False:
        return False
    now = now or _dt.datetime.now(_dt.timezone.utc)

    def parse(v):
        if not v:
            return None
        try:
            return _dt.datetime.fromisoformat(str(v).replace("Z", "+00:00"))
        except ValueError:
            return None

    s, e = parse(row.get("starts_at")), parse(row.get("ends_at"))
    return (s is None or s <= now) and (e is None or e > now)


def register_translations(rows):
    """Матнҳои баннерҳоро ба тарҷумаи барнома илова мекунад (матни тоҷикӣ → русӣ / англисӣ)."""
    from . import i18n

    for r in rows or []:
        for base in ("title", "subtitle", "badge"):
            tg, ru, en = (str(r.get(k) or "") for k in (base, f"{base}_ru", f"{base}_en"))
            if not (tg and ru and en):
                continue
            i18n.register(tg, ru, en)
            i18n.register(tg.replace("\n", " "), ru.replace("\n", " "), en.replace("\n", " "))
            i18n.register(tg.title(), ru.title(), en.title())
            i18n.register(tg.upper(), ru.upper(), en.upper())
        if r.get("cta_label") and r.get("cta_ru") and r.get("cta_en"):
            i18n.register(r["cta_label"], r["cta_ru"], r["cta_en"])


_registered = False


def register_templates():
    """Матнҳои ҳамаи шаблонҳоро (барои галереяи админ) ба тарҷума илова мекунад."""
    global _registered
    if not _registered:
        _registered = True
        register_translations([to_row(t) for t in TEMPLATES])

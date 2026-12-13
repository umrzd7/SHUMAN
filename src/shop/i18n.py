"""Се забон: тоҷикӣ (асосӣ), русӣ ва англисӣ.

Матнҳои барнома дар код бо забони тоҷикӣ навишта шудаанд. Пеш аз ҳар `page.update()` ин модул
дарахти идораҳоро мегузарад ва матнҳои намоёнро (Text, нишонаҳои майдонҳо, тугмаҳо, tooltip,
интихобҳои рӯйхат) ба забони интихобшуда иваз мекунад. Қиматҳои мантиқӣ (ҳолати фармоиш,
номи шаҳр барои сервер, рамзҳо) иваз намешаванд — танҳо он чи ки ба корбар нишон дода мешавад.
Матни аслии ҳар идора нигоҳ дошта мешавад, бинобар ин забонро ҳар вақт иваз кардан мумкин аст.
"""
import re

from . import config
from .i18n_data import TEMPLATES, TR

LANGS = [("tg", "Тоҷикӣ", "TJ"), ("ru", "Русский", "RU"), ("en", "English", "EN")]
_IDX = {"ru": 0, "en": 1}

_lang = "tg"
_COUNT = re.compile(r"^(.*\S)\s*\((\d+)\)$", re.S)
_cache = {}
_CYR = re.compile("[А-Яа-яӮӯҚқҲҳҶҷҒғӢӣЁё]")

# Матнҳои динамикӣ: "Фармоиш · {} дона" -> regex
_PATTERNS = []
for _src, _dst in TEMPLATES.items():
    _parts = _src.split("{}")
    _rx = re.compile("^" + "(.+?)".join(re.escape(p) for p in _parts) + "$", re.S)
    _PATTERNS.append((_rx, _src.count("{}"), _dst))
# дарозтарин қолибҳо аввал (дақиқтар)
_PATTERNS.sort(key=lambda x: -len(x[0].pattern))


def lang():
    return _lang


def register(src, ru="", en=""):
    """Тарҷумаи матни динамикӣ (масалан, номи маҳсулот аз база) илова мекунад."""
    if not isinstance(src, str) or not src.strip() or not (ru or en):
        return
    old = TR.get(src, (src, src))
    TR[src] = ((ru or "").strip() or old[0], (en or "").strip() or old[1])
    _UP.pop(src.upper(), None)
    _cache.clear()


_UP = {}


def _upper_row(text):
    if not _UP:
        for k, v in TR.items():
            _UP.setdefault(k.upper(), v)
    return _UP.get(text)


def set_lang(code):
    global _lang
    _lang = code if code in ("tg", "ru", "en") else "tg"
    config.LANG = _lang
    _cache.clear()


def t(text):
    """Тарҷумаи як сатр ба забони ҷорӣ (агар тарҷума набошад — худи сатр)."""
    if _lang == "tg" or not isinstance(text, str) or not text or not _CYR.search(text):
        return text
    hit = _cache.get(text)
    if hit is not None:
        return hit
    out = _translate(text)
    if len(_cache) > 5000:
        _cache.clear()
    _cache[text] = out
    return out


def _translate(text):
    i = _IDX[_lang]
    row = TR.get(text)
    if row is not None:
        return row[i]
    stripped = text.strip()
    if stripped != text and stripped in TR:
        return text.replace(stripped, TR[stripped][i])
    if text == text.upper():
        up = _upper_row(text)
        if up is not None:
            return up[i].upper()
    for rx, n, dst in _PATTERNS:
        m = rx.match(text)
        if m:
            args = [t(g) for g in m.groups()]
            try:
                return dst[i].format(*args)
            except (IndexError, KeyError):
                return text
    # «Дар роҳ (3)» — матн ва шумора
    m = _COUNT.match(text)
    if m:
        head = t(m.group(1))
        if head != m.group(1):
            return f"{head} ({m.group(2)})"
    # «Сиёҳ · M», «Футболка · 2 дона» — ҳар қисмро алоҳида
    if " · " in text:
        parts = text.split(" · ")
        out = [t(x) for x in parts]
        if out != parts:
            return " · ".join(out)
    # сатрҳои бисёрсатра: ҳар сатрро алоҳида
    if "\n" in text:
        return "\n".join(t(line) for line in text.split("\n"))
    return text


# --------------------------------------------------------------- дарахти UI
_TEXT_PROPS = ("label", "hint_text", "helper_text", "error_text", "prefix_text", "suffix_text", "counter_text",
               "text", "tooltip", "semantics_label")


def _children(c):
    try:
        kids = c._get_children()
    except Exception:  # noqa: BLE001
        return []
    return kids if isinstance(kids, list) else []


def _swap(c, prop, value):
    """Матни идораро тарҷума мекунад ва аслашро нигоҳ медорад."""
    store = c.__dict__.setdefault("_i18n_src", {})
    prev = store.get(prop)
    # агар код матнро иваз накарда бошад, манбаъ ҳамон матни аслии пешина аст
    source = prev[0] if prev is not None and value == prev[1] else value
    out = t(source)
    store[prop] = (source, out)
    if out != value:
        try:
            setattr(c, prop, out)
        except Exception:  # noqa: BLE001
            pass


def translate_control(c, _depth=0, _seen=None):
    if c is None or _depth > 200:
        return
    if _seen is None:
        _seen = set()
    if id(c) in _seen:
        return
    _seen.add(id(c))
    try:
        import flet as ft
    except Exception:  # noqa: BLE001
        return
    try:
        if getattr(c, "data", None) == "no-i18n":
            return
        if isinstance(c, ft.Text):
            v = c.value
            if isinstance(v, str) and (v and (_CYR.search(v) or "_i18n_src" in c.__dict__)):
                _swap(c, "value", v)
            for sp in (c.spans or []):
                if isinstance(getattr(sp, "text", None), str) and _CYR.search(sp.text or ""):
                    _swap(sp, "text", sp.text)
        elif isinstance(c, ft.dropdown.Option):
            if c.text is None and isinstance(c.key, str) and _CYR.search(c.key):
                c.text = c.key
        for prop in _TEXT_PROPS:
            try:
                v = getattr(c, prop, None)
            except Exception:  # noqa: BLE001
                continue
            if isinstance(v, str) and v and (_CYR.search(v) or "_i18n_src" in c.__dict__):
                _swap(c, prop, v)
            elif v is not None and not isinstance(v, str) and hasattr(v, "_get_children"):
                translate_control(v, _depth + 1, _seen)
    except Exception:  # noqa: BLE001
        pass
    for k in _children(c):
        translate_control(k, _depth + 1, _seen)


def translate_page(page, controls=None):
    seen = set()
    try:
        if controls:
            for c in controls:
                translate_control(c, 0, seen)
            return
        for v in list(page.views or []):
            translate_control(v, 0, seen)
        for o in list(page.overlay or []):
            translate_control(o, 0, seen)
    except Exception:  # noqa: BLE001
        pass


def install(page):
    """page.update-ро мепечонад, то пеш аз ҳар навсозӣ матнҳо тарҷума шаванд."""
    if getattr(page, "_i18n_installed", False):
        return
    original = page.update

    def update(*controls):
        # Барои тоҷикӣ (забони асосии код) дарахтро намегузарем — барнома тезтар кор мекунад.
        # Ҳангоми иваз кардани забон тамоми экранҳо аз нав сохта мешаванд, бинобар ин барқарор кардан лозим нест.
        if _lang != "tg":
            translate_page(page, controls)
        return original(*controls)

    try:
        page.update = update
        page._i18n_installed = True
    except Exception:  # noqa: BLE001
        pass

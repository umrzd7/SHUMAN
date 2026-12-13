"""Санҷиши забонҳо: ҳар экранро бо русӣ ва англисӣ мекушояд ва матнҳои тарҷуманашударо меёбад."""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from smoke_test import FakePage, FakeServer, walk  # noqa: E402
from shop import config, i18n, remote  # noqa: E402
from shop.app import ShumanApp  # noqa: E402
from shop.data import PRODUCTS  # noqa: E402

TAJIK = re.compile("[ӮӯҚқҲҳҶҷҒғӢӣ]")
CYR = re.compile("[А-Яа-яЁё]")
PROPS = ("value", "label", "hint_text", "helper_text", "error_text", "text", "tooltip", "prefix_text",
         "suffix_text")
# номҳои хоса, ки тарҷума намешаванд
ALLOW = {"Тоҷикӣ", "Русский", "SHUMAN", "Душанбе", "Салом"}  # «Салом» — паёми мизоҷ дар чати санҷишӣ


def visible_strings(page):
    out = []
    roots = list(page.views) + list(getattr(page, "opened", []))
    for r in roots:
        for c in walk(r):
            for p in PROPS:
                # дар stub матни аввали тугма дар value меафтад; дар flet-и ҳақиқӣ ин `text` аст
                if p == "value" and type(c).__name__ != "Text":
                    continue
                try:
                    v = getattr(c, p, None)
                except Exception:  # noqa: BLE001
                    v = None
                if isinstance(v, str) and v.strip():
                    out.append(v)
    return out


CHECKED = [0]


def bad_for(lang, s):
    CHECKED[0] += 1
    if s in ALLOW or any(a in s for a in ("Тоҷикӣ", "Русский")):
        return False
    if lang == "en":
        return bool(CYR.search(s) or TAJIK.search(s))
    from shop.i18n_data import TR
    if s in TR and TR[s][0] != s:  # калиди тоҷикӣ бетарҷума монд
        return True
    return bool(TAJIK.search(s))


def screens(app, page):
    p = PRODUCTS[0]
    routes = ["/", "/catalog", "/favorites", "/cart", "/profile", f"/product/{p['id']}", "/checkout",
              "/orders", "/page/privacy", "/page/delivery", "/contacts", "/chat", "/nope"]
    for r in routes:
        if r == "/checkout":
            app.store.add_to_cart(p["id"], p["colors"][0], p["sizes"][1], 1)
        yield r, r
    for mode in ("login", "signup", "forgot", "sent", "verify"):
        app.auth.mode = mode
        app.auth.form = getattr(app.auth, "form", {}) or {}
        yield f"/login [{mode}]", "/login"


def main():
    missing = {}
    server = FakeServer()
    orig = (config.SUPABASE_URL, config.SUPABASE_ANON_KEY, remote.http)
    config.SUPABASE_URL, config.SUPABASE_ANON_KEY = "https://x.supabase.co", "sb_publishable_" + "x" * 30
    remote.http = server.http
    try:
        for lang in ("ru", "en"):
            page = FakePage(390)
            page.store_has_cart = lambda: True
            app = ShumanApp(page)
            app.set_language(lang)
            assert i18n.lang() == lang
            for name, route in screens(app, page):
                page.route = None
                page.go(route)
                page.update()
                for s in visible_strings(page):
                    if bad_for(lang, s):
                        missing.setdefault(s, set()).add(f"{lang} {name}")
            # ҳисоби воридшуда
            app.cloud.login("user@x.tj", "pw")
            for route in ("/account", "/profile", "/orders", "/chat"):
                page.go(route)
                page.update()
                for s in visible_strings(page):
                    if bad_for(lang, s):
                        missing.setdefault(s, set()).add(f"{lang} {route}")
            app.cloud.logout()
            # панели админ
            app.cloud.login(FakeServer.ADMIN, "pw")
            app.cloud.seed_products()
            for route in ("/admin", "/admin/orders", "/admin/products", "/admin/settings", "/admin/staff", "/admin/banners",
                          "/admin/chats", "/admin/chat/1"):
                app.admin.orders = app.admin.products = app.admin.stats = app.admin.staff = None
                app.chat.inbox = None
                page.go(route)
                page.update()
                for s in visible_strings(page):
                    if bad_for(lang, s):
                        missing.setdefault(s, set()).add(f"{lang} {route}")
            for step in (1, 2, 3, 4):
                app.admin.edit.pop("new", None)
                page.go("/admin/product/new")
                app.admin.edit["new"]["_step"] = step
                app.refresh()
                page.update()
                for s in visible_strings(page):
                    if bad_for(lang, s):
                        missing.setdefault(s, set()).add(f"{lang} editor step {step}")
            app.cloud.logout()
            app.set_language("tg")
    finally:
        config.SUPABASE_URL, config.SUPABASE_ANON_KEY, remote.http = orig
    if missing:
        print(f"ТАРҶУМА НЕСТ: {len(missing)}")
        for s, where in sorted(missing.items()):
            print(repr(s), "|", ", ".join(sorted(where))[:80])
        sys.exit(1)
    assert CHECKED[0] > 500, f"too few strings checked: {CHECKED[0]}"
    print(f"✅ Ҳамаи экранҳо бо русӣ ва англисӣ пурра тарҷума шудаанд ({CHECKED[0]} матн санҷида шуд)")


if __name__ == "__main__":
    main()

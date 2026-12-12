"""Санҷиши худкор: ҳамаи экранҳо ва тугмаҳоро бе экран месанҷад.

Иҷро:  python tests/smoke_test.py
Агар ягон экран ё тугма хатогӣ диҳад — бо рамзи 1 хотима меёбад.
"""
import os
import sys
import traceback
from types import SimpleNamespace

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

import flet as ft  # noqa: E402

from shop.app import ShumanApp  # noqa: E402
from shop.data import PRODUCTS  # noqa: E402


class Storage(dict):
    def get(self, k):
        return dict.get(self, k)

    def set(self, k, v):
        self[k] = v
        return True


class FakePage:
    def __init__(self, width):
        self.width = width
        self.height = 800
        self.route = "/"
        self.views = []
        self.client_storage = Storage()
        self.opened = []
        self.urls = []
        self.on_route_change = self.on_view_pop = self.on_resized = None

    def update(self, *a):
        pass

    def go(self, route):
        self.route = route
        self.on_route_change(None)

    def open(self, c):
        self.opened.append(c)

    def close(self, c):
        pass

    def launch_url(self, url, *a, **k):
        self.urls.append(url)

    def set_clipboard(self, v):
        pass


def children(c):
    try:
        kids = c._get_children()
    except Exception:
        kids = []
    if not isinstance(kids, (list, tuple)):
        kids = []
    out = list(kids)
    for attr in ("appbar", "navigation_bar", "content", "title", "actions"):
        v = getattr(c, attr, None)
        if isinstance(v, list):
            out += v
        elif v is not None and hasattr(v, "__dict__") and not isinstance(v, str):
            out.append(v)
    seen, res = set(), []
    for k in out:
        if id(k) not in seen and hasattr(k, "_get_children"):
            seen.add(id(k))
            res.append(k)
    return res


def walk(c, depth=0):
    if depth > 60:
        return
    yield c
    for k in children(c):
        yield from walk(k, depth + 1)


ERRORS = []
CALLS = 0


def fire_all(page, route, app):
    global CALLS
    page.go(route)
    view = page.views[-1]
    handlers = []
    for c in walk(view):
        for ev in ("on_click", "on_change", "on_submit"):
            h = getattr(c, ev, None)
            if callable(h):
                handlers.append((c, ev, h))
    for c, ev, h in handlers:
        # ҳолатро барқарор кунем, то ҳар тугма дар ҳамон экран санҷида шавад
        page.route = route
        if not page.store_has_cart():
            app.store.add_to_cart(PRODUCTS[0]["id"], PRODUCTS[0]["colors"][0], PRODUCTS[0]["sizes"][1], 2)
        try:
            CALLS += 1
            h(SimpleNamespace(control=c, data=None, page=page))
        except Exception:
            ERRORS.append(f"{route} [{type(c).__name__}.{ev}]\n{traceback.format_exc()}")
    # диалогҳо
    for d in list(page.opened):
        for c in walk(d):
            h = getattr(c, "on_click", None)
            if callable(h):
                try:
                    CALLS += 1
                    h(SimpleNamespace(control=c, data=None, page=page))
                except Exception:
                    ERRORS.append(f"{route} dialog\n{traceback.format_exc()}")
    page.opened.clear()


def run(width):
    page = FakePage(width)
    app = ShumanApp(page)
    page.store_has_cart = lambda: bool(app.store.cart)
    app.refresh()
    st = app.store
    st.add_to_cart("t01", "black", "L", 2)
    st.add_to_cart("p01", "beige", "32", 1)
    assert st.cart_count == 3, st.cart_count
    assert st.subtotal == 149 * 2 + 299
    assert st.apply_promo("shuman10") and st.discount == round(st.subtotal * 0.10)
    assert not st.apply_promo("XXX")
    st.toggle_fav("h01")
    routes = ["/", "/catalog", "/favorites", "/cart", "/profile", "/checkout", "/orders", "/nope"]
    routes += [f"/product/{p['id']}" for p in PRODUCTS] + ["/product/zzz"]
    for r in routes:
        fire_all(page, r, app)
    # фармоиш
    app.form.update({"name": "Фаридун", "phone": "+992 90 123 45 67", "address": "кӯчаи Рӯдакӣ 25"})
    st.add_to_cart("j01", "olive", "M", 1)
    order = st.place_order({"name": "Тест", "phone": "+992901234567", "city": "Хуҷанд", "address": "x 1",
                            "payment_label": "Нақд"})
    assert order["delivery"] == 45 and not st.cart
    fire_all(page, f"/success/{order['number']}", app)
    fire_all(page, "/orders", app)
    page.go("/success/none")
    # бояд ҳеҷ гоҳ экрани хатогӣ набошад
    for r in ["/", "/catalog", "/cart", "/profile", "/product/t01", "/checkout"]:
        page.go(r)
        txt = repr([getattr(c, "value", "") for c in walk(page.views[-1])])
        if "Хатогӣ рух дод" in txt:
            ERRORS.append(f"error view on {r}: {txt[:500]}")


if __name__ == "__main__":
    for w in (390, 800, 1400):
        run(w)
    print(f"Тугмаҳо санҷида шуданд: {CALLS}")
    if ERRORS:
        print(f"ХАТОГИҲО: {len(ERRORS)}")
        for e in ERRORS[:15]:
            print("-" * 60)
            print(e)
        sys.exit(1)
    print("✅ Ҳамааш бе хатогӣ кор мекунад")

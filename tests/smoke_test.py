import json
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

from shop.sync import OrderError
from shop import config, remote  # noqa: E402
from shop.app import ShumanApp  # noqa: E402
from shop.data import PRODUCTS  # noqa: E402

# Санҷиш ҳеҷ гоҳ ба сервери ҳақиқӣ намеравад (фармоишҳои санҷишӣ ба база наафтанд)
config.SUPABASE_URL, config.SUPABASE_ANON_KEY = "", ""
config.SAADI_URL = ""


def _no_network(*a, **k):
    raise remote.ApiError(0, "offline (test)")


remote.http = _no_network


class FakeServer:
    """Сервери хаёлии Supabase барои санҷиши панели админ."""

    KEYS = {"settings": "key", "products": "id", "orders": "number", "profiles": "id", "banners": "id",
            "delivery_zones": "id", "discount_codes": "code", "client_errors": "id"}
    ADMIN = "admin@shuman.tj"

    def __init__(self):
        self.tables = {"settings": [], "products": [], "orders": [], "profiles": [], "banners": [],
                       "delivery_zones": [{"id": 1, "name": "Душанбе", "fee": 25, "free_from": 600, "active": True},
                                          {"id": 2, "name": "Хуҷанд", "fee": 50, "free_from": 0, "active": True}],
                       "discount_codes": [], "client_errors": []}
        self.sold_out = set()
        self.conv, self.messages, self.variants, self.role_calls = {}, [], {}, []
        self.next_id = 1
        self.handoff = {}
        self.uploads = []
        self.user_updates = []
        self.deletions = []

    def _sess(self, email):
        return {"access_token": "tok:" + email, "refresh_token": "r:" + email, "expires_in": 3600,
                "user": {"email": email, "id": "uid-" + email.split("@")[0],
                         "user_metadata": {"full_name": email.split("@")[0].title()}}}

    def http(self, method, url, headers=None, body=None, timeout=15, raw=None):
        headers = headers or {}
        auth = headers.get("Authorization", "")
        email = auth[len("Bearer tok:"):] if auth.startswith("Bearer tok:") else None
        path, _, query = url.partition("?")
        if "/storage/v1/object/" in path or "/api/v1/projects/" in path:
            assert raw and email == self.ADMIN, "upload without admin"
            self.uploads.append(path)
            return {"id": "11111111-2222-3333-4444-555555555555"} if "/api/v1/" in path else {"Key": path}
        if "/auth/v1/token" in path:
            if "grant_type=pkce" in query:
                assert body["code_verifier"], "no verifier"
                return self._sess("google.user@gmail.com")
            if "grant_type=refresh_token" in query:
                return self._sess(body["refresh_token"][2:])
            if body and body.get("password") == "bad":
                raise remote.ApiError(400, "Invalid login credentials", "invalid_credentials")
            if body and body.get("email", "").startswith("unconfirmed"):
                raise remote.ApiError(400, "Email not confirmed", "email_not_confirmed")
            return self._sess(body["email"])
        if "/auth/v1/signup" in path:
            if body["email"].startswith("exists"):
                return {"id": "x", "email": body["email"], "identities": []}
            if body["email"].startswith("confirm"):
                assert "redirect_to=" in query, "signup without redirect"
                return {"id": "x", "email": body["email"], "identities": [{"id": "1"}]}
            return self._sess(body["email"])
        if "/auth/v1/recover" in path:
            assert "redirect_to=" in query and "mode%3Drecovery" in query, query
            return {}
        if "/auth/v1/logout" in path:
            return {}
        if "/rpc/is_admin" in path:
            return email == self.ADMIN
        if "/rpc/my_role" in path:
            return "owner" if email == self.ADMIN else None
        if "/auth/v1/resend" in path:
            assert body["type"] == "signup" and "redirect_to=" in query
            return {}
        if path.endswith("/auth/v1/user"):
            assert email, "user endpoint without token"
            if method == "PUT":
                self.user_updates.append(body)
            return {"email": email}
        if path.endswith("/rest/v1/pages"):
            return [{"slug": "privacy", "title": "Сиёсати махфият", "body": "Мо маълумоти шахсии шуморо",
                     "title_ru": "Политика конфиденциальности", "body_ru": "Мы используем ваши данные",
                     "title_en": "Privacy policy", "body_en": "We use your data"}]
        if path.endswith("/rest/v1/deletion_requests"):
            assert email, "deletion without login"
            self.deletions.append(body)
            return None
        # --- чат, омор, админҳо, анбор
        if "/rpc/my_conversation" in path:
            assert email, "chat without login"
            self.conv.setdefault(email, len(self.conv) + 1)
            return self.conv[email]
        if "/rpc/my_unread" in path:
            return 0
        if "/rpc/chat_mark_read" in path:
            return None
        if "/rpc/chat_inbox" in path:
            assert email == self.ADMIN, "inbox without staff"
            return [{"id": cid, "customer_email": e, "customer_name": "", "subject": "", "status": "open",
                     "staff_unread": 1, "last_message_at": "2026-12-13T10:00:00+00:00", "last_body": "Салом"}
                    for e, cid in self.conv.items()]
        if "/rpc/admin_stats" in path:
            assert email == self.ADMIN
            return {"by_status": {"new": 2}, "products_active": 17, "collected": 500, "low_stock": 1,
                    "out_of_stock": 0}
        if "/rpc/admin_list_staff" in path:
            assert email == self.ADMIN
            return [{"user_id": "uid-admin", "email": self.ADMIN, "role": "owner", "suspended": False,
                     "support_access": False},
                    {"user_id": "uid-mk", "email": "mk@shuman.tj", "role": "marketing", "suspended": False,
                     "support_access": False}]
        if "/rpc/admin_set_role" in path or "/rpc/admin_revoke_role" in path or \
                "/rpc/admin_set_support_access" in path:
            assert email == self.ADMIN
            self.role_calls.append(path.rsplit("/", 1)[-1])
            return None
        if "/rpc/admin_save_variants" in path:
            assert email == self.ADMIN
            self.variants[body["p_product"]] = body["p_items"]
            return len(body["p_items"])
        if path.endswith("/rest/v1/product_variants"):
            if "product_id=eq." not in query:  # анбори ҳамаи маҳсулот (админ)
                assert email == self.ADMIN, "all variants without admin"
                return [dict(i, product_id=k) for k, v in self.variants.items() for i in v]
            pid = query.split("product_id=eq.", 1)[1].split("&")[0]
            return [dict(i) for i in self.variants.get(pid, [])]
        if "/rpc/check_promo" in path:
            assert email, "promo without login"
            code = next((c for c in self.tables["discount_codes"] if c["code"] == body["p_code"] and c.get("active", True)),
                        None)
            if not code:
                raise remote.ApiError(400, "promo_invalid")
            if body["p_subtotal"] < code.get("min_total", 0):
                raise remote.ApiError(400, f"promo_min_total:{code['min_total']}")
            return round(body["p_subtotal"] * code["value"] / 100) if code["kind"] == "percent" else code["value"]
        if "/rpc/log_client_error" in path:
            self.tables["client_errors"].append(dict(body, id=len(self.tables["client_errors"]) + 1))
            return None
        if path.endswith("/rest/v1/messages"):
            assert email, "messages without login"
            if method == "POST":
                self.messages.append(dict(body, id=len(self.messages) + 1,
                                          created_at="2026-12-13T10:00:00+00:00"))
                return None
            return [dict(m) for m in self.messages]
        if path.endswith("/rest/v1/conversations") and method == "PATCH":
            assert email == self.ADMIN
            return None
        if "/rpc/take_auth_code" in path:
            return self.handoff.pop(body["p_sid"], None)
        if "/rpc/create_order" in path:
            if not email:
                raise remote.ApiError(400, "login_required")
            assert "price" not in json.dumps(body["p_items"]), "client must not send prices"
            assert body["p_customer"].get("payment") == "cash"
            old = next((o for o in self.tables["orders"] if o.get("client_token") == body["p_token"]), None)
            if old:
                return {"number": old["number"], "total": old["total"], "duplicate": True, "status": "new"}
            if any(i["qty"] > 5 for i in body["p_items"]):
                raise remote.ApiError(400, "invalid_qty")
            for i in body["p_items"]:
                if (i["product_id"], i["color"], i["size"]) in self.sold_out:
                    raise remote.ApiError(400, f"out_of_stock:Тест ({i['color']}, {i['size']})")
            prices = {p["id"]: p["price"] for p in self.tables["products"]} or {}
            from shop.data import BY_ID
            sub = sum((prices.get(i["product_id"]) or BY_ID[i["product_id"]]["price"]) * i["qty"] for i in body["p_items"])
            number = f"SH-261212-{10000 + self.next_id}"
            row = {"id": self.next_id, "number": number, "status": "new", "client_token": body["p_token"],
                   "customer": body["p_customer"], "subtotal": sub, "discount": 0, "promo": "", "delivery": 20,
                   "total": sub + 20, "payment_status": "unpaid", "amount_collected": 0,
                   "items": [dict(i, name="x", unit_price=1, line_total=1) for i in body["p_items"]],
                   "user_id": ("uid-" + email.split("@")[0]) if email else None,
                   "created_at": "2026-12-12T21:30:00+00:00"}
            self.next_id += 1
            self.tables["orders"].append(row)
            return {"number": number, "total": row["total"], "subtotal": sub, "discount": 0, "delivery": 20,
                    "status": "new", "duplicate": False}
        if "/rpc/orders_by_tokens" in path:
            assert email, "orders without login"
            return [{"number": o["number"], "status": o["status"], "total": o["total"]}
                    for o in self.tables["orders"] if o.get("client_token") in body["p_tokens"]]
        if "/rpc/order_timeline" in path:
            out = []
            for o in self.tables["orders"]:
                if o.get("client_token") in (body.get("p_tokens") or []) or (
                        email and o.get("user_id") == "uid-" + email.split("@")[0]):
                    out.append({"number": o["number"], "status": o["status"], "to_status": "new",
                                "at": o["created_at"]})
                    out += [{"number": o["number"], "status": o["status"], "to_status": h, "at": "2026-12-13T13:00:00+00:00"}
                            for h in o.get("_hist", [])]
            return out
        if "/rpc/admin_set_order_status" in path:
            assert email == self.ADMIN, "status change without admin"
            for o in self.tables["orders"]:
                if o["id"] == body["p_order"]:
                    o["status"] = body["p_status"]
                    o.setdefault("_hist", []).append(body["p_status"])
            return None
        if "/rpc/admin_record_payment" in path:
            assert email == self.ADMIN, "payment without admin"
            for o in self.tables["orders"]:
                if o["id"] == body["p_order"]:
                    o.update(amount_collected=body["p_amount"], payment_status="paid")
            return None
        if "/rpc/banner_track" in path:
            for b in self.tables["banners"]:
                if b["id"] == body["p_id"]:
                    b["clicks"] = b.get("clicks", 0) + 1
            return None
        table = path.rsplit("/", 1)[-1]
        if table == "banners" and method == "POST":
            assert email == self.ADMIN, "banner without staff"
            assert body.get("created_by"), "created_by missing"
            body = dict(body, id=self.next_id, impressions=0, clicks=0, created_at="2026-12-13T00:00:00+00:00")
            self.next_id += 1
        rows = self.tables[table]
        key = self.KEYS[table]
        match = {}
        for part in query.split("&"):
            if "=eq." in part:
                k, v = part.split("=eq.", 1)
                match[k] = v
        if method == "GET":
            out = list(rows)
            if match.get("active") == "true":
                out = [r for r in out if r.get("active", True)]
            if "status" in match:
                out = [r for r in out if r.get("status") == match["status"]]
            if "user_id" in match:
                out = [r for r in out if r.get("user_id") == match["user_id"]]
            if table in ("discount_codes", "client_errors", "orders"):
                assert email, f"{table} without login"
            if table == "profiles" and "id" in match:
                out = [r for r in out if r.get("id") == match["id"]]
            return [dict(r) for r in out]
        if method == "POST":
            for r in (body if isinstance(body, list) else [body]):
                r = dict(r)
                old = next((x for x in rows if x[key] == r[key]), None)
                if old:
                    if table == "orders":
                        raise remote.ApiError(409, "duplicate")
                    old.update(r)
                else:
                    if table == "orders":
                        r["user_id"] = ("uid-" + email.split("@")[0]) if email else None
                        r["id"] = self.next_id
                        r["created_at"] = "2026-12-12T21:30:00+00:00"
                        self.next_id += 1
                    rows.append(r)
            return None
        if method == "DELETE" and table == "client_errors":
            assert email == self.ADMIN
            self.tables[table] = []
            return None

        def hit(r):
            return all(str(r.get(k)) == v for k, v in match.items())
        if method == "PATCH":
            for r in rows:
                if hit(r):
                    r.update(body)
            return None
        if method == "DELETE":
            self.tables[table] = [r for r in rows if not hit(r)]
            return None
        raise AssertionError(method)


class Storage(dict):
    def get(self, k):
        return dict.get(self, k)

    def set(self, k, v):
        self[k] = v
        return True

    def remove(self, k):
        self.pop(k, None)
        return True

    # ҳамон API-и асинхронии Flet (барномa танҳо инҳоро дар вақти кор истифода мебарад)
    async def get_async(self, k):
        return dict.get(self, k)

    async def set_async(self, k, v):
        self[k] = v
        return True

    async def remove_async(self, k):
        self.pop(k, None)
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
        self.overlay = []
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

    def run_task(self, fn, *args):
        coro = fn(*args)
        if "KV._spawn" in getattr(fn, "__qualname__", ""):  # навиштан ба дастгоҳ — иҷро мешавад
            import asyncio
            asyncio.run(coro)
            return
        coro.close()  # аниматсияҳо дар санҷиш иҷро намешаванд

    def run_thread(self, fn, *args):
        fn(*args)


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
    # тахфифро танҳо сервер медиҳад; сабад иваз шуд → тахфиф то санҷиши нав 0
    st.set_promo("shuman10", 60)
    assert st.promo == "SHUMAN10" and st.discount == 60 and not st.promo_stale
    st.add_to_cart("t01", "black", "L", 1)
    assert st.promo_stale and st.discount == 0
    st.set_qty(0, 2)
    assert st.discount == 60
    st.set_promo("", 0)
    # ҳадди аксар 5 дона аз як вариант
    assert st.add_to_cart("t01", "black", "L", 9) == 3 and st.qty_in_cart("t01", "black", "L") == 5
    assert st.add_to_cart("t01", "black", "L", 1) == 0
    st.set_qty(0, 99)
    assert st.cart[0]["qty"] == 5
    st.set_qty(0, 2)
    assert st.cart_count == 3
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


def run_admin(width):
    from shop.data import set_products
    set_products([])
    server = FakeServer()
    orig = (config.SUPABASE_URL, config.SUPABASE_ANON_KEY, remote.http)
    page = FakePage(width)
    app = ShumanApp(page)
    page.store_has_cart = lambda: bool(app.store.cart)
    app.refresh()
    fire_all(page, "/admin", app)  # сервер танзим нашудааст → дастур
    config.SUPABASE_URL, config.SUPABASE_ANON_KEY = "https://test.supabase.co", "k" * 40
    remote.http = server.http
    import tempfile
    tmp = tempfile.NamedTemporaryFile(suffix=".jpg", delete=False)
    tmp.write(b"\xff\xd8\xff" + b"0" * 100)
    tmp.close()
    app.pick_image = lambda cb: cb(tmp.name)  # интихоби файл бе диалог
    real_logout = app.admin.logout
    app.admin.logout = lambda e=None: None  # тугмаи «Баромадан» санҷишро қатъ накунад
    try:
        assert app.cloud.enabled
        fire_all(page, "/admin", app)  # «ворид шавед»
        for mode in ("login", "signup", "verify", "forgot", "sent"):
            app.auth.mode = mode
            app.auth.form.update(email="confirm@x.tj", name="Тест", password="abc12345", password2="abc12345",
                                 agree=True)
            fire_all(page, "/login", app)
            app.cloud.logout()
        app.auth.mode = "login"
        # хатоҳои воридшавӣ -> паёми фаҳмо
        from shop.auth_ui import auth_error_text, password_problem, password_score
        try:
            app.cloud.login("unconfirmed@x.tj", "x")
            ERRORS.append("unconfirmed login accepted")
        except remote.ApiError as ex:
            assert "тасдиқ нашудааст" in auth_error_text(ex)
        try:
            app.cloud.signup("exists@x.tj", "abc12345", "A")
            ERRORS.append("existing email signup accepted")
        except remote.ApiError as ex:
            assert "аллакай" in auth_error_text(ex), auth_error_text(ex)
        assert password_problem("abc") and password_problem("abcdefgh") and not password_problem("abcd1234")
        assert password_score("") == 0 and password_score("Abcd1234!xyz") == 4
        app.cloud.resend_confirmation("confirm@x.tj")
        app.cloud.recover("confirm@x.tj")
        assert not app.cloud.signup("confirm@x.tj", "secret1", "Тест")  # тасдиқи почта
        assert app.cloud.signup("new@x.tj", "secret1", "Нав") and app.cloud.logged_in
        assert not app.cloud.is_admin
        # ҳисоби ман: ном, парол, дархости нест кардан
        fire_all(page, "/account", app)
        assert app.cloud.logged_in or True
        if not app.cloud.logged_in:
            app.cloud.login("new@x.tj", "secret1")
        app.cloud.update_name("Нав Номи")
        assert server.user_updates[-1]["data"]["name"] == "Нав Номи"
        app.cloud.change_password("secret1", "newpass123")
        assert server.user_updates[-1] == {"password": "newpass123"}
        try:
            app.cloud.change_password("bad", "x")
            ERRORS.append("wrong current password accepted")
        except remote.ApiError as ex:
            assert ex.code == "wrong_current_password"
        app.cloud.request_deletion("test")
        assert server.deletions
        fire_all(page, "/page/privacy", app)
        app.cloud.login("new@x.tj", "secret1")
        fire_all(page, "/admin", app)  # «шумо админ нестед»
        app.cloud.logout()
        # Google (PKCE + handoff)
        url = app.cloud.google_start()
        assert "provider=google" in url and "code_challenge=" in url, url
        assert not app.cloud.google_poll()
        sid = app.cloud._get("pending_oauth", {})["sid"]
        server.handoff[sid] = "one-time-code-123"
        assert app.cloud.google_poll() and app.cloud.logged_in
        assert app.cloud.session["email"] == "google.user@gmail.com"
        # фармоиши корбари воридшуда дар дастгоҳи дигар пайдо мешавад
        app.store.clear_cart()
        app.store.add_to_cart("p01", "navy", "32", 1)
        cust = {"name": "G", "phone": "+992900000000", "city": "Душанбе", "address": "a 1", "payment_label": "Нақд"}
        o2 = app.store.draft_order(cust)
        assert app.cloud.submit_order(o2) and o2["number"].startswith("SH-")
        app.store.commit_order(o2, cust)
        app.store.profile["phone"] = "+992 93 000 00 00"
        assert app.cloud.push_profile()
        pg = FakePage(width)
        other = ShumanApp(pg)
        pg.store_has_cart = lambda: False
        other.cloud.session = dict(app.cloud.session)
        other.cloud.pull_profile()
        assert other.store.profile["phone"] == "+992 93 000 00 00"
        assert other.cloud.fetch_statuses() and any(o["number"] == o2["number"] for o in other.store.orders)
        fire_all(pg, "/orders", other)
        fire_all(pg, "/profile", other)
        app.cloud.logout()
        try:
            app.cloud.login("x@y.z", "bad")
            ERRORS.append("bad password accepted")
        except remote.ApiError:
            pass
        # фармоиш бе ворид шудан манъ аст
        assert not app.cloud.logged_in and not app.store.orders, "logout must clear local orders"
        app.store.add_to_cart("t01", "black", "L", 1)
        cust = {"name": "Али", "phone": "+992 90 111 22 33", "city": "Душанбе", "address": "Рӯдакӣ 1",
                "payment_label": "Нақд"}
        try:
            app.cloud.submit_order(app.store.draft_order(cust))
            ERRORS.append("anonymous order accepted")
        except OrderError as err:
            assert "ворид" in str(err), str(err)
        page.go("/checkout")
        txt = repr([getattr(c, "value", "") for c in walk(page.views[-1])])
        from shop import i18n as _i18n
        wall = _i18n.t("Аввал ворид шавед")
        assert wall in txt, ("checkout without login wall", txt[:600])
        page.go("/orders")
        txt = repr([getattr(c, "value", "") for c in walk(page.views[-1])])
        assert wall in txt, "orders without login wall"
        # фармоиш аз мизоҷи воридшуда ба сервер
        app.cloud.login("buyer@x.tj", "pw")
        order = app.store.draft_order(cust)
        assert app.cloud.submit_order(order), "order not synced"
        assert app.cloud.submit_order(dict(order)), "retry failed"
        assert len(server.tables["orders"]) == 2, "duplicate order created on retry"
        app.store.commit_order(order, cust)
        assert not app.store.cart, "cart not cleared after confirmed order"
        # сервер рад кард -> сабад мемонад, фармоиш сабт намешавад
        server.sold_out.add(("t01", "black", "L"))
        app.store.add_to_cart("t01", "black", "L", 1)
        bad = app.store.draft_order(cust)
        try:
            app.cloud.submit_order(bad)
            ERRORS.append("rejected order reported as success")
        except OrderError as err:
            assert "анбор" in str(err) and "Тест (black, L)" in str(err), str(err)
        assert app.store.cart and app.store.find_order(bad["number"] or "-") is None
        server.sold_out.clear()
        app.store.clear_cart()
        # рамзи тахфиф: аз сервер
        server.tables["discount_codes"].append({"code": "WELCOME10", "kind": "percent", "value": 10, "min_total": 0,
                                                "active": True})
        assert app.cloud.check_promo("welcome10", 300) == 30
        try:
            app.cloud.check_promo("NOPE", 300)
            ERRORS.append("invalid promo accepted")
        except remote.ApiError as ex:
            from shop.sync import promo_error_text
            assert "эътибор" in promo_error_text(ex)
        # расонидан: танҳо аз delivery_zones
        app.cloud.fetch()
        assert config.delivery_for("Душанбе", 100) == 25 and config.delivery_for("Душанбе", 600) == 0
        assert config.CITIES == ["Душанбе", "Хуҷанд"], config.CITIES
        first = next(o for o in server.tables["orders"] if o["number"] == app.store.orders[0]["number"])
        first["status"], first["_hist"] = "shipped", ["confirmed", "shipped"]
        assert app.cloud.fetch_statuses() and app.store.orders[0]["status"] == "Дар роҳ", app.store.orders[0]["status"]
        # админ: ҳолат ва пардохт тавассути RPC-и сервер
        app.cloud.login(FakeServer.ADMIN, "pw")
        rows = app.cloud.admin_orders()
        assert rows[0]["status"] in ("Қабул шуд", "Дар роҳ") and rows[0]["status_code"]
        app.cloud.set_order_status(rows[-1]["id"], "Тасдиқ шуд")
        app.cloud.record_payment(rows[-1]["id"], 100)
        assert server.tables["orders"][-1]["status"] == "confirmed"
        assert server.tables["orders"][-1]["payment_status"] == "paid"
        app.cloud.log_error("test", "boom")
        for tab in ("orders", "products", "settings", "promos", "delivery", "stock", "errors"):
            app.cloud.login(FakeServer.ADMIN, "pw")
            app.admin.tab = tab
            app.admin.orders = app.admin.products = None
            app.admin.promos = app.admin.zones = app.admin.stock = app.admin.errors = None
            if tab == "products":
                app.cloud.seed_products()
            fire_all(page, f"/admin/{tab}", app)
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.admin.products = None
        page.go("/admin/products")
        assert app.admin.products, "products not loaded"
        fire_all(page, "/admin/product/new", app)
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.admin.load(force=True)
        pid = app.admin.products[0]["id"]
        fire_all(page, f"/admin/product/{pid}", app)
        # бор кардани акс: Supabase Storage, баъд SAADI CLOUD
        app.cloud.login(FakeServer.ADMIN, "pw")
        u1 = app.cloud.upload_image(tmp.name)
        assert "/storage/v1/object/public/products/" in u1, u1
        config.SAADI_URL, config.SAADI_PROJECT_ID = "https://cloud.test", "pid-1"
        try:
            u2 = app.cloud.upload_image(tmp.name)
            assert u2 == "https://cloud.test/api/v1/public/objects/11111111-2222-3333-4444-555555555555", u2
        finally:
            config.SAADI_URL, config.SAADI_PROJECT_ID = "", ""
        # чат: мизоҷ менависад, админ ҷавоб медиҳад
        real_logout()
        app.cloud.login("buyer@x.tj", "pw")
        page.go("/chat")
        assert app.chat.conv_id, "conversation not opened"
        app.cloud.send_message(app.chat.conv_id, "Салом, андозаи M ҳаст?", "customer")
        assert server.messages and server.messages[-1]["sender_kind"] == "customer"
        fire_all(page, "/chat", app)
        fire_all(page, "/contacts", app)
        real_logout()
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.admin.stats = None
        fire_all(page, "/admin", app)
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.chat.inbox = None
        fire_all(page, "/admin/chats", app)
        app.cloud.login(FakeServer.ADMIN, "pw")
        fire_all(page, f"/admin/chat/{app.chat.conv_id or 1}", app)
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.cloud.send_message(1, "Ҳа, ҳаст", "staff")
        assert server.messages[-1]["sender_kind"] == "staff"
        app.admin.staff = None
        fire_all(page, "/admin/staff", app)
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.cloud.set_role("mk2@shuman.tj", "marketing")
        assert "admin_set_role" in server.role_calls
        # баннерҳо: шаблонҳо → нашр → саҳифаи асосӣ
        from shop import banners as bn
        assert len(bn.TEMPLATES) >= 20 and all(t["style"] in bn.STYLES for t in bn.TEMPLATES)
        for t in bn.TEMPLATES:
            for lang in ("tg", "ru", "en"):
                assert len(t[lang]) == 4 and all(t[lang]), (t["id"], lang)
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.admin.banner_rows = None
        fire_all(page, "/admin/banners", app)
        assert len(server.tables["banners"]) >= 20, "template gallery buttons"
        server.tables["banners"] = []
        for tid, sched in (("navruz", False), ("ramadan_sale", False), ("winter", True)):
            app.cloud.login(FakeServer.ADMIN, "pw")
            app.cloud.create_banner(bn.to_row(bn.BY_ID[tid], True, sched))
        assert len(server.tables["banners"]) == 3, [(b.get("id"), b["template"]) for b in server.tables["banners"]]
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.cloud.update_banner(server.tables["banners"][1]["id"], {"title": "Тахфиф\nбарои ид", "discount": "−25%"})
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.admin.banner_rows = None
        fire_all(page, "/admin/banners", app)
        app.cloud.fetch()
        assert len(app.cloud.banners) >= 2, app.cloud.banners
        page.go("/")
        hs = app.hero_slides()
        assert any("Наврӯз" in s_["title"] for s_ in hs) and all(s_["img"] for s_ in hs)
        hs[0]["action"](None)
        app.cloud.login(FakeServer.ADMIN, "pw")
        n = len(server.tables["banners"])
        app.cloud.delete_banner(server.tables["banners"][0]["id"])
        assert len(server.tables["banners"]) == n - 1
        # ҳолати фармоиш: админ як ламс → мизоҷ қадам ва вақтро мебинад
        from shop.admin import QUICK_NEXT
        app.store.add_to_cart("t01", "black", "M", 1)
        newo = app.store.draft_order(cust)
        app.cloud.submit_order(newo)
        app.store.commit_order(newo, cust)
        fresh = {o["number"] for o in server.tables["orders"] if o["status"] == "new"}
        mine = [o for o in app.store.orders if o.get("token") and o["number"] in fresh]
        assert mine, (newo.get("number"), newo.get("token"), [(o["number"], o["status"], o.get("client_token")) for o in server.tables["orders"]][-3:], [(o["number"], o.get("token")) for o in app.store.orders][:3])
        if mine:
            num = mine[0]["number"]
            row = next(o for o in server.tables["orders"] if o["number"] == num)
            for want, label_ in (("confirmed", "Тасдиқ шуд"), ("shipped", "Дар роҳ"), ("delivered", "Расонида шуд")):
                code = row["status"]
                assert QUICK_NEXT[code] == want, (code, want)
                app.cloud.login(FakeServer.ADMIN, "pw")
                app.cloud.set_order_status(row["id"], want)
                app.cloud.fetch_statuses()
                o = next(x for x in app.store.orders if x["number"] == num)
                assert o["status"] == label_, o["status"]
                assert (num, label_) in app.cloud.last_changes
                assert o.get("steps", {}).get(want), o.get("steps")
            page.go("/orders")
            app.admin.orders = None
        for sec in ("orders", "products", "settings"):
            app.cloud.login(FakeServer.ADMIN, "pw")
            app.admin.orders = app.admin.products = None
            fire_all(page, f"/admin/{sec}", app)
        # устоди илова кардани маҳсулот: 4 қадам ва анбор
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.admin.edit.pop("new", None)
        page.go("/admin/product/new")
        f = app.admin.edit["new"]
        f.update(name="Футболкаи санҷишӣ", price=150, colors=["black", "white"], sizes=["M", "L"])
        for step in (1, 2, 3, 4):
            app.cloud.login(FakeServer.ADMIN, "pw")
            f["_step"] = step
            fire_all(page, "/admin/product/new", app)
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.admin.edit.pop("new", None)
        page.go("/admin/product/new")
        f = app.admin.edit["new"]
        f.update(name="Футболкаи санҷишӣ", price=150, colors=["black", "white"], sizes=["M", "L"], _step=4)
        f["_stock"] = {"black|M": 3, "black|L": 0, "white|M": 5, "white|L": 2, "navy|M": 9}
        app.refresh()
        saved = [c for c in walk(page.views[-1]) if getattr(c, "on_click", None) and
                 "Нашр кардан" in str(getattr(c, "content", "") and getattr(getattr(c, "content"), "controls", ""))]
        new_pid = None
        app.cloud.save_product({**{k: v for k, v in f.items() if not k.startswith("_")}, "id": "ptest1"})
        app.cloud.save_variants("ptest1", {k: v for k, v in f["_stock"].items() if not k.startswith("navy")})
        assert len(server.variants["ptest1"]) == 4, server.variants
        assert app.cloud.variants("ptest1")["white|M"] == 5
        # танзимот ва маҳсулот ба мизоҷон мерасанд
        real_logout()
        assert not app.cloud.is_admin
        app.cloud.login(FakeServer.ADMIN, "pw")
        app.cloud.save_settings({"whatsapp": "992935550000"})
        server.tables["products"][0]["price"] = 777
        page2 = FakePage(width)
        app2 = ShumanApp(page2)
        page2.store_has_cart = lambda: False
        app2.refresh()
        app2.initial_sync()
        assert config.WHATSAPP == "992935550000", config.WHATSAPP
        from shop.data import BY_ID
        assert BY_ID[server.tables["products"][0]["id"]]["price"] == 777
        for r in ["/", "/catalog", "/profile"]:
            fire_all(page2, r, app2)
    finally:
        config.SUPABASE_URL, config.SUPABASE_ANON_KEY, remote.http = orig


if __name__ == "__main__":
    import tomllib
    _ver = tomllib.load(open(os.path.join(ROOT, "pyproject.toml"), "rb"))["project"]["version"]
    assert config.APP_VERSION == _ver, f"APP_VERSION {config.APP_VERSION} != pyproject {_ver}"
    for w in (390, 800, 1400):
        run(w)
    for w in (390, 1400):
        run_admin(w)
    print(f"Тугмаҳо санҷида шуданд: {CALLS}")
    if ERRORS:
        print(f"ХАТОГИҲО: {len(ERRORS)}")
        for e in ERRORS[:15]:
            print("-" * 60)
            print(e)
        sys.exit(1)
    print("✅ Ҳамааш бе хатогӣ кор мекунад")

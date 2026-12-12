"""Ҳамоҳангсозӣ бо сервер: маълумоти мағоза, воридшавӣ (почта / Google), фармоишҳо ва админ."""
import json
import secrets
import time
import urllib.parse

from . import config, remote
from .data import BY_ID, DEFAULT_PRODUCTS, normalize_product, set_products, to_row

ORDER_STATUSES = ["Қабул шуд", "Тасдиқ шуд", "Дар роҳ", "Расонида шуд", "Бекор шуд"]
K = "shuman."
PROFILE_KEYS = ("name", "phone", "city", "address")


class Cloud:
    def __init__(self, page, store, kv=None):
        self.page = page
        self.kv = kv or page.client_storage
        self.store = store
        self.last_error = ""
        self.session = self._get("session", None)
        if not isinstance(self.session, dict) or not self.session.get("access_token"):
            self.session = None
        self._load_cache()

    # --- storage helpers -------------------------------------------------
    def _get(self, name, default):
        try:
            raw = self.kv.get(K + name)
            return json.loads(raw) if isinstance(raw, str) else (raw if raw is not None else default)
        except Exception:
            return default

    def _set(self, name, value):
        try:
            if value is None:
                self.kv.remove(K + name)
            else:
                self.kv.set(K + name, json.dumps(value, ensure_ascii=False))
        except Exception:
            pass

    @property
    def enabled(self):
        return remote.configured()

    # --- маълумоти мағоза -----------------------------------------------
    def _load_cache(self):
        settings = self._get("cache.settings", None)
        if isinstance(settings, dict):
            config.apply_settings(settings)
        products = self._get("cache.products", None)
        if isinstance(products, list) and products:
            set_products(products)

    def _snapshot(self):
        return json.dumps([config.current_settings(), [to_row(p) for p in BY_ID.values()]],
                          ensure_ascii=False, sort_keys=True)

    def fetch(self):
        """Танзимот ва маҳсулотро аз сервер мегирад. True — агар чизе иваз шуд."""
        if not self.enabled:
            return False
        try:
            before = self._snapshot()
            rows = remote.select("settings", "select=key,value")
            settings = {r["key"]: r["value"] for r in rows if isinstance(r, dict) and "key" in r}
            config.apply_settings(settings)
            self._set("cache.settings", config.current_settings())
            products = remote.select("products", "select=*&active=eq.true&order=sort.asc,name.asc")
            if isinstance(products, list) and products:
                set_products(products)
                self._set("cache.products", products)
            self.last_error = ""
            return before != self._snapshot()
        except Exception as e:  # noqa: BLE001
            self.last_error = str(e)
            return False

    # --- воридшавӣ -------------------------------------------------------
    @property
    def logged_in(self):
        return bool(self.session and self.session.get("access_token"))

    @property
    def is_admin(self):
        return self.logged_in and bool(self.session.get("is_admin"))

    @property
    def user_label(self):
        if not self.logged_in:
            return ""
        return self.session.get("name") or self.session.get("email") or "Корбар"

    def _after_login(self, session):
        self.session = session
        try:
            session["is_admin"] = bool(remote.rpc("is_admin", {}, token=session["access_token"]))
        except Exception:
            session["is_admin"] = False
        self._set("session", session)
        self.pull_profile()
        return session

    def login(self, email, password):
        return self._after_login(remote.sign_in(email.strip(), password))

    def signup(self, email, password, name=""):
        """True — ворид шуд; False — почтаро тасдиқ кардан лозим."""
        s = remote.sign_up(email.strip(), password, name.strip())
        if s:
            if name and not s.get("name"):
                s["name"] = name.strip()
            self._after_login(s)
            if name:
                self.store.profile["name"] = name.strip()
                self.store.save_all()
                self.push_profile()
            return True
        return False

    def recover(self, email):
        remote.recover(email.strip())

    def google_start(self):
        """Пайванди воридшавӣ бо Google-ро месозад (PKCE + handoff)."""
        verifier, challenge = remote.pkce_pair()
        sid = secrets.token_urlsafe(24)
        self._set("pending_oauth", {"sid": sid, "verifier": verifier, "ts": time.time()})
        cb = config.AUTH_CALLBACK_URL + "?" + urllib.parse.urlencode(
            {"sid": sid, "s": config.SUPABASE_URL.strip().rstrip("/"), "k": config.SUPABASE_ANON_KEY.strip()})
        return remote.oauth_url("google", cb, challenge)

    def google_poll(self):
        """True — ворид шуд; False — ҳоло не (бори дигар санҷед)."""
        pending = self._get("pending_oauth", None)
        if not pending or time.time() - pending.get("ts", 0) > 600:
            raise remote.ApiError(408, "Вақт гузашт — аз нав «Бо Google» -ро пахш кунед")
        code = remote.rpc("take_auth_code", {"p_sid": pending["sid"]})
        if not code:
            return False
        session = remote.exchange_code(code, pending["verifier"])
        self._set("pending_oauth", None)
        self._after_login(session)
        return True

    def logout(self):
        if self.session:
            remote.sign_out(self.session.get("access_token"))
        self.session = None
        self._set("session", None)

    def token(self):
        if not self.logged_in:
            raise remote.ApiError(401, "Аввал ворид шавед")
        if time.time() >= float(self.session.get("expires_at", 0)):
            try:
                fresh = remote.refresh(self.session.get("refresh_token", ""))
                fresh["is_admin"] = self.session.get("is_admin", False)
                for k in ("name", "avatar"):
                    fresh[k] = fresh.get(k) or self.session.get(k, "")
                self.session = fresh
                self._set("session", self.session)
            except remote.ApiError as e:
                if e.status == 0:  # интернет нест — сессияро нигоҳ медорем
                    raise
                self.session = None
                self._set("session", None)
                raise remote.ApiError(401, "Вақти воридшавӣ тамом шуд, дубора ворид шавед")
        return self.session["access_token"]

    def _authed(self, fn, *args, **kw):
        """Бо токени корбар; агар кӯҳна бошад — як бор нав карда, дубора."""
        try:
            return fn(*args, token=self.token(), **kw)
        except remote.ApiError as e:
            if e.status == 401 and self.session:
                self.session["expires_at"] = 0
                return fn(*args, token=self.token(), **kw)
            raise

    # --- профили мизоҷ ---------------------------------------------------
    def pull_profile(self):
        if not self.logged_in:
            return False
        try:
            rows = self._authed(remote.select, "profiles", f"select=*&id=eq.{self.session.get('user_id', '')}")
        except Exception:
            return False
        prof = self.store.profile
        if rows:
            for k in PROFILE_KEYS:
                if rows[0].get(k):
                    prof[k] = rows[0][k]
        elif self.session.get("name") and not prof.get("name"):
            prof["name"] = self.session["name"]
        self.store.save_all()
        return True

    def push_profile(self):
        if not self.logged_in or not self.session.get("user_id"):
            return False
        row = {"id": self.session["user_id"], **{k: self.store.profile.get(k, "") for k in PROFILE_KEYS}}
        try:
            self._authed(remote.insert, "profiles", row, upsert=True)
            return True
        except Exception:
            return False

    # --- фармоишҳо -------------------------------------------------------
    @staticmethod
    def _order_row(o):
        return {
            "number": o["number"], "status": ORDER_STATUSES[0], "customer": o["customer"],
            "items": o["items"], "subtotal": o["subtotal"], "discount": o.get("discount", 0),
            "promo": o.get("promo", ""), "delivery": o.get("delivery", 0), "total": o["total"],
        }

    def submit_order(self, order):
        if not self.enabled:
            return False
        try:
            token = None
            if self.logged_in:
                try:
                    token = self.token()
                except remote.ApiError:
                    token = None
            remote.insert("orders", self._order_row(order), token=token)
            order["synced"] = True
        except remote.ApiError as e:
            order["synced"] = e.status == 409  # аллакай ҳаст
        except Exception:
            order["synced"] = False
        self.store.save_all()
        if order["synced"]:
            self.push_profile()
        return order["synced"]

    def push_pending(self):
        if not self.enabled:
            return
        for o in self.store.orders:
            if not o.get("synced"):
                self.submit_order(o)

    def fetch_statuses(self):
        """Ҳолати фармоишҳоро нав мекунад; корбари воридшуда фармоишҳояшро аз дигар дастгоҳҳо ҳам мегирад."""
        if not self.enabled:
            return False
        changed = False
        if self.logged_in:
            try:
                rows = self._authed(remote.select, "orders",
                                    f"select=*&user_id=eq.{self.session.get('user_id', '')}"
                                    "&order=created_at.desc&limit=100")
                known = {o["number"]: o for o in self.store.orders}
                for r in rows or []:
                    o = known.get(r.get("number"))
                    if o is None:
                        self.store.orders.append({
                            "number": r["number"], "date": _fmt(r.get("created_at")), "status": r.get("status", ""),
                            "synced": True, "customer": r.get("customer") or {}, "items": r.get("items") or [],
                            "subtotal": r.get("subtotal") or 0, "discount": r.get("discount") or 0,
                            "promo": r.get("promo") or "", "delivery": r.get("delivery") or 0,
                            "total": r.get("total") or 0,
                        })
                        changed = True
                    elif r.get("status") and r["status"] != o.get("status"):
                        o["status"] = r["status"]
                        changed = True
                if changed:
                    self.store.orders.sort(key=lambda o: _sortkey(o.get("date", "")), reverse=True)
            except Exception:
                pass
        nums = [o["number"] for o in self.store.orders if o.get("synced")]
        if nums:
            try:
                rows = remote.rpc("order_statuses", {"nums": nums[:100]}) or []
                st = {r["number"]: r["status"] for r in rows if isinstance(r, dict)}
                for o in self.store.orders:
                    if o["number"] in st and st[o["number"]] != o.get("status"):
                        o["status"] = st[o["number"]]
                        changed = True
            except Exception:
                pass
        if changed:
            self.store.save_all()
        return changed

    # --- админ -----------------------------------------------------------
    def refresh_admin_flag(self):
        if self.logged_in:
            try:
                self.session["is_admin"] = bool(self._authed(remote.rpc, "is_admin", {}))
                self._set("session", self.session)
            except Exception:
                pass
        return self.is_admin

    def admin_orders(self, status=None):
        q = "select=*&order=created_at.desc&limit=200"
        if status:
            q += "&status=eq." + urllib.parse.quote(status)
        return self._authed(remote.select, "orders", q)

    def set_order_status(self, order_id, status):
        self._authed(remote.update, "orders", {"id": order_id}, {"status": status})

    def delete_order(self, order_id):
        self._authed(remote.delete, "orders", {"id": order_id})

    def admin_products(self):
        rows = self._authed(remote.select, "products", "select=*&order=sort.asc,name.asc")
        return [p for p in (normalize_product(r) for r in rows) if p]

    def save_product(self, p):
        self._authed(remote.insert, "products", to_row(p), upsert=True)

    def delete_product(self, pid):
        self._authed(remote.delete, "products", {"id": pid})

    def seed_products(self):
        rows = [dict(to_row(p), sort=i * 10) for i, p in enumerate(DEFAULT_PRODUCTS)]
        self._authed(remote.insert, "products", rows, upsert=True)

    def save_settings(self, values):
        rows = [{"key": k, "value": v} for k, v in values.items()]
        self._authed(remote.insert, "settings", rows, upsert=True)
        config.apply_settings(values)
        self._set("cache.settings", config.current_settings())

    def upload_image(self, path):
        import os

        size = os.path.getsize(path)
        if size > 8 * 1024 * 1024:
            raise remote.ApiError(413, "Акс аз 8 МБ калон аст")
        ext = os.path.splitext(path)[1].lower()
        ctype = {".png": "image/png", ".webp": "image/webp", ".gif": "image/gif"}.get(ext, "image/jpeg")
        with open(path, "rb") as fh:
            data = fh.read()
        return self._authed(remote.upload_image, data, os.path.basename(path), ctype)


def _fmt(v):
    try:
        d, t = str(v)[:16].split("T")
        y, m, dd = d.split("-")
        return f"{dd}.{m}.{y} {t}"
    except (ValueError, AttributeError):
        return ""


def _sortkey(date):
    try:
        d, t = date.split(" ")
        dd, m, y = d.split(".")
        return f"{y}{m}{dd}{t}"
    except ValueError:
        return ""

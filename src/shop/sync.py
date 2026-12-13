"""Ҳамоҳангсозӣ бо сервер: маълумоти мағоза, воридшавӣ (почта / Google), фармоишҳо ва админ."""
import json
import secrets
import time
import urllib.parse

from . import banners as banners_mod
from . import config, remote
from .data import BY_ID, DEFAULT_PRODUCTS, normalize_product, set_products, to_row

# Ҳолатҳои фармоиш: рамзи сервер -> номи тоҷикӣ
STATUS_LABELS = {
    "new": "Қабул шуд", "confirmed": "Тасдиқ шуд", "processing": "Омода мешавад", "packed": "Бастабандӣ шуд",
    "shipped": "Дар роҳ", "delivered": "Расонида шуд", "cancelled": "Бекор шуд", "returned": "Баргардонида шуд",
}
STATUS_CODES = {v: k for k, v in STATUS_LABELS.items()}
ORDER_STATUSES = list(STATUS_LABELS.values())
# Гузаришҳои иҷозатдодашуда (ҳамон қоидаи сервер)
NEXT_STATUSES = {
    "new": ["confirmed", "cancelled"], "confirmed": ["processing", "packed", "shipped", "cancelled"],
    "processing": ["packed", "shipped", "cancelled"], "packed": ["shipped", "cancelled"],
    "shipped": ["delivered", "returned", "cancelled"], "delivered": ["returned"], "cancelled": [], "returned": [],
}
CUSTOMER_STEPS = ["Қабул шуд", "Тасдиқ шуд", "Дар роҳ", "Расонида шуд"]
STEP_OF = _STEP_OF = {"new": 0, "confirmed": 1, "processing": 1, "packed": 1, "shipped": 2, "delivered": 3}

ORDER_ERRORS = {
    "out_of_stock": "Баъзе андозаҳо ё рангҳо дигар дар анбор нестанд. Сабадро санҷед.",
    "product_unavailable": "Баъзе маҳсулот дигар фурӯхта намешавад. Онро аз сабад хориҷ кунед.",
    "invalid_name": "Номро дуруст нависед.",
    "invalid_phone": "Рақами телефонро дуруст нависед.",
    "invalid_address": "Суроғаро пурра нависед.",
    "invalid_city": "Шаҳрро интихоб кунед.",
    "invalid_qty": "Миқдори маҳсулот нодуруст аст.",
    "invalid_items": "Сабад холӣ аст.",
    "promo_invalid": "Рамзи тахфиф эътибор надорад.",
    "promo_min_total": "Барои ин рамз маблағи фармоиш кам аст.",
    "too_many_orders": "Фармоиш зиёд шуд. Каме дертар кӯшиш кунед ё ба мо занг занед.",
    "too_many_open_orders": "Шумо 3 фармоиши пардохтнашуда доред. Пас аз гирифтани онҳо фармоиши нав диҳед.",
    "login_required": "Барои фармоиш аввал ворид шавед.",
    "email_not_verified": "Аввал почтаи худро тасдиқ кунед (мактубро дар почта бинед).",
    "token_conflict": "Фармоиш фиристода нашуд. Боз кӯшиш кунед.",
}

PROMO_ERRORS = {
    "promo_invalid": "Ин рамз эътибор надорад ё мӯҳлаташ гузашт.",
    "promo_min_total": "Барои ин рамз маблағи фармоиш бояд аз {} смн зиёд бошад.",
}


def promo_error_text(err):
    msg = str(getattr(err, "message", err) or "")
    if msg.startswith("promo_min_total"):
        return PROMO_ERRORS["promo_min_total"].format(msg.split(":", 1)[-1].strip())
    if msg.startswith("promo_invalid"):
        return PROMO_ERRORS["promo_invalid"]
    if getattr(err, "status", None) == 0:
        return "Интернет нест. Пайвастро санҷед."
    if getattr(err, "status", None) == 401:
        return "Барои рамзи тахфиф аввал ворид шавед."
    return "Рамзро санҷидан нашуд. Боз кӯшиш кунед."


def status_label(code):
    return STATUS_LABELS.get(code, code or STATUS_LABELS["new"])


def step_index(label):
    return _STEP_OF.get(STATUS_CODES.get(label, ""), 0)


class OrderError(Exception):
    """Сервер фармоишро қабул накард (паём барои мизоҷ)."""


def order_error_text(err):
    msg = str(getattr(err, "message", err) or "")
    if msg.startswith("out_of_stock:"):
        return f"Дар анбор кофӣ нест: {msg.split(':', 1)[1].strip()}. Миқдорро кам кунед ё онро хориҷ кунед."
    if msg.startswith("promo_min_total"):
        return promo_error_text(err)
    for k, v in ORDER_ERRORS.items():
        if msg.startswith(k):
            return v
    if getattr(err, "status", None) == 0:
        return "Интернет нест. Пайвастро санҷед ва боз кӯшиш кунед — сабади шумо нигоҳ дошта шуд."
    return "Фармоиш фиристода нашуд. Боз кӯшиш кунед."
K = "shuman."
PROFILE_KEYS = ("name", "phone", "city", "address")


class Cloud:
    def __init__(self, page, store, kv=None):
        self.banners = []
        self.last_changes = []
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
        zones = self._get("cache.zones", None)
        if isinstance(zones, list) and zones:
            config.set_zones(zones)
        cached = self._get("cache.banners", None)
        if isinstance(cached, list):
            self.banners = [b for b in cached if isinstance(b, dict) and banners_mod.is_live(b)]
            banners_mod.register_translations(self.banners)

    def _snapshot(self):
        return json.dumps([config.current_settings(), config.DELIVERY_ZONES, [to_row(p) for p in BY_ID.values()],
                           [(b.get("id"), b.get("title"), b.get("updated_at")) for b in (self.banners or [])]],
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
            try:  # баннерҳои саҳифаи асосӣ (танҳо нашршуда ва дар мӯҳлат)
                brows = remote.select("banners", "select=*&status=eq.published&active=eq.true"
                                                 "&order=priority.asc,created_at.desc&limit=20") or []
                brows = [b for b in brows if banners_mod.is_live(b)]
                banners_mod.register_translations(brows)
                self.banners = brows
                self._set("cache.banners", brows)
            except Exception:  # noqa: BLE001
                pass
            try:  # минтақаҳои расонидан — манбаи ягонаи нархи расонидан
                zones = remote.select("delivery_zones", "select=name,fee,free_from,active&active=eq.true"
                                                        "&order=sort.asc,name.asc") or []
                if zones:
                    config.set_zones(zones)
                    self._set("cache.zones", zones)
            except Exception:  # noqa: BLE001
                pass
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
            role = remote.rpc("my_role", {}, token=session["access_token"])
            session["role"] = role if isinstance(role, str) else None
        except Exception:
            session["role"] = None
        session["is_admin"] = session["role"] in ("owner", "super_admin")
        self._set("session", session)
        self.pull_profile()
        return session

    def login(self, email, password):
        return self._after_login(remote.sign_in(email.strip().lower(), password))

    def signup(self, email, password, name=""):
        """True — ворид шуд; False — почтаро тасдиқ кардан лозим."""
        s = remote.sign_up(email.strip().lower(), password, name.strip())
        if name:
            self.store.profile["name"] = name.strip()
            self.store.save_all()
        if s:
            if name and not s.get("name"):
                s["name"] = name.strip()
            self._after_login(s)
            if name:
                self.push_profile()
            return True
        return False

    def resend_confirmation(self, email):
        remote.resend_confirmation(email.strip().lower())

    def recover(self, email):
        remote.recover(email.strip().lower())

    def change_password(self, current, new):
        """Пароли ҷориро месанҷад ва навро мегузорад."""
        email = self.session.get("email", "") if self.session else ""
        if not email:
            raise remote.ApiError(401, "Аввал ворид шавед")
        try:
            fresh = remote.sign_in(email, current)
        except remote.ApiError as e:
            if e.status in (400, 401):
                raise remote.ApiError(400, "Пароли ҷорӣ нодуруст аст", "wrong_current_password") from e
            raise
        for k in ("is_admin", "role"):
            fresh[k] = self.session.get(k)
        self.session = fresh
        self._set("session", fresh)
        remote.update_user({"password": new}, token=fresh["access_token"])

    def update_name(self, name):
        name = name.strip()
        self._authed(remote.update_user, {"data": {"name": name, "full_name": name}})
        self.session["name"] = name
        self._set("session", self.session)
        self.store.profile["name"] = name
        self.store.save_all()
        self.push_profile()

    def request_deletion(self, reason=""):
        self._authed(remote.insert, "deletion_requests", {"reason": reason[:1000]})

    def logout_everywhere(self):
        if self.session:
            try:
                remote.sign_out(self.token(), "global")
            except Exception:  # noqa: BLE001
                pass
        self.session = None
        self._set("session", None)
        self.store.clear_private()

    def save_language(self, lang):
        if self.logged_in:
            try:
                self._authed(remote.update, "profiles", {"id": self.session.get("user_id", "")}, {"language": lang})
            except Exception:  # noqa: BLE001
                pass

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
        self.store.clear_private()

    def token(self):
        if not self.logged_in:
            raise remote.ApiError(401, "Аввал ворид шавед")
        if time.time() >= float(self.session.get("expires_at", 0)):
            try:
                fresh = remote.refresh(self.session.get("refresh_token", ""))
                fresh["is_admin"] = self.session.get("is_admin", False)
                fresh["role"] = self.session.get("role")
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
    def submit_order(self, order):
        """Фармоишро ба сервер мефиристад. Нарх, тахфиф ва расониданро сервер ҳисоб мекунад.
        Танҳо вақте True бармегардонад, ки сервер фармоишро сабт кард; дар хато OrderError мебарорад."""
        if not self.enabled:
            raise OrderError("Мағоза ба сервер пайваст нест.")
        if not self.logged_in:
            raise OrderError(ORDER_ERRORS["login_required"])
        c = order["customer"]
        args = {
            "p_token": order["token"],
            "p_items": [{"product_id": i["pid"], "color": i["color"], "size": i["size"], "qty": i["qty"]}
                        for i in order["items"]],
            "p_customer": {k: c.get(k, "") for k in ("name", "phone", "city", "address", "comment")} | {"payment": "cash"},
            "p_promo": order.get("promo") or "",
        }
        try:
            r = self._authed(remote.rpc, "create_order", args)
        except remote.ApiError as e:
            self.log_error("create_order", e.message if e.status else "")
            raise OrderError(order_error_text(e)) from e
        if not isinstance(r, dict) or not r.get("number"):
            raise OrderError("Ҷавоби сервер нодуруст аст. Боз кӯшиш кунед.")
        order.update(number=r["number"], status=status_label(r.get("status")), synced=True)
        for k in ("total", "subtotal", "discount", "delivery"):
            if k in r:
                order[k] = int(r[k])
        return True

    def check_promo(self, code, subtotal):
        """Тахфифро сервер ҳисоб мекунад. ApiError — агар рамз нодуруст бошад."""
        code = (code or "").strip().upper()
        if not code:
            return 0
        return int(self._authed(remote.rpc, "check_promo", {"p_code": code, "p_subtotal": int(subtotal)}) or 0)

    def push_pending(self):
        """Фармоишҳои кӯҳна (версияи пешин), ки фиристода нашуда буданд, такроран фиристода намешаванд:
        нарх ва анбор метавонад иваз шуда бошад. Онҳо дар рӯйхат бо ишора мемонанд."""
        return

    def fetch_statuses(self):
        """Ҳолати фармоишҳоро нав мекунад; корбари воридшуда фармоишҳояшро аз дигар дастгоҳҳо ҳам мегирад."""
        if not self.enabled or not self.logged_in:
            return False
        changed = False
        before = {o["number"]: o.get("status") for o in self.store.orders}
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
                            "number": r["number"], "date": _fmt(r.get("created_at")), "status": status_label(r.get("status")),
                            "synced": True, "customer": r.get("customer") or {}, "items": r.get("items") or [],
                            "subtotal": r.get("subtotal") or 0, "discount": r.get("discount") or 0,
                            "promo": r.get("promo") or "", "delivery": r.get("delivery") or 0,
                            "total": r.get("total") or 0,
                        })
                        changed = True
                    elif r.get("status") and status_label(r["status"]) != o.get("status"):
                        o["status"] = status_label(r["status"])
                        changed = True
                if changed:
                    self.store.orders.sort(key=lambda o: _sortkey(o.get("date", "")), reverse=True)
            except Exception:
                pass
        tokens = [o["token"] for o in self.store.orders if o.get("synced") and o.get("token")]
        if tokens:
            try:
                rows = self._authed(remote.rpc, "orders_by_tokens", {"p_tokens": tokens[:100]}) or []
                st = {r["number"]: status_label(r["status"]) for r in rows if isinstance(r, dict)}
                for o in self.store.orders:
                    if o["number"] in st and st[o["number"]] != o.get("status"):
                        o["status"] = st[o["number"]]
                        changed = True
            except Exception:
                pass
        # вақти ҳар қадам (Қабул → Тасдиқ → Дар роҳ → Расонида) ва ҳолати охирин
        try:
            toks = [o["token"] for o in self.store.orders if o.get("token")][:100]
            rows = self._authed(remote.rpc, "order_timeline", {"p_tokens": toks})
            by_num = {}
            for r in rows or []:
                if isinstance(r, dict) and r.get("number"):
                    by_num.setdefault(r["number"], {"status": r.get("status"), "steps": {}})
                    by_num[r["number"]]["steps"][r.get("to_status") or "new"] = _local(r.get("at"))
            for o in self.store.orders:
                t = by_num.get(o["number"])
                if not t:
                    continue
                if t["steps"] != o.get("steps"):
                    o["steps"] = t["steps"]
                    changed = True
                lbl = status_label(t["status"])
                if lbl != o.get("status"):
                    o["status"] = lbl
                    changed = True
        except Exception:  # noqa: BLE001
            pass
        self.last_changes = [(o["number"], o["status"]) for o in self.store.orders
                             if o["number"] in before and before[o["number"]] != o.get("status")]
        if changed:
            self.store.save_all()
        return changed

    # --- админ -----------------------------------------------------------
    def refresh_admin_flag(self):
        if self.logged_in:
            try:
                role = self._authed(remote.rpc, "my_role", {})
                self.session["role"] = role if isinstance(role, str) else None
                self.session["is_admin"] = self.session["role"] in ("owner", "super_admin")
                self._set("session", self.session)
            except Exception:
                pass
        return self.is_admin

    def admin_orders(self, status=None, limit=100, offset=0):
        q = f"select=*&order=created_at.desc&limit={int(limit)}&offset={int(offset)}"
        if status:
            q += "&status=eq." + urllib.parse.quote(STATUS_CODES.get(status, status))
        rows = self._authed(remote.select, "orders", q) or []
        for r in rows:
            r["status_code"] = r.get("status") or "new"
            r["status"] = status_label(r["status_code"])
        return rows

    def set_order_status(self, order_id, status, note=""):
        code = STATUS_CODES.get(status, status)
        self._authed(remote.rpc, "admin_set_order_status", {"p_order": order_id, "p_status": code, "p_note": note})

    def record_payment(self, order_id, amount):
        self._authed(remote.rpc, "admin_record_payment", {"p_order": order_id, "p_amount": int(amount)})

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

    # --- нақш ва омор ----------------------------------------------------
    @property
    def role(self):
        return (self.session or {}).get("role") if self.logged_in else None

    @property
    def is_owner(self):
        return self.role == "owner"

    @property
    def is_staff(self):
        return self.role in ("owner", "super_admin", "marketing")

    def admin_stats(self, days=30):
        import datetime as _dt

        now = _dt.datetime.now(_dt.timezone.utc)
        start = now - _dt.timedelta(days=days)
        return self._authed(remote.rpc, "admin_stats", {"p_from": start.isoformat(),
                                                        "p_to": (now + _dt.timedelta(minutes=5)).isoformat()}) or {}

    # --- анбор (вариантҳо) ------------------------------------------------
    def variants(self, pid):
        rows = remote.select("product_variants",
                             "select=color,size,stock&product_id=eq." + urllib.parse.quote(pid)) or []
        return {f"{r['color']}|{r['size']}": int(r.get("stock") or 0) for r in rows if isinstance(r, dict)}

    def save_variants(self, pid, stock):
        items = [{"color": k.split("|", 1)[0], "size": k.split("|", 1)[1], "stock": max(0, int(v))}
                 for k, v in stock.items()]
        self._authed(remote.rpc, "admin_save_variants", {"p_product": pid, "p_items": items})

    # --- чат: мизоҷ ------------------------------------------------------
    def my_conversation(self, subject=""):
        return int(self._authed(remote.rpc, "my_conversation", {"p_subject": subject}))

    def my_unread(self):
        if not self.logged_in:
            return 0
        try:
            return int(self._authed(remote.rpc, "my_unread", {}) or 0)
        except Exception:  # noqa: BLE001
            return 0

    def messages(self, conv_id, after_id=0):
        q = (f"select=id,sender_id,sender_kind,body,image_url,created_at,read_at&conversation_id=eq.{int(conv_id)}"
             f"&id=gt.{int(after_id)}&order=id.asc&limit=200")
        return self._authed(remote.select, "messages", q) or []

    def send_message(self, conv_id, body, kind="customer"):
        body = (body or "").strip()[:4000]
        if not body:
            return
        self._authed(remote.insert, "messages", {"conversation_id": int(conv_id), "sender_kind": kind, "body": body,
                                                 "sender_id": self.session.get("user_id")})

    def chat_image_url(self, path):
        """Акси чат дар анбори пинҳон аст — пайванди 1-соата."""
        return self._authed(remote.sign_url, "chat", path)

    def mark_read(self, conv_id):
        try:
            self._authed(remote.rpc, "chat_mark_read", {"p_conversation": int(conv_id)})
        except Exception:  # noqa: BLE001
            pass

    # --- чат: корманд ----------------------------------------------------
    def chat_inbox(self):
        return self._authed(remote.rpc, "chat_inbox", {}) or []

    def set_conversation_status(self, conv_id, status):
        self._authed(remote.update, "conversations", {"id": int(conv_id)}, {"status": status})

    # --- баннерҳо (админ / маркетинг) -------------------------------------
    def admin_banners(self):
        return self._authed(remote.select, "banners", "select=*&order=priority.asc,created_at.desc&limit=100") or []

    def create_banner(self, row):
        row = dict(row, created_by=self.session.get("user_id"))
        self._authed(remote.insert, "banners", row)

    def update_banner(self, bid, values):
        values = dict(values, updated_at=_now_iso())
        self._authed(remote.update, "banners", {"id": int(bid)}, values)

    def delete_banner(self, bid):
        self._authed(remote.delete, "banners", {"id": int(bid)})

    def track_banner(self, bid, kind="click"):
        if not self.logged_in:  # танҳо корбарони воридшуда, як бор дар рӯз (сервер месанҷад)
            return
        try:
            self._authed(remote.rpc, "banner_track", {"p_id": int(bid), "p_kind": kind})
        except Exception:  # noqa: BLE001
            pass

    # --- рамзҳои тахфиф (админ) -------------------------------------------
    def admin_promos(self):
        return self._authed(remote.select, "discount_codes", "select=*&order=created_at.desc&limit=200") or []

    def save_promo(self, row, is_new):
        row = dict(row, code=str(row["code"]).strip().upper())
        if is_new:
            self._authed(remote.insert, "discount_codes", row)
        else:
            code = row.pop("code")
            self._authed(remote.update, "discount_codes", {"code": code}, row)

    def delete_promo(self, code):
        self._authed(remote.delete, "discount_codes", {"code": code})

    # --- минтақаҳои расонидан (админ) --------------------------------------
    def admin_zones(self):
        return self._authed(remote.select, "delivery_zones", "select=*&order=sort.asc,name.asc") or []

    def save_zone(self, row):
        row = {k: row[k] for k in ("name", "fee", "free_from", "active", "sort") if k in row}
        if row.get("id"):
            self._authed(remote.update, "delivery_zones", {"id": int(row["id"])}, row)
        else:
            self._authed(remote.insert, "delivery_zones", row)

    def update_zone(self, zid, values):
        self._authed(remote.update, "delivery_zones", {"id": int(zid)}, values)

    def delete_zone(self, zid):
        self._authed(remote.delete, "delivery_zones", {"id": int(zid)})

    # --- анбор (ҳамаи маҳсулот) --------------------------------------------
    def all_variants(self):
        rows = self._authed(remote.select, "product_variants",
                            "select=product_id,color,size,stock&order=product_id.asc,color.asc,size.asc&limit=5000") or []
        out = {}
        for r in rows:
            if isinstance(r, dict):
                out.setdefault(r["product_id"], {})[f"{r['color']}|{r['size']}"] = int(r.get("stock") or 0)
        return out

    # --- хатогиҳои барнома ---------------------------------------------------
    def log_error(self, place, message):
        """Хатогиро ба сервер мефиристад (барои админ). Ҳеҷ гоҳ худаш хато намедиҳад."""
        if not self.enabled or not message:
            return
        try:
            import sys as _sys

            args = {"p_place": str(place)[:120], "p_message": str(message)[:2000],
                    "p_platform": "web" if remote.IS_WEB else _sys.platform[:20], "p_version": config.APP_VERSION}
            if self.logged_in:
                self._authed(remote.rpc, "log_client_error", args)
            else:
                remote.rpc("log_client_error", args)
        except Exception:  # noqa: BLE001
            pass

    def admin_errors(self, limit=100):
        return self._authed(remote.select, "client_errors",
                            f"select=*&order=created_at.desc&limit={int(limit)}") or []

    def clear_errors(self):
        def run(token=None):
            return remote.http("DELETE", f"{remote._base()}/rest/v1/client_errors?id=gt.0",
                               remote._headers(token, "return=minimal"))
        self._authed(run)

    # --- админҳо ----------------------------------------------------------
    def list_staff(self):
        return self._authed(remote.rpc, "admin_list_staff", {}) or []

    def set_role(self, email, role):
        self._authed(remote.rpc, "admin_set_role", {"p_email": email.strip(), "p_role": role})

    def revoke_role(self, user_id):
        self._authed(remote.rpc, "admin_revoke_role", {"p_user": user_id})

    def set_support_access(self, user_id, allowed):
        self._authed(remote.rpc, "admin_set_support_access", {"p_user": user_id, "p_allowed": bool(allowed)})



def _now_iso():
    import datetime as _dt

    return _dt.datetime.now(_dt.timezone.utc).isoformat()


def _local(v):
    """Вақти сервер (UTC) → вақти маҳаллии дастгоҳ: «13.12 20:33»."""
    import datetime as _dt

    try:
        d = _dt.datetime.fromisoformat(str(v).replace("Z", "+00:00").replace(" ", "T"))
        if d.tzinfo is None:
            d = d.replace(tzinfo=_dt.timezone.utc)
        return d.astimezone().strftime("%d.%m %H:%M")
    except (ValueError, TypeError):
        return ""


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

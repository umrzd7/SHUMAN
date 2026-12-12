"""Ҳолати барнома: сабад, дӯстдоштаҳо, фармоишҳо ва профил.

Маълумот дар дастгоҳи корбар нигоҳ дошта мешавад (client_storage),
бинобар ин пас аз пӯшидани барнома гум намешавад.
"""
import json
import random
import time

from . import config
from .data import BY_ID

KEY = "shuman."


class Store:
    def __init__(self, page, kv=None):
        self.page = page
        self.kv = kv or page.client_storage
        self.cart = self._load("cart", [])          # [{pid, color, size, qty}]
        self.favorites = self._load("favs", [])     # [pid]
        self.orders = self._load("orders", [])      # [{...}]
        self.profile = self._load("profile", {"name": "", "phone": "", "city": "Душанбе", "address": ""})
        self.promo = self._load("promo", "")
        # тозакунии маълумоти кӯҳна / вайрон
        self.cart = [i for i in self.cart if isinstance(i, dict) and i.get("pid") in BY_ID]
        self.favorites = [p for p in self.favorites if p in BY_ID]
        if not isinstance(self.profile, dict):
            self.profile = {"name": "", "phone": "", "city": "Душанбе", "address": ""}

    def prune(self):
        """Маҳсулоте, ки админ нест кардааст, аз сабад ва дӯстдоштаҳо хориҷ мешавад."""
        cart = [i for i in self.cart if i.get("pid") in BY_ID]
        favs = [p for p in self.favorites if p in BY_ID]
        if cart != self.cart or favs != self.favorites:
            self.cart, self.favorites = cart, favs
            self._save("cart", self.cart)
            self._save("favs", self.favorites)
            return True
        return False

    # --- storage ---------------------------------------------------------
    def _load(self, name, default):
        try:
            raw = self.kv.get(KEY + name)
            if raw is None:
                return default
            value = json.loads(raw) if isinstance(raw, str) else raw
            return value if isinstance(value, type(default)) else default
        except Exception:
            return default

    def _save(self, name, value):
        try:
            self.kv.set(KEY + name, json.dumps(value, ensure_ascii=False))
        except Exception:
            pass

    def save_all(self):
        self._save("cart", self.cart)
        self._save("favs", self.favorites)
        self._save("orders", self.orders)
        self._save("profile", self.profile)
        self._save("promo", self.promo)

    # --- favorites -------------------------------------------------------
    def is_fav(self, pid):
        return pid in self.favorites

    def toggle_fav(self, pid):
        if pid in self.favorites:
            self.favorites.remove(pid)
        else:
            self.favorites.insert(0, pid)
        self._save("favs", self.favorites)
        return pid in self.favorites

    # --- cart ------------------------------------------------------------
    def add_to_cart(self, pid, color, size, qty=1):
        for item in self.cart:
            if item["pid"] == pid and item["color"] == color and item["size"] == size:
                item["qty"] = min(99, item["qty"] + qty)
                break
        else:
            self.cart.append({"pid": pid, "color": color, "size": size, "qty": qty})
        self._save("cart", self.cart)

    def set_qty(self, index, qty):
        if 0 <= index < len(self.cart):
            if qty <= 0:
                self.cart.pop(index)
            else:
                self.cart[index]["qty"] = min(99, qty)
            self._save("cart", self.cart)

    def remove(self, index):
        self.set_qty(index, 0)

    def clear_cart(self):
        self.cart = []
        self.promo = ""
        self._save("cart", self.cart)
        self._save("promo", self.promo)

    @property
    def cart_count(self):
        return sum(i["qty"] for i in self.cart)

    @property
    def subtotal(self):
        return sum(BY_ID[i["pid"]]["price"] * i["qty"] for i in self.cart if i["pid"] in BY_ID)

    def apply_promo(self, code):
        code = (code or "").strip().upper()
        if code in config.PROMO_CODES:
            self.promo = code
            self._save("promo", self.promo)
            return True
        return False

    @property
    def discount(self):
        pct = config.PROMO_CODES.get(self.promo, 0)
        return round(self.subtotal * pct / 100)

    def delivery_fee(self, city=None):
        city = city or self.profile.get("city") or "Душанбе"
        if not self.cart:
            return 0
        if city == "Душанбе":
            return 0 if self.subtotal - self.discount >= config.FREE_DELIVERY_FROM else config.DELIVERY_DUSHANBE
        return config.DELIVERY_REGIONS

    def total(self, city=None):
        return max(0, self.subtotal - self.discount + self.delivery_fee(city))

    # --- orders ----------------------------------------------------------
    def draft_order(self, customer, token=None):
        """Фармоишро омода мекунад, вале то тасдиқи сервер сабадро намерӯбад."""
        import uuid

        self.prune()
        return {
            "number": "",
            "token": token or str(uuid.uuid4()),
            "date": time.strftime("%d.%m.%Y %H:%M"),
            "status": "Қабул шуд",
            "synced": False,
            "customer": customer,
            "items": [dict(i, name=BY_ID[i["pid"]]["name"], price=BY_ID[i["pid"]]["price"]) for i in self.cart],
            "subtotal": self.subtotal,
            "discount": self.discount,
            "promo": self.promo,
            "delivery": self.delivery_fee(customer.get("city")),
            "total": self.total(customer.get("city")),
        }

    def commit_order(self, order, customer):
        """Пас аз он ки сервер фармоишро сабт кард: ба таърих илова, сабад тоза."""
        self.orders.insert(0, order)
        self.profile.update({k: customer.get(k, "") for k in ("name", "phone", "city", "address")})
        self._save("orders", self.orders)
        self._save("profile", self.profile)
        self.clear_cart()
        return order

    def place_order(self, customer):
        """Фармоиши маҳаллӣ (барои санҷишҳо ва ҳолати бе сервер)."""
        order = self.draft_order(customer)
        order["number"] = "SH-" + time.strftime("%y%m%d") + "-" + str(random.randint(10000, 99999))
        return self.commit_order(order, customer)

    def find_order(self, number):
        return next((o for o in self.orders if o["number"] == number), None)

    def reset(self):
        self.cart, self.favorites, self.orders, self.promo = [], [], [], ""
        self.profile = {"name": "", "phone": "", "city": "Душанбе", "address": ""}
        self.save_all()


def order_text(order):
    """Матни фармоиш барои WhatsApp / Telegram."""
    from .data import COLOR_INFO

    c = order["customer"]
    lines = [
        f"🛍 Фармоиши нав — {config.BRAND}",
        f"№ {order['number']}  ({order['date']})",
        "",
    ]
    for i, it in enumerate(order["items"], 1):
        color = COLOR_INFO.get(it["color"], (it["color"],))[0]
        price = int(it.get("price", it.get("unit_price", 0)) or 0)
        lines.append(f"{i}. {it.get('name', '')} — {color}, {it.get('size', '')} × {it.get('qty', 0)} = "
                     f"{price * int(it.get('qty', 0) or 0)} {config.CURRENCY}")
    lines += [
        "",
        f"Ҳамагӣ маҳсулот: {order['subtotal']} {config.CURRENCY}",
    ]
    if order.get("discount"):
        lines.append(f"Тахфиф ({order.get('promo')}): −{order['discount']} {config.CURRENCY}")
    lines += [
        f"Расонидан: {order['delivery']} {config.CURRENCY}",
        f"ПАРДОХТ: {order['total']} {config.CURRENCY}",
        "",
        f"👤 {c.get('name')}",
        f"📞 {c.get('phone')}",
        f"📍 {c.get('city')}, {c.get('address')}",
        f"💳 {c.get('payment_label', '')}",
    ]
    if c.get("comment"):
        lines.append(f"📝 {c['comment']}")
    return "\n".join(lines)

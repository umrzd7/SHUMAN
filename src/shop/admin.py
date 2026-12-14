"""Панели админ: фармоишҳо, маҳсулот ва танзимоти мағоза."""
import time
import urllib.parse

import flet as ft

from . import config, remote
from . import banners as bn
from .data import CATEGORIES, COLOR_INFO, DEFAULT_PRODUCTS, GARMENTS, TAGS, image_for
from .state import order_text
from .sync import CUSTOMER_STEPS, NEXT_STATUSES, ORDER_STATUSES, STEP_OF, status_label
from .theme import (EASE, FAST, SERIF, C, card, chip, danger_button, field, ghost_button, hairline, label, money,
                    primary_button, serif, shadow, text, title)

def app_icon(IC, name):
    return getattr(IC, name or "CAMPAIGN_OUTLINED", None) or IC.CAMPAIGN_OUTLINED


def _d(v, iso=False):
    """Сана аз ISO: «21.03» ё «2027-03-21»."""
    if not v:
        return ""
    s = str(v)[:10]
    if iso:
        return s
    try:
        y, m, d = s.split("-")
        return f"{d}.{m}"
    except ValueError:
        return s


PAGE = 100  # фармоишҳо дар як саҳифа

# Қадамҳои асосӣ барои як ламс (миёнаҳои «омода / бастабандӣ» дар «Тафсилот» мемонанд)
QUICK_NEXT = {"new": "confirmed", "confirmed": "shipped", "processing": "shipped", "packed": "shipped",
              "shipped": "delivered"}
QUICK_LABEL = {"confirmed": "Тасдиқ кардан", "shipped": "Ба роҳ фиристодан", "delivered": "Расонида шуд"}
QUICK_ICON = {"confirmed": "CHECK_ROUNDED", "shipped": "LOCAL_SHIPPING_OUTLINED", "delivered": "DONE_ALL_ROUNDED"}


def status_colors(status):
    """Рангҳои ҳолат — бе сабз: биринҷ, коняк, шампан ва оксблад."""
    return {
        "Қабул шуд": (C.ACCENT_SOFT, C.PRIMARY),
        "Тасдиқ шуд": (C.SURFACE_2, C.TEXT),
        "Омода мешавад": (C.SURFACE_2, C.SUB),
        "Бастабандӣ шуд": (C.SURFACE_2, C.SUB),
        "Дар роҳ": (C.COGNAC, C.TEXT),
        "Расонида шуд": (C.SURFACE_2, C.SUCCESS),
        "Бекор шуд": (C.DANGER_SOFT, C.DANGER),
        "Баргардонида шуд": (C.DANGER_SOFT, C.DANGER),
    }.get(status, (C.SURFACE_2, C.TEXT))


class AdminPanel:
    def __init__(self, app):
        self.app = app
        self.tab = "orders"
        self.status_filter = None
        self.orders = None
        self.products = None
        self.error = ""
        self.edit = {}
        self.settings_form = None
        self.busy = False
        self.orders_more = False
        self.promos = None
        self.zones = None
        self.stock = None
        self.stock_edit = {}
        self.errors = None

    @property
    def cloud(self):
        return self.app.cloud

    @property
    def page(self):
        return self.app.page

    # ------------------------------------------------------------------ data
    def load(self, force=False):
        self.error = ""
        try:
            if self.tab == "orders" and (force or self.orders is None):
                self.orders = self.cloud.admin_orders(limit=PAGE)
                self.orders_more = len(self.orders) >= PAGE
            elif self.tab == "promos" and (force or self.promos is None):
                self.promos = self.cloud.admin_promos()
            elif self.tab == "delivery" and (force or self.zones is None):
                self.zones = self.cloud.admin_zones()
            elif self.tab == "stock" and (force or self.stock is None):
                if self.products is None or force:
                    self.products = self.cloud.admin_products()
                self.stock = self.cloud.all_variants()
                self.stock_edit = {}
            elif self.tab == "errors" and (force or self.errors is None):
                self.errors = self.cloud.admin_errors()
            elif self.tab == "products" and (force or self.products is None):
                self.products = self.cloud.admin_products()
            elif self.tab == "banners" and (force or getattr(self, "banner_rows", None) is None):
                self.banner_rows = self.cloud.admin_banners()
        except remote.ApiError as e:
            self.error = e.message
            if e.status == 401:
                self.cloud.logout()
        except Exception as e:  # noqa: BLE001
            self.error = str(e)

    def run(self, action, ok_msg=None, reload=True, after=None):
        """Амалро бо нишон додани хатогӣ иҷро мекунад."""
        try:
            action()
        except remote.ApiError as e:
            self.app.toast(f"Хатогӣ: {e.message}", C.DANGER)
            if e.status == 401:
                self.cloud.logout()
                self.app.refresh()
            return False
        except Exception as e:  # noqa: BLE001
            self.app.toast(f"Хатогӣ: {e}", C.DANGER)
            return False
        if ok_msg:
            self.app.toast(ok_msg)
        if reload:
            self.load(force=True)
        if after:
            after()
        else:
            self.app.refresh()
        return True

    # ------------------------------------------------------------------ view
    ROLE_LABELS = {"owner": "Соҳиб", "super_admin": "Супер-админ", "marketing": "Маркетинг"}
    SECTIONS = {"orders": "Фармоишҳо", "products": "Маҳсулот", "settings": "Маълумоти мағоза",
                "banners": "Баннерҳо ва ҷашнҳо", "staff": "Админҳо", "promos": "Рамзҳои тахфиф",
                "delivery": "Расонидан", "stock": "Анбор", "errors": "Хатогиҳои барнома"}
    ADMIN_ONLY = ("orders", "products", "settings", "staff", "promos", "delivery", "stock", "errors")

    def guard(self):
        """Агар корбар ворид нашуда ё корманд набошад, экрани мувофиқро бармегардонад."""
        app = self.app
        IC = app.IC
        if not self.cloud.enabled:
            return app.sub_view("/admin", "Панели админ", app.wrap(self.setup_help(), top=4))
        if not self.cloud.logged_in:
            return app.sub_view("/admin", "Панели админ", app.wrap(app.empty(
                IC.ADMIN_PANEL_SETTINGS_OUTLINED, "Воридшавии админ",
                "Бо почта ё Google-и худ ворид шавед. Агар ҳисоби шумо админ бошад, панел кушода мешавад.",
                "Ворид шудан", lambda e: app.require_login("/admin")), top=4))
        if not self.cloud.is_staff:
            self.cloud.refresh_admin_flag()
        if not self.cloud.is_staff:
            return app.sub_view("/admin", "Панели админ", app.wrap(app.empty(
                IC.BLOCK, "Шумо админ нестед",
                f"Ҳисоби {self.cloud.session.get('email', '')} ҳуқуқи админ надорад. "
                "Соҳиби мағоза метавонад шуморо дар бахши «Админҳо» илова кунад.",
                "Бо ҳисоби дигар ворид шудан", self.logout), top=4))
        return None

    def view(self, section=None):
        blocked = self.guard()
        if blocked is not None:
            return blocked
        app = self.app
        IC = app.IC
        if section is None:
            return self.dashboard()
        if section in self.ADMIN_ONLY and not self.cloud.is_admin:
            return app.sub_view(f"/admin/{section}", "Панели админ", app.wrap(app.empty(
                IC.LOCK_OUTLINE, "Дастрасӣ нест", "Ин бахш танҳо барои соҳиб ва супер-админ аст."), top=4))
        self.tab = section
        self.load()
        content = []
        if self.error:
            content.append(card(ft.Row([ft.Icon(IC.ERROR_OUTLINE, color=C.DANGER),
                                        ft.Text(self.error, color=C.DANGER, size=13, expand=True, selectable=True)])))
        if section == "orders":
            content += self.orders_tab()
        elif section == "products":
            content += self.products_tab()
        elif section == "banners":
            content += self.banners_tab()
        elif section == "staff":
            content += self.staff_tab()
        elif section == "promos":
            content += self.promos_tab()
        elif section == "delivery":
            content += self.delivery_tab()
        elif section == "stock":
            content += self.stock_tab()
        elif section == "errors":
            content += self.errors_tab()
        else:
            content += self.settings_tab()

        def reload(e=None):
            self.load(force=True)
            app.refresh()

        return app.sub_view(f"/admin/{section}", self.SECTIONS.get(section, "Панели админ"),
                            app.wrap(*content, spacing=12, top=4),
                            actions=[ft.IconButton(IC.REFRESH_ROUNDED, icon_color=C.PRIMARY, tooltip="Нав кардан",
                                                   on_click=reload)])

    # ------------------------------------------------------------- dashboard
    def dashboard(self):
        app = self.app
        IC = app.IC
        role = self.cloud.role
        if getattr(self, "stats", None) is None:
            self.stats, self.unread_chats = {}, 0
            try:
                if self.cloud.is_admin:
                    self.stats = self.cloud.admin_stats(30) or {}
                rows = self.cloud.chat_inbox()
                self.unread_chats = sum(1 for r in rows if r.get("staff_unread"))
            except remote.ApiError:
                pass
            except Exception:  # noqa: BLE001
                pass
        st = self.stats or {}
        new_orders = int((st.get("by_status") or {}).get("new", 0))

        def tile(value, label_, ic, dark=False, on_click=None, i=0):
            fg = C.TEXT
            return app.enter(ft.Container(
                ft.Column([
                    ft.Row([ft.Text(str(value), size=32, weight=ft.FontWeight.W_600, font_family=SERIF,
                                    color=C.PRIMARY, max_lines=1, expand=True),
                            ft.Icon(ic, size=20, color=C.PRIMARY if dark else C.MUTED)]),
                    ft.Text(label_, size=12, color=C.SUB, max_lines=1, overflow=ft.TextOverflow.ELLIPSIS,
                            style=ft.TextStyle(letter_spacing=0.3)),
                ], spacing=4),
                bgcolor=C.ACCENT_SOFT if dark else C.SURFACE, border_radius=12, padding=18, expand=1,
                border=hairline(C.BORDER_FOCUS if dark else C.BORDER),
                on_click=on_click, ink=on_click is not None,
            ), i)

        tiles = []
        if self.cloud.is_admin:
            tiles = [
                ft.Row([tile(new_orders, "Фармоишҳои нав", IC.RECEIPT_LONG_OUTLINED, True,
                             lambda e: app.go("/admin/orders"), 0),
                        tile(st.get("products_active", 0), "Маҳсулот дар мағоза", IC.CHECKROOM,
                             on_click=lambda e: app.go("/admin/products"), i=1)], spacing=12),
                ft.Row([tile(money(st.get("collected", 0)), "Пули гирифташуда · 30 рӯз", IC.PAYMENTS_OUTLINED, i=2),
                        tile(self.unread_chats, "Нохонда · Чатҳо", IC.CHAT_BUBBLE_OUTLINE_ROUNDED,
                             on_click=lambda e: app.go("/admin/chats"), i=3)], spacing=12),
            ]
            low = int(st.get("low_stock", 0)) + int(st.get("out_of_stock", 0))
            if low:
                tiles.append(card(ft.Row([
                    ft.Icon(IC.WARNING_AMBER_ROUNDED, color=C.ACCENT),
                    ft.Text(f"Анбор: {st.get('out_of_stock', 0)} вариант тамом шуд, {st.get('low_stock', 0)} кам монд",
                            size=13, color=C.TEXT, expand=True),
                ], spacing=10), padding=14, on_click=lambda e: app.go("/admin/stock"), ink=True))

        add_btn = ft.Container(
            ft.Row([ft.Icon(IC.ADD_ROUNDED, color=C.ON_PRIMARY, size=24),
                    ft.Text("Илова кардани маҳсулот", size=16, weight=ft.FontWeight.W_600, color=C.ON_PRIMARY,
                            style=ft.TextStyle(letter_spacing=0.3))],
                   alignment=ft.MainAxisAlignment.CENTER, spacing=10),
            height=56, border_radius=8, bgcolor=C.PRIMARY, ink=True, animate_scale=ft.Animation(140, EASE),
            on_click=lambda e: self.open_editor("new"), visible=self.cloud.is_admin)

        def row(ic, lbl, route, sub=None, badge_n=0, danger=False):
            return ft.Container(ft.Row([
                ft.Container(ft.Icon(ic, size=22, color=C.TEXT if danger else C.PRIMARY), width=46, height=46,
                             border_radius=8, bgcolor=C.DANGER_FILL if danger else C.ACCENT_SOFT,
                             alignment=ft.alignment.center),
                ft.Column([ft.Text(lbl, size=16, weight=ft.FontWeight.W_700, color=C.DANGER if danger else C.TEXT)]
                          + ([ft.Text(sub, size=12, color=C.SUB)] if sub else []), spacing=1, expand=True),
                ft.Container(ft.Text(str(badge_n), size=12, color=C.ON_PRIMARY, weight=ft.FontWeight.W_700),
                             bgcolor=C.ACCENT, border_radius=10, visible=badge_n > 0,
                             padding=ft.padding.symmetric(horizontal=8, vertical=3)),
                ft.Icon(IC.CHEVRON_RIGHT_ROUNDED, color=C.SUB),
            ], spacing=14), padding=ft.padding.symmetric(horizontal=16, vertical=12), ink=True,
                on_click=(route if callable(route) else (lambda e, r=route: app.go(r))))

        rows = []
        if self.cloud.is_admin:
            rows += [row(IC.RECEIPT_LONG_OUTLINED, "Фармоишҳо", "/admin/orders", "Ҳолат, пардохт, таърих",
                         new_orders),
                     row(IC.CHECKROOM, "Маҳсулот", "/admin/products", "Илова, таҳрир, нарх, акс"),
                     row(IC.INVENTORY_2_OUTLINED, "Анбор", "/admin/stock", "Миқдори ҳар ранг ва андоза"),
                     row(IC.LOCAL_OFFER_OUTLINED, "Рамзҳои тахфиф", "/admin/promos", "Сохтан, мӯҳлат, ҳудуд"),
                     row(IC.LOCAL_SHIPPING_OUTLINED, "Расонидан", "/admin/delivery", "Шаҳрҳо ва нархҳо")]
        rows.append(row(IC.CAMPAIGN_OUTLINED, "Баннерҳо ва ҷашнҳо", "/admin/banners",
                        "Наврӯз, Рамазон, тахфифҳо — шаблонҳо"))
        rows.append(row(IC.CHAT_BUBBLE_OUTLINE_ROUNDED, "Чатҳо", "/admin/chats", "Паёмҳои мизоҷон",
                        self.unread_chats))
        if self.cloud.is_admin:
            rows += [row(IC.GROUP_OUTLINED, "Админҳо", "/admin/staff", "Нақшҳо ва дастрасӣ"),
                     row(IC.STOREFRONT_OUTLINED, "Маълумоти мағоза", "/admin/settings", "Тамос, баннер, дар бораи мо"),
                     row(IC.BUG_REPORT_OUTLINED, "Хатогиҳои барнома", "/admin/errors", "Барои ислоҳ")]
        rows += [row(IC.LOCK_OUTLINE, "Иваз кардани парол", "/account"),
                 row(IC.LOGOUT_ROUNDED, "Баромадан", self.logout, danger=True)]
        menu = ft.Container(ft.Column([x for r in rows for x in (r, ft.Divider(height=1, color=C.BORDER))][:-1],
                                      spacing=0), bgcolor=C.SURFACE, border_radius=12, border=hairline(),
                            clip_behavior=ft.ClipBehavior.ANTI_ALIAS)

        def reload(e=None):
            self.stats = None
            self.orders = self.products = None
            app.refresh()

        head = ft.Column([
            ft.Text(f"{config.BRAND} · {self.ROLE_LABELS.get(role, '')}", size=15, color=C.SUB),
            ft.Text(self.cloud.session.get("email", ""), size=12, color=C.SUB, max_lines=1,
                    overflow=ft.TextOverflow.ELLIPSIS),
        ], spacing=2)
        body = app.wrap(head, *tiles, app.enter(add_btn, 4), app.enter(menu, 5), spacing=14, top=4)
        return app.sub_view("/admin", "Панели админ", body,
                            actions=[ft.IconButton(IC.REFRESH_ROUNDED, icon_color=C.PRIMARY, tooltip="Нав кардан",
                                                   on_click=reload)])

    # --------------------------------------------------------------- banners
    def banners_tab(self):
        """Баннерҳои саҳифаи асосӣ: рӯйхати ҷорӣ + китобхонаи шаблонҳо (ҷашнҳо, фаслҳо, тахфифҳо)."""
        app = self.app
        IC = app.IC
        rows = getattr(self, "banner_rows", None) or []
        bn.register_templates()
        bn.register_translations(rows)
        live_n = sum(1 for b in rows if bn.is_live(b))

        def reload():
            self.banner_rows = None
            app.bg(app.sync_public)
            app.refresh()

        def mini(style, ic, title_, w=None, h=64):
            g = bn.STYLES.get(style, bn.STYLES["cognac"])
            return ft.Container(
                ft.Row([ft.Text(str(title_).replace("\n", " "), size=13, weight=ft.FontWeight.W_600, color=C.TEXT,
                                font_family=SERIF, max_lines=2, overflow=ft.TextOverflow.ELLIPSIS, expand=True),
                        ft.Icon(app_icon(IC, ic), size=22, color=C.PRIMARY)], spacing=8),
                width=w, height=h, border_radius=8, padding=ft.padding.symmetric(horizontal=12, vertical=8),
                gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right, colors=g),
                border=hairline())

        def status_text(b):
            if not b.get("active") or b.get("status") != "published":
                return "Хомӯш", C.MUTED
            if bn.is_live(b):
                return "Дар саҳифаи асосӣ", C.SUCCESS
            return "Бо сана · " + _d(b.get("starts_at")) + " – " + _d(b.get("ends_at")), C.PRIMARY

        def toggle(b, on):
            vals = {"status": "published", "active": True} if on else {"active": False}
            self.run(lambda: self.cloud.update_banner(b["id"], vals), "Нигоҳ дошта шуд", reload=False,
                     after=reload)

        def move(b, d):
            self.run(lambda: self.cloud.update_banner(b["id"], {"priority": max(0, int(b.get("priority") or 100) + d)}),
                     reload=False, after=reload)

        def remove(b):
            self.confirm("Баннерро нест кардан?", str(b.get("title", "")).replace("\n", " "),
                         lambda: self.run(lambda: self.cloud.delete_banner(b["id"]), "Нест шуд", reload=False,
                                          after=reload))

        items = [card(ft.Column([
            label("Ҳоло дар саҳифаи асосӣ"),
            ft.Text(f"Баннерҳои фаъол ({live_n})", size=15, weight=ft.FontWeight.W_600, color=C.TEXT),
            ft.Text("Шаблонро интихоб кунед, таҳрир кунед ё хомӯш кунед. Мизоҷон баннерҳоро ҳам худкор, "
                    "ҳам бо ангушт иваз мекунанд.", size=13, color=C.SUB),
        ], spacing=8))]
        if not rows:
            items.append(ft.Text("Ҳоло баннер нест — дар саҳифаи асосӣ баннерҳои пешфарз нишон дода мешаванд.",
                                 size=13, color=C.MUTED))
        for b in rows:
            st_txt, st_col = status_text(b)
            items.append(card(ft.Column([
                mini(b.get("style"), b.get("icon"), b.get("title", "")),
                ft.Row([ft.Text(st_txt, size=12, color=st_col, expand=True),
                        ft.Text(f"👁 {b.get('impressions', 0)}  ·  ↗ {b.get('clicks', 0)}", size=11, color=C.MUTED)]),
                ft.Row([
                    ft.Switch(value=bool(b.get("active")) and b.get("status") == "published",
                              active_color=C.PRIMARY, on_change=lambda e, b=b: toggle(b, e.control.value)),
                    ft.Container(expand=True),
                    ft.IconButton(IC.ARROW_UPWARD_ROUNDED, icon_color=C.SUB, tooltip="Боло",
                                  on_click=lambda e, b=b: move(b, -10)),
                    ft.IconButton(IC.ARROW_DOWNWARD_ROUNDED, icon_color=C.SUB, tooltip="Поён",
                                  on_click=lambda e, b=b: move(b, 10)),
                    ft.IconButton(IC.EDIT_OUTLINED, icon_color=C.PRIMARY, tooltip="Таҳрир",
                                  on_click=lambda e, b=b: self.banner_editor(b)),
                    ft.IconButton(IC.DELETE_OUTLINE, icon_color=C.DANGER, tooltip="Нест кардан",
                                  on_click=lambda e, b=b: remove(b)),
                ], spacing=0),
            ], spacing=8), padding=12))

        # китобхонаи шаблонҳо
        used = {b.get("template") for b in rows}
        for gid, gname in bn.GROUPS:
            items.append(ft.Container(label(gname), padding=ft.padding.only(top=10)))
            tiles = []
            for t in [x for x in bn.TEMPLATES if x["group"] == gid]:
                s0, e0 = bn.suggested_dates(t)
                when = f"{s0.strftime('%d.%m')} – {e0.strftime('%d.%m')}" if s0 else "Бе сана"
                tiles.append(ft.Container(ft.Column([
                    mini(t["style"], t["icon"], t["tg"][1], h=72),
                    ft.Row([ft.Text(t["tg"][0].title(), size=12, weight=ft.FontWeight.W_600, color=C.TEXT,
                                    expand=True, max_lines=1, overflow=ft.TextOverflow.ELLIPSIS),
                            ft.Icon(IC.CHECK_CIRCLE_OUTLINE, size=14, color=C.SUCCESS, visible=t["id"] in used)]),
                    ft.Text(when, size=11, color=C.MUTED),
                ], spacing=6), width=168, on_click=lambda e, t=t: self.template_dialog(t), ink=True,
                    border_radius=8, padding=4))
            items.append(ft.Row(tiles, wrap=True, spacing=10, run_spacing=10))
        return items

    def template_dialog(self, t):
        app = self.app
        s0, e0 = bn.suggested_dates(t)

        def add(publish, scheduled):
            self.page.close(dlg)

            def done():
                self.banner_rows = None
                app.bg(app.sync_public)
                app.refresh()

            msg = ("Баннер ба саҳифаи асосӣ илова шуд ✓" if publish and not scheduled else
                   "Баннер бо сана гузошта шуд ✓" if publish else "Ҳамчун сиёҳнавис нигоҳ дошта шуд")
            self.run(lambda: self.cloud.create_banner(bn.to_row(t, publish, scheduled)), msg, reload=False,
                     after=done)

        g = bn.STYLES.get(t["style"])
        preview = ft.Container(ft.Row([
            ft.Column([
                ft.Text(t["tg"][0], size=10, color=C.PRIMARY, weight=ft.FontWeight.W_600,
                        style=ft.TextStyle(letter_spacing=1.2)),
                ft.Text(t["tg"][1], size=24, color=C.TEXT, font_family=SERIF, weight=ft.FontWeight.W_600,
                        style=ft.TextStyle(height=1.05)),
                ft.Text(t["tg"][2], size=12, color=C.SUB),
            ], spacing=6, expand=True),
            ft.Icon(app_icon(app.IC, t["icon"]), size=40, color=C.PRIMARY),
        ], spacing=10), padding=16, border_radius=10, border=hairline(),
            gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right, colors=g))
        actions = [ghost_button("Сиёҳнавис", lambda e: add(False, False), height=44),
                   primary_button("Ҳозир нашр кардан", lambda e: add(True, False), height=44)]
        if s0:
            actions.insert(1, ghost_button(f"Бо сана · {s0.strftime('%d.%m')} – {e0.strftime('%d.%m')}",
                                           lambda e: add(True, True), height=44))
        dlg = ft.AlertDialog(
            modal=False, bgcolor=C.SURFACE, shape=ft.RoundedRectangleBorder(radius=12),
            title=ft.Text("Шаблон", font_family=SERIF, size=24, weight=ft.FontWeight.W_600, color=C.TEXT),
            content=ft.Container(ft.Column([
                preview,
                ft.Text("Матн ба се забон тайёр аст. Баъд аз илова кардан онро таҳрир кардан мумкин аст.",
                        size=12, color=C.MUTED),
            ], spacing=12, tight=True), width=420),
            actions=[ft.Column(actions, spacing=8, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)],
        )
        self.page.open(dlg)

    def banner_editor(self, b):
        app = self.app
        IC = app.IC
        f = {k: b.get(k) or "" for k in ("badge", "title", "subtitle", "cta_label", "discount", "target", "style")}
        f["start"], f["end"] = _d(b.get("starts_at"), iso=True), _d(b.get("ends_at"), iso=True)

        def setv(k):
            def h(e):
                f[k] = e.control.value or ""
            return h

        fields = [
            field("Тамға", f["badge"], setv("badge"), IC.SELL_OUTLINED),
            field("Сарлавҳа (то 2 сатр)", f["title"], setv("title"), IC.TITLE, multiline=True),
            field("Матн", f["subtitle"], setv("subtitle"), IC.NOTES, multiline=True),
            field("Тугма", f["cta_label"], setv("cta_label"), IC.SMART_BUTTON),
            field("Тахфиф (масалан −20%)", f["discount"], setv("discount"), IC.LOCAL_OFFER_OUTLINED),
            field("Оғоз (СССС-ММ-РР, ихтиёрӣ)", f["start"], setv("start"), IC.EVENT),
            field("Анҷом (СССС-ММ-РР, ихтиёрӣ)", f["end"], setv("end"), IC.EVENT_BUSY),
        ]
        target = ft.Dropdown(label="Тугма ба куҷо мебарад", value=f["target"] or "catalog", border_radius=8,
                             border_color=C.BORDER, options=[
                                 ft.dropdown.Option("catalog", "Каталог"), ft.dropdown.Option("sale", "Тахфифҳо"),
                                 ft.dropdown.Option("new", "Навигариҳо"), ft.dropdown.Option("chat", "Чат"),
                             ] + [ft.dropdown.Option(f"cat:{c['id']}", c["name"]) for c in CATEGORIES
                                  if c["id"] != "all"],
                             on_change=lambda e: f.__setitem__("target", e.control.value))
        style = ft.Dropdown(label="Ранг", value=f["style"] or "cognac", border_radius=8, border_color=C.BORDER,
                            options=[ft.dropdown.Option(k, k.title()) for k in bn.STYLES],
                            on_change=lambda e: f.__setitem__("style", e.control.value))

        def save(e):
            import re as _re

            vals = {k: f[k].strip() for k in ("badge", "title", "subtitle", "cta_label", "discount")}
            if not vals["title"]:
                fields[1].error_text = "Сарлавҳаро нависед"
                self.page.update()
                return
            for k, src in (("starts_at", "start"), ("ends_at", "end")):
                v = f[src].strip()
                if v and not _re.match(r"^\d{4}-\d{2}-\d{2}$", v):
                    app.toast("Санаро чун 2027-03-21 нависед", C.DANGER)
                    return
                vals[k] = (v + ("T00:00:00+05:00" if k == "starts_at" else "T23:59:00+05:00")) if v else None
            vals["target"], vals["style"] = f["target"] or "catalog", f["style"] or "cognac"
            # матни тоҷикӣ иваз шуд → тарҷумаи кӯҳнаи шаблон дигар мувофиқ нест
            for k, ru, en in (("badge", "badge_ru", "badge_en"), ("title", "title_ru", "title_en"),
                              ("subtitle", "subtitle_ru", "subtitle_en"), ("cta_label", "cta_ru", "cta_en")):
                if vals[k] != (b.get(k) or ""):
                    vals[ru] = vals[en] = ""
            self.page.close(dlg)

            def done():
                self.banner_rows = None
                app.bg(app.sync_public)
                app.refresh()

            self.run(lambda: self.cloud.update_banner(b["id"], vals), "Нигоҳ дошта шуд ✓", reload=False, after=done)

        dlg = ft.AlertDialog(
            bgcolor=C.SURFACE, shape=ft.RoundedRectangleBorder(radius=12), scrollable=True,
            title=ft.Text("Таҳрири баннер", font_family=SERIF, size=24, weight=ft.FontWeight.W_600, color=C.TEXT),
            content=ft.Container(ft.Column(fields + [target, style, ft.Text(
                "Агар матнро иваз кунед, дар русӣ ва англисӣ ҳам матни нави шумо нишон дода мешавад.", size=11, color=C.MUTED)], spacing=10, tight=True),
                width=440),
            actions=[ghost_button("Бекор", lambda e: self.page.close(dlg), height=44),
                     primary_button("Нигоҳ доштан", save, height=44)],
        )
        self.page.open(dlg)

    # ----------------------------------------------------------------- staff
    def staff_tab(self):
        app = self.app
        IC = app.IC
        if getattr(self, "staff", None) is None:
            try:
                self.staff = self.cloud.list_staff()
            except remote.ApiError as ex:
                self.staff = []
                self.error = ex.message
        me = self.cloud.session.get("user_id")
        owner = self.cloud.is_owner
        email = field("Почтаи корманд", "", None, IC.ALTERNATE_EMAIL, ft.KeyboardType.EMAIL)
        roles = [("marketing", "Маркетинг — баннер ва реклама")]
        if owner:
            roles.insert(0, ("super_admin", "Супер-админ — ҳама чиз, ба ҷуз соҳиб"))
        role_dd = ft.Dropdown(value=roles[-1][0], options=[ft.dropdown.Option(k, v) for k, v in roles],
                              border_radius=8, border_color=C.BORDER, label="Нақш")

        def add(e):
            v = (email.value or "").strip()
            if "@" not in v:
                email.error_text = "Почтаи дуруст нависед"
                self.page.update()
                return

            def done():
                self.staff = None
                app.refresh()

            self.run(lambda: self.cloud.set_role(v, role_dd.value), "Нақш дода шуд ✓", reload=False, after=done)

        def revoke(r):
            def yes():
                def done():
                    self.staff = None
                    app.refresh()
                self.run(lambda: self.cloud.revoke_role(r["user_id"]), "Нақш гирифта шуд", reload=False, after=done)
            self.confirm("Нақшро гирифтан?", f"{r.get('email')} дигар ба панели админ дастрасӣ надорад.", yes)

        def support(r, v):
            def done():
                self.staff = None
                app.refresh()
            self.run(lambda: self.cloud.set_support_access(r["user_id"], v), "Нигоҳ дошта шуд", reload=False,
                     after=done)

        items = [card(ft.Column([
            text("Илова кардани корманд", 16, ft.FontWeight.W_800),
            ft.Text("Корманд аввал бояд дар барнома бо ҳамин почта ба қайд гирад ва почтаашро тасдиқ кунад.",
                    size=12, color=C.SUB),
            email, role_dd, primary_button("Додани нақш", add, IC.PERSON_ADD_ALT_1_ROUNDED, height=48),
        ], spacing=10))]
        for r in self.staff or []:
            rl = r.get("role")
            can_touch = rl != "owner" and r.get("user_id") != me and (owner or rl == "marketing")
            items.append(card(ft.Column([
                ft.Row([
                    ft.Container(ft.Icon(IC.VERIFIED_USER_OUTLINED if rl != "marketing" else IC.CAMPAIGN_OUTLINED,
                                         color=C.PRIMARY), width=44, height=44, border_radius=22,
                                 bgcolor=C.PRIMARY_SOFT, alignment=ft.alignment.center),
                    ft.Column([ft.Text(r.get("email") or "—", size=14, weight=ft.FontWeight.W_700, color=C.TEXT,
                                       max_lines=1, overflow=ft.TextOverflow.ELLIPSIS),
                               ft.Text(self.ROLE_LABELS.get(rl, rl) + (" · таваққуф" if r.get("suspended") else ""),
                                       size=12, color=C.SUB)], spacing=2, expand=True),
                    ft.IconButton(IC.PERSON_REMOVE_OUTLINED, icon_color=C.DANGER, tooltip="Гирифтани нақш",
                                  visible=can_touch, on_click=lambda e, r=r: revoke(r)),
                ], spacing=12),
                ft.Switch(label="Дастрасӣ ба чатҳо", value=bool(r.get("support_access")), active_color=C.PRIMARY,
                          visible=owner and rl == "marketing",
                          on_change=lambda e, r=r: support(r, e.control.value)),
            ], spacing=6), padding=12))
        return items

    def switch(self, tab):
        self.tab = tab
        self.app.refresh()

    def logout(self, e=None):
        self.cloud.logout()
        self.orders = self.products = None
        self.stats = self.staff = None
        self.settings_form = None
        self.app.toast("Шумо баромадед")
        if (self.page.route or "").startswith("/admin"):
            self.app.require_login("/admin")
        else:
            self.app.refresh()

    # ----------------------------------------------------------------- setup
    def setup_help(self):
        IC = self.app.IC
        steps = [
            "supabase.com → ройгон ворид шавед → New project",
            "SQL Editor → файлҳои supabase/migrations-ро бо тартиб иҷро кунед (дастур: SUPABASE.md)",
            "Дар барнома бо ҳамон почта (ё Google) ворид шавед — панел кушода мешавад",
            "Project Settings → API: Project URL ва anon public key-ро нусха кунед",
            "Дар src/shop/config.py: SUPABASE_URL ва SUPABASE_ANON_KEY-ро пур кунед",
            "Ба GitHub push кунед — APK ва EXE-и нав бо админ панел сохта мешаванд",
        ]
        return ft.Column([
            ft.Container(ft.Icon(IC.CLOUD_OFF_OUTLINED, color=C.ACCENT, size=40), bgcolor=C.ACCENT_SOFT, width=84,
                         height=84, border_radius=42, alignment=ft.alignment.center),
            title("Сервер ҳоло пайваст нест", 20),
            ft.Text("Барои он ки маълумоти тамос, маҳсулот ва нархҳоро аз ин ҷо иваз кунед ва фармоишҳоро "
                    "бинед, як бор серверро пайваст кунед (5 дақиқа, ройгон):", size=14, color=C.SUB),
            card(ft.Column([
                ft.Row([ft.Container(ft.Text(str(i), color=C.ON_PRIMARY, weight=ft.FontWeight.W_800, size=12),
                                     bgcolor=C.PRIMARY, width=24, height=24, border_radius=12,
                                     alignment=ft.alignment.center),
                        ft.Text(s, size=13, color=C.TEXT, expand=True)], spacing=10,
                       vertical_alignment=ft.CrossAxisAlignment.START)
                for i, s in enumerate(steps, 1)
            ], spacing=12)),
            ft.Text("Дастури пурра: файли SUPABASE.md дар папкаи лоиҳа.", size=12, color=C.SUB),
        ], spacing=14, horizontal_alignment=ft.CrossAxisAlignment.CENTER)

    # ---------------------------------------------------------------- orders
    def status_badge(self, status):
        bg, fg = status_colors(status)
        return ft.Container(ft.Text(status, size=11, weight=ft.FontWeight.W_700, color=fg), bgcolor=bg,
                            border_radius=8, padding=ft.padding.symmetric(horizontal=8, vertical=4))

    def orders_tab(self):
        app = self.app
        IC = app.IC
        orders = self.orders or []
        counts = {s: sum(1 for o in orders if o.get("status") == s) for s in ORDER_STATUSES}
        filt = ft.Row([chip(f"Ҳама ({len(orders)})", self.status_filter is None, lambda e: self.set_filter(None))]
                      + [chip(f"{s} ({counts[s]})", self.status_filter == s, lambda e, s=s: self.set_filter(s))
                         for s in ORDER_STATUSES], spacing=8, scroll=ft.ScrollMode.HIDDEN)
        shown = [o for o in orders if not self.status_filter or o.get("status") == self.status_filter]
        # Танҳо пули воқеан гирифташуда даромад ҳисоб мешавад (пардохт ҳангоми гирифтан).
        collected = sum(int(o.get("amount_collected") or 0) for o in orders if o.get("payment_status") == "paid")
        stats = ft.Row([
            self.stat(str(counts.get("Қабул шуд", 0)), "Нав"),
            self.stat(str(len(orders)), "Ҳамагӣ"),
            self.stat(money(collected), "Гирифта шуд"),
        ], spacing=10)
        items = [stats, filt]
        if not shown:
            items.append(app.empty(IC.RECEIPT_LONG_OUTLINED, "Фармоиш нест",
                                   "Вақте ки мизоҷон фармоиш медиҳанд, онҳо дар ин ҷо пайдо мешаванд."))
        for o in shown:
            c = o.get("customer") or {}
            code = o.get("status_code") or "new"
            nxt = QUICK_NEXT.get(code)
            stopped = code in ("cancelled", "returned")
            idx = STEP_OF.get(code, 0)
            progress = ft.Row([ft.Container(height=4, border_radius=2, expand=1,
                                            bgcolor=(C.DANGER if stopped else C.PRIMARY) if (j <= idx or stopped)
                                            else C.SURFACE_2) for j in range(len(CUSTOMER_STEPS))], spacing=4)
            step_lbls = ft.Row([ft.Text(x, size=10, color=C.SUB if j != idx or stopped else C.PRIMARY, expand=1,
                                        text_align=ft.TextAlign.CENTER, max_lines=1)
                                for j, x in enumerate(CUSTOMER_STEPS)])
            actions = [ft.Container(expand=True)]
            if nxt:
                actions.append(ft.Container(
                    ft.Row([ft.Icon(getattr(IC, QUICK_ICON[nxt]), size=16, color=C.ON_PRIMARY),
                            ft.Text(QUICK_LABEL[nxt], size=13, weight=ft.FontWeight.W_700, color=C.ON_PRIMARY)],
                           tight=True, spacing=6),
                    bgcolor=C.PRIMARY, border_radius=8, padding=ft.padding.symmetric(horizontal=14, vertical=9),
                    ink=True, on_click=lambda e, o=o, nxt=nxt: self.quick_status(o, nxt)))
            items.append(card(ft.Column([
                ft.Row([ft.Text(f"№ {o.get('number')}", weight=ft.FontWeight.W_800, color=C.TEXT, expand=True,
                                selectable=True),
                        self.status_badge(o.get("status", ""))]),
                ft.Text(f"{c.get('name', '')} · {c.get('phone', '')}", size=13, color=C.TEXT),
                ft.Text("✅ Пардохт шуд · аз анбор кам шуд" if o.get("payment_status") == "paid"
                        else "⏳ Пардохт нашудааст · анбор ҳанӯз кам нашуд", size=12,
                        color=C.SUCCESS if o.get("payment_status") == "paid" else C.SUB,
                        visible=code not in ("cancelled", "returned")),
                ft.Row([ft.Text(f"{self.fmt_date(o.get('created_at'))} · {c.get('city', '')}", size=12,
                                color=C.SUB, expand=True),
                        ft.Text(money(o.get("total") or 0), weight=ft.FontWeight.W_800, color=C.PRIMARY)]),
                progress, step_lbls,
                ft.Row([ft.TextButton("Тафсилот", icon=IC.RECEIPT_LONG_OUTLINED,
                                      on_click=lambda e, o=o: self.order_dialog(o),
                                      style=ft.ButtonStyle(color=C.SUB))] + actions,
                       vertical_alignment=ft.CrossAxisAlignment.CENTER),
            ], spacing=8), padding=14, on_click=lambda e, o=o: self.order_dialog(o), ink=True))
        if self.orders_more and not self.status_filter:
            items.append(ghost_button("Боз нишон додан", self.more_orders, IC.EXPAND_MORE_ROUNDED, height=46))
        return items

    def more_orders(self, e=None):
        def work():
            rows = self.cloud.admin_orders(limit=PAGE, offset=len(self.orders or []))
            self.orders = (self.orders or []) + rows
            self.orders_more = len(rows) >= PAGE

        self.run(work, reload=False)

    def quick_status(self, o, nxt):
        """Як ламс: фармоишро ба қадами навбатӣ мебарад; мизоҷ инро дарҳол дар «Фармоишҳои ман» мебинад."""
        label_ = status_label(nxt)

        def do():
            self.cloud.set_order_status(o["id"], nxt)

        self.confirm(f"№ {o.get('number')}", f"{label_} · Мизоҷ инро дарҳол дар барнома мебинад",
                     lambda: self.run(do, f"Ҳолат иваз шуд · {label_}"))

    def stat(self, value, label):
        return ft.Container(ft.Column([
            ft.Text(value, size=17, weight=ft.FontWeight.W_900, color=C.PRIMARY, max_lines=1),
            ft.Text(label, size=12, color=C.SUB)], spacing=2, horizontal_alignment=ft.CrossAxisAlignment.CENTER),
            bgcolor=C.SURFACE, border_radius=12, border=ft.border.all(1, C.BORDER), padding=12, expand=1)

    def set_filter(self, s):
        self.status_filter = s
        self.app.refresh()

    @staticmethod
    def fmt_date(v):
        if not v:
            return ""
        try:
            d, t = str(v)[:16].split("T")
            y, m, dd = d.split("-")
            return f"{dd}.{m}.{y} {t}"
        except ValueError:
            return str(v)

    def order_dialog(self, o):
        app = self.app
        c = o.get("customer") or {}
        local = {
            "number": o.get("number"), "date": self.fmt_date(o.get("created_at")), "customer": c,
            "items": [dict(i, price=i.get("unit_price", i.get("price", 0))) for i in (o.get("items") or [])],
            "subtotal": o.get("subtotal") or 0, "discount": o.get("discount") or 0,
            "promo": o.get("promo") or "", "delivery": o.get("delivery") or 0, "total": o.get("total") or 0,
        }
        try:
            details = order_text(local)
        except Exception:  # noqa: BLE001
            details = str(o)
        code = o.get("status_code") or "new"
        choices = [code] + NEXT_STATUSES.get(code, [])
        status = ft.Dropdown(value=code, options=[ft.dropdown.Option(k, status_label(k)) for k in choices],
                             label="Ҳолат", border_radius=8, border_color=C.BORDER, width=300,
                             disabled=len(choices) == 1)
        paid = o.get("payment_status") == "paid"
        amount = ft.TextField(label="Пули гирифташуда (смн)", value=str(o.get("amount_collected") or o.get("total") or 0),
                              keyboard_type=ft.KeyboardType.NUMBER, border_radius=8, border_color=C.BORDER, width=300,
                              visible=code not in ("cancelled", "returned"))
        digits = "".join(ch for ch in str(c.get("phone", "")) if ch.isdigit())
        if len(digits) == 9:
            digits = "992" + digits

        def save(e):
            if status.value == code:
                self.page.close(dlg)
                return

            def do():
                self.cloud.set_order_status(o["id"], status.value)

            self.page.close(dlg)
            if status.value in ("cancelled", "returned"):
                self.confirm(f"{status_label(status.value)}?",
                             "Агар пардохт шуда бошад, маҳсулот ба анбор бармегардад; рамзи тахфиф озод мешавад.",
                             lambda: self.run(do, "Ҳолат иваз шуд"))
            else:
                self.run(do, "Ҳолат иваз шуд")

        def take_payment(e):
            try:
                value = int(str(amount.value).strip() or "0")
                if value < 0:
                    raise ValueError
            except ValueError:
                amount.error_text = "Рақам ворид кунед"
                self.page.update()
                return
            self.page.close(dlg)
            msg = "Пардохт сабт шуд · маҳсулот аз анбор кам шуд" if value > 0 else "Пардохт бекор шуд · анбор баргашт"
            self.run(lambda: self.cloud.record_payment(o["id"], value), msg)

        dlg = ft.AlertDialog(
            title=ft.Text(f"№ {o.get('number')}", weight=ft.FontWeight.W_800),
            content=ft.Container(ft.Column([
                status,
                ft.Row([
                    ft.OutlinedButton("Занг", icon=app.IC.PHONE_OUTLINED,
                                      on_click=lambda e: app.open_url(f"tel:+{digits}")),
                    ft.OutlinedButton("WhatsApp", icon=app.IC.CHAT_OUTLINED,
                                      on_click=lambda e: app.open_url(f"https://wa.me/{digits}")),
                ], wrap=True),
                amount,
                ft.Text(("✅ Пардохт гирифта шуд: " + money(o.get("amount_collected") or 0)) if paid
                        else "Пардохт ҳоло гирифта нашудааст", size=13, color=C.SUCCESS if paid else C.SUB),
                ft.Text("Маҳсулот танҳо пас аз «Пардохт гирифта шуд» аз анбор кам мешавад. "
                        "Барои бекор кардани пардохт 0 нависед.", size=12, color=C.SUB),
                ft.Text(details, size=13, selectable=True),
            ], tight=True, spacing=12), width=380),
            actions=[
                ft.TextButton("Пардохт гирифта шуд", on_click=take_payment, visible=amount.visible),
                ft.TextButton("Пӯшидан", on_click=lambda e: self.page.close(dlg)),
                ft.FilledButton("Нигоҳ доштан", on_click=save, style=ft.ButtonStyle(bgcolor=C.PRIMARY)),
            ],
            bgcolor=C.SURFACE, scrollable=True,
        )
        self.page.open(dlg)

    def confirm(self, heading, body, on_yes):
        def yes(e):
            self.page.close(dlg)
            on_yes()

        dlg = ft.AlertDialog(
            modal=True,
            title=ft.Text(heading, font_family=SERIF, size=24, weight=ft.FontWeight.W_600, color=C.TEXT),
            content=ft.Text(body, color=C.SUB, size=14),
            bgcolor=C.SURFACE, shape=ft.RoundedRectangleBorder(radius=12),
            actions=[ghost_button("Бекор", lambda e: self.page.close(dlg), height=44),
                     danger_button("Тасдиқ", yes, height=44)],
            actions_alignment=ft.MainAxisAlignment.END,
        )
        self.page.open(dlg)

    # -------------------------------------------------------------- products
    def products_tab(self):
        app = self.app
        IC = app.IC
        items = [ft.Row([
            ft.Container(primary_button("Маҳсулоти нав", lambda e: self.open_editor("new"), IC.ADD, height=46),
                         expand=True),
        ])]
        products = self.products
        if products is not None and not products:
            items.append(card(ft.Column([
                text("Дар сервер ҳоло маҳсулот нест", 15, ft.FontWeight.W_800),
                ft.Text(f"Мизоҷон ҳоло {len(DEFAULT_PRODUCTS)} маҳсулоти намунаро мебинанд. Онҳоро ба сервер "
                        "бор кунед, то таҳрир карда тавонед.", size=13, color=C.SUB),
                ghost_button("Бор кардани маҳсулоти намуна", self.seed, IC.CLOUD_UPLOAD_OUTLINED, height=46),
            ], spacing=10)))
        for p in products or []:
            items.append(card(ft.Row([
                ft.Container(width=64, height=64, border_radius=10, bgcolor=C.SURFACE_2,
                             image=ft.DecorationImage(src=image_for(p), fit=ft.ImageFit.COVER)),
                ft.Column([
                    ft.Text(p["name"], weight=ft.FontWeight.W_700, color=C.TEXT, max_lines=1,
                            overflow=ft.TextOverflow.ELLIPSIS),
                    ft.Text(f"{money(p['price'])}" + (f"  (пеш {money(p['old_price'])})" if p.get("old_price") else ""),
                            size=13, color=C.PRIMARY, weight=ft.FontWeight.W_700),
                    ft.Text(("✅ Дар мағоза" if p["active"] else "⛔ Пинҳон") + f" · {len(p['colors'])} ранг",
                            size=12, color=C.SUB),
                ], spacing=3, expand=True),
                ft.Icon(IC.CHEVRON_RIGHT, color=C.SUB),
            ], spacing=12), padding=10, on_click=lambda e, pid=p["id"]: self.open_editor(pid), ink=True))
        return items

    def seed(self, e=None):
        self.run(self.cloud.seed_products, "Маҳсулот ба сервер бор шуд",
                 after=lambda: (self.app.bg(self.app.sync_public), self.app.refresh()))

    def open_editor(self, pid):
        self.edit.pop(pid, None)
        self.app.go(f"/admin/product/{pid}")

    def product_view(self, pid):
        app = self.app
        IC = app.IC
        if not self.cloud.is_admin:
            return self.view()
        is_new = pid == "new"
        if pid not in self.edit:
            src = next((p for p in (self.products or []) if p["id"] == pid), None)
            if src is None:
                src = {"id": "", "name": "", "category": "tshirts", "garment": "tshirt", "price": 0,
                       "old_price": None, "colors": ["black"], "sizes": ["S", "M", "L", "XL", "XXL"],
                       "tags": ["new"], "rating": 5.0, "reviews": 0, "desc": "", "image_url": "", "active": True,
                       "sort": 100}
            self.edit[pid] = {**src, "colors": list(src["colors"]), "sizes": list(src["sizes"]),
                              "tags": list(src.get("tags", [])), "_step": 1, "_stock": {}}
            if not is_new:
                try:
                    self.edit[pid]["_stock"] = self.cloud.variants(pid)
                except Exception:  # noqa: BLE001
                    pass
        f = self.edit[pid]
        step = f.get("_step", 1)

        def setv(key, conv=str):
            def h(e):
                f[key] = conv(e.control.value) if e.control.value not in (None, "") else (
                    None if conv is not str else "")
                if key in ("garment", "image_url"):
                    update_preview()
            return h

        def to_int(v):
            try:
                return max(0, int(float(v)))
            except (TypeError, ValueError):
                return 0

        def to_float(v):
            try:
                return max(0.0, min(5.0, float(str(v).replace(",", "."))))
            except (TypeError, ValueError):
                return 5.0

        preview = ft.Container(width=120, height=120, border_radius=12, bgcolor=C.SURFACE_2)

        def update_preview():
            fake = {**f, "colors": f["colors"] or ["black"]}
            preview.image = ft.DecorationImage(src=image_for(fake), fit=ft.ImageFit.COVER)
            self.page.update()

        fake0 = {**f, "colors": f["colors"] or ["black"]}
        preview.image = ft.DecorationImage(src=image_for(fake0), fit=ft.ImageFit.COVER)

        name = field("Номи маҳсулот *", f["name"], setv("name"), IC.LABEL_OUTLINE)
        price = field("Нарх (смн) *", str(f["price"] or ""), setv("price", to_int), IC.PAYMENTS_OUTLINED,
                      ft.KeyboardType.NUMBER)
        old = field("Нархи пешина (барои тахфиф)", str(f.get("old_price") or ""), setv("old_price", to_int),
                    IC.MONEY_OFF, ft.KeyboardType.NUMBER)
        sizes = field("Андозаҳо (бо вергул)", ", ".join(f["sizes"]),
                      lambda e: f.__setitem__("sizes", [x.strip() for x in (e.control.value or "").split(",")
                                                         if x.strip()]), IC.STRAIGHTEN,
                      hint="S, M, L, XL  ё  30, 32, 34")
        desc = field("Тавсиф", f.get("desc", ""), setv("desc"), IC.NOTES, multiline=True)
        name_ru = field("Номи маҳсулот (русӣ)", f.get("name_ru", ""), setv("name_ru"), IC.TRANSLATE)
        name_en = field("Номи маҳсулот (англисӣ)", f.get("name_en", ""), setv("name_en"), IC.TRANSLATE)
        desc_ru = field("Тавсиф (русӣ)", f.get("desc_ru", ""), setv("desc_ru"), IC.NOTES, multiline=True)
        desc_en = field("Тавсиф (англисӣ)", f.get("desc_en", ""), setv("desc_en"), IC.NOTES, multiline=True)
        img = field("Пайванди акс (ихтиёрӣ, https://…)", f.get("image_url", ""), setv("image_url"), IC.IMAGE_OUTLINED,
                    ft.KeyboardType.URL)
        upload_state = ft.Text("", size=12, color=C.SUB, visible=False)

        def on_file(path):
            upload_state.value, upload_state.color, upload_state.visible = "Бор шуда истодааст…", C.SUB, True
            self.page.update()

            def work():
                try:
                    url = self.cloud.upload_image(path)
                except remote.ApiError as ex:
                    upload_state.value, upload_state.color = f"Хатогӣ: {ex.message}", C.DANGER
                    self.page.update()
                    return
                except Exception as ex:  # noqa: BLE001
                    upload_state.value, upload_state.color = f"Хатогӣ: {ex}", C.DANGER
                    self.page.update()
                    return
                f["image_url"] = url
                img.value = url
                where = "SAADI CLOUD" if remote.saadi_configured() else "Supabase Storage"
                upload_state.value, upload_state.color = f"✓ Акс бор шуд ({where})", C.PRIMARY
                update_preview()

            app.bg(work)

        def clear_img(e):
            f["image_url"] = ""
            img.value = ""
            upload_state.visible = False
            update_preview()
        sort = field("Тартиб (рақами хурд — аввал)", str(f.get("sort", 100)), setv("sort", to_int), IC.SORT,
                     ft.KeyboardType.NUMBER)

        category = ft.Dropdown(label="Категория", value=f["category"], border_radius=8, border_color=C.BORDER,
                               expand=True, on_change=setv("category"),
                               options=[ft.dropdown.Option(c["id"], c["name"]) for c in CATEGORIES if c["id"] != "all"])
        garment = ft.Dropdown(label="Расми намуна", value=f["garment"], border_radius=8, border_color=C.BORDER,
                              expand=True, on_change=setv("garment"),
                              options=[ft.dropdown.Option(g, n) for g, n in GARMENTS])

        colors_row = ft.Row(wrap=True, spacing=8)
        tags_row = ft.Row(wrap=True, spacing=8)

        def build_colors():
            colors_row.controls = [
                ft.Container(
                    ft.Row([ft.Container(width=14, height=14, border_radius=7, bgcolor=hexv,
                                         border=ft.border.all(1, C.BORDER)),
                            ft.Text(label, size=12, color=C.ON_PRIMARY if c in f["colors"] else C.TEXT)], tight=True, spacing=6),
                    bgcolor=C.PRIMARY if c in f["colors"] else C.SURFACE, border=ft.border.all(1, C.PRIMARY if c in f["colors"] else C.BORDER),
                    border_radius=12, padding=ft.padding.symmetric(horizontal=10, vertical=7),
                    on_click=lambda e, c=c: toggle(f["colors"], c, build_colors),
                ) for c, (label, hexv) in COLOR_INFO.items()
            ]

        def build_tags():
            tags_row.controls = [chip(label, t in f["tags"], lambda e, t=t: toggle(f["tags"], t, build_tags))
                                 for t, label in TAGS]

        def toggle(lst, v, rebuild):
            if v in lst:
                lst.remove(v)
            else:
                lst.append(v)
            rebuild()
            if rebuild is build_colors:
                update_preview()
            else:
                self.page.update()

        build_colors()
        build_tags()

        active = ft.Switch(label="Дар мағоза нишон додан", value=bool(f.get("active", True)), active_color=C.PRIMARY,
                           on_change=lambda e: f.__setitem__("active", bool(e.control.value)))

        stock_box = ft.Column(spacing=10)

        def stock_key(c, z):
            return f"{c}|{z}"

        def build_stock():
            rows_ = []
            for c in f["colors"]:
                label_, hexv = COLOR_INFO.get(c, (c, "#999999"))
                cells = []
                for z in f["sizes"]:
                    k = stock_key(c, z)
                    f["_stock"].setdefault(k, 10)
                    tf = ft.TextField(value=str(f["_stock"][k]), width=70, height=44, text_size=14, dense=True,
                                      keyboard_type=ft.KeyboardType.NUMBER, border_radius=8, label=z,
                                      border_color=C.BORDER, content_padding=ft.padding.symmetric(horizontal=8,
                                                                                                vertical=6))

                    def ch(e, k=k):
                        try:
                            f["_stock"][k] = max(0, int(float(e.control.value or 0)))
                        except ValueError:
                            f["_stock"][k] = 0
                    tf.on_change = ch
                    cells.append(tf)
                rows_.append(ft.Column([
                    ft.Row([ft.Container(width=14, height=14, border_radius=7, bgcolor=hexv,
                                         border=ft.border.all(1, C.BORDER)),
                            ft.Text(label_, size=13, weight=ft.FontWeight.W_700, color=C.TEXT)], spacing=8),
                    ft.Row(cells, wrap=True, spacing=8, run_spacing=8),
                ], spacing=6))
            stock_box.controls = rows_ or [ft.Text("Аввал ранг ва андозаро интихоб кунед", size=12, color=C.SUB)]

        sizes.on_blur = lambda e: (build_stock(), self.page.update())
        build_stock()
        _old_toggle = toggle

        def toggle2(lst, v, rebuild):
            _old_toggle(lst, v, rebuild)
            build_stock()
            update_preview()

        # рангҳо ҳангоми иваз анборро ҳам нав мекунанд
        def build_colors2():
            build_colors()
            for ctl, c in zip(colors_row.controls, list(COLOR_INFO.keys())):
                ctl.on_click = lambda e, c=c: toggle2(f["colors"], c, build_colors2)
        build_colors2()

        STEPS = ["Асосӣ", "Тафсилот", "Акс", "Нашр"]

        def go_step(n):
            f["_dir"] = "right" if n > f.get("_step", 1) else "left"
            f["_step"] = n
            app.refresh()

        def validate(n):
            ok = True
            if n == 1:
                if len((f.get("name") or "").strip()) < 2:
                    name.error_text = "Номро нависед"
                    ok = False
                if not f.get("price"):
                    price.error_text = "Нархро нависед"
                    ok = False
                if not ok:
                    self.page.update()
                    app.toast("Майдонҳои сурхро санҷед", C.DANGER)
            elif n == 2:
                if not f["colors"]:
                    app.toast("Ақаллан як рангро интихоб кунед", C.DANGER)
                    ok = False
                elif not f["sizes"]:
                    app.toast("Андозаҳоро нависед", C.DANGER)
                    ok = False
            elif n == 3:
                if f.get("image_url") and not str(f["image_url"]).startswith(("http://", "https://")):
                    img.error_text = "Пайванд бояд бо https:// сар шавад"
                    self.page.update()
                    ok = False
            return ok

        def save(e=None):
            for n in (1, 2, 3):
                if not validate(n):
                    go_step(n)
                    return
            prod = {k: v for k, v in f.items() if not k.startswith("_")}
            prod["name"] = prod["name"].strip()
            if prod.get("old_price") and prod["old_price"] <= prod["price"]:
                prod["old_price"] = None
            if is_new or not prod.get("id"):
                prod["id"] = "p" + str(int(time.time() * 1000))[-9:]
            stock = {k: v for k, v in f["_stock"].items()
                     if k.split("|", 1)[0] in prod["colors"] and k.split("|", 1)[1] in prod["sizes"]}

            def work():
                self.cloud.save_product(prod)
                self.cloud.save_variants(prod["id"], stock)

            def done():
                self.edit.pop(pid, None)
                self.stats = None
                app.bg(app.sync_public)
                app.go("/admin/products")

            self.run(work, "Нашр шуд ✓", after=done)

        def remove(e):
            def yes():
                def done():
                    self.edit.pop(pid, None)
                    app.bg(app.sync_public)
                    app.go("/admin/products")
                self.run(lambda: self.cloud.delete_product(pid), "Маҳсулот нест шуд", after=done)
            self.confirm("Маҳсулотро нест кардан?", f"«{f.get('name')}» абадан нест мешавад. "
                         "Агар муваққатан лозим набошад, беҳтар «Пинҳон» кунед.", yes)

        def stepper():
            cells = []
            for i, lbl in enumerate(STEPS, 1):
                done_ = i < step
                on = i == step
                cells.append(ft.Container(ft.Column([
                    ft.Container(ft.Icon(IC.CHECK_ROUNDED, size=16, color=C.ON_PRIMARY) if done_ else
                                 ft.Text(str(i), size=16, weight=ft.FontWeight.W_600, font_family=SERIF,
                                         color=C.ON_PRIMARY if on else C.MUTED),
                                 width=34, height=34, border_radius=8, alignment=ft.alignment.center,
                                 bgcolor=C.PRIMARY if (on or done_) else None,
                                 border=hairline(C.PRIMARY if (on or done_) else C.BORDER), animate=FAST),
                    ft.Text(lbl.upper(), size=10, weight=ft.FontWeight.W_600,
                            color=C.PRIMARY if on else C.MUTED, style=ft.TextStyle(letter_spacing=1.4)),
                ], spacing=6, horizontal_alignment=ft.CrossAxisAlignment.CENTER), expand=1,
                    on_click=(lambda e, i=i: go_step(i)) if i < step else None))
            # хати биринҷии пешрафт — ҳамон идора байни қадамҳо мемонад, бинобар ин нарм дароз мешавад
            track_w = min(app.width, 760) - 36
            bar = getattr(self, "_step_bar", None)
            if bar is None:
                bar = self._step_bar = ft.Container(height=1.5, bgcolor=C.PRIMARY, width=0,
                                                    animate=ft.Animation(240, EASE))
            bar.width = max(0, track_w * step / len(STEPS))
            track = ft.Container(ft.Stack([bar]), height=1.5, bgcolor=C.BORDER, width=track_w)
            return ft.Column([ft.Row(cells, spacing=4), track], spacing=12)

        def section(title_, *ctrls):
            return ft.Column([label(title_)] + list(ctrls), spacing=10)

        if step == 1:
            content = [section("Ном", name), section("Категория", ft.Row([category])),
                       section("Расми намуна", ft.Row([garment])),
                       section("Нарх", ft.Row([ft.Container(price, expand=1), ft.Container(old, expand=1)],
                                              spacing=10))]
        elif step == 2:
            content = [section("Рангҳо", colors_row), section("Андозаҳо", sizes),
                       section("Миқдор дар анбор (барои ҳар ранг ва андоза)", stock_box),
                       section("Тамғаҳо", tags_row), section("Тавсиф", desc),
                       section("Тарҷума барои мизоҷони русзабон ва англисзабон", name_ru, name_en, desc_ru, desc_en)]
        elif step == 3:
            content = [ft.Container(preview, alignment=ft.alignment.center),
                       ft.Text("Агар акс набошад, расми намуна бо ранги аввал нишон дода мешавад.", size=12,
                               color=C.SUB, text_align=ft.TextAlign.CENTER),
                       ft.Row([
                           ft.Container(ghost_button("Бор кардани акс", lambda e: app.pick_image(on_file),
                                                     IC.UPLOAD_OUTLINED, height=48), expand=True),
                           ft.TextButton("Тоза", on_click=clear_img, style=ft.ButtonStyle(color=C.SUB)),
                       ], spacing=8),
                       upload_state, img]
            preview.width = preview.height = 220
            preview.border_radius = 26
        else:
            total = sum(v for k, v in f["_stock"].items()
                        if k.split("|", 1)[0] in f["colors"] and k.split("|", 1)[1] in f["sizes"])
            content = [card(ft.Row([
                ft.Container(width=96, height=96, border_radius=12, bgcolor=C.SURFACE_2, image=preview.image),
                ft.Column([
                    ft.Text(f.get("name") or "—", size=16, weight=ft.FontWeight.W_800, color=C.TEXT, max_lines=2),
                    ft.Text(money(f.get("price") or 0), size=15, weight=ft.FontWeight.W_800, color=C.PRIMARY),
                    ft.Text(f"{len(f['colors'])} ранг · {len(f['sizes'])} андоза · {total} дона дар анбор",
                            size=12, color=C.SUB),
                ], spacing=4, expand=True),
            ], spacing=14), padding=14), sort, active]
            if not is_new:
                content.append(ghost_button("Нест кардани маҳсулот", remove, IC.DELETE_OUTLINE, color=C.DANGER))

        direction = f.pop("_dir", None)
        body = app.wrap(stepper(), *[app.enter(c, i, kind=direction or "slide") for i, c in enumerate(content)],
                        spacing=18, top=4)
        if step < 4:
            nxt = primary_button("Минбаъд", lambda e: validate(step) and go_step(step + 1),
                                 IC.ARROW_FORWARD_ROUNDED, expand=True)
        else:
            nxt = primary_button("Нашр кардан", save, IC.CHECK_ROUNDED, expand=True)
        back = ghost_button("Бозгашт", lambda e: go_step(step - 1) if step > 1 else app.back(), expand=True)
        bottom = ft.Row([back, nxt], spacing=12)
        return app.sub_view(f"/admin/product/{pid}", "Маҳсулоти нав" if is_new else "Таҳрири маҳсулот", body,
                            bottom)

    # -------------------------------------------------------------- settings
    # --------------------------------------------------------------- promos
    def promos_tab(self):
        app = self.app
        IC = app.IC
        rows = self.promos or []
        items = [primary_button("Рамзи нав", lambda e: self.promo_dialog(None), IC.ADD, height=46),
                 ft.Text("Тахфифро сервер ҳисоб мекунад. Рамзи бекоршуда ё мӯҳлаташ гузашта қабул намешавад.",
                         size=12, color=C.SUB)]
        if not rows:
            items.append(app.empty(IC.LOCAL_OFFER_OUTLINED, "Рамз нест", "Рамзи аввалро созед — масалан WELCOME10."))
        for r in rows:
            val = f"−{r.get('value')}%" if r.get("kind") == "percent" else f"−{money(r.get('value') or 0)}"
            uses = f"{r.get('used') or 0}/{r.get('max_uses')}" if r.get("max_uses") else f"{r.get('used') or 0}/∞"
            period = " – ".join(x for x in (_d(r.get("starts_at")), _d(r.get("ends_at"))) if x)
            sub = [f"Истифода: {uses}"]
            if r.get("min_total"):
                sub.append(f"аз {money(r['min_total'])}")
            if period:
                sub.append(period)
            items.append(card(ft.Row([
                ft.Column([
                    ft.Row([ft.Text(r.get("code", ""), size=17, weight=ft.FontWeight.W_800, color=C.TEXT,
                                    selectable=True),
                            ft.Text(val, size=15, weight=ft.FontWeight.W_700, color=C.PRIMARY)], spacing=10),
                    ft.Text(" · ".join(sub), size=12, color=C.SUB),
                ], spacing=4, expand=True),
                ft.Switch(value=bool(r.get("active")), active_color=C.PRIMARY,
                          on_change=lambda e, r=r: self.run(
                              lambda: self.cloud.save_promo({"code": r["code"], "active": e.control.value}, False),
                              "Нигоҳ дошта шуд")),
                ft.IconButton(IC.EDIT_OUTLINED, icon_color=C.SUB, on_click=lambda e, r=r: self.promo_dialog(r)),
            ], spacing=8), padding=14))
        return items

    def promo_dialog(self, r):
        is_new = r is None
        r = {"code": "", "kind": "percent", "value": 10, "min_total": 0, "max_uses": None,
             "starts_at": None, "ends_at": None, "active": True, **(r or {})}
        tf = lambda lbl, v, kb=ft.KeyboardType.NUMBER, **kw: ft.TextField(  # noqa: E731
            label=lbl, value="" if v is None else str(v), keyboard_type=kb, border_radius=8, border_color=C.BORDER,
            dense=True, **kw)
        code = tf("Рамз (лотинӣ, рақам)", r["code"], ft.KeyboardType.TEXT, read_only=not is_new,
                  capitalization=ft.TextCapitalization.CHARACTERS)
        kind = ft.Dropdown(value=r["kind"], label="Навъ", border_radius=8, border_color=C.BORDER, dense=True,
                           options=[ft.dropdown.Option("percent", "Фоиз (%)"), ft.dropdown.Option("fixed", "Маблағ (смн)")])
        value = tf("Андоза", r["value"])
        min_total = tf("Ҳадди ақали фармоиш (смн)", r["min_total"])
        max_uses = tf("Ҳадди истифода (холӣ — беҳад)", r["max_uses"])
        starts = tf("Аз сана (YYYY-MM-DD, ихтиёрӣ)", _d(r.get("starts_at"), True), ft.KeyboardType.DATETIME)
        ends = tf("То сана (YYYY-MM-DD, ихтиёрӣ)", _d(r.get("ends_at"), True), ft.KeyboardType.DATETIME)
        active = ft.Switch(label="Фаъол", value=bool(r["active"]), active_color=C.PRIMARY)
        err = ft.Text("", color=C.DANGER, size=12)

        def date_or_none(v, end=False):
            v = (v or "").strip()
            if not v:
                return None
            time.strptime(v, "%Y-%m-%d")
            return f"{v}T23:59:59+05:00" if end else f"{v}T00:00:00+05:00"

        def save(e):
            try:
                c = (code.value or "").strip().upper()
                if not c or len(c) > 30 or not all(ch.isascii() and (ch.isalnum() or ch in "-_") for ch in c):
                    raise ValueError("Рамз: 1–30 ҳарфи лотинӣ ё рақам")
                v = int(value.value or 0)
                if kind.value == "percent" and not 1 <= v <= 90:
                    raise ValueError("Фоиз бояд аз 1 то 90 бошад")
                if kind.value == "fixed" and v < 1:
                    raise ValueError("Маблағ бояд аз 1 смн зиёд бошад")
                mx = (max_uses.value or "").strip()
                row = {"code": c, "kind": kind.value, "value": v, "min_total": max(0, int(min_total.value or 0)),
                       "max_uses": int(mx) if mx else None, "starts_at": date_or_none(starts.value),
                       "ends_at": date_or_none(ends.value, True), "active": active.value}
            except ValueError as ex:
                msg = str(ex)
                err.value = msg if any(x in msg for x in ("Рамз", "Фоиз", "Маблағ")) else "Рақам ё санаро санҷед"
                self.page.update()
                return
            self.page.close(dlg)
            self.run(lambda: self.cloud.save_promo(row, is_new), "Рамз нигоҳ дошта шуд")

        def remove(e):
            self.page.close(dlg)
            self.confirm(f"{r['code']} нест карда шавад?", "Фармоишҳои пешина тағйир намеёбанд.",
                         lambda: self.run(lambda: self.cloud.delete_promo(r["code"]), "Нест шуд"))

        dlg = ft.AlertDialog(
            title=ft.Text("Рамзи нав" if is_new else f"Рамз {r['code']}", weight=ft.FontWeight.W_800),
            content=ft.Container(ft.Column([code, kind, value, min_total, max_uses, starts, ends, active, err],
                                           tight=True, spacing=10, scroll=ft.ScrollMode.AUTO), width=360),
            actions=([] if is_new else [ft.TextButton("Нест кардан", on_click=remove,
                                                      style=ft.ButtonStyle(color=C.DANGER))])
            + [ft.TextButton("Бекор", on_click=lambda e: self.page.close(dlg)),
               ft.FilledButton("Нигоҳ доштан", on_click=save, style=ft.ButtonStyle(bgcolor=C.PRIMARY))],
            bgcolor=C.SURFACE, scrollable=True)
        self.page.open(dlg)

    # -------------------------------------------------------------- delivery
    def delivery_tab(self):
        app = self.app
        IC = app.IC
        rows = self.zones or []
        items = [primary_button("Шаҳри нав", lambda e: self.zone_dialog(None), IC.ADD, height=46),
                 ft.Text("Нархи расонидан дар сабад ва фармоиш танҳо аз ҳамин рӯйхат гирифта мешавад. "
                         "«Ройгон аз» = 0 — ҳамеша пулакӣ.", size=12, color=C.SUB)]
        for z in rows:
            sub = f"{money(z.get('fee') or 0)}" + (f" · аз {money(z['free_from'])} ройгон" if z.get("free_from") else "")
            items.append(card(ft.Row([
                ft.Column([ft.Text(z.get("name", ""), size=16, weight=ft.FontWeight.W_700, color=C.TEXT),
                           ft.Text(sub, size=12, color=C.SUB)], spacing=2, expand=True),
                ft.Switch(value=bool(z.get("active")), active_color=C.PRIMARY,
                          on_change=lambda e, z=z: self.run(
                              lambda: self.cloud.update_zone(z["id"], {"active": e.control.value}), "Нигоҳ дошта шуд",
                              after=self._zones_changed)),
                ft.IconButton(IC.EDIT_OUTLINED, icon_color=C.SUB, on_click=lambda e, z=z: self.zone_dialog(z)),
            ], spacing=8), padding=14))
        return items

    def _zones_changed(self):
        self.app.bg(self.app.sync_public)
        self.app.refresh()

    def zone_dialog(self, z):
        is_new = z is None
        z = dict(z or {"name": "", "fee": 45, "free_from": 0, "active": True, "sort": 100})
        name = ft.TextField(label="Шаҳр", value=z["name"], border_radius=8, border_color=C.BORDER, dense=True)
        fee = ft.TextField(label="Нархи расонидан (смн)", value=str(z["fee"]), keyboard_type=ft.KeyboardType.NUMBER,
                           border_radius=8, border_color=C.BORDER, dense=True)
        free = ft.TextField(label="Ройгон аз (смн, 0 — не)", value=str(z["free_from"]),
                            keyboard_type=ft.KeyboardType.NUMBER, border_radius=8, border_color=C.BORDER, dense=True)
        sort = ft.TextField(label="Тартиб (хурдтар — болотар)", value=str(z.get("sort", 100)),
                            keyboard_type=ft.KeyboardType.NUMBER, border_radius=8, border_color=C.BORDER, dense=True)
        err = ft.Text("", color=C.DANGER, size=12)

        def save(e):
            try:
                n = (name.value or "").strip()
                if not 2 <= len(n) <= 60:
                    raise ValueError
                row = {"name": n, "fee": max(0, int(fee.value or 0)), "free_from": max(0, int(free.value or 0)),
                       "sort": int(sort.value or 100), "active": bool(z.get("active", True))}
                if z.get("id"):
                    row["id"] = z["id"]
            except ValueError:
                err.value = "Ном ва рақамҳоро санҷед"
                self.page.update()
                return
            self.page.close(dlg)
            self.run(lambda: self.cloud.save_zone(row), "Нигоҳ дошта шуд", after=self._zones_changed)

        def remove(e):
            self.page.close(dlg)
            self.confirm(f"{z['name']} нест карда шавад?", "Беҳтар аст танҳо хомӯш кунед — фармоишҳои пешина мемонанд.",
                         lambda: self.run(lambda: self.cloud.delete_zone(z["id"]), "Нест шуд",
                                          after=self._zones_changed))

        dlg = ft.AlertDialog(
            title=ft.Text("Шаҳри нав" if is_new else z["name"], weight=ft.FontWeight.W_800),
            content=ft.Container(ft.Column([name, fee, free, sort, err], tight=True, spacing=10), width=340),
            actions=([] if is_new else [ft.TextButton("Нест кардан", on_click=remove,
                                                      style=ft.ButtonStyle(color=C.DANGER))])
            + [ft.TextButton("Бекор", on_click=lambda e: self.page.close(dlg)),
               ft.FilledButton("Нигоҳ доштан", on_click=save, style=ft.ButtonStyle(bgcolor=C.PRIMARY))],
            bgcolor=C.SURFACE)
        self.page.open(dlg)

    # ----------------------------------------------------------------- stock
    def stock_tab(self):
        """Анбор: миқдори ҳар ранг ва андоза барои ҳамаи маҳсулот, бо +/− ва нигоҳ доштан."""
        app = self.app
        IC = app.IC
        items = [ft.Text("Маҳсулот танҳо пас аз тасдиқи пардохт аз анбор кам мешавад; бекор кардан — бармегардад.",
                         size=12, color=C.SUB)]
        stock = self.stock or {}
        for p in self.products or []:
            pid = p["id"]
            cur = dict(stock.get(pid, {}))
            edit = self.stock_edit.setdefault(pid, dict(cur))
            for c in p["colors"]:
                for z in p["sizes"]:
                    edit.setdefault(f"{c}|{z}", 0)
            total = sum(v for k, v in edit.items() if k.split("|")[0] in p["colors"] and k.split("|")[1] in p["sizes"])
            save_btn = ft.FilledButton("Нигоҳ доштан", style=ft.ButtonStyle(bgcolor=C.PRIMARY), visible=False)

            def changed(btn=save_btn):
                btn.visible = True
                self.page.update()

            def cell(pid, key, ed=edit, chg=changed):
                tf = ft.TextField(value=str(ed[key]), width=64, height=40, text_size=14, dense=True,
                                  text_align=ft.TextAlign.CENTER, keyboard_type=ft.KeyboardType.NUMBER,
                                  border_radius=8, border_color=C.BORDER, content_padding=6)

                def set_v(v):
                    ed[key] = max(0, min(100000, v))
                    tf.value = str(ed[key])
                    chg()

                def typed(e):
                    try:
                        set_v(int(float(e.control.value or 0)))
                    except ValueError:
                        set_v(0)

                tf.on_change = typed
                return ft.Row([
                    ft.IconButton(IC.REMOVE_ROUNDED, icon_size=16, on_click=lambda e: set_v(ed[key] - 1)),
                    tf,
                    ft.IconButton(IC.ADD_ROUNDED, icon_size=16, on_click=lambda e: set_v(ed[key] + 1)),
                ], spacing=0, tight=True)

            rows_ = []
            for c in p["colors"]:
                rows_.append(ft.Text(COLOR_INFO.get(c, (c,))[0], size=13, weight=ft.FontWeight.W_700, color=C.TEXT))
                rows_.append(ft.Row([ft.Column([ft.Text(z, size=12, color=C.SUB), cell(pid, f"{c}|{z}")], spacing=2,
                                               horizontal_alignment=ft.CrossAxisAlignment.CENTER)
                                     for z in p["sizes"]], wrap=True, spacing=6, run_spacing=6))

            def save(e, p=p):
                keep = {k: v for k, v in self.stock_edit[p["id"]].items()
                        if k.split("|", 1)[0] in p["colors"] and k.split("|", 1)[1] in p["sizes"]}
                self.run(lambda: self.cloud.save_variants(p["id"], keep), f"Анбор нигоҳ дошта шуд · {p['name']}")

            save_btn.on_click = save
            items.append(card(ft.Column([
                ft.Row([ft.Text(p["name"], size=15, weight=ft.FontWeight.W_800, color=C.TEXT, expand=True,
                                max_lines=1, overflow=ft.TextOverflow.ELLIPSIS),
                        ft.Text(f"{total} дона", size=13, color=C.DANGER if total == 0 else C.PRIMARY,
                                weight=ft.FontWeight.W_700)]),
                ft.ExpansionTile(title=ft.Text("Тағйир додан", size=13, color=C.SUB), controls=rows_ + [save_btn],
                                 tile_padding=0, controls_padding=ft.padding.only(bottom=8),
                                 collapsed_icon_color=C.SUB, icon_color=C.PRIMARY,
                                 initially_expanded=self.stock_edit[pid] != cur and bool(cur)),
            ], spacing=4), padding=12))
        if not self.products:
            items.append(app.empty(IC.INVENTORY_2_OUTLINED, "Маҳсулот нест", "Аввал маҳсулот илова кунед."))
        return items

    # ---------------------------------------------------------------- errors
    def errors_tab(self):
        app = self.app
        IC = app.IC
        rows = self.errors or []
        items = [ft.Text("Хатогиҳое, ки дар телефон/компютери мизоҷон рух доданд (60 рӯз нигоҳ дошта мешаванд).",
                         size=12, color=C.SUB)]
        if rows:
            items.append(ghost_button("Ҳамаро тоза кардан", lambda e: self.confirm(
                "Тоза карда шавад?", "Рӯйхати хатогиҳо нест мешавад.",
                lambda: self.run(self.cloud.clear_errors, "Тоза шуд")), IC.DELETE_OUTLINE_ROUNDED, height=44))
        else:
            items.append(app.empty(IC.CHECK_CIRCLE_OUTLINE, "Хато нест", "Барнома бе хатогӣ кор мекунад."))
        for r in rows:
            items.append(card(ft.Column([
                ft.Text(f"{self.fmt_date(r.get('created_at'))} · {r.get('platform', '')} · v{r.get('version', '')} · "
                        f"{r.get('place', '')}", size=12, color=C.SUB),
                ft.Text(r.get("message", ""), size=12, color=C.TEXT, selectable=True, max_lines=12),
            ], spacing=4), padding=12))
        return items

    def settings_tab(self):
        app = self.app
        IC = app.IC
        if self.settings_form is None:
            cur = config.current_settings()
            self.settings_form = {k: str(cur[k]) for k, _a, _l, _kind in config.SETTINGS_FIELDS}
        form = self.settings_form
        icons = {"whatsapp": IC.CHAT_OUTLINED, "phone": IC.PHONE_OUTLINED, "telegram": IC.SEND_OUTLINED,
                 "instagram": IC.CAMERA_ALT_OUTLINED, "address": IC.PLACE_OUTLINED, "work_hours": IC.SCHEDULE,
                 "email": IC.ALTERNATE_EMAIL, "website": IC.LANGUAGE,
                 "promo_codes": IC.LOCAL_OFFER_OUTLINED}
        fields = {}
        groups = [("Тамос", ["whatsapp", "phone", "telegram", "instagram", "email", "website", "address",
                             "work_hours"]),
                  ("Баннери саҳифаи асосӣ", ["hero_badge", "hero_title", "hero_subtitle", "about_text"])]
        meta = {k: (label, kind) for k, _a, label, kind in config.SETTINGS_FIELDS}

        def setter(k):
            def h(e):
                form[k] = e.control.value or ""
                if e.control.error_text:
                    e.control.error_text = None
                    self.page.update()
            return h

        out = []
        for heading, keys in groups:
            col = []
            for k in keys:
                label, kind = meta[k]
                kb = ft.KeyboardType.NUMBER if kind == "int" else (ft.KeyboardType.PHONE if k in ("whatsapp", "phone")
                                                                   else None)
                tf = field(label, form.get(k, ""), setter(k), icons.get(k), kb, multiline=kind == "text")
                fields[k] = tf
                col.append(tf)
            out.append(text(heading, 16, ft.FontWeight.W_800))
            out.append(ft.Column(col, spacing=10))

        def save(e):
            values, bad = {}, False
            for k, _a, _l, kind in config.SETTINGS_FIELDS:
                v = (form.get(k) or "").strip()
                if kind == "int":
                    try:
                        values[k] = max(0, int(float(v)))
                    except ValueError:
                        fields[k].error_text = "Рақам нависед"
                        bad = True
                elif k == "whatsapp":
                    values[k] = "".join(ch for ch in v if ch.isdigit())
                elif k in ("telegram", "instagram"):
                    values[k] = v.lstrip("@").strip()
                else:
                    values[k] = v
            if bad:
                self.page.update()
                app.toast("Майдонҳои сурхро санҷед", C.DANGER)
                return
            self.run(lambda: self.cloud.save_settings(values), "Танзимот нигоҳ дошта шуд ✓", reload=False,
                     after=lambda: (self.__setattr__("settings_form", None), app.refresh()))

        out.append(ft.Text("Тағйирот пас аз нигоҳ доштан дар ҳамаи телефонҳо ва сайт нав мешавад "
                           "(ҳангоми кушодани барнома).", size=12, color=C.SUB))
        out.append(primary_button("Нигоҳ доштани танзимот", save, IC.SAVE_OUTLINED))
        return out


def whatsapp_link(number, message=""):
    return f"https://wa.me/{number}" + (f"?text={urllib.parse.quote(message)}" if message else "")

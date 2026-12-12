"""SHUMAN — барномаи мағозаи либоси мардона (Flet)."""
import time
import urllib.parse

import flet as ft

from . import config, remote
from .admin import AdminPanel
from .data import (BY_ID, CATEGORIES, COLOR_INFO, PRODUCTS, SIZE_GUIDE_PANTS,
                   SIZE_GUIDE_TOPS, discount_percent, image_for)
from .state import Store, order_text
from .sync import Cloud
from .theme import (CARD, CREAM, GOLD, GOLD_SOFT, GREEN, GREEN_2, GREEN_SOFT, INK, LINE,
                    MAX_WIDTH, MUTED, RED, SAND, app_theme, card, chip, field,
                    ghost_button, money, primary_button, text, title)

TABS = ["/", "/catalog", "/favorites", "/cart", "/profile"]


class _SafeIcons:
    """ft.Icons бо ҳимоя: агар икона набошад, хатогӣ намедиҳад."""

    def __getattr__(self, name):
        return getattr(ft.Icons, name, None) or getattr(ft.Icons, "CIRCLE_OUTLINED")


IC = _SafeIcons()


def icon(name):
    return getattr(IC, name)


class ShumanApp:
    def __init__(self, page: ft.Page):
        self.page = page
        self.store = Store(page)
        self.category = "all"
        self.sort = "popular"
        self.query = ""
        self.last_tab = "/"
        self.form = {}
        self._last_width = 0
        self._status_checked = 0
        self.IC = IC
        self.cloud = Cloud(page, self.store)
        self.admin = AdminPanel(self)
        self.login_mode = "login"
        self.login_form = {"email": "", "password": "", "name": ""}
        self.after_login = "/profile"
        self._oauth_cancel = False
        self._file_cb = None
        self.file_picker = None

        page.title = f"{config.BRAND} — {config.TAGLINE}"
        page.theme = app_theme()
        page.theme_mode = ft.ThemeMode.LIGHT
        page.bgcolor = CREAM
        page.padding = 0
        page.on_route_change = self.route_change
        page.on_view_pop = self.view_pop
        page.on_resized = self.on_resized

    # ------------------------------------------------------------------ utils
    @property
    def width(self):
        try:
            w = self.page.width
            return float(w) if w and float(w) > 0 else 420.0
        except Exception:
            return 420.0

    def wrap(self, *controls, spacing=18, scroll=True, top=12):
        """Мундариҷаро дар марказ бо паҳнои ҳадди аксар ҷойгир мекунад."""
        side = max(16, (self.width - MAX_WIDTH) / 2)
        col = ft.Column(list(controls), spacing=spacing, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)
        return ft.Column(
            [ft.Container(col, padding=ft.padding.only(left=side, right=side, top=top, bottom=28))],
            scroll=ft.ScrollMode.AUTO if scroll else None,
            expand=True,
        )

    def toast(self, msg, color=GREEN):
        try:
            self.page.open(ft.SnackBar(ft.Text(msg, color=CREAM), bgcolor=color, duration=1800))
        except Exception:
            pass

    def open_url(self, url):
        try:
            self.page.launch_url(url)
        except Exception:
            self.toast("Пайвандро кушода натавонистам", RED)

    def go(self, route):
        self.page.go(route)

    def refresh(self):
        self.route_change(None)

    # ------------------------------------------------------------ background
    def bg(self, fn):
        """Корро дар замина иҷро мекунад (дар веб — фавран)."""
        def safe():
            try:
                fn()
            except Exception:
                pass
        if remote.IS_WEB:
            safe()
        else:
            try:
                self.page.run_thread(safe)
            except Exception:
                safe()

    def _can_auto_refresh(self):
        r = (self.page.route or "/")
        return not r.startswith("/admin") and r != "/checkout"

    def sync_public(self):
        if self.cloud.fetch():
            self.store.prune()
            if self._can_auto_refresh():
                self.refresh()

    def initial_sync(self):
        self.sync_public()
        self.cloud.push_pending()
        if self.cloud.logged_in:
            self.cloud.refresh_admin_flag()

    async def io(self, fn, *args):
        """Даъвати шабака бе бастани экран."""
        import asyncio

        if remote.IS_WEB:
            return fn(*args)
        return await asyncio.to_thread(fn, *args)

    def pick_image(self, callback):
        """Интихоби акс аз дастгоҳ (Android / Windows)."""
        if remote.IS_WEB:
            self.toast("Дар сайт акс бор кардан намешавад — аз барномаи Windows ё телефон кунед", RED)
            return
        if self.file_picker is None:
            self.file_picker = ft.FilePicker(on_result=self._on_file)
            self.page.overlay.append(self.file_picker)
            self.page.update()
        self._file_cb = callback
        self.file_picker.pick_files(allow_multiple=False, file_type=ft.FilePickerFileType.IMAGE)

    def _on_file(self, e):
        files = getattr(e, "files", None) or []
        if files and self._file_cb and getattr(files[0], "path", None):
            self._file_cb(files[0].path)

    def require_login(self, after):
        self.after_login = after
        self.login_mode = "login"
        self.go("/login")

    def on_resized(self, e):
        w = self.width
        if abs(w - self._last_width) > 60:
            self._last_width = w
            self.refresh()

    # ----------------------------------------------------------------- router
    def route_change(self, e):
        route = self.page.route or "/"
        path = route.split("?")[0]
        self._last_width = self.width
        self.store.prune()
        views = []
        try:
            if path in TABS:
                self.last_tab = path
                views.append(self.tab_view(path))
            elif path.startswith("/product/"):
                pid = path.split("/")[2] if len(path.split("/")) > 2 else ""
                views.append(self.tab_view(self.last_tab))
                views.append(self.product_view(pid) if pid in BY_ID else self.not_found())
            elif path == "/checkout":
                views.append(self.tab_view("/cart"))
                views.append(self.checkout_view() if self.store.cart else self.tab_view("/cart"))
            elif path.startswith("/success/"):
                views.append(self.tab_view("/"))
                views.append(self.success_view(path.split("/")[2]))
            elif path == "/orders":
                views.append(self.tab_view("/profile"))
                views.append(self.orders_view())
            elif path == "/login":
                views.append(self.tab_view("/profile"))
                views.append(self.login_view())
            elif path == "/admin":
                views.append(self.tab_view("/profile"))
                views.append(self.admin.view())
            elif path.startswith("/admin/product/"):
                views.append(self.tab_view("/profile"))
                views.append(self.admin.view())
                if self.cloud.is_admin:
                    views.append(self.admin.product_view(path.split("/")[3] or "new"))
            else:
                views.append(self.tab_view("/"))
        except Exception as ex:  # ҳеҷ гоҳ экрани холӣ нишон надиҳем
            views = [self.error_view(ex)]
        self.page.views.clear()
        self.page.views.extend(views)
        self.page.update()

    def view_pop(self, e):
        if len(self.page.views) > 1:
            self.page.views.pop()
            self.go(self.page.views[-1].route)

    # --------------------------------------------------------------- tab shell
    def nav_bar(self, path):
        count = self.store.cart_count
        items = [
            (IC.HOME_OUTLINED, IC.HOME_ROUNDED, "Асосӣ"),
            (IC.GRID_VIEW_OUTLINED, IC.GRID_VIEW_ROUNDED, "Каталог"),
            (IC.FAVORITE_BORDER, IC.FAVORITE, "Дӯстдошта"),
            (IC.SHOPPING_BAG_OUTLINED, IC.SHOPPING_BAG, f"Сабад{f' ({count})' if count else ''}"),
            (IC.PERSON_OUTLINE, IC.PERSON, "Профил"),
        ]
        return ft.NavigationBar(
            selected_index=TABS.index(path),
            bgcolor=CARD,
            indicator_color=GREEN_SOFT,
            height=68,
            label_behavior=ft.NavigationBarLabelBehavior.ALWAYS_SHOW,
            destinations=[ft.NavigationBarDestination(icon=a, selected_icon=b, label=c) for a, b, c in items],
            on_change=lambda e: self.go(TABS[int(e.control.selected_index)]),
        )

    def tab_view(self, path):
        builders = {
            "/": self.home,
            "/catalog": self.catalog,
            "/favorites": self.favorites,
            "/cart": self.cart,
            "/profile": self.profile,
        }
        return ft.View(
            route=path,
            controls=[ft.SafeArea(builders[path](), expand=True)],
            navigation_bar=self.nav_bar(path),
            bgcolor=CREAM,
            padding=0,
        )

    def sub_view(self, route, heading, body, bottom=None):
        controls = [body]
        if bottom is not None:
            side = max(0, (self.width - MAX_WIDTH) / 2)
            controls.append(ft.Container(
                bottom, bgcolor=CARD, padding=ft.padding.only(left=16 + side, right=16 + side, top=12, bottom=14),
                border=ft.border.only(top=ft.BorderSide(1, LINE)),
            ))
        return ft.View(
            route=route,
            appbar=ft.AppBar(
                title=ft.Text(heading, weight=ft.FontWeight.W_700, size=18, color=INK),
                bgcolor=CREAM, color=INK, center_title=True, elevation=0,
            ),
            controls=[ft.SafeArea(ft.Column(controls, spacing=0, expand=True), expand=True)],
            bgcolor=CREAM,
            padding=0,
        )

    # ------------------------------------------------------------- components
    def logo_header(self):
        return ft.Row(
            [
                ft.Row([
                    ft.Image(src="logo_dark.png", width=34, height=34),
                    ft.Column([
                        ft.Text(config.BRAND, size=20, weight=ft.FontWeight.W_900, color=GREEN),
                        ft.Text(config.TAGLINE.upper(), size=9, color=GOLD, weight=ft.FontWeight.W_700),
                    ], spacing=0),
                ], spacing=10),
                ft.Row([
                    ft.IconButton(IC.CHAT_OUTLINED, icon_color=GREEN, tooltip="WhatsApp",
                                  on_click=lambda e: self.open_url(f"https://wa.me/{config.WHATSAPP}")),
                    self.cart_button(),
                ], spacing=0),
            ],
            alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
        )

    def cart_button(self):
        count = self.store.cart_count
        badge = ft.Container(
            ft.Text(str(count), size=10, color=CREAM, weight=ft.FontWeight.W_700),
            bgcolor=GOLD, width=18, height=18, border_radius=9, alignment=ft.alignment.center,
            right=4, top=4, visible=count > 0,
        )
        return ft.Stack([
            ft.IconButton(IC.SHOPPING_BAG_OUTLINED, icon_color=GREEN, on_click=lambda e: self.go("/cart")),
            badge,
        ], width=48, height=48)

    def search_box(self, on_submit, value="", autofocus=False, on_change=None):
        return ft.TextField(
            value=value,
            hint_text="Ҷустуҷӯи либос…",
            prefix_icon=IC.SEARCH,
            border_radius=16,
            border_color=LINE,
            focused_border_color=GREEN,
            filled=True,
            fill_color=CARD,
            content_padding=ft.padding.symmetric(horizontal=14, vertical=12),
            text_size=15,
            autofocus=autofocus,
            on_submit=on_submit,
            on_change=on_change,
        )

    def fav_button(self, p, size=20, bg=True):
        btn = ft.IconButton(
            icon=IC.FAVORITE if self.store.is_fav(p["id"]) else IC.FAVORITE_BORDER,
            icon_color=RED if self.store.is_fav(p["id"]) else INK,
            icon_size=size,
            bgcolor=CARD if bg else None,
            tooltip="Дӯстдошта",
        )

        def toggle(e):
            on = self.store.toggle_fav(p["id"])
            btn.icon = IC.FAVORITE if on else IC.FAVORITE_BORDER
            btn.icon_color = RED if on else INK
            self.page.update()
            self.toast("Ба дӯстдоштаҳо илова шуд" if on else "Аз дӯстдоштаҳо хориҷ шуд")
            if self.page.route == "/favorites":
                self.refresh()

        btn.on_click = toggle
        return btn

    def price_row(self, p, size=15):
        parts = [ft.Text(money(p["price"]), size=size, weight=ft.FontWeight.W_800, color=GREEN)]
        if discount_percent(p):
            parts.append(ft.Text(money(p["old_price"]), size=size - 3, color=MUTED,
                                 style=ft.TextStyle(decoration=ft.TextDecoration.LINE_THROUGH)))
        return ft.Row(parts, spacing=8, wrap=True)

    def badge(self, label, bg, fg=CREAM):
        return ft.Container(ft.Text(label, size=11, weight=ft.FontWeight.W_700, color=fg),
                            bgcolor=bg, border_radius=8, padding=ft.padding.symmetric(horizontal=8, vertical=4))

    def product_card(self, p, width=None):
        tags = []
        d = discount_percent(p)
        if d:
            tags.append(self.badge(f"−{d}%", RED))
        elif "new" in p["tags"]:
            tags.append(self.badge("НАВ", GREEN))
        elif "hit" in p["tags"]:
            tags.append(self.badge("ХИТ", GOLD))

        dots = ft.Row([
            ft.Container(width=12, height=12, border_radius=6, bgcolor=COLOR_INFO[c][1],
                         border=ft.border.all(1, LINE)) for c in p["colors"][:5]
        ], spacing=4)

        return ft.Container(
            width=width,
            bgcolor=CARD,
            border_radius=18,
            border=ft.border.all(1, LINE),
            clip_behavior=ft.ClipBehavior.ANTI_ALIAS,
            on_click=lambda e: self.go(f"/product/{p['id']}"),
            ink=True,
            content=ft.Column([
                ft.Stack([
                    ft.Container(
                        height=200,
                        image=ft.DecorationImage(src=image_for(p), fit=ft.ImageFit.COVER),
                        bgcolor=SAND,
                    ),
                    ft.Container(ft.Row(tags, tight=True), left=10, top=10),
                    ft.Container(self.fav_button(p, size=18), right=4, top=4),
                ], height=200),
                ft.Container(ft.Column([
                    ft.Text(p["name"], size=14, weight=ft.FontWeight.W_700, color=INK,
                            max_lines=1, overflow=ft.TextOverflow.ELLIPSIS),
                    ft.Row([ft.Icon(IC.STAR_ROUNDED, color=GOLD, size=14),
                            ft.Text(f"{p['rating']}", size=12, color=MUTED),
                            ft.Container(expand=True), dots], spacing=3),
                    self.price_row(p, 15),
                ], spacing=6), padding=ft.padding.only(left=12, right=12, top=10, bottom=12)),
            ], spacing=0, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        )

    def product_grid(self, items):
        if not items:
            return self.empty(IC.SEARCH_OFF, "Ҳеҷ чиз ёфт нашуд", "Калимаи дигар ё категорияи дигарро санҷед.")
        return ft.ResponsiveRow(
            [ft.Container(self.product_card(p), col={"xs": 6, "sm": 4, "md": 3, "xl": 3}) for p in items],
            spacing=12, run_spacing=12,
        )

    def section(self, heading, action=None, on_action=None):
        row = [title(heading, 19)]
        if action:
            row.append(ft.TextButton(action, on_click=on_action,
                                     style=ft.ButtonStyle(color=GREEN)))
        return ft.Row(row, alignment=ft.MainAxisAlignment.SPACE_BETWEEN)

    def empty(self, ic, heading, sub, action=None, on_action=None):
        items = [
            ft.Container(ft.Icon(ic, size=42, color=GREEN), bgcolor=GREEN_SOFT, width=96, height=96,
                         border_radius=48, alignment=ft.alignment.center),
            ft.Text(heading, size=18, weight=ft.FontWeight.W_800, color=INK, text_align=ft.TextAlign.CENTER),
            ft.Text(sub, size=14, color=MUTED, text_align=ft.TextAlign.CENTER),
        ]
        if action:
            items.append(ft.Container(primary_button(action, on_action), width=240, padding=ft.padding.only(top=8)))
        return ft.Container(
            ft.Column(items, horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=12),
            padding=ft.padding.symmetric(vertical=48), alignment=ft.alignment.center,
        )

    # ------------------------------------------------------------------- home
    def home(self):
        def do_search(e):
            self.query = (e.control.value or "").strip()
            self.category = "all"
            self.go("/catalog")

        hero = ft.Container(
            border_radius=24,
            padding=24,
            gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right,
                                       colors=[GREEN, GREEN_2]),
            content=ft.Row([
                ft.Column([
                    self.badge(config.HERO_BADGE, GOLD) if config.HERO_BADGE else ft.Container(),
                    ft.Text(config.HERO_TITLE.replace("\\n", "\n"), size=26, weight=ft.FontWeight.W_900,
                            color=CREAM),
                    ft.Text(config.HERO_SUBTITLE, size=13, color="#CFDCD3"),
                    ft.Container(
                        ft.Row([ft.Text("Харид кардан", color=GREEN, weight=ft.FontWeight.W_700),
                                ft.Icon(IC.ARROW_FORWARD_ROUNDED, color=GREEN, size=18)], tight=True, spacing=6),
                        bgcolor=CREAM, border_radius=12, padding=ft.padding.symmetric(horizontal=18, vertical=11),
                        on_click=lambda e: self._open_category("all"), ink=True,
                    ),
                ], spacing=12, expand=True),
                ft.Image(src="logo_light.png", width=110 if self.width < 600 else 170, opacity=0.9),
            ], vertical_alignment=ft.CrossAxisAlignment.CENTER),
        )

        cats = ft.Row(scroll=ft.ScrollMode.HIDDEN, spacing=14, controls=[
            ft.Container(
                ft.Column([
                    ft.Container(ft.Icon(icon(c["icon"]), color=GREEN, size=24), width=60, height=60,
                                 bgcolor=CARD, border_radius=20, border=ft.border.all(1, LINE),
                                 alignment=ft.alignment.center),
                    ft.Text(c["name"], size=11, color=INK, weight=ft.FontWeight.W_600),
                ], horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=6),
                on_click=lambda e, cid=c["id"]: self._open_category(cid),
            ) for c in CATEGORIES if c["id"] != "all"
        ])

        def strip(items):
            return ft.Row([self.product_card(p, width=180) for p in items], scroll=ft.ScrollMode.HIDDEN, spacing=12)

        new = [p for p in PRODUCTS if "new" in p["tags"]]
        hits = [p for p in PRODUCTS if "hit" in p["tags"]]
        sale = [p for p in PRODUCTS if discount_percent(p)]

        promo = ft.Container(
            bgcolor=GOLD_SOFT, border_radius=20, padding=18, border=ft.border.all(1, "#E8D6B8"),
            content=ft.Row([
                ft.Container(ft.Icon(IC.LOCAL_SHIPPING_OUTLINED, color=GOLD, size=26), bgcolor=CARD,
                             width=52, height=52, border_radius=16, alignment=ft.alignment.center),
                ft.Column([
                    ft.Text(f"Расонидани ройгон аз {money(config.FREE_DELIVERY_FROM)}", weight=ft.FontWeight.W_800,
                            color=INK, size=14),
                    ft.Text("Дар Душанбе. Рамзи WELCOME — тахфифи 15% барои фармоиши аввал.", size=12, color=MUTED),
                ], spacing=3, expand=True),
            ], spacing=14),
        )

        return self.wrap(
            self.logo_header(),
            self.search_box(do_search),
            hero,
            cats,
            self.section("Навигариҳо", "Ҳама", lambda e: self._open_category("all", "new")),
            strip(new),
            promo,
            self.section("Хитҳои фурӯш", "Ҳама", lambda e: self._open_category("all", "popular")),
            self.product_grid(hits),
            self.section("Тахфифҳо", "Ҳама", lambda e: self._open_category("all", "sale")),
            strip(sale),
            self.footer(),
        )

    def _open_category(self, cid, sort=None):
        self.category = cid
        self.query = ""
        if sort:
            self.sort = sort
        self.go("/catalog")

    def footer(self):
        return ft.Container(
            padding=ft.padding.only(top=10),
            content=ft.Column([
                ft.Divider(color=LINE),
                ft.Row([
                    ft.Text(f"© 2026 {config.BRAND}", size=12, color=MUTED),
                    ft.Text(config.ADDRESS, size=12, color=MUTED),
                ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN, wrap=True),
            ]),
        )

    # ---------------------------------------------------------------- catalog
    def filtered(self):
        items = PRODUCTS
        if self.category != "all":
            items = [p for p in items if p["category"] == self.category]
        q = self.query.lower().strip()
        if q:
            cat_names = {c["id"]: c["name"].lower() for c in CATEGORIES}
            items = [p for p in items if q in p["name"].lower() or q in p["desc"].lower()
                     or q in cat_names.get(p["category"], "")
                     or any(q in COLOR_INFO[c][0].lower() for c in p["colors"])]
        if self.sort == "cheap":
            items = sorted(items, key=lambda p: p["price"])
        elif self.sort == "expensive":
            items = sorted(items, key=lambda p: -p["price"])
        elif self.sort == "new":
            items = sorted(items, key=lambda p: "new" not in p["tags"])
        elif self.sort == "sale":
            items = sorted(items, key=lambda p: -discount_percent(p))
        else:
            items = sorted(items, key=lambda p: -p["reviews"])
        return items

    def catalog(self):
        grid_holder = ft.Container(self.product_grid(self.filtered()))
        count = ft.Text(f"{len(self.filtered())} маҳсулот", size=13, color=MUTED)
        chips_row = ft.Row(scroll=ft.ScrollMode.HIDDEN, spacing=8)

        def update_results():
            items = self.filtered()
            grid_holder.content = self.product_grid(items)
            count.value = f"{len(items)} маҳсулот"
            build_chips()
            self.page.update()

        def build_chips():
            chips_row.controls = [
                chip(c["name"], self.category == c["id"], lambda e, cid=c["id"]: set_cat(cid))
                for c in CATEGORIES
            ]

        def set_cat(cid):
            self.category = cid
            update_results()

        def on_search(e):
            self.query = e.control.value or ""
            update_results()

        def on_sort(e):
            self.sort = e.control.value or "popular"
            update_results()

        build_chips()
        sort_dd = ft.Dropdown(
            value=self.sort,
            width=190,
            border_radius=12,
            border_color=LINE,
            text_size=13,
            options=[
                ft.dropdown.Option("popular", "Маъмул"),
                ft.dropdown.Option("new", "Навтарин"),
                ft.dropdown.Option("cheap", "Арзонтар"),
                ft.dropdown.Option("expensive", "Қиматтар"),
                ft.dropdown.Option("sale", "Тахфиф"),
            ],
            on_change=on_sort,
        )
        return self.wrap(
            title("Каталог", 26),
            self.search_box(on_search, value=self.query, on_change=on_search),
            chips_row,
            ft.Row([count, sort_dd], alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                   vertical_alignment=ft.CrossAxisAlignment.CENTER),
            grid_holder,
        )

    # -------------------------------------------------------------- favorites
    def favorites(self):
        items = [BY_ID[i] for i in self.store.favorites if i in BY_ID]
        if not items:
            body = self.empty(IC.FAVORITE_BORDER, "Рӯйхат холӣ аст",
                              "Либосҳои писандидаро бо ♡ қайд кунед — онҳо дар ин ҷо меоянд.",
                              "Ба каталог", lambda e: self.go("/catalog"))
        else:
            body = self.product_grid(items)
        return self.wrap(title("Дӯстдоштаҳо", 26), body)

    # ---------------------------------------------------------------- product
    def product_view(self, pid):
        p = BY_ID[pid]
        sel = {"color": p["colors"][0], "size": None, "qty": 1}
        if len(p["sizes"]) == 1:
            sel["size"] = p["sizes"][0]
        img_h = 420 if self.width >= 700 else 340
        wide = self.width >= 900

        image = ft.Container(
            height=img_h, border_radius=24, bgcolor=SAND, clip_behavior=ft.ClipBehavior.ANTI_ALIAS,
            image=ft.DecorationImage(src=image_for(p, sel["color"]), fit=ft.ImageFit.COVER),
        )
        color_name = ft.Text(COLOR_INFO[sel["color"]][0], size=13, color=MUTED)
        colors_row = ft.Row(spacing=10, wrap=True)
        sizes_row = ft.Row(spacing=8, wrap=True)
        qty_text = ft.Text("1", size=16, weight=ft.FontWeight.W_700, color=INK)
        size_hint = ft.Text("Андозаро интихоб кунед", size=12, color=RED, visible=False)

        def build_colors():
            colors_row.controls = []
            for c in p["colors"]:
                active = c == sel["color"]
                colors_row.controls.append(ft.Container(
                    width=40, height=40, border_radius=20,
                    border=ft.border.all(2.5, GREEN if active else LINE),
                    padding=3,
                    content=ft.Container(bgcolor=COLOR_INFO[c][1], border_radius=17,
                                         border=ft.border.all(1, LINE)),
                    on_click=lambda e, c=c: pick_color(c),
                    tooltip=COLOR_INFO[c][0],
                ))

        def build_sizes():
            sizes_row.controls = []
            for s in p["sizes"]:
                active = s == sel["size"]
                sizes_row.controls.append(ft.Container(
                    ft.Text(s, size=14, weight=ft.FontWeight.W_700, color=CREAM if active else INK),
                    bgcolor=GREEN if active else CARD,
                    border=ft.border.all(1, GREEN if active else LINE),
                    border_radius=12, height=44,
                    padding=ft.padding.symmetric(horizontal=16),
                    alignment=ft.alignment.center,
                    on_click=lambda e, s=s: pick_size(s), ink=True,
                ))

        def pick_color(c):
            sel["color"] = c
            image.image = ft.DecorationImage(src=image_for(p, c), fit=ft.ImageFit.COVER)
            color_name.value = COLOR_INFO[c][0]
            build_colors()
            self.page.update()

        def pick_size(s):
            sel["size"] = s
            size_hint.visible = False
            build_sizes()
            self.page.update()

        def change_qty(d):
            sel["qty"] = max(1, min(20, sel["qty"] + d))
            qty_text.value = str(sel["qty"])
            self.page.update()

        def ensure_size():
            if not sel["size"]:
                size_hint.visible = True
                self.page.update()
                self.toast("Аввал андозаро интихоб кунед", RED)
                return False
            return True

        def add(e):
            if not ensure_size():
                return
            self.store.add_to_cart(p["id"], sel["color"], sel["size"], sel["qty"])
            self.toast(f"{p['name']} ба сабад илова шуд ✓")
            self.refresh()

        def buy_now(e):
            if not ensure_size():
                return
            self.store.add_to_cart(p["id"], sel["color"], sel["size"], sel["qty"])
            self.go("/checkout")

        def ask_whatsapp(e):
            msg = (f"Салом! Ман ба {p['name']} ({COLOR_INFO[sel['color']][0]}"
                   f"{', ' + sel['size'] if sel['size'] else ''}) — {money(p['price'])} шавқ дорам.")
            self.open_url(f"https://wa.me/{config.WHATSAPP}?text={urllib.parse.quote(msg)}")

        build_colors()
        build_sizes()

        cat_name = next((c["name"] for c in CATEGORIES if c["id"] == p["category"]), "")
        d = discount_percent(p)
        info = ft.Column([
            ft.Row([text(cat_name.upper(), 12, ft.FontWeight.W_700, GOLD),
                    self.badge(f"−{d}%", RED) if d else ft.Container()],
                   alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
            ft.Row([ft.Text(p["name"], size=24, weight=ft.FontWeight.W_900, color=INK, expand=True),
                    self.fav_button(p, 24, bg=False)]),
            ft.Row([ft.Icon(IC.STAR_ROUNDED, color=GOLD, size=18),
                    ft.Text(f"{p['rating']}", weight=ft.FontWeight.W_700, color=INK),
                    ft.Text(f"({p['reviews']} баҳо)", color=MUTED, size=13)], spacing=4),
            self.price_row(p, 24),
            ft.Divider(color=LINE),
            ft.Row([text("Ранг:", 14, ft.FontWeight.W_700), color_name], spacing=6),
            colors_row,
            ft.Row([text("Андоза:", 14, ft.FontWeight.W_700),
                    ft.TextButton("Ҷадвали андозаҳо", icon=IC.STRAIGHTEN,
                                  on_click=lambda e: self.size_guide(p), style=ft.ButtonStyle(color=GREEN))],
                   alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
            sizes_row,
            size_hint,
            ft.Row([
                text("Миқдор:", 14, ft.FontWeight.W_700),
                ft.Container(ft.Row([
                    ft.IconButton(IC.REMOVE, icon_size=18, on_click=lambda e: change_qty(-1)),
                    qty_text,
                    ft.IconButton(IC.ADD, icon_size=18, on_click=lambda e: change_qty(1)),
                ], tight=True), bgcolor=CARD, border_radius=14, border=ft.border.all(1, LINE)),
            ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
            ft.Divider(color=LINE),
            text("Тавсиф", 15, ft.FontWeight.W_800),
            ft.Text(p["desc"], size=14, color=MUTED),
            card(ft.Column([
                self._perk(IC.LOCAL_SHIPPING_OUTLINED, f"Расонидан дар Душанбе — {money(config.DELIVERY_DUSHANBE)}, "
                                                              f"аз {money(config.FREE_DELIVERY_FROM)} ройгон"),
                self._perk(IC.CACHED_ROUNDED, "Иваз ё баргардонидан дар давоми 14 рӯз"),
                self._perk(IC.VERIFIED_OUTLINED, "Пардохт ҳангоми гирифтан — бе пешпардохт"),
            ], spacing=12), padding=14),
            ghost_button("Пурсидан дар WhatsApp", ask_whatsapp, IC.CHAT_OUTLINED),
        ], spacing=14)

        if wide:
            content = ft.Row([
                ft.Container(image, expand=1),
                ft.Container(info, expand=1),
            ], spacing=28, vertical_alignment=ft.CrossAxisAlignment.START)
        else:
            content = ft.Column([image, info], spacing=18)

        bottom = ft.Row([
            ft.Container(ghost_button("Ҳозир харидан", buy_now), expand=1),
            ft.Container(primary_button("Ба сабад", add, IC.SHOPPING_BAG_OUTLINED), expand=1),
        ], spacing=12)

        related = [x for x in PRODUCTS if x["category"] == p["category"] and x["id"] != p["id"]][:4]
        extra = []
        if related:
            extra = [self.section("Шояд писанд ояд"), self.product_grid(related)]
        return self.sub_view(f"/product/{pid}", p["name"], self.wrap(content, *extra, top=4), bottom)

    def _perk(self, ic, label):
        return ft.Row([ft.Icon(ic, color=GREEN, size=20), ft.Text(label, size=13, color=INK, expand=True)], spacing=10)

    def size_guide(self, p):
        if p["category"] == "pants":
            head = ["Андоза", "Камар (см)"]
            rows = SIZE_GUIDE_PANTS
        elif p["category"] == "accessories":
            head = ["Андоза", "Давраи сар"]
            rows = [("One size", "54–60 см")]
        else:
            head = ["Андоза", "Сина (см)", "RU"]
            rows = SIZE_GUIDE_TOPS

        def cell(v, bold=False):
            return ft.Container(ft.Text(v, weight=ft.FontWeight.W_700 if bold else None, color=INK, size=14),
                                expand=1, padding=8)

        table = ft.Column(
            [ft.Container(ft.Row([cell(h, True) for h in head]), bgcolor=SAND, border_radius=8)]
            + [ft.Row([cell(v) for v in r]) for r in rows],
            spacing=2, tight=True,
        )
        dlg = ft.AlertDialog(
            title=ft.Text("Ҷадвали андозаҳо", weight=ft.FontWeight.W_800),
            content=ft.Container(table, width=340),
            actions=[ft.TextButton("Фаҳмо", on_click=lambda e: self.page.close(dlg))],
            bgcolor=CREAM,
        )
        self.page.open(dlg)

    # ------------------------------------------------------------------- cart
    def cart(self):
        st = self.store
        if not st.cart:
            return self.wrap(title("Сабад", 26), self.empty(
                IC.SHOPPING_BAG_OUTLINED, "Сабад холӣ аст",
                "Ба каталог гузаред ва либоси дилхоҳро интихоб кунед.",
                "Ба каталог", lambda e: self.go("/catalog")))

        def qty(i, d):
            if i >= len(st.cart):  # тугмаи кӯҳна (дукарата пахш)
                return
            st.set_qty(i, st.cart[i]["qty"] + d)
            self.refresh()

        def remove(i):
            if i >= len(st.cart):
                return
            st.remove(i)
            self.toast("Аз сабад хориҷ шуд")
            self.refresh()

        rows = []
        for i, it in enumerate(st.cart):
            p = BY_ID[it["pid"]]
            rows.append(card(ft.Row([
                ft.Container(width=92, height=92, border_radius=14, bgcolor=SAND,
                             image=ft.DecorationImage(src=image_for(p, it["color"]), fit=ft.ImageFit.COVER),
                             on_click=lambda e, pid=p["id"]: self.go(f"/product/{pid}")),
                ft.Column([
                    ft.Row([ft.Text(p["name"], size=15, weight=ft.FontWeight.W_700, color=INK, expand=True,
                                    max_lines=1, overflow=ft.TextOverflow.ELLIPSIS),
                            ft.IconButton(IC.DELETE_OUTLINE, icon_color=MUTED, icon_size=20,
                                          tooltip="Нест кардан", on_click=lambda e, i=i: remove(i))]),
                    ft.Text(f"{COLOR_INFO[it['color']][0]} · Андоза {it['size']}", size=12, color=MUTED),
                    ft.Row([
                        ft.Text(money(p["price"] * it["qty"]), size=16, weight=ft.FontWeight.W_800, color=GREEN),
                        ft.Container(ft.Row([
                            ft.IconButton(IC.REMOVE, icon_size=16, on_click=lambda e, i=i: qty(i, -1)),
                            ft.Text(str(it["qty"]), weight=ft.FontWeight.W_700, color=INK),
                            ft.IconButton(IC.ADD, icon_size=16, on_click=lambda e, i=i: qty(i, 1)),
                        ], tight=True, spacing=0), border=ft.border.all(1, LINE), border_radius=12, height=40),
                    ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                ], spacing=4, expand=True),
            ], spacing=12, vertical_alignment=ft.CrossAxisAlignment.START), padding=12))

        promo_field = ft.TextField(
            value=st.promo, hint_text="Рамзи тахфиф", border_radius=12, border_color=LINE,
            filled=True, fill_color=CARD, dense=True, expand=True, capitalization=ft.TextCapitalization.CHARACTERS,
            prefix_icon=IC.LOCAL_OFFER_OUTLINED,
        )

        def apply(e):
            if st.apply_promo(promo_field.value):
                self.toast(f"Рамз қабул шуд: −{config.PROMO_CODES[st.promo]}%")
                self.refresh()
            else:
                promo_field.error_text = "Рамз нодуруст аст"
                self.page.update()

        promo_field.on_submit = apply

        delivery = st.delivery_fee("Душанбе")
        summary = card(ft.Column([
            self._sum_row("Маҳсулот", money(st.subtotal)),
            self._sum_row(f"Тахфиф ({st.promo})", "−" + money(st.discount), RED) if st.discount else ft.Container(),
            self._sum_row("Расонидан (Душанбе)", "Ройгон" if delivery == 0 else money(delivery)),
            ft.Text(f"Боз {money(config.FREE_DELIVERY_FROM - (st.subtotal - st.discount))} — ва расонидан ройгон!",
                    size=12, color=GOLD, visible=delivery > 0),
            ft.Divider(color=LINE),
            self._sum_row("Ҳамагӣ", money(st.total("Душанбе")), GREEN, big=True),
        ], spacing=10))

        return self.wrap(
            ft.Row([title("Сабад", 26), ft.Text(f"{st.cart_count} дона", color=MUTED)],
                   alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
            *rows,
            ft.Row([promo_field, ft.Container(primary_button("Татбиқ", apply, height=48), width=110)], spacing=10),
            summary,
            primary_button("Расмиятдарории фармоиш", lambda e: self.go("/checkout"), IC.ARROW_FORWARD_ROUNDED),
            spacing=12,
        )

    def _sum_row(self, label, value, color=INK, big=False):
        return ft.Row([
            ft.Text(label, size=16 if big else 14, color=INK if big else MUTED,
                    weight=ft.FontWeight.W_800 if big else None),
            ft.Text(value, size=20 if big else 14, color=color, weight=ft.FontWeight.W_800 if big else ft.FontWeight.W_600),
        ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN)

    # --------------------------------------------------------------- checkout
    def checkout_view(self):
        st = self.store
        f = self.form
        for k in ("name", "phone", "city", "address"):
            f.setdefault(k, st.profile.get(k, "") or ("Душанбе" if k == "city" else ""))
        f.setdefault("comment", "")
        f.setdefault("payment", "cash")
        if not f["phone"]:
            f["phone"] = "+992 "

        def setter(key):
            def h(e):
                f[key] = e.control.value or ""
                if getattr(e.control, "error_text", None):
                    e.control.error_text = None
                    self.page.update()
            return h

        name = field("Ному насаб", f["name"], setter("name"), IC.PERSON_OUTLINE)
        phone = field("Рақами телефон", f["phone"], setter("phone"), IC.PHONE_OUTLINED,
                      ft.KeyboardType.PHONE, hint="+992 90 123 45 67")
        address = field("Суроға (кӯча, хона, ҳуҷра)", f["address"], setter("address"), IC.HOME_OUTLINED)
        comment = field("Шарҳ (ихтиёрӣ)", f["comment"], setter("comment"), IC.NOTES, multiline=True,
                        hint="Масалан: пас аз соати 18:00 занг занед")

        total_text = ft.Text(money(st.total(f["city"])), size=20, weight=ft.FontWeight.W_900, color=GREEN)
        delivery_text = ft.Text("", size=14, color=INK, weight=ft.FontWeight.W_600)

        def upd_totals():
            fee = st.delivery_fee(f["city"])
            delivery_text.value = "Ройгон" if fee == 0 else money(fee)
            total_text.value = money(st.total(f["city"]))

        def on_city(e):
            f["city"] = e.control.value or "Душанбе"
            upd_totals()
            self.page.update()

        upd_totals()
        city = ft.Dropdown(
            label="Шаҳр", value=f["city"] if f["city"] in config.CITIES else "Душанбе",
            options=[ft.dropdown.Option(c, c) for c in config.CITIES],
            border_radius=14, border_color=LINE, expand=True,
            on_change=on_city,
        )
        f["city"] = city.value

        def on_pay(e):
            f["payment"] = e.control.value or "cash"

        payment = ft.RadioGroup(
            value=f["payment"], on_change=on_pay,
            content=ft.Column([ft.Radio(value=k, label=v, active_color=GREEN) for k, v in config.PAYMENT_METHODS],
                              spacing=0),
        )

        def submit(e):
            ok = True
            digits = "".join(ch for ch in f["phone"] if ch.isdigit())
            if len(f["name"].strip()) < 2:
                name.error_text = "Номи худро ворид кунед"
                ok = False
            if len(digits) < 9:
                phone.error_text = "Рақами дуруст ворид кунед (масалан +992 90 123 45 67)"
                ok = False
            if len(f["address"].strip()) < 4:
                address.error_text = "Суроғаро пурра нависед"
                ok = False
            if not ok:
                self.page.update()
                self.toast("Майдонҳои сурхро пур кунед", RED)
                return
            label = dict(config.PAYMENT_METHODS).get(f["payment"], "")
            order = st.place_order({
                "name": f["name"].strip(), "phone": f["phone"].strip(), "city": f["city"],
                "address": f["address"].strip(), "comment": f["comment"].strip(),
                "payment": f["payment"], "payment_label": label,
            })
            f["comment"] = ""
            self.go(f"/success/{order['number']}")
            self.bg(lambda: self.cloud.submit_order(order))

        items_preview = ft.Row([
            ft.Container(width=56, height=56, border_radius=12, bgcolor=SAND,
                         image=ft.DecorationImage(src=image_for(BY_ID[i["pid"]], i["color"]), fit=ft.ImageFit.COVER))
            for i in st.cart[:6]
        ], spacing=8, scroll=ft.ScrollMode.HIDDEN)

        body = self.wrap(
            card(ft.Column([text("Маҳсулот", 15, ft.FontWeight.W_800), items_preview,
                            self._sum_row("Нархи маҳсулот", money(st.subtotal)),
                            self._sum_row("Тахфиф", "−" + money(st.discount), RED) if st.discount else ft.Container(),
                            ft.Row([ft.Text("Расонидан", color=MUTED, size=14), delivery_text],
                                   alignment=ft.MainAxisAlignment.SPACE_BETWEEN)], spacing=10)),
            text("Маълумоти гиранда", 16, ft.FontWeight.W_800),
            name, phone, ft.Row([city]), address, comment,
            text("Тарзи пардохт", 16, ft.FontWeight.W_800),
            card(payment, padding=6),
            ft.Text("Пас аз фармоиш менеҷери мо барои тасдиқ занг мезанад.", size=12, color=MUTED),
            self.login_hint("/checkout"),
            spacing=12, top=4,
        )
        bottom = ft.Row([
            ft.Column([ft.Text("Ҳамагӣ", size=12, color=MUTED), total_text], spacing=0, tight=True),
            ft.Container(primary_button("Тасдиқи фармоиш", submit, IC.CHECK_ROUNDED), expand=True),
        ], spacing=16)
        return self.sub_view("/checkout", "Расмиятдарорӣ", body, bottom)

    def login_hint(self, after):
        if not self.cloud.enabled or self.cloud.logged_in:
            return ft.Container()
        return card(ft.Row([
            ft.Icon(IC.ACCOUNT_CIRCLE_OUTLINED, color=GREEN, size=28),
            ft.Text("Ворид шавед, то фармоишҳо дар ҳамаи дастгоҳҳо нигоҳ дошта шаванд.", size=13, color=INK,
                    expand=True),
            ft.TextButton("Ворид", on_click=lambda e: self.require_login(after), style=ft.ButtonStyle(color=GREEN)),
        ], spacing=10), padding=12)

    # ------------------------------------------------------------------ login
    def login_view(self):
        if self.cloud.logged_in:
            return self.sub_view("/login", "Ворид шудан", self.wrap(self.empty(
                IC.VERIFIED_USER_OUTLINED, "Шумо ворид шудед", self.cloud.user_label, "Идома",
                lambda e: self.go(self.after_login or "/profile"))))
        if not self.cloud.enabled:
            return self.sub_view("/login", "Ворид шудан", self.wrap(self.empty(
                IC.CLOUD_OFF_OUTLINED, "Сервер ҳоло пайваст нест",
                "Воридшавӣ пас аз пайваст кардани Supabase кор мекунад (SUPABASE.md).")))
        f = self.login_form
        signup = self.login_mode == "signup"

        def setter(k):
            def h(e):
                f[k] = e.control.value or ""
                if e.control.error_text:
                    e.control.error_text = None
                    self.page.update()
            return h

        name = field("Ному насаб", f["name"], setter("name"), IC.PERSON_OUTLINE)
        email = field("Почта (email)", f["email"], setter("email"), IC.MAIL_OUTLINE, ft.KeyboardType.EMAIL)
        pw = field("Парол", f["password"], setter("password"), IC.LOCK_OUTLINE)
        pw.password = True
        pw.can_reveal_password = True
        msg = ft.Text("", color=RED, size=13, visible=False)

        def show(m, color=RED):
            msg.value, msg.color, msg.visible = m, color, True
            self.page.update()

        def done():
            self.login_form = {"email": "", "password": "", "name": ""}
            self.toast(f"Хуш омадед, {self.cloud.user_label}!")
            self.bg(self.cloud.push_pending)
            self.go(self.after_login or "/profile")

        def submit(e):
            em, pwd = f["email"].strip(), f["password"]
            if "@" not in em or "." not in em:
                email.error_text = "Почтаи дуруст нависед"
                self.page.update()
                return
            if len(pwd) < 6:
                pw.error_text = "Парол ақаллан 6 аломат"
                self.page.update()
                return
            try:
                if signup:
                    if not self.cloud.signup(em, pwd, f["name"]):
                        show("Ба почтаи шумо мактуб фиристода шуд — онро тасдиқ кунед ва баъд ворид шавед.",
                             GREEN)
                        self.login_mode = "login"
                        return
                else:
                    self.cloud.login(em, pwd)
            except remote.ApiError as ex:
                m = ex.message
                if ex.status in (400, 401) and not signup:
                    m = "Почта ё парол нодуруст аст (ё почта ҳоло тасдиқ нашудааст)"
                elif "already" in m.lower() or "registered" in m.lower():
                    m = "Ин почта аллакай сабт шудааст — «Ворид шудан»-ро интихоб кунед"
                show(m)
                return
            done()

        pw.on_submit = submit

        def forgot(e):
            em = f["email"].strip()
            if "@" not in em:
                email.error_text = "Аввал почтаро нависед"
                self.page.update()
                return
            try:
                self.cloud.recover(em)
                show("Пайванди иваз кардани парол ба почта фиристода шуд.", GREEN)
            except remote.ApiError as ex:
                show(ex.message)

        def google(e):
            try:
                url = self.cloud.google_start()
            except Exception as ex:  # noqa: BLE001
                show(str(ex))
                return
            self._oauth_cancel = False

            def cancel(ev):
                self._oauth_cancel = True
                self.page.close(dlg)

            def again(ev):
                self.open_url(url)

            dlg = ft.AlertDialog(
                modal=True,
                title=ft.Text("Ворид шудан бо Google", weight=ft.FontWeight.W_800),
                content=ft.Container(ft.Column([
                    ft.Row([ft.ProgressRing(width=22, height=22, stroke_width=3, color=GREEN),
                            ft.Text("Дар браузер ҳисоби Google-ро интихоб кунед, баъд ба ин ҷо баргардед.",
                                    size=14, expand=True)], spacing=14),
                ], tight=True), width=360),
                actions=[ft.TextButton("Браузерро аз нав кушодан", on_click=again),
                         ft.TextButton("Бекор", on_click=cancel)],
                bgcolor=CREAM,
            )
            self.page.open(dlg)
            self.open_url(url)
            try:
                self.page.run_task(self._poll_google, dlg)
            except Exception:  # noqa: BLE001
                pass

        google_btn = ft.Container(
            ft.Row([
                ft.Container(ft.Text("G", size=18, weight=ft.FontWeight.W_900, color="#4285F4"), width=28,
                             alignment=ft.alignment.center),
                ft.Text("Бо Google ворид шудан", size=15, weight=ft.FontWeight.W_700, color=INK),
            ], alignment=ft.MainAxisAlignment.CENTER, spacing=10),
            bgcolor=CARD, border=ft.border.all(1.5, LINE), border_radius=14, height=52, on_click=google, ink=True,
        )

        def mode(m):
            self.login_mode = m
            self.refresh()

        body = self.wrap(
            ft.Container(ft.Image(src="logo_dark.png", width=60, height=60), alignment=ft.alignment.center),
            ft.Text("Бақайдгирӣ" if signup else "Хуш омадед", size=24, weight=ft.FontWeight.W_900, color=INK,
                    text_align=ft.TextAlign.CENTER),
            ft.Text("Фармоишҳо ва маълумоти шумо дар ҳамаи дастгоҳҳо", size=13, color=MUTED,
                    text_align=ft.TextAlign.CENTER),
            ft.Row([chip("Ворид шудан", not signup, lambda e: mode("login")),
                    chip("Бақайдгирӣ", signup, lambda e: mode("signup"))],
                   alignment=ft.MainAxisAlignment.CENTER, spacing=8),
            google_btn,
            ft.Row([ft.Container(ft.Divider(color=LINE), expand=True), ft.Text("ё", color=MUTED),
                    ft.Container(ft.Divider(color=LINE), expand=True)], spacing=10),
            name if signup else ft.Container(),
            email, pw, msg,
            primary_button("Сабт шудан" if signup else "Ворид шудан", submit, IC.LOGIN),
            ft.TextButton("Паролро фаромӯш кардед?", on_click=forgot, style=ft.ButtonStyle(color=MUTED))
            if not signup else ft.Container(),
            spacing=14, top=8,
        )
        return self.sub_view("/login", "Ворид шудан", body)

    async def _poll_google(self, dlg):
        import asyncio

        for _ in range(150):
            await asyncio.sleep(2)
            if self._oauth_cancel:
                return
            try:
                ok = await self.io(self.cloud.google_poll)
            except remote.ApiError as ex:
                if ex.status == 0:
                    continue
                self._close(dlg)
                self.toast(ex.message, RED)
                return
            except Exception:  # noqa: BLE001
                continue
            if ok:
                self._close(dlg)
                self.toast(f"Хуш омадед, {self.cloud.user_label}!")
                self.bg(self.cloud.push_pending)
                self.go(self.after_login or "/profile")
                return
        self._close(dlg)
        self.toast("Вақт гузашт — аз нав кӯшиш кунед", RED)

    def _close(self, dlg):
        try:
            self.page.close(dlg)
        except Exception:  # noqa: BLE001
            pass

    # ---------------------------------------------------------------- success
    def success_view(self, number):
        order = self.store.find_order(number)
        if not order:
            return self.not_found()
        msg = order_text(order)

        def wa(e):
            self.open_url(f"https://wa.me/{config.WHATSAPP}?text={urllib.parse.quote(msg)}")

        def tg(e):
            try:
                self.page.set_clipboard(msg)
                self.toast("Матни фармоиш нусха шуд — дар Telegram гузоред")
            except Exception:
                pass
            self.open_url(f"https://t.me/{config.TELEGRAM}")

        body = self.wrap(
            ft.Container(height=10),
            ft.Container(ft.Icon(IC.CHECK_ROUNDED, color=CREAM, size=54), width=110, height=110,
                         border_radius=55, bgcolor=GREEN, alignment=ft.alignment.center),
            ft.Text("Фармоиш қабул шуд!", size=26, weight=ft.FontWeight.W_900, color=INK,
                    text_align=ft.TextAlign.CENTER),
            ft.Container(ft.Text(f"№ {order['number']}", size=18, weight=ft.FontWeight.W_800, color=GREEN),
                         bgcolor=GREEN_SOFT, border_radius=12, padding=ft.padding.symmetric(horizontal=18, vertical=10),
                         alignment=ft.alignment.center),
            ft.Text("Барои зудтар тасдиқ шудан, фармоишро ба менеҷер фиристед.", size=14, color=MUTED,
                    text_align=ft.TextAlign.CENTER),
            card(ft.Column([
                self._sum_row("Маҳсулот", f"{sum(i['qty'] for i in order['items'])} дона"),
                self._sum_row("Расонидан", "Ройгон" if order["delivery"] == 0 else money(order["delivery"])),
                self._sum_row("Пардохт", order["customer"].get("payment_label", "")),
                ft.Divider(color=LINE),
                self._sum_row("Ҳамагӣ", money(order["total"]), GREEN, big=True),
            ], spacing=10)),
            primary_button("Фиристодан ба WhatsApp", wa, IC.CHAT_ROUNDED),
            ghost_button("Фиристодан ба Telegram", tg, IC.SEND_ROUNDED),
            ft.TextButton("Фармоишҳои ман", on_click=lambda e: self.go("/orders"),
                          style=ft.ButtonStyle(color=GREEN)),
            ft.TextButton("Идомаи харид", on_click=lambda e: self.go("/"), style=ft.ButtonStyle(color=MUTED)),
            spacing=14,
        )
        return self.sub_view(f"/success/{number}", "Тайёр", body)

    # ----------------------------------------------------------------- orders
    def orders_view(self):
        st = self.store
        if time.time() - self._status_checked > 30 and self.cloud.enabled:
            self._status_checked = time.time()

            def check():
                if self.cloud.fetch_statuses() and self.page.route == "/orders":
                    self.refresh()
            self.bg(check)
        if not st.orders:
            body = self.wrap(self.empty(IC.RECEIPT_LONG_OUTLINED, "Ҳоло фармоиш нест",
                                        "Пас аз харид фармоишҳои шумо дар ин ҷо нишон дода мешаванд.",
                                        "Ба каталог", lambda e: self.go("/catalog")))
            return self.sub_view("/orders", "Фармоишҳои ман", body)

        def details(o):
            dlg = ft.AlertDialog(
                title=ft.Text(f"№ {o['number']}", weight=ft.FontWeight.W_800),
                content=ft.Container(ft.Text(order_text(o), size=13, selectable=True), width=360),
                actions=[
                    ft.TextButton("WhatsApp", on_click=lambda e: self.open_url(
                        f"https://wa.me/{config.WHATSAPP}?text={urllib.parse.quote(order_text(o))}")),
                    ft.TextButton("Пӯшидан", on_click=lambda e: self.page.close(dlg)),
                ],
                bgcolor=CREAM, scrollable=True,
            )
            self.page.open(dlg)

        rows = []
        for o in st.orders:
            first = o["items"][0] if o["items"] else None
            thumb = ft.Container(width=64, height=64, border_radius=12, bgcolor=SAND)
            if first and first["pid"] in BY_ID:
                thumb.image = ft.DecorationImage(src=image_for(BY_ID[first["pid"]], first["color"]),
                                                 fit=ft.ImageFit.COVER)
            rows.append(card(ft.Row([
                thumb,
                ft.Column([
                    ft.Row([ft.Text(f"№ {o['number']}", weight=ft.FontWeight.W_800, color=INK),
                            self.badge(o.get("status", ""), GREEN_SOFT, GREEN)],
                           alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                    ft.Text(f"{o['date']} · {sum(i['qty'] for i in o['items'])} дона", size=12, color=MUTED),
                    ft.Text(money(o["total"]), weight=ft.FontWeight.W_800, color=GREEN, size=15),
                ], spacing=4, expand=True),
            ], spacing=12), padding=12, on_click=lambda e, o=o: details(o), ink=True))
        return self.sub_view("/orders", "Фармоишҳои ман", self.wrap(*rows, spacing=12, top=4))

    # ---------------------------------------------------------------- profile
    def profile(self):
        st = self.store
        prof = st.profile
        initials = "".join(w[0] for w in (prof.get("name") or "").split()[:2]).upper() or None

        def logout(e):
            self.cloud.logout()
            self.toast("Шумо аз ҳисоб баромадед")
            self.refresh()

        def account_card():
            if not self.cloud.enabled:
                return ft.Container()
            if self.cloud.logged_in:
                return card(ft.Column([
                    menu(IC.LOGOUT, "Баромадан аз ҳисоб", logout, self.cloud.session.get("email"), color=RED),
                ]), padding=6)
            return card(ft.Column([
                menu(IC.LOGIN, "Ворид шудан / Бақайдгирӣ", lambda e: self.require_login("/profile"),
                     "Бо Google ё почта"),
            ]), padding=6)

        def edit(e):
            n = field("Ному насаб", prof.get("name", ""), icon=IC.PERSON_OUTLINE)
            ph = field("Телефон", prof.get("phone", ""), icon=IC.PHONE_OUTLINED, keyboard=ft.KeyboardType.PHONE)
            ad = field("Суроға", prof.get("address", ""), icon=IC.HOME_OUTLINED)

            def save(ev):
                prof.update({"name": n.value or "", "phone": ph.value or "", "address": ad.value or ""})
                st.save_all()
                self.bg(self.cloud.push_profile)
                self.page.close(dlg)
                self.toast("Маълумот нигоҳ дошта шуд")
                self.refresh()

            dlg = ft.AlertDialog(
                title=ft.Text("Маълумоти ман", weight=ft.FontWeight.W_800),
                content=ft.Container(ft.Column([n, ph, ad], tight=True, spacing=12), width=360),
                actions=[ft.TextButton("Бекор", on_click=lambda ev: self.page.close(dlg)),
                         ft.FilledButton("Нигоҳ доштан", on_click=save, style=ft.ButtonStyle(bgcolor=GREEN))],
                bgcolor=CREAM,
            )
            self.page.open(dlg)

        def about(e):
            dlg = ft.AlertDialog(
                title=ft.Row([ft.Image(src="logo_dark.png", width=30, height=30),
                              ft.Text(config.BRAND, weight=ft.FontWeight.W_900, color=GREEN)], spacing=10),
                content=ft.Container(ft.Column([
                    ft.Text(config.ABOUT_TEXT, size=14),
                    ft.Text(f"📍 {config.ADDRESS}\n🕘 {config.WORK_HOURS}\n📞 {config.PHONE}", size=13, color=MUTED),
                    ft.Text("Версия 1.0.0", size=12, color=MUTED),
                ], tight=True, spacing=12), width=360),
                actions=[ft.TextButton("Пӯшидан", on_click=lambda ev: self.page.close(dlg))],
                bgcolor=CREAM,
            )
            self.page.open(dlg)

        def reset(e):
            def yes(ev):
                st.reset()
                self.page.close(dlg)
                self.toast("Ҳамаи маълумот тоза шуд")
                self.refresh()

            dlg = ft.AlertDialog(
                title=ft.Text("Тоза кардани маълумот?"),
                content=ft.Text("Сабад, дӯстдоштаҳо, фармоишҳо ва профил нест мешаванд."),
                actions=[ft.TextButton("Не", on_click=lambda ev: self.page.close(dlg)),
                         ft.TextButton("Ҳа, тоза кун", on_click=yes, style=ft.ButtonStyle(color=RED))],
                bgcolor=CREAM,
            )
            self.page.open(dlg)

        def menu(ic, label, on_click, sub=None, color=INK):
            return ft.Container(
                ft.Row([
                    ft.Container(ft.Icon(ic, color=GREEN if color == INK else color, size=20), width=40, height=40,
                                 bgcolor=GREEN_SOFT if color == INK else "#F6E1DC", border_radius=12,
                                 alignment=ft.alignment.center),
                    ft.Column([ft.Text(label, size=15, weight=ft.FontWeight.W_600, color=color)]
                              + ([ft.Text(sub, size=12, color=MUTED)] if sub else []), spacing=1, expand=True),
                    ft.Icon(IC.CHEVRON_RIGHT, color=MUTED),
                ], spacing=14),
                padding=ft.padding.symmetric(horizontal=14, vertical=10), on_click=on_click, ink=True,
                border_radius=14,
            )

        header = ft.Container(
            border_radius=24, padding=20,
            gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right,
                                       colors=[GREEN, GREEN_2]),
            content=ft.Row([
                ft.Container(
                    ft.Text(initials, size=22, weight=ft.FontWeight.W_800, color=GREEN) if initials
                    else ft.Icon(IC.PERSON, color=GREEN, size=30),
                    width=64, height=64, border_radius=32, bgcolor=CREAM, alignment=ft.alignment.center),
                ft.Column([
                    ft.Text(prof.get("name") or (self.cloud.session.get("name") if self.cloud.logged_in else "")
                            or "Меҳмон", size=19, weight=ft.FontWeight.W_800, color=CREAM),
                    ft.Text((self.cloud.session.get("email") if self.cloud.logged_in else "")
                            or prof.get("phone") or "Маълумотро пур кунед", size=13, color="#CFDCD3"),
                ], spacing=2, expand=True),
                ft.IconButton(IC.EDIT_OUTLINED, icon_color=CREAM, on_click=edit, tooltip="Таҳрир"),
            ], spacing=14),
        )

        stats = ft.Row([
            self._stat(str(len(st.orders)), "Фармоиш", lambda e: self.go("/orders")),
            self._stat(str(len(st.favorites)), "Дӯстдошта", lambda e: self.go("/favorites")),
            self._stat(str(st.cart_count), "Дар сабад", lambda e: self.go("/cart")),
        ], spacing=10)

        return self.wrap(
            title("Профил", 26),
            header,
            account_card(),
            stats,
            card(ft.Column([
                menu(IC.RECEIPT_LONG_OUTLINED, "Фармоишҳои ман", lambda e: self.go("/orders")),
                menu(IC.PERSON_OUTLINE, "Маълумоти ман", edit, prof.get("address") or None),
                menu(IC.STRAIGHTEN, "Ҷадвали андозаҳо", lambda e: self.size_guide(PRODUCTS[0])),
            ], spacing=2), padding=6),
            text("Тамос бо мо", 16, ft.FontWeight.W_800),
            card(ft.Column([
                menu(IC.CHAT_OUTLINED, "WhatsApp", lambda e: self.open_url(f"https://wa.me/{config.WHATSAPP}"),
                     config.PHONE),
                menu(IC.SEND_OUTLINED, "Telegram", lambda e: self.open_url(f"https://t.me/{config.TELEGRAM}"),
                     "@" + config.TELEGRAM),
                menu(IC.CAMERA_ALT_OUTLINED, "Instagram",
                     lambda e: self.open_url(f"https://instagram.com/{config.INSTAGRAM}"), "@" + config.INSTAGRAM),
                menu(IC.PHONE_OUTLINED, "Занг задан",
                     lambda e: self.open_url("tel:" + config.PHONE.replace(" ", "")), config.WORK_HOURS),
            ], spacing=2), padding=6),
            card(ft.Column([
                menu(IC.INFO_OUTLINE, f"Дар бораи {config.BRAND}", about),
                menu(IC.ADMIN_PANEL_SETTINGS_OUTLINED, "Панели админ", lambda e: self.go("/admin"),
                     "Барои соҳиби мағоза"),
                menu(IC.DELETE_SWEEP_OUTLINED, "Тоза кардани маълумот", reset, color=RED),
            ], spacing=2), padding=6),
            self.footer(),
            spacing=14,
        )

    def _stat(self, value, label, on_click):
        return ft.Container(
            ft.Column([ft.Text(value, size=22, weight=ft.FontWeight.W_900, color=GREEN),
                       ft.Text(label, size=12, color=MUTED)],
                      horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=2),
            bgcolor=CARD, border_radius=18, border=ft.border.all(1, LINE), padding=14, expand=1,
            on_click=on_click, ink=True,
        )

    # ----------------------------------------------------------------- errors
    def not_found(self):
        body = self.wrap(self.empty(IC.SEARCH_OFF, "Саҳифа ёфт нашуд", "Шояд ин маҳсулот дигар нест.",
                                    "Ба асосӣ", lambda e: self.go("/")))
        return self.sub_view(self.page.route, "Ёфт нашуд", body)

    def error_view(self, ex):
        return ft.View(
            route="/",
            bgcolor=CREAM,
            controls=[ft.SafeArea(ft.Column([
                ft.Icon(IC.ERROR_OUTLINE, color=RED, size=48),
                ft.Text("Хатогӣ рух дод", size=20, weight=ft.FontWeight.W_800, color=INK),
                ft.Text(str(ex), size=12, color=MUTED, selectable=True),
                ft.FilledButton("Ба асосӣ", on_click=lambda e: self.go("/")),
            ], horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=12), expand=True)],
        )


def main(page: ft.Page):
    app = ShumanApp(page)
    app.refresh()
    app.bg(app.initial_sync)

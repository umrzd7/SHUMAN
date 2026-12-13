"""SHUMAN — мағозаи либоси мардона (Flet). Версияи 2.0: тарҳи нав ва аниматсияҳо."""
import asyncio
import json
import os
import threading
import time
import urllib.parse

import flet as ft

from . import config, i18n, remote
from .admin import AdminPanel
from .auth_ui import AuthScreens
from .chat_ui import ChatScreens
from .data import (BY_ID, CATEGORIES, COLOR_INFO, PRODUCTS, SIZE_GUIDE_PANTS, SIZE_GUIDE_TOPS,
                   discount_percent, image_for)
from .state import Store, order_text
from .banners import STYLES as BANNER_STYLES
from .storage import KV
from .sync import CUSTOMER_STEPS, Cloud, OrderError, promo_error_text, step_index
from .theme import (EASE as T_EASE, FAST, FONTS, HERO_GRADIENTS, MAX_WIDTH, NORMAL, SERIF, SPRING, C, app_theme,
                    badge, card, chip, circle_button, danger_button, field, ghost_button, hairline, label, money,
                    primary_button, serif, set_dark, shadow,
                    soft_button, text, title)

TABS = ["/", "/catalog", "/cart", "/favorites", "/profile"]
EASE = T_EASE          # cubic-bezier(0.22, 1, 0.36, 1) — бе ҷаҳиш
EASE_CUBIC = T_EASE


class _SafeIcons:
    """ft.Icons бо ҳимоя: агар икона набошад, хатогӣ намедиҳад."""

    def __getattr__(self, name):
        return getattr(ft.Icons, name, None) or getattr(ft.Icons, "CIRCLE_OUTLINED")


IC = _SafeIcons()


def hairline_div():
    return ft.Container(height=1, bgcolor=C.BORDER)


def icon(name):
    return getattr(IC, name)


def filled(value):
    return bool(str(value or "").strip())


class TabBox(ft.Container):
    """Ҷадвали нигоҳдошташуда. Вақте пинҳон аст, Flet ҳангоми навсозӣ ба дохили он намедарояд
    (танҳо `visible`-ро мефиристад) — ҳар ламс танҳо ҷадвали намоёнро месанҷад, на ҳамаи 5-ро."""

    def is_isolated(self):
        return not self.visible


# Саҳифаҳои ҳуқуқӣ — фавран (бе интернет ҳам); нусхаи нав аз сервер дар замина меояд.
DEFAULT_PAGES = {
    "privacy": {"title": "Сиёсати махфият",
                "body": "Мо маълумоти шахсии шуморо (ном, телефон, суроға, почта) танҳо барои иҷрои фармоиш ва тамос "
                        "бо шумо истифода мебарем ва ба шахсони сеюм намедиҳем, ба ғайр аз хадамоти расонидан. "
                        "Барои нест кардани ҳисоб ва маълумот аз бахши «Профил» дархост фиристед.",
                "title_ru": "Политика конфиденциальности",
                "body_ru": "Мы используем ваши персональные данные (имя, телефон, адрес, e-mail) только для выполнения "
                           "заказа и связи с вами и не передаём их третьим лицам, кроме службы доставки. Чтобы удалить "
                           "аккаунт и данные, отправьте запрос в разделе «Профиль».",
                "title_en": "Privacy policy",
                "body_en": "We use your personal data (name, phone, address, email) only to fulfil your order and contact "
                           "you, and never share it with third parties except the delivery service. To delete your "
                           "account and data, send a request from the Profile section."},
    "terms": {"title": "Шартҳои истифода",
              "body": "Нархҳо бо сомонӣ (TJS) нишон дода шудаанд. Фармоиш пас аз тасдиқи менеҷер иҷро мешавад. "
                      "Пардохт — нақд ҳангоми гирифтан.",
              "title_ru": "Условия использования",
              "body_ru": "Цены указаны в сомони (TJS). Заказ выполняется после подтверждения менеджером. Оплата "
                         "наличными при получении.",
              "title_en": "Terms of use",
              "body_en": "Prices are in somoni (TJS). Orders are processed after confirmation by our manager. "
                         "Payment is in cash on delivery."},
}


class ShumanApp:
    def __init__(self, page: ft.Page, kv=None):
        self.page = page
        self.kv = kv or KV(page)
        self.store = Store(page, self.kv)
        self.IC = IC
        self.category = "all"
        self.sort = "popular"
        self.query = ""
        self.focus_search = False
        self.last_tab = "/"
        self.form = {}
        self.login_mode = "login"
        self.login_form = {"email": "", "password": "", "name": ""}
        self.after_login = "/profile"
        self._oauth_cancel = False
        self._file_cb = None
        self.file_picker = None
        self._last_width = 0
        self._status_checked = 0
        self._enter = []
        self._carousel = 0
        self.shell = None
        self.body = None
        self.shell_tab = None
        self.dirty = True
        self.nav_refs = {}
        self.cart_badge = None

        self.dark = True  # мавзӯи ягонаи «Old Money Atelier»
        set_dark(self.dark)
        lang = self._pref("lang", "tg")
        i18n.set_lang(lang if isinstance(lang, str) else "tg")
        i18n.install(page)
        # Як қулф барои ҳамаи навсозиҳои экран: сохтани экран (route_change) ва навсозиҳо аз ҷараёнҳои дигар
        # (аниматсияҳо, заминаи шабака) ҳеҷ гоҳ ҳамзамон иҷро намешаванд — вагарна дарахти идораҳои Flet вайрон
        # мешавад (AssertionError) ва барнома «мечаспад».
        self.ui_lock = threading.RLock()
        _upd = page.update

        def locked_update(*controls):
            with self.ui_lock:
                try:
                    return _upd(*controls)
                except AssertionError as ex:  # идораи аллакай хориҷшуда — навсозии пурра
                    self.report("update", ex)
                    if controls:
                        return _upd()
                    raise

        try:
            page.update = locked_update
        except Exception:  # noqa: BLE001
            pass
        self.cloud = Cloud(page, self.store, self.kv)
        self.admin = AdminPanel(self)
        self.auth = AuthScreens(self)
        self.chat = ChatScreens(self)

        page.title = f"{config.BRAND} — {i18n.t(config.TAGLINE)}"
        page.padding = 0
        page.on_route_change = self.route_change
        page.on_view_pop = self.view_pop
        page.on_resized = self.on_resized
        self._apply_theme()

    # ------------------------------------------------------------- settings
    def _pref(self, name, default):
        try:
            v = self.kv.get("shuman.pref." + name)
            return default if v is None else v
        except Exception:
            return default

    def _set_pref(self, name, value):
        try:
            self.kv.set("shuman.pref." + name, value)
        except Exception:
            pass

    def _apply_theme(self):
        set_dark(self.dark)
        try:
            self.page.fonts = dict(FONTS)
        except Exception:  # noqa: BLE001
            pass
        self.page.theme = app_theme()
        self.page.dark_theme = app_theme()
        self.page.theme_mode = ft.ThemeMode.DARK
        self.page.bgcolor = C.BG
        self.page.bgcolor = C.BG

    def toggle_dark(self, value):
        self.dark = bool(value)
        self._set_pref("dark", self.dark)
        self._apply_theme()
        self.shell = None  # рангҳо дар компонентҳо — аз нав сохтан
        self.dirty = True
        self.refresh()

    # ------------------------------------------------------------------ utils
    @property
    def width(self):
        try:
            w = self.page.width
            return float(w) if w and float(w) > 0 else 420.0
        except Exception:
            return 420.0

    @property
    def wide(self):
        return self.width >= 900

    def wrap(self, *controls, spacing=18, scroll=True, top=12, bottom=None):
        """Мундариҷа дар марказ бо паҳнои ҳадди аксар."""
        side = max(18, (self.width - MAX_WIDTH) / 2)
        if bottom is None:
            bottom = 120 if getattr(self, "_building_tab", False) else 32
        col = ft.Column(list(controls), spacing=spacing, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)
        return ft.Column(
            [ft.Container(col, padding=ft.padding.only(left=side, right=side, top=top, bottom=bottom))],
            scroll=ft.ScrollMode.AUTO if scroll else None, expand=True,
        )

    def start_order_watch(self):
        """Ҳолати фармоишҳоро пайгирӣ мекунад: дар «Фармоишҳои ман» ҳар 8 сония, дар дигар ҷо ҳар 45 сония
        (танҳо агар фармоиши фаъол бошад). Вақте ки админ қадамро иваз мекунад, мизоҷ хабар мегирад."""
        def active():
            return any(o.get("status") not in ("Расонида шуд", "Бекор шуд", "Баргардонида шуд")
                       for o in self.store.orders)

        def check():
            if not self.cloud.enabled or not self.store.orders:
                return
            changed = self.cloud.fetch_statuses()
            for num, st in (self.cloud.last_changes or [])[:3]:
                self.toast(f"Фармоиш · № {num} · {st}")
            if changed and self.page.route == "/orders":
                self.quiet_refresh()

        async def loop():
            waited = 0
            while True:
                await asyncio.sleep(4)
                waited += 4
                on_orders = self.page.route == "/orders"
                if (on_orders and waited >= 8) or (waited >= 45 and active()):
                    waited = 0
                    self.bg(check)

        self.run_async(loop)

    def run_async(self, fn, *args):
        """Корутинаро иҷро мекунад: дар веб (Pyodide) — asyncio.ensure_future, дигар ҷо — page.run_task."""
        if remote.IS_WEB:
            try:
                asyncio.ensure_future(fn(*args))
                return True
            except Exception:
                return False
        try:
            self.page.run_task(fn, *args)
            return True
        except Exception:
            return False

    def toast(self, msg, color=None):
        try:
            self.page.open(ft.SnackBar(
                ft.Row([ft.Icon(IC.CHECK_CIRCLE_OUTLINE if color is None else IC.ERROR_OUTLINE,
                                color=C.PRIMARY if color is None else C.DANGER, size=20),
                        ft.Text(msg, color=C.TEXT, size=14, expand=True)], spacing=10),
                bgcolor=C.SURFACE_2 if color is None else C.DANGER_SOFT, duration=2200, behavior=ft.SnackBarBehavior.FLOATING,
                shape=ft.RoundedRectangleBorder(radius=16), margin=ft.margin.only(left=16, right=16, bottom=96),
            ))
        except Exception:
            pass

    def open_url(self, url):
        try:
            self.page.launch_url(url)
        except Exception:
            self.toast("Пайвандро кушода натавонистам", C.DANGER)

    def go(self, route):
        """Гузариш бо ЯК навсозӣ. `page.go`-и Flet route_change-ро дар ҷараёни дигар оғоз мекунад ва ҳамзамон
        навсозии пурраи дуюм месозад — ин ҳам сусттар аст ва ҳам дарахти идораҳоро вайрон мекард."""
        self.page.route = route  # бо навсозии route_change ба клиент меравад (URL / тугмаи «бозгашт»)
        self.route_change(None)

    def back(self, e=None):
        if len(self.page.views) > 1:
            self.page.views.pop()
            self.go(self.page.views[-1].route)
        else:
            self.go("/")

    def refresh(self):
        self.route_change(None)

    def on_resized(self, e):
        self._resizes = getattr(self, "_resizes", 0) + 1
        w = self.width
        if abs(w - self._last_width) > 60:
            self._last_width = w
            self.dirty = True
            self.shell = None
            self.refresh()

    def report(self, place, ex):
        """Хатогиро ба сервер (барои админ) мефиристад — бе халал ба кор."""
        try:
            import traceback

            msg = f"{type(ex).__name__}: {ex}\n" + "".join(traceback.format_exc(limit=6))[-1500:]
            if remote.IS_WEB:
                self.cloud.log_error(place, msg)
            else:
                self.page.run_thread(self.cloud.log_error, place, msg)
        except Exception:  # noqa: BLE001
            pass

    def bg(self, fn):
        """Кор дар замина (дар веб — фавран). Хатогиҳо ба сервер навишта мешаванд."""
        def safe():
            try:
                fn()
            except remote.ApiError as ex:
                if ex.status not in (0, 401):  # бе интернет / сессия — хатои барнома нест
                    self.report(getattr(fn, "__name__", "bg"), ex)
            except Exception as ex:  # noqa: BLE001
                self.report(getattr(fn, "__name__", "bg"), ex)
        if remote.IS_WEB:
            safe()
        else:
            try:
                self.page.run_thread(safe)
            except Exception:
                safe()

    async def io(self, fn, *args):
        if remote.IS_WEB:
            return fn(*args)
        return await asyncio.to_thread(fn, *args)

    def _can_auto_refresh(self):
        r = self.page.route or "/"
        return not r.startswith("/admin") and r not in ("/checkout", "/login", "/account")

    def sync_public(self):
        if self.cloud.fetch():
            self.store.prune()
            self.dirty = True
            if self._can_auto_refresh():
                self.quiet_refresh()

    def quiet_refresh(self):
        """Экранро бо маълумоти нав нав мекунад, бе такрори аниматсияи пайдошавӣ."""
        self._quiet = True
        try:
            self.refresh()
        finally:
            self._quiet = False

    def initial_sync(self):
        self.sync_public()
        self.cloud.push_pending()
        if self.cloud.logged_in:
            self.cloud.refresh_admin_flag()

    def pick_image(self, callback):
        if remote.IS_WEB:
            self.toast("Дар сайт акс бор кардан намешавад — аз барномаи Windows ё телефон кунед", C.DANGER)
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
        self.auth.mode = "login"
        self.auth.notice = None
        self.go("/login")

    def after_sign_in(self):
        self.dirty = True
        name = (self.cloud.session or {}).get("name") or self.store.profile.get("name") or ""
        self.toast(f"Хуш омадед, {name.split(' ')[0]}!" if name else "Хуш омадед")
        self.bg(self.cloud.push_pending)
        self.bg(self.cloud.fetch_statuses)  # фармоишҳои ҳисоб аз сервер
        lang = self._pref("lang", None)
        if isinstance(lang, str):
            self.bg(lambda: self.cloud.save_language(lang))
        self.go(self.after_login or "/profile")

    def sign_out(self):
        self.cloud.logout()
        self.dirty = True
        self.toast("Шумо аз ҳисоб баромадед")
        self.go("/profile")

    def set_language(self, code):
        i18n.set_lang(code)
        self._set_pref("lang", code)
        self.bg(lambda: self.cloud.save_language(code))
        self.page.title = f"{config.BRAND} — {i18n.t(config.TAGLINE)}"
        self.shell = None
        self.dirty = True
        self.refresh()
        self.toast({"tg": "Забон: Тоҷикӣ", "ru": "Язык: русский", "en": "Language: English"}[i18n.lang()])

    # -------------------------------------------------------------- animation
    def enter(self, ctrl, i=0, kind="slide"):
        """Аниматсияи пайдошавӣ: ҳангоми кушодани экран нарм пайдо мешавад."""
        if getattr(self, "_quiet", False):  # навсозии заминавӣ — бе аниматсия (экран «намеларзад»)
            return ctrl
        # оромона: 260 мс + 35 мс барои ҳар унсур (то 6), бе ҷаҳиш
        d = 260 + 35 * min(i, 6)
        ctrl.opacity = 0
        ctrl.animate_opacity = ft.Animation(d, EASE)
        if kind == "fade":
            ctrl.opacity = 0
            ctrl.animate_opacity = ft.Animation(200, EASE)
        elif kind == "scale":
            ctrl.scale = 0.98
            ctrl.animate_scale = ft.Animation(240, EASE)
        elif kind in ("left", "right"):  # қадамҳои устод: 18px ба паҳлу
            ctrl.offset = ft.Offset(0.04 if kind == "right" else -0.04, 0)
            ctrl.animate_offset = ft.Animation(240, EASE)
        else:
            ctrl.offset = ft.Offset(0, 0.03)
            ctrl.animate_offset = ft.Animation(d, EASE)
        self._enter.append((ctrl, kind))
        return ctrl

    def play_enter(self):
        items, self._enter = self._enter, []
        if not items:
            return

        def show():
            for c, kind in items:
                c.opacity = 1
                if kind == "scale":
                    c.scale = 1
                elif kind != "fade":
                    c.offset = ft.Offset(0, 0)

        async def run():
            await asyncio.sleep(0.04)
            show()
            try:  # танҳо идораҳои аниматсия, на тамоми саҳифа
                self.page.update(*[c for c, _ in items])
            except Exception:
                try:
                    self.page.update()
                except Exception:
                    pass

        if not self.run_async(run):
            show()
            try:
                self.page.update()
            except Exception:
                pass

    def bump_badge(self):
        b = getattr(self, "cart_center", None)
        if b is None:
            return

        async def run():
            b.scale = 1.5
            try:
                self.page.update(b)
            except Exception:
                return
            await asyncio.sleep(0.18)
            b.scale = 1
            try:
                self.page.update(b)
            except Exception:
                pass

        self.run_async(run)

    # ----------------------------------------------------------------- router
    def route_change(self, e):
        # Клиент route-и навро, ки худи мо гузоштем, бармегардонад — дубора сохтан лозим нест.
        if e is not None and (getattr(e, "route", None) or self.page.route) == getattr(self, "_handled_route", None):
            return
        with self.ui_lock:
            self._handled_route = self.page.route
            self._route_change()

    def _route_change(self):
        route = self.page.route or "/"
        path = route.split("?")[0]
        self._last_width = self.width
        self.store.prune()
        try:
            views = self._build_views(path)
        except Exception as ex:  # ҳеҷ гоҳ экрани холӣ
            self.report(f"view:{path}", ex)
            self._enter = []
            views = [self.error_view(ex)]
            self.shell = None
        pv = self.page.views
        if pv and views and pv[0] is views[0]:
            del pv[1:]
            pv.extend(views[1:])
        else:
            pv.clear()
            pv.extend(views)
        self.page.update()
        self.play_enter()

    def _build_views(self, path):
        if path in TABS:
            self.last_tab = path
            self.show_tab(path)
            return [self.shell]
        base = self.last_tab
        sub = None
        if path.startswith("/product/"):
            parts = path.split("/")
            pid = parts[2] if len(parts) > 2 else ""
            sub = [self.product_view(pid) if pid in BY_ID else self.not_found()]
        elif path == "/checkout":
            base = "/cart"
            sub = [self.checkout_view()] if self.store.cart else []
        elif path.startswith("/success/"):
            base = "/"
            sub = [self.success_view(path.split("/")[2])]
        elif path == "/orders":
            base = "/profile"
            sub = [self.orders_view()]
        elif path == "/login":
            base = "/profile"
            sub = [self.auth.view()]
        elif path == "/account":
            base = "/profile"
            sub = [self.auth.account_view()]
        elif path.startswith("/page/"):
            sub = [self.info_page(path.split("/")[2])]
        elif path == "/chat":
            base = "/profile"
            sub = [self.chat.customer_view()]
        elif path == "/contacts":
            base = "/profile"
            sub = [self.contacts_view()]
        elif path == "/admin":
            base = "/profile"
            sub = [self.admin.view()]
        elif path.startswith("/admin/"):
            base = "/profile"
            parts = path.split("/")
            sub = [self.admin.view()]
            staff_ok = self.cloud.logged_in and self.cloud.is_staff
            if parts[2] == "product" and self.cloud.is_admin:
                sub += [self.admin.view("products"), self.admin.product_view(parts[3] if len(parts) > 3 else "new")]
            elif parts[2] == "chats" and staff_ok:
                sub.append(self.chat.inbox_view())
            elif parts[2] == "chat" and staff_ok and len(parts) > 3 and parts[3].isdigit():
                sub += [self.chat.inbox_view(), self.chat.staff_thread_view(parts[3])]
            elif parts[2] in AdminPanel.SECTIONS and staff_ok:
                sub.append(self.admin.view(parts[2]))
        else:
            base = "/"
            sub = []
        self.show_tab(base, keep=True)
        return [self.shell] + sub

    def view_pop(self, e):
        self.back()

    # ------------------------------------------------------------------ shell
    # Ҷадвалҳо (Асосӣ, Каталог, …) як бор сохта ва нигоҳ дошта мешаванд: гузариш танҳо visible-ро иваз
    # мекунад (навсозии хурд ба ҷои фиристодани ~500 идора), scroll ҳам нигоҳ дошта мешавад.
    @property
    def dirty(self):
        return getattr(self, "_dirty_flag", True)

    @dirty.setter
    def dirty(self, value):
        self._dirty_flag = bool(value)
        if value:
            self._stale = set(getattr(self, "_tabs", {}))

    def ensure_shell(self):
        if self.shell is not None:
            return
        self._tabs, self._stale = {}, set()
        self.body = ft.Stack(expand=True)
        self.nav = self.build_nav()  # self._nav_w
        self.shell = ft.View(
            route="/", bgcolor=C.BG, padding=0,
            controls=[ft.SafeArea(ft.Stack([
                ft.Container(self.body, left=0, right=0, top=0, bottom=0),
                ft.Container(self.nav, left=max(0, (self.width - self._nav_w) / 2), bottom=0),
            ], expand=True), expand=True)],
        )
        self.shell_tab = None

    def show_tab(self, path, keep=False):
        """Ҷадвалро дар shell нишон медиҳад; агар чизе иваз нашуда бошад, аз нав намесозад (scroll нигоҳ дошта мешавад)."""
        self.ensure_shell()
        self.shell.route = path
        switched = self.shell_tab != path
        if path not in self._tabs or path in self._stale:
            builders = {"/": self.home, "/catalog": self.catalog, "/cart": self.cart,
                        "/favorites": self.favorites, "/profile": self.profile}
            self._building_tab = True
            try:
                tab = TabBox(builders[path](), alignment=ft.alignment.top_center, left=0, right=0, top=0,
                             bottom=0, key=f"tab{path}")
            finally:
                self._building_tab = False
            old = self._tabs.get(path)
            if old is not None and old in self.body.controls:
                self.body.controls[self.body.controls.index(old)] = tab
            else:
                self.body.controls.append(tab)
            self._tabs[path] = tab
            self._stale.discard(path)
        for p_, c_ in self._tabs.items():
            c_.visible = p_ == path
        self.shell_tab = path
        self._dirty_flag = bool(self._stale)
        self.update_nav(path)

    def build_nav(self):
        items = [
            ("/", IC.HOME_OUTLINED, IC.HOME_ROUNDED, "Асосӣ"),
            ("/catalog", IC.GRID_VIEW_OUTLINED, IC.GRID_VIEW_ROUNDED, "Каталог"),
            ("/cart", None, None, "Сабад"),
            ("/favorites", IC.FAVORITE_BORDER, IC.FAVORITE_ROUNDED, "Дӯстдошта"),
            ("/profile", IC.PERSON_OUTLINE, IC.PERSON_ROUNDED, "Профил"),
        ]
        cells = []
        self.nav_refs = {}
        for route, ic, ic_on, name in items:
            if route == "/cart":
                self.cart_badge = ft.Badge(text="0", bgcolor=C.TEXT, text_color=C.ON_PRIMARY, label_visible=False)
                medal = ft.Container(
                    ft.Icon(IC.SHOPPING_BAG_OUTLINED, color=C.ON_PRIMARY, size=23), width=48, height=48,
                    border_radius=12, bgcolor=C.PRIMARY, alignment=ft.alignment.center,
                    border=ft.border.all(1, C.ON_PRIMARY),
                )
                # ҳалқаи дутаъна: ҳалқаи берунии биринҷӣ гирди медалйон
                center = ft.Container(
                    medal, width=58, height=58, border_radius=15, alignment=ft.alignment.center,
                    border=ft.border.all(1, C.BORDER_FOCUS), badge=self.cart_badge, bgcolor=C.BG,
                    on_click=lambda e: self.go("/cart"), tooltip="Сабад", animate_scale=FAST, scale=1,
                )
                self.cart_center = center
                self.nav_refs[route] = (center, None, None, None)
                cells.append(ft.Container(center, expand=1, alignment=ft.alignment.center))
                continue
            ico = ft.Icon(ic, size=23, color=C.MUTED)
            txt = ft.Text(name, size=10, weight=ft.FontWeight.W_600, color=C.MUTED,
                          style=ft.TextStyle(letter_spacing=0.4))
            pill = ft.Container(ico, padding=ft.padding.symmetric(horizontal=16, vertical=5), border_radius=12,
                                animate=NORMAL)
            cell = ft.Container(
                ft.Column([pill, txt], spacing=3, horizontal_alignment=ft.CrossAxisAlignment.CENTER, tight=True),
                expand=1, on_click=lambda e, r=route: self.go(r), alignment=ft.alignment.center,
            )
            self.nav_refs[route] = (cell, pill, ico, txt, ic, ic_on)
            cells.append(cell)
        bar_w = min(self.width - 24, 560)
        self._nav_w = bar_w + 24
        bar = ft.Container(
            ft.Row(cells, alignment=ft.MainAxisAlignment.SPACE_AROUND,
                   vertical_alignment=ft.CrossAxisAlignment.CENTER),
            bgcolor=C.SURFACE, border_radius=12, height=72, border=hairline(), shadow=shadow(1.0),
            padding=ft.padding.symmetric(horizontal=6), width=bar_w,
        )
        return ft.Container(bar, padding=ft.padding.only(left=12, right=12, bottom=12), width=self._nav_w)

    def update_nav(self, active):
        for route, ref in self.nav_refs.items():
            if route == "/cart":
                ref[0].scale = 1.04 if active == "/cart" else 1
                continue
            cell, pill, ico, txt, ic, ic_on = ref
            on = route == active
            if on and ico.name != ic_on:  # ҷадвали нав интихоб шуд — тасвир андаке «ҷаҳида» бармегардад
                self._nav_bounce(pill)
            pill.bgcolor = C.ACCENT_SOFT if on else None
            ico.name = ic_on if on else ic
            ico.color = C.PRIMARY if on else C.MUTED
            txt.color = C.PRIMARY if on else C.MUTED
            txt.weight = ft.FontWeight.W_700 if on else ft.FontWeight.W_600
        n = self.store.cart_count
        if self.cart_badge is not None:
            self.cart_badge.label_visible = n > 0
            self.cart_badge.text = str(n) if n < 100 else "99+"

    def _nav_bounce(self, pill):
        pill.animate_scale = ft.Animation(160, EASE)
        pill.scale = 1.14

        async def run():
            await asyncio.sleep(0.16)
            pill.scale = 1
            try:
                pill.update()
            except Exception:  # noqa: BLE001
                pass
        self.run_async(run)

    def counter(self, value, size=16):
        """Рақам бо гузариши нарм (миқдор): ҳар бор, ки иваз мешавад, рақами нав аз поён меояд."""
        sw = ft.AnimatedSwitcher(self._num(value, size), transition=ft.AnimatedSwitcherTransition.SCALE,
                                 duration=180, reverse_duration=120, switch_in_curve=EASE, switch_out_curve=EASE)
        sw.data = size
        return sw

    @staticmethod
    def _num(value, size):
        return ft.Text(str(value), size=size, weight=ft.FontWeight.W_800, color=C.TEXT, key=f"n{value}",
                       text_align=ft.TextAlign.CENTER)

    def set_counter(self, sw, value):
        sw.content = self._num(value, sw.data or 16)

    def sub_view(self, route, heading, body, bottom=None, actions=None):
        controls = [body]
        if bottom is not None:
            side = max(0, (self.width - MAX_WIDTH) / 2)
            controls.append(ft.Container(
                bottom, bgcolor=C.SURFACE, padding=ft.padding.only(left=18 + side, right=18 + side, top=14, bottom=16),
                shadow=[ft.BoxShadow(blur_radius=20, color=C.SHADOW, offset=ft.Offset(0, -4))],
                border_radius=ft.border_radius.only(top_left=26, top_right=26),
            ))
        return ft.View(
            route=route,
            appbar=ft.AppBar(
                leading=ft.Container(circle_button(IC.ARROW_BACK_ROUNDED, self.back, 40), padding=ft.padding.only(left=8)),
                leading_width=56,
                title=ft.Text(heading, weight=ft.FontWeight.W_800, size=18, color=C.TEXT),
                bgcolor=C.BG, center_title=True, elevation=0, actions=actions or [],
            ),
            controls=[ft.SafeArea(ft.Column(controls, spacing=0, expand=True), expand=True)],
            bgcolor=C.BG, padding=0,
        )

    # ------------------------------------------------------------- components
    def fav_button(self, p, size=36):
        on = self.store.is_fav(p["id"])
        ico = ft.Icon(IC.FAVORITE_ROUNDED if on else IC.FAVORITE_BORDER_ROUNDED,
                      color=C.DANGER if on else C.TEXT, size=size * 0.52)
        btn = ft.Container(ico, width=size, height=size, border_radius=size / 2, bgcolor=C.SURFACE,
                           alignment=ft.alignment.center, tooltip="Дӯстдошта", animate_scale=SPRING,
                           shadow=shadow(0.3))

        def toggle(e):
            now = self.store.toggle_fav(p["id"])
            ico.name = IC.FAVORITE_ROUNDED if now else IC.FAVORITE_BORDER_ROUNDED
            ico.color = C.DANGER if now else C.TEXT
            btn.scale = 1.35
            self.dirty = True
            try:
                btn.update()
            except Exception:
                pass

            async def settle():
                await asyncio.sleep(0.16)
                btn.scale = 1
                try:
                    btn.update()
                except Exception:
                    pass

            self.run_async(settle)
            self.toast("Ба дӯстдоштаҳо илова шуд" if now else "Аз дӯстдоштаҳо хориҷ шуд")
            if self.shell_tab == "/favorites" and len(self.page.views) == 1:
                self.refresh()

        btn.on_click = toggle
        return btn

    def price_row(self, p, size=15):
        # нарх — бо serif (Cormorant), мисли нархномаи ателье
        parts = [ft.Text(money(p["price"]), size=size + 3, weight=ft.FontWeight.W_600, color=C.PRIMARY,
                         font_family=SERIF)]
        if discount_percent(p):
            parts.append(ft.Text(money(p["old_price"]), size=size - 3, color=C.MUTED,
                                 style=ft.TextStyle(decoration=ft.TextDecoration.LINE_THROUGH)))
        return ft.Row(parts, spacing=8, wrap=True, vertical_alignment=ft.CrossAxisAlignment.END)

    def product_card(self, p, width=None, img_h=None):
        img_h = img_h or (240 if self.wide else 200)
        tag = None
        d = discount_percent(p)
        if d:
            tag = badge(f"−{d}%", C.DANGER_FILL, C.TEXT)
        elif "new" in p["tags"]:
            tag = badge("НАВ", C.PRIMARY, C.ON_PRIMARY)
        elif "hit" in p["tags"]:
            tag = badge("ХИТ", C.COGNAC, C.TEXT)
        dots = ft.Row([ft.Container(width=10, height=10, border_radius=5, bgcolor=COLOR_INFO[c][1],
                                    border=ft.border.all(1, C.BORDER)) for c in p["colors"][:4]]
                      + ([ft.Text(f"+{len(p['colors']) - 4}", size=10, color=C.SUB)] if len(p["colors"]) > 4 else []),
                      spacing=4)
        cat = next((c["name"] for c in CATEGORIES if c["id"] == p["category"]), "")
        def open_(e):
            box.scale = 0.96  # «пахш»: карт андаке хурд мешавад, баъд саҳифа мекушояд
            try:
                box.update()
            except Exception:  # noqa: BLE001
                pass
            self.go(f"/product/{p['id']}")

            async def back():
                await asyncio.sleep(0.35)
                box.scale = 1
                try:
                    box.update()
                except Exception:  # noqa: BLE001
                    pass
            self.run_async(back)

        box = ft.Container(
            width=width, animate_scale=ft.Animation(140, EASE),
            on_click=open_,
            content=ft.Column([
                ft.Container(
                    ft.Row([tag or ft.Container(), self.fav_button(p, 34)],
                           alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                           vertical_alignment=ft.CrossAxisAlignment.START),
                    height=img_h, border_radius=12, bgcolor=C.SURFACE_2, padding=8,
                    alignment=ft.alignment.top_center,
                    image=ft.DecorationImage(src=image_for(p), fit=ft.ImageFit.COVER),
                    on_click=open_,
                ),
                ft.Container(ft.Column([
                    ft.Text(cat, size=11, color=C.SUB, max_lines=1),
                    ft.Text(p["name"], size=14, weight=ft.FontWeight.W_700, color=C.TEXT, max_lines=1,
                            overflow=ft.TextOverflow.ELLIPSIS),
                    ft.Row([ft.Container(self.price_row(p, 15), expand=True), dots],
                           vertical_alignment=ft.CrossAxisAlignment.CENTER),
                ], spacing=3), padding=ft.padding.only(left=4, right=4, top=10, bottom=4)),
            ], spacing=0, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        )

        def hover(e):
            box.scale = 1.03 if e.data == "true" else 1
            try:
                box.update()
            except Exception:
                pass

        box.on_hover = hover
        return box

    def product_grid(self, items, animate=True):
        if not items:
            return self.empty(IC.SEARCH_OFF_ROUNDED, "Ҳеҷ чиз ёфт нашуд", "Калимаи дигар ё категорияи дигарро санҷед.")
        cells = []
        for i, p in enumerate(items):
            cell = ft.Container(self.product_card(p), col={"xs": 6, "sm": 4, "md": 3, "xl": 3})
            cells.append(self.enter(cell, i) if animate else cell)
        return ft.ResponsiveRow(cells, spacing=14, run_spacing=20)

    def section(self, heading, action=None, on_action=None, sub=None):
        left = ft.Column([title(heading, 20)] + ([ft.Text(sub, size=12, color=C.SUB)] if sub else []), spacing=0)
        row = [left]
        if action:
            row.append(ft.Container(
                ft.Row([ft.Text(action, size=13, weight=ft.FontWeight.W_600, color=C.PRIMARY,
                                style=ft.TextStyle(letter_spacing=0.6)),
                        ft.Icon(IC.ARROW_FORWARD_ROUNDED, size=16, color=C.PRIMARY)], spacing=4, tight=True),
                on_click=on_action, padding=ft.padding.symmetric(horizontal=8, vertical=6), border_radius=10, ink=True))
        return ft.Row(row, alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                      vertical_alignment=ft.CrossAxisAlignment.END)

    def empty(self, ic, heading, sub, action=None, on_action=None):
        items = [
            self.enter(ft.Container(ft.Icon(ic, size=44, color=C.PRIMARY), bgcolor=C.PRIMARY_SOFT, width=108,
                                    height=108, border_radius=54, alignment=ft.alignment.center), kind="scale"),
            ft.Text(heading, size=26, weight=ft.FontWeight.W_600, color=C.TEXT, text_align=ft.TextAlign.CENTER,
                    font_family=SERIF),
            ft.Text(sub, size=14, color=C.SUB, text_align=ft.TextAlign.CENTER),
        ]
        if action:
            items.append(ft.Container(primary_button(action, on_action), padding=ft.padding.only(top=10)))
        return ft.Container(ft.Column(items, horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=12),
                            padding=ft.padding.symmetric(vertical=56, horizontal=20), alignment=ft.alignment.center)

    def top_bar(self, heading=None):
        if heading:
            left = title(heading, 28)
        else:
            hello = "Хуш омадед"
            if self.cloud.logged_in:
                first = (self.store.profile.get("name") or self.cloud.session.get("name") or "").split(" ")[0]
                if first:
                    hello = f"Салом, {first} 👋"
            left = ft.Row([
                ft.Container(ft.Image(src="logo_light.png", width=26, height=26),
                             width=44, height=44, border_radius=12, bgcolor=C.SURFACE, alignment=ft.alignment.center,
                             shadow=shadow(0.4)),
                ft.Column([ft.Text(hello, size=12, color=C.SUB),
                           ft.Text(config.BRAND, size=20, weight=ft.FontWeight.W_900, color=C.TEXT)], spacing=0),
            ], spacing=12)
        return ft.Row([
            left,
            ft.Row([circle_button(IC.SEARCH_ROUNDED, self.open_search, tooltip="Ҷустуҷӯ")], spacing=8),
        ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN)

    def open_search(self, e=None):
        self.focus_search = True
        self.query = ""
        self.category = "all"
        self.dirty = True
        self.go("/catalog")

    # ------------------------------------------------------------------- home
    def banner_action(self, target, bid=None):
        """Тугмаи баннер: ба куҷо мебарад (catalog / sale / new / cat:<id> / chat / url:<…>)."""
        def go(e=None):
            if bid:
                self.bg(lambda: self.cloud.track_banner(bid, "click"))
            t = (target or "catalog").strip()
            if t == "sale":
                self.open_category("all", "sale")
            elif t == "new":
                self.open_category("all", "new")
            elif t.startswith("cat:"):
                self.open_category(t[4:])
            elif t == "chat":
                self.go("/chat")
            elif t.startswith("url:") and t[4:].startswith("https://"):
                self.open_url(t[4:])
            else:
                self.open_category("all")
        return go

    def banner_product(self, target, i=0):
        """Акси аслии либос барои баннер: аз категорияи тугма, тахфиф ё навигариҳо."""
        t = (target or "").strip()
        pool = []
        if t.startswith("cat:"):
            pool = [p for p in PRODUCTS if p["category"] == t[4:]]
        elif t == "sale":
            pool = sorted([p for p in PRODUCTS if discount_percent(p)], key=discount_percent, reverse=True)
        elif t == "new":
            pool = [p for p in PRODUCTS if "new" in p["tags"]]
        pool = pool or [p for p in PRODUCTS if p["category"] in ("jackets", "sweaters", "shirts", "hoodies")] \
            or PRODUCTS
        return pool[i % len(pool)] if pool else None

    def hero_slides(self):
        live = [b for b in (self.cloud.banners or []) if b.get("position", "home_top") == "home_top"]
        if live:  # баннерҳое, ки админ интихоб кардааст
            return [{
                "badge": b.get("badge", ""), "title": b.get("title", ""), "sub": b.get("subtitle", ""),
                "cta": b.get("cta_label") or "Дидан", "action": self.banner_action(b.get("target"), b.get("id")),
                "img": self.banner_product(b.get("target"), i), "image_url": b.get("image_url") or "",
                "style": b.get("style") or "cognac",
                "icon": b.get("icon") or "", "discount": b.get("discount") or "",
            } for i, b in enumerate(live[:8])]
        slides = [{
            "badge": config.HERO_BADGE, "title": config.HERO_TITLE.replace("\\n", "\n"),
            "sub": config.HERO_SUBTITLE, "cta": "Харид кардан", "action": lambda e: self.open_category("all"),
            "img": next((p for p in PRODUCTS if "new" in p["tags"]), PRODUCTS[0] if PRODUCTS else None),
        }]
        sale = [p for p in PRODUCTS if discount_percent(p)]
        if sale:
            best = max(discount_percent(p) for p in sale)
            slides.append({"badge": "ТАХФИФҲО", "title": f"То −{best}%\nбарои {len(sale)} маҳсулот",
                           "sub": "Нархҳои махсус — то тамом шудани захира.", "cta": "Дидан",
                           "action": lambda e: self.open_category("all", "sale"),
                           "img": max(sale, key=discount_percent)})
        if config.free_from():
            slides.append({"badge": "РАСОНИДАН", "title": f"Ройгон\nдар {config.CITIES[0]}",
                           "sub": f"Ҳангоми фармоиш аз {money(config.free_from())}. Пардохт — ҳангоми гирифтан.",
                           "cta": "Каталог", "action": lambda e: self.open_category("all"),
                           "img": next((p for p in PRODUCTS if p["category"] == "jackets"), None)})
        return slides

    def hero_slide(self, s, i, height):
        g = BANNER_STYLES.get(s.get("style") or "", HERO_GRADIENTS[i % len(HERO_GRADIENTS)])
        w = self.width
        compact = w < 600
        side = min(height * (0.62 if compact else 0.8), (min(w, MAX_WIDTH) - 36) * 0.36)
        art = None
        if w >= 340:
            if s.get("image_url"):
                art = ft.Container(width=side, height=side, border_radius=12, border=hairline(C.BORDER_FOCUS),
                                   image=ft.DecorationImage(src=s["image_url"], fit=ft.ImageFit.COVER))
            elif s.get("img"):
                art = ft.Container(width=side, height=side, border_radius=12,
                                   image=ft.DecorationImage(src=image_for(s["img"]), fit=ft.ImageFit.COVER),
                                   border=hairline(C.BORDER_FOCUS),
                                   shadow=[ft.BoxShadow(blur_radius=20, color=C.SHADOW, offset=ft.Offset(0, 10))])
            elif s.get("icon"):  # нақши хаттӣ дар доираи борик — барои ҷашнҳо
                art = ft.Container(
                    ft.Icon(icon(s["icon"]), color=C.PRIMARY, size=side * 0.42), width=side, height=side,
                    border_radius=side / 2, alignment=ft.alignment.center, bgcolor="#14C29B61",
                    border=ft.border.all(1, C.BORDER_FOCUS))
        ell = ft.TextOverflow.ELLIPSIS
        tsize = (20 if w < 360 else 23) if compact else 34
        items = []
        top = []
        if s.get("badge"):
            top.append(ft.Container(
                ft.Text(s["badge"].upper(), size=9 if compact else 11, weight=ft.FontWeight.W_600, color=C.PRIMARY,
                        max_lines=1, overflow=ell, style=ft.TextStyle(letter_spacing=0.9 if compact else 1.6)),
                border=hairline(C.BORDER_FOCUS), border_radius=6, padding=ft.padding.symmetric(horizontal=10, vertical=5)))
        if s.get("discount"):
            top.append(ft.Container(ft.Text(s["discount"], size=11, weight=ft.FontWeight.W_700, color=C.ON_PRIMARY),
                                    bgcolor=C.PRIMARY, border_radius=6,
                                    padding=ft.padding.symmetric(horizontal=8, vertical=5)))
        if top:
            items.append(ft.Row(top, spacing=6, wrap=True))
        items += [
            ft.Text(s["title"], size=tsize + 4, weight=ft.FontWeight.W_600, color=C.TEXT, max_lines=2, overflow=ell,
                    font_family=SERIF, style=ft.TextStyle(letter_spacing=-0.4, height=1.05)),
            ft.Text(s["sub"], size=12 if compact else 13, color=C.SUB, max_lines=3, overflow=ell),
            ft.Container(
                ft.Row([ft.Text(s["cta"], color=C.ON_PRIMARY, size=13, weight=ft.FontWeight.W_700, max_lines=1),
                        ft.Icon(IC.ARROW_FORWARD_ROUNDED, color=C.ON_PRIMARY, size=16)], tight=True, spacing=6),
                bgcolor=C.PRIMARY, border_radius=8, padding=ft.padding.symmetric(horizontal=16, vertical=9),
                on_click=s["action"], ink=True),
        ]
        text_col = ft.Column(items, spacing=8 if compact else 10, alignment=ft.MainAxisAlignment.CENTER,
                             horizontal_alignment=ft.CrossAxisAlignment.START, tight=True)
        return ft.Container(
            key=f"slide{i}", height=height, border_radius=12, border=hairline(),
            padding=ft.padding.only(left=20 if compact else 28, right=14, top=16, bottom=16),
            gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right, colors=g),
            content=ft.Row([ft.Container(text_col, expand=True)] + ([art] if art else []),
                           vertical_alignment=ft.CrossAxisAlignment.CENTER, spacing=10),
        )

    def hero(self):
        slides = self.hero_slides()
        height = 216 if self.width < 700 else 300
        state = {"i": 0, "manual": 0.0, "dx": 0.0}
        switcher = ft.AnimatedSwitcher(self.hero_slide(slides[0], 0, height),
                                       transition=ft.AnimatedSwitcherTransition.FADE, duration=450,
                                       reverse_duration=260, switch_in_curve=EASE, switch_out_curve=EASE)
        dots = ft.Row(alignment=ft.MainAxisAlignment.CENTER, spacing=6)

        def paint():
            dots.controls = [ft.Container(width=22 if j == state["i"] else 8, height=6, border_radius=3,
                                          bgcolor=C.PRIMARY if j == state["i"] else C.BORDER, animate=NORMAL,
                                          on_click=lambda e, j=j: show(j, True), padding=ft.padding.all(0))
                             for j in range(len(slides))]

        def show(j, manual=False):
            if manual:
                state["manual"] = time.time()  # пас аз ивази дастӣ автоплей каме таваққуф мекунад
            state["i"] = j % len(slides)
            switcher.content = self.hero_slide(slides[state["i"]], state["i"], height)
            paint()
            try:  # танҳо карусел
                self.page.update(switcher, dots)
            except Exception:
                pass

        # ивази дастӣ: бо ангушт ба чап / рост кашидан
        def drag_start(e):
            state["dx"] = 0.0

        def drag_update(e):
            d = getattr(e, "primary_delta", None)
            if d is None:
                d = getattr(e, "delta_x", 0) or 0
            state["dx"] += float(d or 0)

        def drag_end(e):
            v = getattr(e, "primary_velocity", None)
            if v is None:
                v = getattr(e, "velocity_x", 0) or 0
            dx = state["dx"]
            if dx < -30 or (v or 0) < -250:
                show(state["i"] + 1, True)
            elif dx > 30 or (v or 0) > 250:
                show(state["i"] - 1, True)
            state["dx"] = 0.0

        paint()
        self._carousel += 1
        token = self._carousel

        async def autoplay():
            while token == self._carousel:
                await asyncio.sleep(5)
                if token != self._carousel:
                    return
                if time.time() - state["manual"] < 8:
                    continue
                if self.shell_tab == "/" and len(self.page.views) == 1 and len(slides) > 1:
                    show(state["i"] + 1)

        if len(slides) == 1:
            return ft.Column([switcher], spacing=12)
        self.run_async(autoplay)
        swipe = ft.GestureDetector(content=switcher, on_horizontal_drag_start=drag_start,
                                   on_horizontal_drag_update=drag_update, on_horizontal_drag_end=drag_end,
                                   drag_interval=10)
        controls = [swipe]
        if self.width >= 700:  # дар экрани калон тугмаҳои тир ҳам
            arrow = lambda ic, d: ft.Container(  # noqa: E731
                ft.Icon(ic, size=18, color=C.PRIMARY), width=34, height=34, border_radius=8, border=hairline(),
                alignment=ft.alignment.center, ink=True, on_click=lambda e: show(state["i"] + d, True))
            controls.append(ft.Row([arrow(IC.CHEVRON_LEFT_ROUNDED, -1), dots, arrow(IC.CHEVRON_RIGHT_ROUNDED, 1)],
                                   alignment=ft.MainAxisAlignment.CENTER, spacing=14))
        else:
            controls.append(dots)
        return ft.Column(controls, spacing=12)

    def category_thumb(self, cid, size=68):
        p = next((x for x in PRODUCTS if x["category"] == cid and "new" in x["tags"]), None) or \
            next((x for x in PRODUCTS if x["category"] == cid), None)
        if p is None:
            return ft.Container(ft.Image(src=f"icons/cat_{cid}.png", width=32, height=32, fit=ft.ImageFit.CONTAIN),
                                width=size, height=size, border_radius=12, bgcolor=C.SURFACE, border=hairline(),
                                alignment=ft.alignment.center)
        return ft.Container(width=size, height=size, border_radius=12, bgcolor=C.SURFACE,
                            border=hairline(C.BORDER_FOCUS), clip_behavior=ft.ClipBehavior.ANTI_ALIAS,
                            image=ft.DecorationImage(src=image_for(p), fit=ft.ImageFit.COVER))

    def home(self):
        cats = ft.Row(scroll=ft.ScrollMode.HIDDEN, spacing=12, controls=[
            self.enter(ft.Container(
                ft.Column([
                    # акси аслии маҳсулоти ҳамин категория (футболка, свитер, куртка …)
                    self.category_thumb(c["id"]),
                    ft.Text(c["name"], size=11, color=C.SUB, weight=ft.FontWeight.W_600,
                            style=ft.TextStyle(letter_spacing=0.3)),
                ], horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=8),
                on_click=lambda e, cid=c["id"]: self.open_category(cid), padding=ft.padding.only(top=4, bottom=4),
            ), i) for i, c in enumerate(CATEGORIES) if c["id"] != "all"
        ])

        def strip(items):
            return ft.Row([self.enter(self.product_card(p, width=190), i) for i, p in enumerate(items)],
                          scroll=ft.ScrollMode.HIDDEN, spacing=14)

        new = [p for p in PRODUCTS if "new" in p["tags"]]
        hits = [p for p in PRODUCTS if "hit" in p["tags"]] or PRODUCTS[:8]
        sale = [p for p in PRODUCTS if discount_percent(p)]

        perks = ft.ResponsiveRow([
            ft.Container(self._perk_tile(IC.LOCAL_SHIPPING_OUTLINED, "Расонидан",
                                         self._delivery_short()), col={"xs": 12, "sm": 4}),
            ft.Container(self._perk_tile(IC.PAYMENTS_OUTLINED, "Пардохт", "Ҳангоми гирифтан"), col={"xs": 12, "sm": 4}),
            ft.Container(self._perk_tile(IC.CACHED_ROUNDED, "Иваз", "Дар давоми 14 рӯз"), col={"xs": 12, "sm": 4}),
        ], spacing=12, run_spacing=12)

        blocks = [self.top_bar(), self.enter(self.hero()), cats]
        if new:
            blocks += [self.section("Навигариҳо", "Ҳама", lambda e: self.open_category("all", "new"),
                                    "Коллексияи охирин"), strip(new)]
        blocks += [self.section("Маъмул", "Ҳама", lambda e: self.open_category("all", "popular"),
                                "Интихоби харидорони мо"), self.product_grid(hits)]
        if sale:
            blocks += [self.section("Тахфифҳо", "Ҳама", lambda e: self.open_category("all", "sale")), strip(sale)]
        blocks += [perks, self.footer()]
        return self.wrap(*blocks, spacing=22)

    def _perk_tile(self, ic, head, sub):
        return card(ft.Row([
            ft.Container(ft.Icon(ic, color=C.PRIMARY, size=22), width=44, height=44, border_radius=12,
                         bgcolor=C.PRIMARY_SOFT, alignment=ft.alignment.center),
            ft.Column([ft.Text(head, size=14, weight=ft.FontWeight.W_700, color=C.TEXT),
                       ft.Text(sub, size=12, color=C.SUB)], spacing=1, expand=True),
        ], spacing=12), padding=14, radius=20)

    def open_category(self, cid, sort=None):
        self.category = cid
        self.query = ""
        self.focus_search = False
        if sort:
            self.sort = sort
        self.dirty = True
        self.go("/catalog")

    def footer(self):
        return ft.Container(
            padding=ft.padding.only(top=8),
            content=ft.Column([
                ft.Divider(color=C.BORDER),
                ft.Row([ft.Text(f"© 2026 {config.BRAND}", size=12, color=C.MUTED,
                                style=ft.TextStyle(letter_spacing=1.2)),
                        ft.Text(config.ADDRESS, size=12, color=C.MUTED) if filled(config.ADDRESS) else ft.Container()],
                       alignment=ft.MainAxisAlignment.SPACE_BETWEEN, wrap=True),
            ]),
        )

    # ---------------------------------------------------------------- catalog
    SORTS = [("popular", "Маъмул", "LOCAL_FIRE_DEPARTMENT_OUTLINED"), ("new", "Навтарин", "NEW_RELEASES_OUTLINED"),
             ("cheap", "Арзонтар", "ARROW_UPWARD_ROUNDED"), ("expensive", "Қиматтар", "ARROW_DOWNWARD_ROUNDED"),
             ("sale", "Тахфифҳо", "LOCAL_OFFER_OUTLINED")]

    def filtered(self):
        items = list(PRODUCTS)
        if self.category != "all":
            items = [p for p in items if p["category"] == self.category]
        q = self.query.lower().strip()
        if q:
            names = {c["id"]: c["name"].lower() for c in CATEGORIES}
            items = [p for p in items if q in p["name"].lower() or q in p.get("desc", "").lower()
                     or q in names.get(p["category"], "") or any(q in COLOR_INFO[c][0].lower() for c in p["colors"])]
        if self.sort == "cheap":
            items.sort(key=lambda p: p["price"])
        elif self.sort == "expensive":
            items.sort(key=lambda p: -p["price"])
        elif self.sort == "new":
            items.sort(key=lambda p: "new" not in p["tags"])
        elif self.sort == "sale":
            items.sort(key=lambda p: -discount_percent(p))
        else:
            items.sort(key=lambda p: ("hit" not in p["tags"], p.get("sort", 100)))
        return items

    def catalog(self):
        holder = ft.Container(self.product_grid(self.filtered()))
        count = ft.Text("", size=13, color=C.SUB)
        chips_row = ft.Row(scroll=ft.ScrollMode.HIDDEN, spacing=8)
        sort_label = ft.Text("", size=13, weight=ft.FontWeight.W_700, color=C.TEXT)

        def paint():
            items = self.filtered()
            count.value = f"{len(items)} маҳсулот"
            sort_label.value = dict((k, n) for k, n, _ in self.SORTS).get(self.sort, "Маъмул")
            chips_row.controls = [chip(c["name"], self.category == c["id"], lambda e, cid=c["id"]: set_cat(cid))
                                  for c in CATEGORIES]
            return items

        def update_results(animate=False):
            items = paint()
            holder.content = self.product_grid(items, animate=animate)
            try:
                self.page.update()
            except Exception:
                pass
            if animate:
                self.play_enter()

        def set_cat(cid):
            self.category = cid
            update_results(True)

        def on_search(e):
            self.query = e.control.value or ""
            update_results(False)

        def open_sort(e):
            def pick(k):
                self.sort = k
                self.page.close(sheet)
                update_results(True)

            sheet = ft.BottomSheet(ft.Container(ft.Column(
                [ft.Container(width=40, height=4, border_radius=2, bgcolor=C.BORDER),
                 ft.Text("Тартиб додан", size=18, weight=ft.FontWeight.W_800, color=C.TEXT)]
                + [ft.Container(ft.Row([
                    ft.Icon(icon(ic), color=C.PRIMARY if self.sort == k else C.SUB),
                    ft.Text(n, size=15, color=C.TEXT, weight=ft.FontWeight.W_700 if self.sort == k else None,
                            expand=True),
                    ft.Icon(IC.CHECK_ROUNDED, color=C.PRIMARY) if self.sort == k else ft.Container(),
                ], spacing=14), padding=ft.padding.symmetric(horizontal=12, vertical=14), border_radius=12,
                    bgcolor=C.PRIMARY_SOFT if self.sort == k else None, on_click=lambda ev, k=k: pick(k), ink=True)
                   for k, n, ic in self.SORTS],
                tight=True, spacing=6, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
                padding=ft.padding.only(left=20, right=20, top=12, bottom=28), bgcolor=C.SURFACE),
                bgcolor=C.SURFACE, show_drag_handle=False)
            self.page.open(sheet)

        paint()
        search = ft.TextField(
            value=self.query, hint_text="Ҷустуҷӯи либос, ранг, категория…", prefix_icon=IC.SEARCH_ROUNDED,
            border_radius=8, border_color=C.BORDER, focused_border_color=C.PRIMARY, filled=True,
            fill_color=C.SURFACE, content_padding=ft.padding.symmetric(horizontal=16, vertical=14), text_size=15,
            color=C.TEXT, autofocus=self.focus_search, on_change=on_search, on_submit=on_search, expand=True,
        )
        self.focus_search = False
        sort_btn = ft.Container(
            ft.Row([ft.Icon(IC.TUNE_ROUNDED, size=18, color=C.TEXT), sort_label], spacing=6, tight=True),
            padding=ft.padding.symmetric(horizontal=14, vertical=10), border_radius=12, bgcolor=C.SURFACE,
            on_click=open_sort, ink=True, shadow=shadow(0.3))
        return self.wrap(
            self.top_bar("Каталог"),
            ft.Row([search]),
            chips_row,
            ft.Row([count, sort_btn], alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                   vertical_alignment=ft.CrossAxisAlignment.CENTER),
            holder,
            spacing=16,
        )

    # -------------------------------------------------------------- favorites
    def favorites(self):
        items = [BY_ID[i] for i in self.store.favorites if i in BY_ID]
        if not items:
            body = self.empty(IC.FAVORITE_BORDER_ROUNDED, "Ҳоло холӣ аст",
                              "Либосҳои писандидаро бо ♡ қайд кунед — онҳо дар ин ҷо нигоҳ дошта мешаванд.",
                              "Ба каталог", lambda e: self.go("/catalog"))
        else:
            body = self.product_grid(items)
        return self.wrap(self.top_bar("Дӯстдоштаҳо"), body)

    @staticmethod
    def _delivery_short():
        z = config.zone_for(config.CITIES[0]) if config.CITIES else None
        return f"{z['name']} — {money(z['fee'])}" if z and z["fee"] else "Дар тамоми Тоҷикистон"

    @staticmethod
    def _delivery_long():
        z = config.zone_for(config.CITIES[0]) if config.CITIES else None
        if not z:
            return "Расонидан дар тамоми Тоҷикистон"
        txt = f"Расонидан дар {z['name']} — {money(z['fee'])}"
        return txt + (f", аз {money(z['free_from'])} ройгон" if z["free_from"] else "")

    # ---------------------------------------------------------------- product
    def product_view(self, pid):
        p = BY_ID[pid]
        sel = {"color": p["colors"][0], "size": p["sizes"][0] if len(p["sizes"]) == 1 else None, "qty": 1}
        stock = {}  # "ранг|андоза" -> миқдор дар анбор (аз сервер)
        stock_hint = ft.Text("", size=12, color=C.SUB, visible=False)

        def left(c, z):
            """Чанд дона боз илова кардан мумкин аст (анбор ва ҳадди 5 дона)."""
            have = self.store.qty_in_cart(p["id"], c, z)
            cap = config.MAX_QTY if not stock else min(config.MAX_QTY, stock.get(f"{c}|{z}", 0))
            return max(0, cap - have)
        img_h = 460 if self.wide else min(420, max(320, self.width * 0.95))

        def image(c):
            return ft.Container(key=f"img-{c}", expand=True, bgcolor=C.SURFACE_2,
                                image=ft.DecorationImage(src=image_for(p, c), fit=ft.ImageFit.COVER))

        img_switch = ft.AnimatedSwitcher(image(sel["color"]), transition=ft.AnimatedSwitcherTransition.FADE,
                                         duration=350, switch_in_curve=EASE, switch_out_curve=EASE)
        color_name = ft.Text(COLOR_INFO[sel["color"]][0], size=13, color=C.SUB)
        colors_row = ft.Row(spacing=12, wrap=True)
        sizes_row = ft.Row(spacing=8, wrap=True, run_spacing=8)
        qty_text = self.counter(1, 16)
        size_hint = ft.Text("Аввал андозаро интихоб кунед", size=12, color=C.DANGER, visible=False)

        def build_colors():
            colors_row.controls = [ft.Container(
                ft.Container(bgcolor=COLOR_INFO[c][1], border_radius=12, border=ft.border.all(1, C.BORDER)),
                width=42, height=42, border_radius=21, padding=4, animate=FAST,
                border=ft.border.all(2, C.PRIMARY if c == sel["color"] else C.BORDER),
                on_click=lambda e, c=c: pick_color(c), tooltip=COLOR_INFO[c][0],
            ) for c in p["colors"]]

        def sold_out(z):
            return bool(stock) and stock.get(f"{sel['color']}|{z}", 0) <= 0

        def build_sizes():
            if sel["size"] and sold_out(sel["size"]):
                sel["size"] = None
            sizes_row.controls = [ft.Container(
                ft.Text(s, size=14, weight=ft.FontWeight.W_700,
                        color=C.ON_PRIMARY if s == sel["size"] else (C.MUTED if sold_out(s) else C.TEXT),
                        style=ft.TextStyle(decoration=ft.TextDecoration.LINE_THROUGH) if sold_out(s) else None),
                width=max(54, 16 + 11 * len(s)),  # тугмаи хурд (на дар тамоми паҳно)
                scale=1.06 if s == sel["size"] else 1, animate_scale=SPRING,
                bgcolor=C.PRIMARY if s == sel["size"] else C.SURFACE, height=46,
                border=ft.border.all(1.2, C.PRIMARY if s == sel["size"] else C.BORDER), border_radius=12,
                alignment=ft.alignment.center, animate=FAST,
                on_click=None if sold_out(s) else (lambda e, s=s: pick_size(s)), ink=not sold_out(s),
                tooltip="Тамом шуд" if sold_out(s) else None, opacity=0.45 if sold_out(s) else 1,
            ) for s in p["sizes"]]
            upd_stock_hint()

        def upd_stock_hint():
            if not stock:
                stock_hint.visible = False
                return
            if all(sold_out(z) for z in p["sizes"]):
                stock_hint.value, stock_hint.color = "Ин ранг ҳоло тамом шуд", C.DANGER
            elif sel["size"]:
                n = stock.get(f"{sel['color']}|{sel['size']}", 0)
                stock_hint.value = f"Дар анбор кам монд: {n} дона" if n <= 3 else "Дар анбор ҳаст"
                stock_hint.color = C.ACCENT if n <= 3 else C.SUB
            else:
                stock_hint.value, stock_hint.color = "Хатзада — тамом шуд", C.SUB
            stock_hint.visible = True
            sel["qty"] = max(1, min(sel["qty"], max(1, left(sel["color"], sel["size"])) if sel["size"] else sel["qty"]))
            self.set_counter(qty_text, sel["qty"])

        def upd():
            try:
                self.page.update()
            except Exception:
                pass

        def pick_color(c):
            sel["color"] = c
            img_switch.content = image(c)
            color_name.value = COLOR_INFO[c][0]
            build_colors()
            build_sizes()
            upd()

        def pick_size(s):
            sel["size"] = s
            size_hint.visible = False
            build_sizes()
            upd()

        def change_qty(dlt):
            cap = left(sel["color"], sel["size"]) if sel["size"] else config.MAX_QTY
            if dlt > 0 and sel["qty"] >= max(1, cap):
                self.toast(f"Ҳадди аксар {config.MAX_QTY} дона аз як маҳсулот" if cap >= sel["qty"] or not stock
                           else f"Дар анбор ҳамагӣ {stock.get(sel['color'] + '|' + sel['size'], 0)} дона", C.DANGER)
                return
            sel["qty"] = max(1, min(max(1, cap), sel["qty"] + dlt))
            self.set_counter(qty_text, sel["qty"])
            upd()

        def load_stock():
            try:
                got = self.cloud.variants(p["id"]) if self.cloud.enabled else {}
            except Exception:  # noqa: BLE001
                return
            if got:
                stock.clear()
                stock.update(got)
                build_sizes()
                upd()

        def ensure_size():
            if sel["size"]:
                return True
            size_hint.visible = True
            upd()
            self.toast("Аввал андозаро интихоб кунед", C.DANGER)
            return False

        add_label = ft.Text("Ба сабад", color=C.ON_PRIMARY, size=15, weight=ft.FontWeight.W_800)
        add_icon = ft.Icon(IC.SHOPPING_BAG_OUTLINED, color=C.ON_PRIMARY, size=20)
        add_btn = ft.Container(ft.Row([add_icon, add_label], alignment=ft.MainAxisAlignment.CENTER, spacing=10),
                               bgcolor=C.PRIMARY, height=56, border_radius=8, expand=True, animate=NORMAL, ink=True)

        def can_add():
            if not ensure_size():
                return False
            if left(sel["color"], sel["size"]) <= 0:
                self.toast(f"Дар сабад аллакай ҳадди аксар ({config.MAX_QTY} дона) ё ҳамаи бақия ҳаст", C.DANGER)
                return False
            return True

        def add(e):
            if not can_add():
                return
            self.store.add_to_cart(p["id"], sel["color"], sel["size"], min(sel["qty"], left(sel["color"], sel["size"])))
            self.dirty = True
            self.update_nav(self.shell_tab or "/")
            add_label.value, add_icon.name, add_btn.bgcolor = "Илова шуд", IC.CHECK_ROUNDED, C.SUCCESS
            upd()
            self.bump_badge()

            async def restore():
                await asyncio.sleep(1.4)
                add_label.value, add_icon.name, add_btn.bgcolor = "Ба сабад", IC.SHOPPING_BAG_OUTLINED, C.PRIMARY
                upd()

            self.run_async(restore)

        add_btn.on_click = add

        def buy_now(e):
            if not ensure_size():
                return
            if left(sel["color"], sel["size"]) > 0:
                self.store.add_to_cart(p["id"], sel["color"], sel["size"],
                                       min(sel["qty"], left(sel["color"], sel["size"])))
            self.dirty = True
            self.go_checkout()

        def ask(e):
            msg = (f"Салом! Ман ба {p['name']} ({COLOR_INFO[sel['color']][0]}"
                   f"{', ' + sel['size'] if sel['size'] else ''}) — {money(p['price'])} шавқ дорам.")
            self.open_url(f"https://wa.me/{config.WHATSAPP}?text={urllib.parse.quote(msg)}")

        build_colors()
        build_sizes()
        self.bg(load_stock)
        cat = next((c["name"] for c in CATEGORIES if c["id"] == p["category"]), "")
        d = discount_percent(p)

        header = ft.Row([
            circle_button(IC.ARROW_BACK_ROUNDED, self.back, 44, tooltip="Бозгашт"),
            ft.Text(cat, size=14, weight=ft.FontWeight.W_700, color=C.SUB, expand=True,
                    text_align=ft.TextAlign.CENTER),
            self.fav_button(p, 44),
        ])
        gallery = ft.Container(
            img_switch, height=img_h, border_radius=12, clip_behavior=ft.ClipBehavior.ANTI_ALIAS,
            bgcolor=C.SURFACE_2,
        )

        stepper = ft.Container(ft.Row([
            ft.IconButton(IC.REMOVE_ROUNDED, icon_size=18, icon_color=C.TEXT, on_click=lambda e: change_qty(-1)),
            qty_text,
            ft.IconButton(IC.ADD_ROUNDED, icon_size=18, icon_color=C.TEXT, on_click=lambda e: change_qty(1)),
        ], tight=True, spacing=0), bgcolor=C.SURFACE_2, border_radius=8, height=56,
            padding=ft.padding.symmetric(horizontal=4))

        info = ft.Column([
            self.enter(ft.Column([
                ft.Row([label(cat), badge(f"−{d}%", C.DANGER_FILL, C.TEXT) if d else ft.Container()],
                       alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                ft.Text(p["name"], size=30, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF,
                        style=ft.TextStyle(height=1.1, letter_spacing=-0.3)),
                self.price_row(p, 22),
            ], spacing=6), 0),
            self.enter(ft.Column([
                ft.Row([text("Ранг", 15, ft.FontWeight.W_800), color_name], spacing=8),
                colors_row,
            ], spacing=10), 1),
            self.enter(ft.Column([
                ft.Row([text("Андоза", 15, ft.FontWeight.W_800),
                        ft.Container(ft.Row([ft.Icon(IC.STRAIGHTEN_ROUNDED, size=16, color=C.PRIMARY),
                                             ft.Text("Ҷадвали андозаҳо", size=13, color=C.PRIMARY,
                                                     weight=ft.FontWeight.W_700)], spacing=4, tight=True),
                                     on_click=lambda e: self.size_guide(p), padding=6, border_radius=10, ink=True)],
                       alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                sizes_row, size_hint, stock_hint,
            ], spacing=10), 2),
            self.enter(ft.Column([
                text("Тавсиф", 15, ft.FontWeight.W_800),
                ft.Text(p.get("desc") or "—", size=14, color=C.SUB),
            ], spacing=6), 3),
            self.enter(card(ft.Column([
                self._perk(IC.LOCAL_SHIPPING_OUTLINED, self._delivery_long()),
                self._perk(IC.CACHED_ROUNDED, "Иваз ё баргардонидан дар давоми 14 рӯз"),
                self._perk(IC.VERIFIED_OUTLINED, "Пардохт ҳангоми гирифтан — бе пешпардохт"),
            ], spacing=12), padding=16), 4),
            ghost_button("Ҳозир харидан", buy_now, IC.BOLT_ROUNDED),
        ] + ([soft_button("Пурсидан дар WhatsApp", ask, IC.CHAT_OUTLINED)] if filled(config.WHATSAPP) else []),
            spacing=22)

        side = max(18, (self.width - MAX_WIDTH) / 2)
        related = [x for x in PRODUCTS if x["category"] == p["category"] and x["id"] != p["id"]][:4]
        extra = [self.section("Шояд писанд ояд"), self.product_grid(related, animate=False)] if related else []
        if self.wide:
            main = ft.Container(ft.Column([
                header,
                ft.Row([ft.Container(gallery, expand=1), ft.Container(info, expand=1)], spacing=36,
                       vertical_alignment=ft.CrossAxisAlignment.START),
                *extra], spacing=20), padding=ft.padding.only(left=side, right=side, top=12, bottom=40))
        else:
            main = ft.Container(ft.Column([header, gallery, info, *extra], spacing=20),
                                padding=ft.padding.only(left=16, right=16, top=10, bottom=40))

        bottom = ft.Container(
            ft.Row([stepper, add_btn], spacing=12),
            bgcolor=C.SURFACE, padding=ft.padding.only(left=18 + (side - 18 if self.wide else 0),
                                                       right=18 + (side - 18 if self.wide else 0), top=14, bottom=16),
            shadow=[ft.BoxShadow(blur_radius=20, color=C.SHADOW, offset=ft.Offset(0, -4))],
            border_radius=ft.border_radius.only(top_left=26, top_right=26),
        )
        return ft.View(
            route=f"/product/{pid}", bgcolor=C.BG, padding=0,
            controls=[ft.SafeArea(ft.Column([
                ft.Column([main], scroll=ft.ScrollMode.AUTO, expand=True),
                bottom,
            ], spacing=0, expand=True), expand=True)],
        )

    def _perk(self, ic, txt):
        return ft.Row([ft.Icon(ic, color=C.PRIMARY, size=20), ft.Text(txt, size=13, color=C.TEXT, expand=True)],
                      spacing=12)

    def size_guide(self, p):
        if p["category"] == "pants":
            head, rows = ["Андоза", "Камар (см)"], SIZE_GUIDE_PANTS
        elif p["category"] == "accessories":
            head, rows = ["Андоза", "Давраи сар"], [("One size", "54–60 см")]
        else:
            head, rows = ["Андоза", "Сина (см)", "RU"], SIZE_GUIDE_TOPS

        def cell(v, bold=False):
            return ft.Container(ft.Text(v, weight=ft.FontWeight.W_700 if bold else None, color=C.TEXT, size=14),
                                expand=1, padding=10)

        table = ft.Column([ft.Container(ft.Row([cell(h, True) for h in head]), bgcolor=C.SURFACE_2, border_radius=10)]
                          + [ft.Row([cell(v) for v in r]) for r in rows], spacing=2, tight=True)
        dlg = ft.AlertDialog(title=ft.Text("Ҷадвали андозаҳо", weight=ft.FontWeight.W_800, color=C.TEXT),
                             content=ft.Container(table, width=340),
                             actions=[ft.TextButton("Фаҳмо", on_click=lambda e: self.page.close(dlg))],
                             bgcolor=C.SURFACE)
        self.page.open(dlg)

    # ------------------------------------------------------------------- cart
    def cart(self):
        st = self.store
        if not st.cart:
            return self.wrap(self.top_bar("Сабад"), self.empty(
                IC.SHOPPING_BAG_OUTLINED, "Сабад холӣ аст", "Ба каталог гузаред ва либоси дилхоҳро интихоб кунед.",
                "Ба каталог", lambda e: self.go("/catalog")))

        items_col = ft.Column(spacing=12)
        subtotal_t, discount_t, delivery_t, total_t = (ft.Text("", size=14, color=C.TEXT, weight=ft.FontWeight.W_600)
                                                        for _ in range(4))
        total_t.size, total_t.weight = 22, ft.FontWeight.W_900
        discount_row = ft.Row([ft.Text("Тахфиф", color=C.SUB, size=14), discount_t],
                              alignment=ft.MainAxisAlignment.SPACE_BETWEEN)
        free_hint = ft.Text("", size=12, color=C.ACCENT)
        count_t = ft.Text("", color=C.SUB, size=14)

        home_city = st.profile.get("city") if st.profile.get("city") in config.CITIES else \
            (config.CITIES[0] if config.CITIES else "")

        def upd_summary():
            if st.promo_stale and self.cloud.logged_in:
                self.bg(recheck_promo)
            delivery = st.delivery_fee(home_city)
            subtotal_t.value = money(st.subtotal)
            discount_t.value = "−" + money(st.discount)
            discount_t.color = C.DANGER
            discount_row.visible = st.discount > 0
            delivery_t.value = "Ройгон" if delivery == 0 else money(delivery)
            total_t.value = money(st.total(home_city))
            ff = config.free_from(home_city)
            left = ff - (st.subtotal - st.discount)
            free_hint.visible = delivery > 0 and ff > 0 and left > 0
            free_hint.value = f"Боз {money(left)} — ва расонидан дар {home_city} ройгон мешавад"
            count_t.value = f"{st.cart_count} дона"
            self.update_nav("/cart")

        def recheck_promo():
            """Сабад иваз шуд → тахфифро сервер аз нав ҳисоб мекунад."""
            code = st.promo
            try:
                amount = self.cloud.check_promo(code, st.subtotal)
                st.set_promo(code, amount)
            except Exception as ex:  # noqa: BLE001
                if getattr(ex, "status", 1) == 0:
                    return
                st.set_promo("", 0)
                self.toast(promo_error_text(ex), C.DANGER)
            if code == st.promo or not st.promo:
                upd_summary()
                upd()

        def upd():
            try:
                self.page.update()
            except Exception:
                pass

        def make_row(item):
            p = BY_ID[item["pid"]]
            qty_t = self.counter(item["qty"], 15)
            line_t = ft.Text(money(p["price"] * item["qty"]), size=16, weight=ft.FontWeight.W_800, color=C.TEXT)

            def set_qty(dlt):
                if item not in st.cart:
                    return
                if dlt > 0 and item["qty"] >= config.MAX_QTY:
                    self.toast(f"Ҳадди аксар {config.MAX_QTY} дона аз як маҳсулот", C.DANGER)
                    return
                q = item["qty"] + dlt
                if q <= 0:
                    remove()
                    return
                st.set_qty(st.cart.index(item), q)
                self.set_counter(qty_t, item["qty"])
                line_t.value = money(p["price"] * item["qty"])
                upd_summary()
                upd()

            def remove(e=None):
                if item in st.cart:
                    st.remove(st.cart.index(item))
                if row in items_col.controls:
                    items_col.controls.remove(row)
                self.dirty = True
                upd_summary()
                upd()
                self.toast("Аз сабад хориҷ шуд")
                if not st.cart:
                    self.refresh()

            content = card(ft.Row([
                ft.Container(width=96, height=110, border_radius=12, bgcolor=C.SURFACE_2,
                             image=ft.DecorationImage(src=image_for(p, item["color"]), fit=ft.ImageFit.COVER),
                             on_click=lambda e: self.go(f"/product/{p['id']}")),
                ft.Column([
                    ft.Row([ft.Text(p["name"], size=15, weight=ft.FontWeight.W_800, color=C.TEXT, expand=True,
                                    max_lines=1, overflow=ft.TextOverflow.ELLIPSIS),
                            ft.Container(ft.Icon(IC.CLOSE_ROUNDED, size=18, color=C.SUB), on_click=remove,
                                         padding=4, border_radius=10, tooltip="Нест кардан")]),
                    ft.Row([ft.Container(width=12, height=12, border_radius=6, bgcolor=COLOR_INFO[item["color"]][1],
                                         border=ft.border.all(1, C.BORDER)),
                            ft.Text(f"{COLOR_INFO[item['color']][0]} · {item['size']}", size=12, color=C.SUB)],
                           spacing=6),
                    ft.Row([line_t, ft.Container(ft.Row([
                        ft.IconButton(IC.REMOVE_ROUNDED, icon_size=16, icon_color=C.TEXT, on_click=lambda e: set_qty(-1)),
                        qty_t,
                        ft.IconButton(IC.ADD_ROUNDED, icon_size=16, icon_color=C.TEXT, on_click=lambda e: set_qty(1)),
                    ], tight=True, spacing=0), bgcolor=C.SURFACE_2, border_radius=12, height=40)],
                        alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                ], spacing=6, expand=True),
            ], spacing=14, vertical_alignment=ft.CrossAxisAlignment.START), padding=12)

            row = ft.Dismissible(
                content=content, dismiss_direction=ft.DismissDirection.END_TO_START,
                background=ft.Container(), on_dismiss=remove,
                secondary_background=ft.Container(
                    ft.Row([ft.Icon(IC.DELETE_OUTLINE_ROUNDED, color=C.TEXT),
                            ft.Text("Нест кардан", color=C.TEXT, weight=ft.FontWeight.W_700)],
                           alignment=ft.MainAxisAlignment.END, spacing=8),
                    bgcolor=C.DANGER_FILL, border_radius=12, padding=ft.padding.only(right=24)),
            )
            return row

        for i, it in enumerate(list(st.cart)):
            items_col.controls.append(self.enter(make_row(it), i))

        promo_block = ft.Container()
        if self.cloud.enabled:
            promo_field = ft.TextField(
                value=st.promo, hint_text="Рамзи тахфиф", border_radius=8, border_color=C.BORDER, filled=True,
                fill_color=C.SURFACE, dense=True, expand=True, color=C.TEXT,
                capitalization=ft.TextCapitalization.CHARACTERS, prefix_icon=IC.LOCAL_OFFER_OUTLINED)

            def apply(e):
                code = (promo_field.value or "").strip().upper()
                if not code:
                    st.set_promo("", 0)
                    promo_field.error_text = None
                    upd_summary()
                    upd()
                    return
                if not self.cloud.logged_in:
                    self.toast("Барои рамзи тахфиф аввал ворид шавед")
                    self.require_login("/cart")
                    return

                def work():
                    try:
                        amount = self.cloud.check_promo(code, st.subtotal)
                    except Exception as ex:  # noqa: BLE001
                        promo_field.error_text = promo_error_text(ex)
                        upd()
                        return
                    st.set_promo(code, amount)
                    promo_field.error_text = None
                    upd_summary()
                    upd()
                    self.toast(f"Рамз қабул шуд: −{money(amount)}" if amount else "Рамз қабул шуд")

                self.bg(work)

            promo_field.on_submit = apply
            promo_block = ft.Row([promo_field, ft.Container(primary_button("Татбиқ", apply, height=48))], spacing=10)

        upd_summary()
        summary = card(ft.Column([
            ft.Row([ft.Text("Маҳсулот", color=C.SUB, size=14), subtotal_t], alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
            discount_row,
            ft.Row([ft.Text(f"Расонидан ({home_city})", color=C.SUB, size=14), delivery_t],
                   alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
            free_hint,
            ft.Divider(color=C.BORDER),
            ft.Row([ft.Text("Ҳамагӣ", size=16, weight=ft.FontWeight.W_800, color=C.TEXT), total_t],
                   alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
        ], spacing=10), padding=18)
        return self.wrap(
            ft.Row([title("Сабад", 28), count_t], alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                   vertical_alignment=ft.CrossAxisAlignment.CENTER),
            ft.Text("Барои нест кардан маҳсулотро ба чап кашед", size=12, color=C.SUB),
            items_col, promo_block, self.enter(summary, 3),
            ft.Text("Ҳадди аксар 5 дона аз ҳар маҳсулот. Нархи ниҳоиро сервер ҳангоми фармоиш тасдиқ мекунад.",
                    size=12, color=C.SUB),
            primary_button("Расмиятдарории фармоиш", lambda e: self.go_checkout(), IC.ARROW_FORWARD_ROUNDED),
            spacing=14,
        )

    # --------------------------------------------------------------- checkout
    def go_checkout(self):
        """Фармоиш танҳо пас аз ворид шудан."""
        if self.cloud.enabled and not self.cloud.logged_in:
            self.toast("Барои фармоиш аввал ворид шавед ё сабт шавед")
            self.require_login("/checkout")
            return
        self.go("/checkout")

    def login_wall(self, route, heading, text_):
        return self.sub_view(route, heading, self.wrap(self.empty(
            IC.LOCK_OUTLINE, "Аввал ворид шавед", text_, "Ворид шудан / Сабт шудан",
            lambda e: self.require_login(route)), top=4))

    def checkout_view(self):
        if self.cloud.enabled and not self.cloud.logged_in:
            return self.login_wall("/checkout", "Расмиятдарорӣ",
                                   "Барои фармоиш ҳисоб лозим аст — ҳолати фармоиш ва таърихи он дар ҳамаи "
                                   "дастгоҳҳои шумо нигоҳ дошта мешавад.")
        st = self.store
        f = self.form
        for k in ("name", "phone", "city", "address"):
            f.setdefault(k, st.profile.get(k, "") or ((config.CITIES[0] if config.CITIES else "") if k == "city" else ""))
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

        name = field("Ному насаб", f["name"], setter("name"), IC.PERSON_OUTLINE_ROUNDED)
        phone = field("Рақами телефон", f["phone"], setter("phone"), IC.PHONE_OUTLINED, ft.KeyboardType.PHONE,
                      hint="+992 90 123 45 67")
        address = field("Суроға (кӯча, хона, ҳуҷра)", f["address"], setter("address"), IC.HOME_OUTLINED)
        comment = field("Шарҳ (ихтиёрӣ)", f["comment"], setter("comment"), IC.NOTES_ROUNDED, multiline=True,
                        hint="Масалан: пас аз соати 18:00 занг занед")
        total_t = ft.Text("", size=22, weight=ft.FontWeight.W_900, color=C.TEXT)
        delivery_t = ft.Text("", size=14, color=C.TEXT, weight=ft.FontWeight.W_600)

        def upd_totals():
            fee = st.delivery_fee(f["city"])
            delivery_t.value = "Ройгон" if fee == 0 else money(fee)
            total_t.value = money(st.total(f["city"]))

        def on_city(e):
            f["city"] = e.control.value or (config.CITIES[0] if config.CITIES else "")
            upd_totals()
            self.page.update()

        if f["city"] not in config.CITIES:
            f["city"] = "Душанбе"
        upd_totals()
        city = ft.Dropdown(label="Шаҳр", value=f["city"], options=[ft.dropdown.Option(c, c) for c in config.CITIES],
                           border_radius=8, border_color=C.BORDER, expand=True, on_change=on_city, text_size=15)

        pay_row = ft.Column(spacing=10)
        pay_icons = {"cash": IC.PAYMENTS_OUTLINED, "card": IC.CREDIT_CARD_ROUNDED,
                     "wallet": IC.ACCOUNT_BALANCE_WALLET_OUTLINED}

        def paint_pay():
            pay_row.controls = [ft.Container(
                ft.Row([
                    ft.Container(ft.Icon(pay_icons.get(k, IC.PAYMENTS_OUTLINED), color=C.PRIMARY, size=22), width=44,
                                 height=44, border_radius=12, bgcolor=C.PRIMARY_SOFT, alignment=ft.alignment.center),
                    ft.Text(v, size=14, weight=ft.FontWeight.W_700, color=C.TEXT, expand=True),
                    ft.Icon(IC.RADIO_BUTTON_CHECKED_ROUNDED if f["payment"] == k else IC.RADIO_BUTTON_UNCHECKED_ROUNDED,
                            color=C.PRIMARY if f["payment"] == k else C.SUB),
                ], spacing=12),
                padding=12, border_radius=12, bgcolor=C.SURFACE, animate=FAST,
                border=ft.border.all(1.6, C.PRIMARY if f["payment"] == k else C.BORDER),
                on_click=lambda e, k=k: choose(k), ink=True,
            ) for k, v in config.PAYMENT_METHODS]

        def choose(k):
            f["payment"] = k
            paint_pay()
            self.page.update()

        paint_pay()

        submit_btn = primary_button("Тасдиқи фармоиш", lambda e: submit(e), IC.CHECK_ROUNDED)
        submit_content = submit_btn.content
        self.submitting = False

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
                self.toast("Майдонҳои сурхро пур кунед", C.DANGER)
                return
            if self.submitting:
                return
            label_ = dict(config.PAYMENT_METHODS).get(f["payment"], "")
            customer = {
                "name": f["name"].strip(), "phone": f["phone"].strip(), "city": f["city"],
                "address": f["address"].strip(), "comment": f["comment"].strip(),
                "payment": "cash", "payment_label": label_,
            }
            # Як калиди махфӣ барои ин фармоиш: пахши такрорӣ ё такрори шабака фармоиши дукарата намесозад.
            sig = repr((customer, [(i["pid"], i["color"], i["size"], i["qty"]) for i in st.cart], st.promo))
            if f.get("sig") != sig:
                f["sig"], f["token"] = sig, None
            order = st.draft_order(customer, f.get("token"))
            f["token"] = order["token"]
            if not self.cloud.enabled:
                self.toast("Мағоза ҳоло ба сервер пайваст нест. Фармоиш фиристода нашуд.", C.DANGER)
                return
            self.submitting = True
            submit_btn.disabled = True
            submit_btn.content = ft.Row([ft.ProgressRing(width=18, height=18, stroke_width=2.4, color=C.ON_PRIMARY),
                                         ft.Text("Фиристода мешавад…", color=C.ON_PRIMARY, weight=ft.FontWeight.W_700)],
                                        alignment=ft.MainAxisAlignment.CENTER, spacing=10)
            self.page.update()
            try:
                if st.promo_stale:  # тахфиф барои сабади ҳозира
                    st.set_promo(st.promo, self.cloud.check_promo(st.promo, st.subtotal))
                    order = st.draft_order(customer, f.get("token"))
                self.cloud.submit_order(order)
            except Exception as err:  # noqa: BLE001
                if not isinstance(err, OrderError):
                    err = OrderError(promo_error_text(err) if st.promo else str(err))
                    st.set_promo("", 0)
                self.submitting = False
                submit_btn.disabled = False
                submit_btn.content = submit_content
                self.page.update()
                self.toast(str(err), C.DANGER)
                return
            self.submitting = False
            st.commit_order(order, customer)
            f["comment"], f["sig"], f["token"] = "", None, None
            self.dirty = True
            self.cloud.push_profile()
            self.go(f"/success/{order['number']}")

        def section(ic, head, *controls):
            return card(ft.Column([
                ft.Row([ft.Icon(ic, color=C.PRIMARY, size=20), serif(head, 20)], spacing=10),
                *controls,
            ], spacing=12), padding=16)

        thumbs = ft.Row([ft.Container(width=56, height=64, border_radius=12, bgcolor=C.SURFACE_2,
                                      image=ft.DecorationImage(src=image_for(BY_ID[i["pid"]], i["color"]),
                                                               fit=ft.ImageFit.COVER))
                         for i in st.cart[:8]], spacing=8, scroll=ft.ScrollMode.HIDDEN)
        body = self.wrap(
            self.enter(section(IC.SHOPPING_BAG_OUTLINED, f"Фармоиш · {st.cart_count} дона", thumbs,
                               ft.Row([ft.Text("Маҳсулот", color=C.SUB, size=14),
                                       ft.Text(money(st.subtotal), color=C.TEXT, size=14, weight=ft.FontWeight.W_600)],
                                      alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                               ft.Row([ft.Text("Тахфиф", color=C.SUB, size=14),
                                       ft.Text("−" + money(st.discount), color=C.DANGER, size=14)],
                                      alignment=ft.MainAxisAlignment.SPACE_BETWEEN, visible=st.discount > 0),
                               ft.Row([ft.Text("Расонидан", color=C.SUB, size=14), delivery_t],
                                      alignment=ft.MainAxisAlignment.SPACE_BETWEEN)), 0),
            self.enter(section(IC.PERSON_OUTLINE_ROUNDED, "Гиранда", name, phone), 1),
            self.enter(section(IC.LOCATION_ON_OUTLINED, "Расонидан", ft.Row([city]), address, comment), 2),
            self.enter(section(IC.PAYMENTS_OUTLINED, "Тарзи пардохт", pay_row), 3),
            ft.Row([ft.Icon(IC.VERIFIED_USER_OUTLINED, size=16, color=C.SUB),
                    ft.Text("Пас аз фармоиш менеҷери мо барои тасдиқ занг мезанад.", size=12, color=C.SUB,
                            expand=True)], spacing=8),
            self.login_hint("/checkout"),
            spacing=14, top=4,
        )
        bottom = ft.Row([
            ft.Column([ft.Text("Ҳамагӣ", size=12, color=C.SUB), total_t], spacing=0, tight=True),
            ft.Container(submit_btn, expand=True),
        ], spacing=16)
        return self.sub_view("/checkout", "Расмиятдарорӣ", body, bottom)

    def login_hint(self, after):
        if not self.cloud.enabled or self.cloud.logged_in:
            return ft.Container()
        return card(ft.Row([
            ft.Icon(IC.ACCOUNT_CIRCLE_OUTLINED, color=C.PRIMARY, size=28),
            ft.Text("Ворид шавед, то фармоишҳо дар ҳамаи дастгоҳҳо нигоҳ дошта шаванд.", size=13, color=C.TEXT,
                    expand=True),
            ft.TextButton("Ворид", on_click=lambda e: self.require_login(after), style=ft.ButtonStyle(color=C.PRIMARY)),
        ], spacing=10), padding=12)

    # ------------------------------------------------------------------ login
    def login_view(self):
        return self.auth.view()

    def info_page(self, slug):
        """Саҳифаҳои иттилоотӣ (махфият, шартҳо, расонидан, баргардонидан) аз база."""
        cache = getattr(self, "_pages", None)
        if cache is None:
            cache = self._pages = {}
        row = cache.get(slug) or DEFAULT_PAGES.get(slug)
        if slug not in cache and self.cloud.enabled and not getattr(self, f"_page_req_{slug}", False):
            setattr(self, f"_page_req_{slug}", True)

            def load():  # матни нав аз сервер — дар замина, экран интизор намешавад
                rows = remote.select("pages", "select=*&slug=eq." + urllib.parse.quote(slug))
                if rows:
                    cache[slug] = rows[0]
                    if self.page.route == f"/page/{slug}":
                        self.quiet_refresh()
            self.bg(load)
        if not row:
            return self.not_found()
        lg = i18n.lang()
        title_ = (row.get(f"title_{lg}") if lg != "tg" else "") or row.get("title", "")
        body_ = (row.get(f"body_{lg}") if lg != "tg" else "") or row.get("body", "")
        body = self.wrap(
            self.enter(card(ft.Column([
                ft.Text(title_, size=28, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF),
                ft.Text(body_, size=15, color=C.TEXT, selectable=True, style=ft.TextStyle(height=1.5)),
            ], spacing=14), padding=20), 0),
            top=8,
        )
        return self.sub_view(f"/page/{slug}", title_, body)

    async def _poll_google(self, dlg):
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
                self.toast(ex.message, C.DANGER)
                return
            except Exception:  # noqa: BLE001
                continue
            if ok:
                self._close(dlg)
                self.after_sign_in()
                return
        self._close(dlg)
        self.toast("Вақт гузашт — аз нав кӯшиш кунед", C.DANGER)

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
        sent = bool(order.get("synced"))

        def wa(e):
            self.open_url(f"https://wa.me/{config.WHATSAPP}?text={urllib.parse.quote(msg)}")

        def tg(e):
            try:
                self.page.set_clipboard(msg)
                self.toast("Матни фармоиш нусха шуд — дар Telegram гузоред")
            except Exception:
                pass
            self.open_url(f"https://t.me/{config.TELEGRAM}")

        info = ("Фармоиш дар мағоза сабт шуд. Менеҷер ба зудӣ барои тасдиқ занг мезанад."
                if sent else "Ин фармоиш ба мағоза нарасидааст. Лутфан ба мо занг занед.")
        buttons = []
        if filled(config.WHATSAPP):
            buttons.append(soft_button("Нусха ба WhatsApp", wa, IC.CHAT_ROUNDED))
        if filled(config.TELEGRAM):
            buttons.append(ghost_button("Нусха ба Telegram", tg, IC.SEND_ROUNDED))
        body = self.wrap(
            ft.Container(height=12),
            ft.Container(self.enter(ft.Container(ft.Icon(IC.CHECK_ROUNDED, color=C.ON_PRIMARY, size=58), width=120,
                                                 height=120, border_radius=60, bgcolor=C.PRIMARY,
                                                 alignment=ft.alignment.center,
                                                 shadow=[ft.BoxShadow(blur_radius=30, color=C.SHADOW,
                                                                      offset=ft.Offset(0, 14))]), kind="scale"),
                         alignment=ft.alignment.center),
            self.enter(ft.Text("Ташаккур! Фармоиш қабул шуд", size=24, weight=ft.FontWeight.W_900, color=C.TEXT,
                               text_align=ft.TextAlign.CENTER), 1),
            self.enter(ft.Container(ft.Text(f"№ {order['number']}", size=17, weight=ft.FontWeight.W_800,
                                            color=C.PRIMARY), bgcolor=C.PRIMARY_SOFT, border_radius=12,
                                    padding=ft.padding.symmetric(horizontal=18, vertical=10),
                                    alignment=ft.alignment.center), 2),
            ft.Text(info, size=14, color=C.SUB, text_align=ft.TextAlign.CENTER),
            self.enter(card(ft.Column([
                self._sum_row("Маҳсулот", f"{sum(i['qty'] for i in order['items'])} дона"),
                self._sum_row("Расонидан", "Ройгон" if order["delivery"] == 0 else money(order["delivery"])),
                self._sum_row("Пардохт", order["customer"].get("payment_label", "")),
                ft.Divider(color=C.BORDER),
                self._sum_row("Ҳамагӣ", money(order["total"]), big=True),
            ], spacing=10), padding=18), 3),
            primary_button("Пайгирии фармоиш", lambda e: self.go("/orders"), IC.LOCAL_SHIPPING_OUTLINED),
            *buttons,
            ft.TextButton("Идомаи харид", on_click=lambda e: self.go("/"), style=ft.ButtonStyle(color=C.SUB)),
            spacing=14,
        )
        return self.sub_view(f"/success/{number}", "Тайёр", body)

    def _sum_row(self, lbl, value, big=False):
        return ft.Row([
            ft.Text(lbl, size=16 if big else 14, color=C.TEXT if big else C.SUB,
                    weight=ft.FontWeight.W_800 if big else None),
            ft.Text(value, size=20 if big else 14, color=C.TEXT,
                    weight=ft.FontWeight.W_900 if big else ft.FontWeight.W_600),
        ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN)

    # ----------------------------------------------------------------- orders
    def orders_view(self):
        st = self.store
        if self.cloud.enabled and not self.cloud.logged_in:
            return self.login_wall("/orders", "Фармоишҳои ман",
                                   "Фармоишҳо ба ҳисоби шумо баста шудаанд. Ворид шавед, то онҳо ва ҳолаташонро бинед.")
        if time.time() - self._status_checked > 6 and self.cloud.enabled:
            self._status_checked = time.time()

            def check():
                if self.cloud.fetch_statuses() and self.page.route == "/orders":
                    self.quiet_refresh()
            self.bg(check)
        if not st.orders:
            body = self.wrap(self.empty(IC.RECEIPT_LONG_OUTLINED, "Ҳоло фармоиш нест",
                                        "Пас аз харид фармоишҳои шумо ва ҳолати онҳо дар ин ҷо нишон дода мешаванд.",
                                        "Ба каталог", lambda e: self.go("/catalog")))
            return self.sub_view("/orders", "Фармоишҳои ман", body)

        steps = CUSTOMER_STEPS
        step_codes = [("new",), ("confirmed", "processing", "packed"), ("shipped",), ("delivered",)]

        def step_time(o, j):
            got = o.get("steps") or {}
            return next((got[c] for c in step_codes[j] if got.get(c)), "")

        def details(o):
            status = o.get("status") or steps[0]
            stopped = status in ("Бекор шуд", "Баргардонида шуд")
            cur = step_index(status)
            line = []
            for j, name in enumerate(steps):
                done = j <= cur and not stopped
                line.append(ft.Row([
                    ft.Container(ft.Icon(IC.CHECK_ROUNDED, size=12, color=C.ON_PRIMARY) if done else None,
                                 width=20, height=20, border_radius=10, alignment=ft.alignment.center,
                                 bgcolor=C.PRIMARY if done else None,
                                 border=None if done else ft.border.all(1, C.BORDER)),
                    ft.Text(name, size=13, color=C.TEXT if done else C.MUTED, expand=True,
                            weight=ft.FontWeight.W_600 if j == cur and not stopped else None),
                    ft.Text(step_time(o, j), size=12, color=C.SUB, data="no-i18n"),
                ], spacing=10))
            if stopped:
                line.append(ft.Text(status, size=13, color=C.DANGER, weight=ft.FontWeight.W_700))

            def copy_id(e):
                try:
                    self.page.set_clipboard(o["number"])
                    self.toast("Рақами фармоиш нусха шуд")
                except Exception:  # noqa: BLE001
                    pass

            dlg = ft.AlertDialog(
                title=ft.Row([ft.Text(f"№ {o['number']}", weight=ft.FontWeight.W_800, color=C.TEXT, expand=True,
                                      selectable=True, data="no-i18n"),
                              ft.IconButton(IC.CONTENT_COPY_ROUNDED, icon_color=C.PRIMARY, icon_size=18,
                                            tooltip="Нусха", on_click=copy_id)]),
                content=ft.Container(ft.Column([
                    ft.Column(line, spacing=10), hairline_div(),
                    ft.Text(order_text(o), size=13, selectable=True, color=C.TEXT),
                ], spacing=14, tight=True), width=360),
                actions=([ft.TextButton("WhatsApp", on_click=lambda e: self.open_url(
                    f"https://wa.me/{config.WHATSAPP}?text={urllib.parse.quote(order_text(o))}"))]
                    if filled(config.WHATSAPP) else []) + [ft.TextButton("Пӯшидан", on_click=lambda e: self.page.close(dlg))],
                bgcolor=C.SURFACE, scrollable=True,
            )
            self.page.open(dlg)

        rows = []
        for i, o in enumerate(st.orders):
            status = o.get("status") or steps[0]
            cancelled = status in ("Бекор шуд", "Баргардонида шуд")
            idx = step_index(status)
            first = o["items"][0] if o.get("items") else None
            thumb = ft.Container(width=60, height=68, border_radius=12, bgcolor=C.SURFACE_2)
            fpid = (first or {}).get("pid") or (first or {}).get("product_id")
            if fpid in BY_ID:
                thumb.image = ft.DecorationImage(src=image_for(BY_ID[fpid], first.get("color")),
                                                 fit=ft.ImageFit.COVER)
            progress = ft.Row([ft.Container(height=6, border_radius=3, expand=1,
                                            bgcolor=(C.DANGER if cancelled else C.PRIMARY) if (j <= idx or cancelled)
                                            else C.SURFACE_2) for j in range(len(steps))], spacing=4)
            rows.append(self.enter(card(ft.Column([
                ft.Row([thumb, ft.Column([
                    ft.Row([ft.Text(f"№ {o['number']}", weight=ft.FontWeight.W_800, color=C.TEXT, expand=True),
                            ft.Text(money(o.get("total", 0)), weight=ft.FontWeight.W_800, color=C.TEXT)]),
                    ft.Text(f"{o.get('date', '')} · {sum(x.get('qty', 0) for x in o.get('items', []))} дона",
                            size=12, color=C.SUB),
                    ft.Text(("Ба мағоза нарасид — лутфан занг занед" if not o.get("synced") and self.cloud.enabled else status),
                            size=13, weight=ft.FontWeight.W_700, color=C.DANGER if cancelled else C.PRIMARY),
                ], spacing=3, expand=True)], spacing=12),
                progress,
                ft.Row([ft.Column([
                    ft.Text(s, size=10, color=C.PRIMARY if (j == idx and not cancelled) else C.SUB,
                            text_align=ft.TextAlign.CENTER, max_lines=1,
                            weight=ft.FontWeight.W_600 if j == idx else None),
                    ft.Text(step_time(o, j), size=9, color=C.MUTED, text_align=ft.TextAlign.CENTER, max_lines=1,
                            data="no-i18n", visible=bool(step_time(o, j))),
                ], spacing=1, expand=1, horizontal_alignment=ft.CrossAxisAlignment.CENTER)
                    for j, s in enumerate(steps)]),
            ], spacing=10), padding=14, on_click=lambda e, o=o: details(o), ink=True), i))
        return self.sub_view("/orders", "Фармоишҳои ман", self.wrap(*rows, spacing=12, top=4))

    # ---------------------------------------------------------------- profile
    def profile(self):
        st = self.store
        if self.cloud.logged_in and time.time() - getattr(self, "_unread_t", 0) > 30:
            self._unread_t = time.time()

            def check_unread():
                if self.chat.refresh_unread() and self.shell_tab == "/profile":
                    self.dirty = True
                    self.quiet_refresh()
            self.bg(check_unread)
        prof = st.profile
        name_ = prof.get("name") or (self.cloud.session.get("name") if self.cloud.logged_in else "") or ""
        initials = "".join(w[0] for w in name_.split()[:2]).upper() or None

        def edit(e):
            n = field("Ному насаб", prof.get("name", ""), icon=IC.PERSON_OUTLINE_ROUNDED)
            ph = field("Телефон", prof.get("phone", ""), icon=IC.PHONE_OUTLINED, keyboard=ft.KeyboardType.PHONE)
            ad = field("Суроға", prof.get("address", ""), icon=IC.HOME_OUTLINED)

            def save(ev):
                prof.update({"name": n.value or "", "phone": ph.value or "", "address": ad.value or ""})
                st.save_all()
                self.bg(self.cloud.push_profile)
                self.page.close(dlg)
                self.dirty = True
                self.toast("Маълумот нигоҳ дошта шуд")
                self.refresh()

            dlg = ft.AlertDialog(
                title=ft.Text("Маълумоти ман", weight=ft.FontWeight.W_800, color=C.TEXT),
                content=ft.Container(ft.Column([n, ph, ad], tight=True, spacing=12), width=360),
                actions=[ft.TextButton("Бекор", on_click=lambda ev: self.page.close(dlg)),
                         ft.FilledButton("Нигоҳ доштан", on_click=save,
                                         style=ft.ButtonStyle(bgcolor=C.PRIMARY, color=C.ON_PRIMARY))],
                bgcolor=C.SURFACE,
            )
            self.page.open(dlg)

        def about(e):
            lines = [x for x in [f"📍 {config.ADDRESS}" if filled(config.ADDRESS) else "",
                                 f"🕘 {config.WORK_HOURS}" if filled(config.WORK_HOURS) else "",
                                 f"📞 {config.PHONE}" if filled(config.PHONE) else ""] if x]
            dlg = ft.AlertDialog(
                title=ft.Row([ft.Image(src="logo_light.png", width=30, height=30),
                              ft.Text(config.BRAND, weight=ft.FontWeight.W_900, color=C.TEXT)], spacing=10),
                content=ft.Container(ft.Column([ft.Text(config.ABOUT_TEXT, size=14, color=C.TEXT)]
                                               + ([ft.Text("\n".join(lines), size=13, color=C.SUB)] if lines else [])
                                               + [ft.Text("Версия 2.5", size=12, color=C.SUB)],
                                               tight=True, spacing=12), width=360),
                actions=[ft.TextButton("Пӯшидан", on_click=lambda ev: self.page.close(dlg))], bgcolor=C.SURFACE)
            self.page.open(dlg)

        def reset(e):
            def yes(ev):
                st.reset()
                self.page.close(dlg)
                self.dirty = True
                self.toast("Маълумоти ин дастгоҳ тоза шуд")
                self.refresh()

            dlg = ft.AlertDialog(
                title=ft.Text("Тоза кардан?", color=C.TEXT),
                content=ft.Text("Сабад, дӯстдоштаҳо ва таърихи фармоишҳо дар ин дастгоҳ нест мешаванд.", color=C.TEXT),
                actions=[ft.TextButton("Не", on_click=lambda ev: self.page.close(dlg)),
                         ft.TextButton("Ҳа, тоза кун", on_click=yes, style=ft.ButtonStyle(color=C.DANGER))],
                bgcolor=C.SURFACE)
            self.page.open(dlg)

        def logout(e):
            self.sign_out()

        def row(ic, lbl, on_click=None, sub=None, color=None, trailing=None):
            color = color or C.TEXT
            return ft.Container(ft.Row([
                ft.Container(ft.Icon(ic, color=C.PRIMARY if color == C.TEXT else C.TEXT, size=20), width=42, height=42,
                             border_radius=8, bgcolor=C.ACCENT_SOFT if color == C.TEXT else C.DANGER_FILL,
                             alignment=ft.alignment.center),
                ft.Column([ft.Text(lbl, size=15, weight=ft.FontWeight.W_600, color=color)]
                          + ([ft.Text(sub, size=12, color=C.SUB)] if sub else []), spacing=1, expand=True),
                trailing or ft.Icon(IC.CHEVRON_RIGHT_ROUNDED, color=C.SUB),
            ], spacing=14), padding=ft.padding.symmetric(horizontal=12, vertical=10), on_click=on_click,
                ink=on_click is not None, border_radius=12)

        def group(heading, rows_, i):
            rows_ = [r for r in rows_ if r is not None]
            if not rows_:
                return ft.Container()
            return self.enter(ft.Column(([label(heading)] if heading else [])
                                        + [card(ft.Column(rows_, spacing=2), padding=6)], spacing=10), i)

        header = ft.Container(
            border_radius=12, padding=22, border=hairline(C.BORDER_FOCUS),
            gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right,
                                       colors=HERO_GRADIENTS[0]),
            content=ft.Row([
                ft.Container(ft.Text(initials, size=26, weight=ft.FontWeight.W_600, color=C.ON_PRIMARY,
                                     font_family=SERIF) if initials
                             else ft.Icon(IC.PERSON_ROUNDED, color=C.ON_PRIMARY, size=30),
                             width=64, height=64, border_radius=12, bgcolor=C.PRIMARY, alignment=ft.alignment.center),
                ft.Column([
                    ft.Text(name_ or "Меҳмон", size=24, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF),
                    ft.Text((self.cloud.session.get("email") if self.cloud.logged_in else "")
                            or prof.get("phone") or "Барои харид ворид шавед ё маълумотро пур кунед",
                            size=12, color=C.SUB, max_lines=2, overflow=ft.TextOverflow.ELLIPSIS),
                ], spacing=3, expand=True),
                ft.Container(ft.Icon(IC.EDIT_OUTLINED, color=C.PRIMARY, size=20), width=40, height=40,
                             border_radius=8, border=hairline(C.BORDER_FOCUS), alignment=ft.alignment.center, on_click=edit,
                             tooltip="Таҳрир"),
            ], spacing=14),
        )
        stats = ft.Row([
            self._stat(str(len(st.orders)), "Фармоиш", IC.RECEIPT_LONG_OUTLINED, lambda e: self.go("/orders")),
            self._stat(str(len(st.favorites)), "Дӯстдошта", IC.FAVORITE_BORDER_ROUNDED, lambda e: self.go("/favorites")),
            self._stat(str(st.cart_count), "Дар сабад", IC.SHOPPING_BAG_OUTLINED, lambda e: self.go("/cart")),
        ], spacing=10)

        login_card = None
        if self.cloud.enabled and not self.cloud.logged_in:
            login_card = self.enter(ft.Container(ft.Row([
                ft.Column([ft.Text("Ҳисоби SHUMAN", size=16, weight=ft.FontWeight.W_800, color=C.TEXT),
                           ft.Text("Бо Google ё почта — фармоишҳо дар ҳамаи дастгоҳҳо", size=12, color=C.SUB)],
                          spacing=2, expand=True),
                ft.Container(primary_button("Ворид", lambda e: self.require_login("/profile"), height=44)),
            ], spacing=12), bgcolor=C.ACCENT_SOFT, border_radius=12, padding=16), 1)

        contacts = [
            row(IC.CHAT_OUTLINED, "WhatsApp", lambda e: self.open_url(f"https://wa.me/{config.WHATSAPP}"),
                config.PHONE if filled(config.PHONE) else None) if filled(config.WHATSAPP) else None,
            row(IC.SEND_OUTLINED, "Telegram", lambda e: self.open_url(f"https://t.me/{config.TELEGRAM}"),
                "@" + config.TELEGRAM) if filled(config.TELEGRAM) else None,
            row(IC.CAMERA_ALT_OUTLINED, "Instagram", lambda e: self.open_url(f"https://instagram.com/{config.INSTAGRAM}"),
                "@" + config.INSTAGRAM) if filled(config.INSTAGRAM) else None,
            row(IC.PHONE_OUTLINED, "Занг задан", lambda e: self.open_url("tel:" + config.PHONE.replace(" ", "")),
                config.WORK_HOURS if filled(config.WORK_HOURS) else None) if filled(config.PHONE) else None,
        ]
        blocks = [
            self.top_bar("Профил"),
            self.enter(header, 0),
            login_card or ft.Container(),
            self.enter(stats, 1),
            group("Ҳисоб", [
                row(IC.MANAGE_ACCOUNTS_OUTLINED, "Ҳисоби ман", lambda e: self.go("/account"),
                    "Ном, парол, амният") if self.cloud.logged_in else None,
                row(IC.RECEIPT_LONG_OUTLINED, "Фармоишҳои ман", lambda e: self.go("/orders"), "Ҳолат ва таърих"),
                row(IC.PERSON_OUTLINE_ROUNDED, "Маълумоти ман", edit, prof.get("address") or "Ном, телефон, суроға"),
                row(IC.ADMIN_PANEL_SETTINGS_OUTLINED, "Панели админ", lambda e: self.go("/admin"),
                    "Фармоишҳо, маҳсулот, чатҳо, танзимот")
                if self.cloud.logged_in and self.cloud.is_staff else None,
            ], 2),
            group("Барнома", [
                row(IC.LANGUAGE_ROUNDED, "Забон", lambda e: self.auth.language_sheet(),
                    {c: n for c, n, _s in i18n.LANGS}[i18n.lang()]),
                row(IC.STRAIGHTEN_ROUNDED, "Ҷадвали андозаҳо",
                    lambda e: self.size_guide(PRODUCTS[0] if PRODUCTS else {"category": "tshirts"})),
                row(IC.INFO_OUTLINE_ROUNDED, f"Дар бораи {config.BRAND}", about),
                row(IC.PRIVACY_TIP_OUTLINED, "Сиёсати махфият", lambda e: self.go("/page/privacy")),
                row(IC.DESCRIPTION_OUTLINED, "Шартҳои истифода", lambda e: self.go("/page/terms")),
            ], 3),
            group("Тамос бо мо", [
                row(IC.CHAT_BUBBLE_OUTLINE_ROUNDED, "Чат бо SHUMAN", lambda e: self.go("/chat"),
                    "Савол диҳед — мо дар ҳамин ҷо ҷавоб медиҳем",
                    trailing=ft.Row([
                        ft.Container(ft.Text(str(self.chat.unread), size=12, color=C.ON_PRIMARY,
                                             weight=ft.FontWeight.W_800), bgcolor=C.ACCENT, border_radius=10,
                                     padding=ft.padding.symmetric(horizontal=8, vertical=3),
                                     visible=self.chat.unread > 0),
                        ft.Icon(IC.CHEVRON_RIGHT_ROUNDED, color=C.SUB)], tight=True, spacing=6)),
                row(IC.STOREFRONT_OUTLINED, "Тамос ва суроға", lambda e: self.go("/contacts"),
                    config.ADDRESS if filled(config.ADDRESS) else None),
            ] + contacts[:2], 4),
            group("", [
                row(IC.LOGOUT_ROUNDED, "Баромадан аз ҳисоб", logout, self.cloud.session.get("email"), color=C.DANGER)
                if self.cloud.logged_in else None,
                row(IC.DELETE_SWEEP_OUTLINED, "Тоза кардани маълумоти дастгоҳ", reset, color=C.DANGER),
            ], 5),
            self.footer(),
        ]
        return self.wrap(*blocks, spacing=18)

    def contacts_view(self):
        """Саҳифаи тамос: бренд, тугмаҳои занг, WhatsApp, Telegram, Instagram, чат ва суроға."""
        def row(ic, lbl, sub, on_click):
            return ft.Container(ft.Row([
                ft.Container(ft.Icon(ic, color=C.ACCENT, size=24), width=52, height=52, border_radius=12,
                             bgcolor=C.ACCENT_SOFT, alignment=ft.alignment.center),
                ft.Column([ft.Text(lbl, size=16, weight=ft.FontWeight.W_700, color=C.TEXT)]
                          + ([ft.Text(sub, size=13, color=C.SUB, max_lines=2)] if sub else []),
                          spacing=2, expand=True),
                ft.Icon(IC.CHEVRON_RIGHT_ROUNDED, color=C.SUB) if on_click else ft.Container(),
            ], spacing=16), padding=ft.padding.symmetric(horizontal=16, vertical=14), on_click=on_click,
                ink=on_click is not None)

        phone = config.PHONE.replace(" ", "")
        rows = [
            row(IC.PHONE_OUTLINED, "Занг задан", config.PHONE, lambda e: self.open_url("tel:" + phone))
            if filled(config.PHONE) else None,
            row(IC.CHAT_OUTLINED, "WhatsApp", "+" + config.WHATSAPP.lstrip("+"),
                lambda e: self.open_url(f"https://wa.me/{config.WHATSAPP.lstrip('+')}"))
            if filled(config.WHATSAPP) else None,
            row(IC.SEND_OUTLINED, "Telegram", "@" + config.TELEGRAM.lstrip("@"),
                lambda e: self.open_url(f"https://t.me/{config.TELEGRAM.lstrip('@')}"))
            if filled(config.TELEGRAM) else None,
            row(IC.CAMERA_ALT_OUTLINED, "Instagram", "@" + config.INSTAGRAM.lstrip("@"),
                lambda e: self.open_url(f"https://instagram.com/{config.INSTAGRAM.lstrip('@')}"))
            if filled(config.INSTAGRAM) else None,
            row(IC.ALTERNATE_EMAIL, "Почта", config.EMAIL, lambda e: self.open_url("mailto:" + config.EMAIL))
            if filled(config.EMAIL) else None,
            row(IC.LANGUAGE, "Сайт", config.WEBSITE.replace("https://", ""), lambda e: self.open_url(config.WEBSITE))
            if filled(config.WEBSITE) and config.WEBSITE.startswith("http") else None,
            row(IC.CHAT_BUBBLE_OUTLINE_ROUNDED, "Чат бо SHUMAN", "Дар дохили барнома", lambda e: self.go("/chat")),
            row(IC.PLACE_OUTLINED, config.ADDRESS or "Душанбе",
                f"Вақти корӣ: {config.WORK_HOURS}" if filled(config.WORK_HOURS) else None, None),
        ]
        rows = [r for r in rows if r is not None]
        listing = ft.Container(ft.Column([x for r in rows for x in (r, ft.Divider(height=1, color=C.BORDER))][:-1],
                                         spacing=0), bgcolor=C.SURFACE, border_radius=12, shadow=shadow(0.5),
                               clip_behavior=ft.ClipBehavior.ANTI_ALIAS)
        logo = ft.Container(ft.Image(src="logo_light.png", width=62, height=62), width=124, height=124,
                            border_radius=62, alignment=ft.alignment.center,
                            bgcolor=C.SURFACE_2, border=ft.border.all(1, C.BORDER_FOCUS))
        body = self.wrap(
            ft.Container(self.enter(logo, kind="scale"), alignment=ft.alignment.center),
            self.enter(ft.Text(config.BRAND, size=38, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF,
                               text_align=ft.TextAlign.CENTER, style=ft.TextStyle(letter_spacing=3)), 1),
            self.enter(ft.Text(config.ABOUT_TEXT, size=15, color=C.SUB, text_align=ft.TextAlign.CENTER), 2),
            self.enter(listing, 3),
            spacing=16, top=8,
        )
        return self.sub_view("/contacts", "Тамос", body)

    def _stat(self, value, lbl, ic, on_click):
        return ft.Container(
            ft.Column([ft.Icon(ic, size=20, color=C.PRIMARY),
                       ft.Text(value, size=22, weight=ft.FontWeight.W_900, color=C.TEXT),
                       ft.Text(lbl, size=12, color=C.SUB)],
                      horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=2),
            bgcolor=C.SURFACE, border_radius=12, padding=14, expand=1, on_click=on_click, ink=True, shadow=shadow(0.4))

    # ----------------------------------------------------------------- errors
    def not_found(self):
        body = self.wrap(self.empty(IC.SEARCH_OFF_ROUNDED, "Саҳифа ёфт нашуд", "Шояд ин маҳсулот дигар нест.",
                                    "Ба асосӣ", lambda e: self.go("/")))
        return self.sub_view(self.page.route or "/", "Ёфт нашуд", body)

    def error_view(self, ex):
        return ft.View(
            route="/", bgcolor=C.BG,
            controls=[ft.SafeArea(ft.Container(ft.Column([
                ft.Icon(IC.ERROR_OUTLINE, color=C.DANGER, size=48),
                ft.Text("Хатогӣ рух дод", size=20, weight=ft.FontWeight.W_800, color=C.TEXT),
                ft.Text(str(ex), size=12, color=C.SUB, selectable=True),
                ft.FilledButton("Ба асосӣ", on_click=lambda e: (setattr(self, "dirty", True), self.go("/"))),
            ], horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=12), padding=24), expand=True)],
        )


def build_splash():
    """Экрани оғоз: эспрессо, ҳалқаҳои биринҷии борик, логотип, номи serif ва хати биринҷӣ."""
    ring = lambda size, w: ft.Container(width=size, height=size, border_radius=size / 2,  # noqa: E731
                                        border=ft.border.all(w, "#1AC29B61"))
    logo = ft.Container(
        ft.Image(src="logo_light.png", width=70, height=70), width=144, height=144, border_radius=72,
        bgcolor=C.SURFACE, border=ft.border.all(1, C.BORDER_FOCUS), alignment=ft.alignment.center,
        scale=0.96, opacity=0, animate_scale=ft.Animation(700, T_EASE), animate_opacity=ft.Animation(600, T_EASE),
    )
    name = ft.Text(spans=[ft.TextSpan("SHUMAN", ft.TextStyle(color=C.TEXT)),
                          ft.TextSpan(".", ft.TextStyle(color=C.PRIMARY))],
                   size=46, weight=ft.FontWeight.W_600, font_family=SERIF, opacity=0, offset=ft.Offset(0, 0.12),
                   style=ft.TextStyle(letter_spacing=4),
                   animate_opacity=ft.Animation(650, T_EASE), animate_offset=ft.Animation(650, T_EASE))
    tag = ft.Text("ЛИБОСИ МАРДОНА  ·  ДУШАНБЕ", size=11, color=C.SUB, weight=ft.FontWeight.W_500,
                  style=ft.TextStyle(letter_spacing=3.2), opacity=0, animate_opacity=ft.Animation(800, T_EASE))
    bar = ft.Container(width=0, height=1.5, border_radius=1, bgcolor=C.PRIMARY,
                       animate=ft.Animation(1300, T_EASE))
    track = ft.Container(ft.Stack([bar]), width=180, height=1.5, border_radius=1, bgcolor=C.BORDER)
    center = ft.Column([logo, ft.Container(height=26), name, tag, ft.Container(height=30), track],
                       horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=8, tight=True)
    root = ft.Container(
        ft.Stack([
            ft.Container(ring(420, 1), right=-170, top=-150),
            ft.Container(ring(340, 1), left=-170, bottom=-120),
            ft.Container(center, alignment=ft.alignment.center, left=0, right=0, top=0, bottom=0),
        ], expand=True),
        expand=True, opacity=1, animate_opacity=ft.Animation(420, T_EASE), left=0, top=0, right=0, bottom=0,
        gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right,
                                   colors=[C.SURFACE_2, C.BG, "#0A0907"]),
    )
    parts = {"logo": logo, "name": name, "tag": tag, "bar": bar, "root": root}
    return root, parts


def _mark_ui_ready():
    """Ба шаблони Flutter (tools/patch_template.py) хабар медиҳад, ки экрани оғози Python дида мешавад —
    экрани оғози Flutter танҳо баъд аз ин нопадид мешавад, бинобар ин дар байн экрани сафед нест."""
    tmp = os.environ.get("FLET_APP_STORAGE_TEMP")
    if not tmp:
        return
    try:
        with open(os.path.join(tmp, "shuman_ui_ready"), "w") as f:
            f.write("1")
    except OSError:
        pass


async def main(page: ft.Page):
    trace = {"py_start": round(time.time() - float(os.environ.get("SHUMAN_T0") or time.time()), 2)}
    t0 = time.time()

    def mark(k):
        trace[k] = round(time.time() - t0, 2)

    page.bgcolor = C.BG
    kv = KV(page)
    await kv.preload()  # дар веб — пеш аз сохтани экран
    app = ShumanApp(page, kv)
    mark("app_init")
    if not remote.IS_WEB:
        # Телефон / компютер: экрани оғози Flutter (торик) то тайёр шудани экрани асосӣ мемонад,
        # бинобар ин экрани оғози дуюми Python лозим нест — фавран экрани асосӣ сохта мешавад.
        try:
            app.refresh()
            mark("main_view")
            await asyncio.sleep(0.4)  # то Flutter экрани асосиро пурра кашад
        except Exception as ex:  # noqa: BLE001
            app.report("startup", ex)
        _mark_ui_ready()
        mark("ready")

        def sync_and_trace():
            try:
                app.initial_sync()
            finally:
                mark("sync_done")
                trace.update(resizes=getattr(app, "_resizes", 0), width=app.width, route=page.route or "/")
                app.cloud.log_error("startup_trace", json.dumps(trace))  # муваққатӣ: барои ёфтани сабаби экрани сафед

        app.bg(sync_and_trace)
    else:
        splash, sp = build_splash()
        page.overlay.append(splash)
        try:
            page.update()
            await asyncio.sleep(0.05)
            sp["logo"].scale, sp["logo"].opacity = 1, 1
            page.update(sp["logo"])
            await asyncio.sleep(0.25)
            sp["name"].opacity, sp["name"].offset = 1, ft.Offset(0, 0)
            sp["tag"].opacity = 1
            sp["bar"].width = 180
            page.update(sp["name"], sp["tag"], sp["bar"])
        except Exception:  # noqa: BLE001
            pass
        app.refresh()  # экрани асосӣ дар паси экрани оғоз сохта мешавад
        rest = 1.7 - (time.time() - t0)
        if rest > 0:
            await asyncio.sleep(rest)
        try:
            splash.opacity = 0
            page.update(splash)
            await asyncio.sleep(0.45)
            page.overlay.remove(splash)
            page.update()
        except Exception:  # noqa: BLE001
            pass

        async def later():
            await asyncio.sleep(0.4)
            app.initial_sync()
        asyncio.ensure_future(later())
    app.start_order_watch()

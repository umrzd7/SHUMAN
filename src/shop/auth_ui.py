"""Экранҳои ҳисоб: воридшавӣ, бақайдгирӣ, тасдиқи почта, барқарор кардани парол,
ҳисоби ман (ном, парол, баромадан, дархости нест кардан) ва интихоби забон."""
import asyncio
import re

import flet as ft

from . import i18n, remote
from .theme import FAST, HERO_GRADIENTS, NORMAL, SERIF, SPRING, C, card, field, hairline, primary_button, shadow

EMAIL_RX = re.compile(r"^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$")
EASE = ft.AnimationCurve.EASE_OUT_CUBIC
RESEND_SECONDS = 60


def password_score(pw):
    """0..4 — қувваи парол."""
    if not pw:
        return 0
    score = 0
    if len(pw) >= 8:
        score += 1
    if len(pw) >= 12:
        score += 1
    if re.search(r"[A-Za-zА-Яа-яӮӯҚқҲҳҶҷҒғӢӣ]", pw) and re.search(r"\d", pw):
        score += 1
    if re.search(r"[^\w\s]", pw) or (re.search(r"[a-zа-я]", pw) and re.search(r"[A-ZА-Я]", pw)):
        score += 1
    return min(score, 4)


def password_problem(pw):
    if len(pw) < 8:
        return "Парол ақаллан 8 аломат бошад"
    if not re.search(r"\d", pw) or not re.search(r"[^\d\s]", pw):
        return "Паролро аз ҳарф ва рақам созед"
    return None


def auth_error_text(ex):
    """Хатои Supabase -> паёми фаҳмо барои корбар."""
    code = (getattr(ex, "code", "") or "").lower()
    msg = (getattr(ex, "message", "") or str(ex)).lower()
    status = getattr(ex, "status", None)
    if status == 0:
        return "Интернет нест — пайвастро санҷед"
    if code == "email_not_confirmed" or "not confirmed" in msg:
        return "Почта ҳоло тасдиқ нашудааст. Мактуби тасдиқро дар почтаи худ кушоед."
    if code in ("invalid_credentials",) or "invalid login" in msg:
        return "Почта ё парол нодуруст аст"
    if code in ("user_already_exists", "email_exists") or "already registered" in msg:
        return "Ин почта аллакай сабт шудааст. Ворид шавед ё паролро барқарор кунед."
    if code == "weak_password" or "weak" in msg:
        return "Парол хеле содда аст — паролро мураккабтар кунед"
    if code.startswith("over_") or status == 429 or "rate limit" in msg:
        return "Кӯшишҳо зиёд шуданд. Каме сабр карда, боз кӯшиш кунед."
    if code == "signup_disabled":
        return "Бақайдгирӣ ҳоло баста аст"
    if code == "wrong_current_password":
        return "Пароли ҷорӣ нодуруст аст"
    if code == "same_password":
        return "Пароли нав бояд аз пароли ҷорӣ фарқ кунад"
    if code == "email_address_invalid" or "invalid format" in msg or "email address" in msg:
        return "Почтаи дуруст нависед"
    if status and status >= 500:
        return "Сервер ҳоло ҷавоб намедиҳад. Каме дертар кӯшиш кунед."
    return "Хатогӣ рух дод. Боз кӯшиш кунед."


class AuthScreens:
    def __init__(self, app):
        self.app = app
        self.mode = "login"           # login | signup | verify | forgot | sent
        self.form = {"name": "", "email": "", "password": "", "password2": "", "agree": False}
        self.busy = False
        self.cooldown = 0
        self._cool_token = 0
        self.notice = None            # (kind, text, action)

    # ----------------------------------------------------------------- utils
    @property
    def page(self):
        return self.app.page

    @property
    def cloud(self):
        return self.app.cloud

    def update(self):
        try:
            self.page.update()
        except Exception:  # noqa: BLE001
            pass

    def set_mode(self, mode, keep_notice=False):
        self.mode = mode
        if not keep_notice:
            self.notice = None
        self.app.refresh()

    def _start_cooldown(self, label_ref=None, btn=None):
        self.cooldown = RESEND_SECONDS
        self._cool_token += 1
        token = self._cool_token

        async def tick():
            while self.cooldown > 0 and token == self._cool_token:
                await asyncio.sleep(1)
                self.cooldown -= 1
                if label_ref is not None:
                    label_ref.value = self._resend_label()
                if btn is not None:
                    btn.disabled = self.cooldown > 0
                    btn.opacity = 0.5 if self.cooldown > 0 else 1
                self.update()

        self.app.run_async(tick)

    def _resend_label(self):
        return f"Дубора фиристодан ({self.cooldown})" if self.cooldown > 0 else "Дубора фиристодан"

    # ------------------------------------------------------------- language
    def language_button(self):
        code = {c: s for c, _n, s in i18n.LANGS}[i18n.lang()]
        return ft.Container(
            ft.Row([ft.Icon(self.app.IC.LANGUAGE_ROUNDED, size=18, color=C.PRIMARY),
                    ft.Text(code, size=13, weight=ft.FontWeight.W_800, color=C.PRIMARY)], spacing=6, tight=True),
            padding=ft.padding.symmetric(horizontal=12, vertical=8), border_radius=12, bgcolor=C.PRIMARY_SOFT,
            on_click=lambda e: self.language_sheet(), ink=True, tooltip="Забон",
        )

    def language_sheet(self):
        app = self.app

        def pick(code):
            self.page.close(sheet)
            app.set_language(code)

        rows = []
        for code, name, short in i18n.LANGS:
            on = code == i18n.lang()
            rows.append(ft.Container(
                ft.Row([
                    ft.Container(ft.Text(short, size=12, weight=ft.FontWeight.W_900,
                                         color=C.ON_PRIMARY if on else C.PRIMARY),
                                 width=40, height=40, border_radius=12, alignment=ft.alignment.center,
                                 bgcolor=C.PRIMARY if on else C.PRIMARY_SOFT),
                    # номи забон бо худи ҳамон забон навишта мешавад ва тарҷума намешавад
                    ft.Text(name, size=16, weight=ft.FontWeight.W_700 if on else ft.FontWeight.W_500, color=C.TEXT,
                            expand=True, data="no-i18n"),
                    ft.Icon(app.IC.CHECK_CIRCLE_ROUNDED if on else app.IC.CIRCLE_OUTLINED,
                            color=C.PRIMARY if on else C.BORDER),
                ], spacing=14),
                padding=ft.padding.symmetric(horizontal=14, vertical=12), border_radius=12,
                bgcolor=C.SURFACE_2 if on else None, on_click=lambda e, c=code: pick(c), ink=True, animate=FAST,
            ))
        sheet = ft.BottomSheet(
            ft.Container(ft.Column([
                ft.Container(width=40, height=4, border_radius=2, bgcolor=C.BORDER),
                ft.Text("Забон", size=18, weight=ft.FontWeight.W_800, color=C.TEXT),
                ft.Text("Забони тамоми барнома иваз мешавад", size=13, color=C.SUB),
                ft.Column(rows, spacing=6),
            ], spacing=12, horizontal_alignment=ft.CrossAxisAlignment.CENTER, tight=True),
                padding=ft.padding.only(left=18, right=18, top=12, bottom=28)),
            bgcolor=C.SURFACE, show_drag_handle=False,
        )
        self.page.open(sheet)

    # ---------------------------------------------------------------- pieces
    def _banner(self):
        if not self.notice:
            return ft.Container(height=0)
        kind, msg, action = self.notice
        color = {"error": C.DANGER, "ok": C.SUCCESS, "info": C.PRIMARY}[kind]
        soft = {"error": C.DANGER_SOFT, "ok": C.PRIMARY_SOFT, "info": C.PRIMARY_SOFT}[kind]
        ic = {"error": self.app.IC.ERROR_OUTLINE_ROUNDED, "ok": self.app.IC.CHECK_CIRCLE_OUTLINE_ROUNDED,
              "info": self.app.IC.INFO_OUTLINE_ROUNDED}[kind]
        items = [ft.Row([ft.Icon(ic, color=color, size=20),
                         ft.Text(msg, color=C.TEXT, size=13, expand=True)], spacing=10,
                        vertical_alignment=ft.CrossAxisAlignment.START)]
        if action:
            items.append(ft.Row([ft.TextButton(action[0], on_click=action[1], style=ft.ButtonStyle(color=color))],
                                alignment=ft.MainAxisAlignment.END))
        box = ft.Container(ft.Column(items, spacing=4, tight=True), bgcolor=soft, border_radius=12,
                           padding=ft.padding.only(left=14, right=10, top=12, bottom=6 if action else 12),
                           border=ft.border.all(1, color + "33"))
        return self.app.enter(box, 0)

    def _show(self, kind, msg, action=None):
        self.notice = (kind, msg, action)
        self.app.refresh()

    def _button(self, label_, on_click, icon=None):
        btn = primary_button(label_, None, icon)
        content = btn.content

        def click(e):
            if self.busy:
                return
            btn.disabled = True
            btn.content = ft.ProgressRing(width=22, height=22, stroke_width=2.6, color=C.ON_PRIMARY)
            self.update()
            self.busy = True
            try:
                on_click(e)
            finally:
                self.busy = False
                btn.disabled = False
                btn.content = content
                self.update()

        btn.on_click = click
        return btn

    def _google_button(self):
        return ft.Container(
            ft.Row([
                ft.Image(src="google.png", width=22, height=22, fit=ft.ImageFit.CONTAIN),
                ft.Text("Идома бо Google", size=15, weight=ft.FontWeight.W_700, color=C.TEXT),
            ], alignment=ft.MainAxisAlignment.CENTER, spacing=12),
            bgcolor=C.SURFACE, border_radius=8, height=52, on_click=lambda e: self.google(), ink=True,
            border=ft.border.all(1, C.BORDER), animate=FAST,
        )

    def _divider(self, text_):
        return ft.Row([ft.Container(ft.Divider(color=C.BORDER, height=1), expand=True),
                       ft.Text(text_, color=C.SUB, size=12),
                       ft.Container(ft.Divider(color=C.BORDER, height=1), expand=True)], spacing=12)

    def _setter(self, key, extra=None):
        def h(e):
            self.form[key] = e.control.value or ""
            if e.control.error_text:
                e.control.error_text = None
                self.update()
            if extra:
                extra()
        return h

    def _pw_field(self, label_, key, on_submit=None, extra=None, autofill=None):
        f = field(label_, self.form[key], self._setter(key, extra), self.app.IC.LOCK_OUTLINE_ROUNDED)
        f.password = True
        f.can_reveal_password = True
        if on_submit:
            f.on_submit = on_submit
        if autofill:
            try:
                f.autofill_hints = autofill
            except Exception:  # noqa: BLE001
                pass
        return f

    def _strength(self):
        bars = [ft.Container(height=5, border_radius=3, expand=1, bgcolor=C.SURFACE_2, animate=NORMAL)
                for _ in range(4)]
        hint = ft.Text("", size=12, color=C.SUB)
        colors = [C.DANGER, C.COGNAC, C.PRIMARY, C.SUCCESS]  # оксблад → коняк → биринҷ → шампан
        names = ["Заиф", "Миёна", "Хуб", "Қавӣ"]

        def paint():
            s = password_score(self.form["password"])
            for i, b in enumerate(bars):
                b.bgcolor = colors[max(0, s - 1)] if i < s else C.SURFACE_2
            pw = self.form["password"]
            prob = password_problem(pw) if pw else None
            hint.value = prob or (names[s - 1] if s else "Ақаллан 8 аломат: ҳарф ва рақам")
            hint.color = C.SUB if (prob or not s) else colors[s - 1]

        paint()
        return ft.Column([ft.Row(bars, spacing=6), hint], spacing=6), paint

    # ------------------------------------------------------------------ view
    def view(self):
        app = self.app
        IC = app.IC
        if self.cloud.logged_in:
            return self.account_view()
        if not self.cloud.enabled:
            return app.sub_view("/login", "Ворид шудан", app.wrap(app.empty(
                IC.CLOUD_OFF_OUTLINED, "Сервер ҳоло пайваст нест",
                "Воридшавӣ пас аз пайваст кардани сервер кор мекунад.")))
        builders = {"login": self._login, "signup": self._signup, "verify": self._verify,
                    "forgot": self._forgot, "sent": self._sent}
        content = builders.get(self.mode, self._login)()
        switcher = ft.AnimatedSwitcher(
            ft.Container(content, key=self.mode), transition=ft.AnimatedSwitcherTransition.FADE,
            duration=260, reverse_duration=120, switch_in_curve=EASE, switch_out_curve=EASE,
        )
        body = app.wrap(switcher, spacing=16, top=4)
        heading = {"login": "Ҳисоб", "signup": "Ҳисоб", "verify": "Тасдиқи почта", "forgot": "Барқарории парол",
                   "sent": "Барқарории парол"}[self.mode]
        return app.sub_view("/login", heading, body,
                            actions=[ft.Container(self.language_button(), padding=ft.padding.only(right=12))])

    def _hero(self, title_, sub, icon_name=None):
        app = self.app
        if icon_name:
            mark = ft.Container(ft.Icon(getattr(app.IC, icon_name), size=40, color=C.PRIMARY), width=88, height=88,
                                border_radius=12, bgcolor=C.PRIMARY_SOFT, alignment=ft.alignment.center)
        else:
            mark = ft.Container(ft.Image(src="logo_light.png", width=44, height=44),
                                width=84, height=84, border_radius=42, bgcolor=C.SURFACE,
                                border=ft.border.all(1, C.BORDER_FOCUS), alignment=ft.alignment.center)
        return ft.Column([
            ft.Container(app.enter(mark, kind="scale"), alignment=ft.alignment.center),
            app.enter(ft.Text(title_, size=32, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF,
                              text_align=ft.TextAlign.CENTER, style=ft.TextStyle(letter_spacing=-0.3)), 1),
            app.enter(ft.Text(sub, size=14, color=C.SUB, text_align=ft.TextAlign.CENTER), 2),
        ], spacing=10, horizontal_alignment=ft.CrossAxisAlignment.CENTER)

    def _tabs(self):
        signup = self.mode == "signup"

        def tab(label_, on, mode):
            return ft.Container(
                ft.Text(label_, size=14, weight=ft.FontWeight.W_700, color=C.ON_PRIMARY if on else C.SUB),
                expand=1, height=42, border_radius=6, alignment=ft.alignment.center,
                bgcolor=C.PRIMARY if on else None, animate=NORMAL, on_click=lambda e: self.set_mode(mode),
            )

        return ft.Container(ft.Row([tab("Ворид шудан", not signup, "login"), tab("Бақайдгирӣ", signup, "signup")],
                                   spacing=4), bgcolor=C.SURFACE, border=hairline(), border_radius=8, padding=3)

    # ---------------------------------------------------------------- login
    def _login(self):
        app = self.app
        IC = app.IC
        email = field("Почта (email)", self.form["email"], self._setter("email"), IC.MAIL_OUTLINE_ROUNDED,
                      ft.KeyboardType.EMAIL)
        pw = self._pw_field("Парол", "password")

        def submit(e=None):
            em, p = self.form["email"].strip().lower(), self.form["password"]
            bad = False
            if not EMAIL_RX.match(em):
                email.error_text = "Почтаи дуруст нависед"
                bad = True
            if not p:
                pw.error_text = "Паролро нависед"
                bad = True
            if bad:
                self.update()
                return
            try:
                self.cloud.login(em, p)
            except remote.ApiError as ex:
                msg = auth_error_text(ex)
                action = None
                if "тасдиқ нашудааст" in msg:
                    action = ("Мактубро дубора фиристодан", lambda ev: self.resend(em))
                elif "нодуруст" in msg:
                    action = ("Паролро фаромӯш кардед?", lambda ev: self.set_mode("forgot"))
                self._show("error", msg, action)
                return
            self.done()

        pw.on_submit = lambda e: submit()
        btn = self._button("Ворид шудан", submit, IC.ARROW_FORWARD_ROUNDED)
        return ft.Column([
            self._hero("Хуш омадед", "Ба ҳисоби SHUMAN-и худ ворид шавед"),
            app.enter(self._tabs(), 2),
            app.enter(self._google_button(), 3),
            self._divider("ё бо почта"),
            self._banner(),
            app.enter(email, 4), app.enter(pw, 5),
            ft.Row([ft.TextButton("Паролро фаромӯш кардед?", on_click=lambda e: self.set_mode("forgot"),
                                  style=ft.ButtonStyle(color=C.PRIMARY))], alignment=ft.MainAxisAlignment.END),
            app.enter(btn, 6),
            ft.Row([ft.Text("Ҳисоб надоред?", size=13, color=C.SUB),
                    ft.TextButton("Бақайдгирӣ", on_click=lambda e: self.set_mode("signup"),
                                  style=ft.ButtonStyle(color=C.PRIMARY))],
                   alignment=ft.MainAxisAlignment.CENTER, spacing=2),
        ], spacing=14, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)

    # --------------------------------------------------------------- signup
    def _signup(self):
        app = self.app
        IC = app.IC
        meter, paint = self._strength()
        name = field("Ному насаб", self.form["name"], self._setter("name"), IC.PERSON_OUTLINE_ROUNDED)
        email = field("Почта (email)", self.form["email"], self._setter("email"), IC.MAIL_OUTLINE_ROUNDED,
                      ft.KeyboardType.EMAIL)

        def repaint():
            paint()
            self.update()

        pw = self._pw_field("Парол", "password", extra=repaint)
        pw2 = self._pw_field("Такрори парол", "password2")
        agree = ft.Checkbox(value=self.form["agree"], active_color=C.PRIMARY,
                            on_change=lambda e: self.form.__setitem__("agree", bool(e.control.value)))
        agree_err = ft.Text("Барои идома розигӣ лозим аст", size=12, color=C.DANGER, visible=False)

        def submit(e=None):
            f = self.form
            nm, em, p = f["name"].strip(), f["email"].strip().lower(), f["password"]
            bad = False
            if len(nm) < 2:
                name.error_text = "Номи худро нависед"
                bad = True
            if not EMAIL_RX.match(em):
                email.error_text = "Почтаи дуруст нависед"
                bad = True
            prob = password_problem(p)
            if prob:
                pw.error_text = prob
                bad = True
            elif p != f["password2"]:
                pw2.error_text = "Паролҳо мувофиқ нестанд"
                bad = True
            agree_err.visible = not f["agree"]
            bad = bad or not f["agree"]
            if bad:
                self.update()
                return
            try:
                logged = self.cloud.signup(em, p, nm)
            except remote.ApiError as ex:
                msg = auth_error_text(ex)
                action = None
                if "аллакай" in msg:
                    action = ("Ворид шудан", lambda ev: self.set_mode("login"))
                self._show("error", msg, action)
                return
            f["password"] = f["password2"] = ""
            if logged:
                self.done()
            else:
                self.cooldown = 0
                self.set_mode("verify")
                self._start_cooldown()

        pw2.on_submit = lambda e: submit()
        btn = self._button("Сохтани ҳисоб", submit, IC.PERSON_ADD_ALT_ROUNDED)
        terms = ft.Row([
            agree,
            ft.Column([
                ft.Text("Ман бо шартҳои истифода ва сиёсати махфият розӣ ҳастам", size=13, color=C.TEXT),
                ft.Row([ft.TextButton("Шартҳо", on_click=lambda e: app.go("/page/terms"),
                                      style=ft.ButtonStyle(color=C.PRIMARY, padding=4)),
                        ft.TextButton("Махфият", on_click=lambda e: app.go("/page/privacy"),
                                      style=ft.ButtonStyle(color=C.PRIMARY, padding=4))], spacing=0),
                agree_err,
            ], spacing=0, expand=True),
        ], vertical_alignment=ft.CrossAxisAlignment.START, spacing=4)
        return ft.Column([
            self._hero("Ҳисоби нав", "Фармоишҳо, дӯстдоштаҳо ва суроғаҳо дар ҳамаи дастгоҳҳо"),
            app.enter(self._tabs(), 2),
            app.enter(self._google_button(), 3),
            self._divider("ё бо почта"),
            self._banner(),
            app.enter(name, 4), app.enter(email, 4), app.enter(pw, 5), meter, app.enter(pw2, 5),
            terms,
            app.enter(btn, 6),
        ], spacing=14, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)

    # --------------------------------------------------------------- verify
    def _verify(self):
        app = self.app
        IC = app.IC
        em = self.form["email"].strip().lower()
        label_ = ft.Text(self._resend_label(), size=15, weight=ft.FontWeight.W_700, color=C.PRIMARY)
        resend_btn = ft.Container(label_, height=52, border_radius=8, alignment=ft.alignment.center,
                                  bgcolor=C.PRIMARY_SOFT, ink=True, disabled=self.cooldown > 0,
                                  opacity=0.5 if self.cooldown > 0 else 1, animate_opacity=FAST)
        resend_btn.on_click = lambda e: self.resend(em, label_, resend_btn)
        if self.cooldown > 0:
            self._start_cooldown(label_, resend_btn)
        return ft.Column([
            self._hero("Почтаи худро тасдиқ кунед", "Мо ба почтаи шумо пайванди тасдиқ фиристодем:",
                       "MARK_EMAIL_UNREAD_OUTLINED"),
            ft.Container(ft.Text(em, size=16, weight=ft.FontWeight.W_800, color=C.PRIMARY, data="no-i18n"),
                         alignment=ft.alignment.center),
            self._banner(),
            app.enter(card(ft.Column([
                self._step(1, "Почтаро кушоед ва мактуби SHUMAN-ро ёбед (папкаи «Спам»-ро ҳам санҷед)."),
                self._step(2, "Тугмаи «Confirm your mail»-ро пахш кунед."),
                self._step(3, "Ба ин ҷо баргардед ва ворид шавед."),
            ], spacing=12), padding=16), 3),
            app.enter(primary_button("Ман тасдиқ кардам — ворид шудан", lambda e: self.set_mode("login"),
                                     IC.LOGIN_ROUNDED), 4),
            app.enter(resend_btn, 5),
            ft.TextButton("Почтаи дигар", on_click=lambda e: self.set_mode("signup"),
                          style=ft.ButtonStyle(color=C.SUB)),
        ], spacing=14, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)

    def _step(self, n, text_):
        return ft.Row([
            ft.Container(ft.Text(str(n), size=13, weight=ft.FontWeight.W_800, color=C.ON_PRIMARY), width=26,
                         height=26, border_radius=13, bgcolor=C.PRIMARY, alignment=ft.alignment.center),
            ft.Text(text_, size=14, color=C.TEXT, expand=True),
        ], spacing=12, vertical_alignment=ft.CrossAxisAlignment.START)

    def resend(self, email, label_=None, btn=None):
        if self.cooldown > 0:
            return
        try:
            self.cloud.resend_confirmation(email)
        except remote.ApiError as ex:
            self._show("error", auth_error_text(ex))
            return
        self.app.toast("Мактуби тасдиқ дубора фиристода шуд")
        if self.mode != "verify":
            self.form["email"] = email
            self.mode = "verify"
            self.notice = None
            self.app.refresh()
            self._start_cooldown()
        else:
            self._start_cooldown(label_, btn)

    # --------------------------------------------------------------- forgot
    def _forgot(self):
        app = self.app
        IC = app.IC
        email = field("Почта (email)", self.form["email"], self._setter("email"), IC.MAIL_OUTLINE_ROUNDED,
                      ft.KeyboardType.EMAIL)

        def submit(e=None):
            em = self.form["email"].strip().lower()
            if not EMAIL_RX.match(em):
                email.error_text = "Почтаи дуруст нависед"
                self.update()
                return
            try:
                self.cloud.recover(em)
            except remote.ApiError as ex:
                self._show("error", auth_error_text(ex))
                return
            self.set_mode("sent")
            self._start_cooldown()

        email.on_submit = lambda e: submit()
        return ft.Column([
            self._hero("Паролро фаромӯш кардед?", "Почтаи худро нависед — мо пайванди гузоштани пароли навро "
                                                  "мефиристем.", "LOCK_RESET_ROUNDED"),
            self._banner(),
            app.enter(email, 3),
            app.enter(self._button("Фиристодани пайванд", submit, IC.SEND_ROUNDED), 4),
            ft.TextButton("Бозгашт ба воридшавӣ", on_click=lambda e: self.set_mode("login"),
                          style=ft.ButtonStyle(color=C.SUB)),
        ], spacing=14, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)

    def _sent(self):
        app = self.app
        IC = app.IC
        em = self.form["email"].strip().lower()
        label_ = ft.Text(self._resend_label(), size=15, weight=ft.FontWeight.W_700, color=C.PRIMARY)
        again = ft.Container(label_, height=52, border_radius=8, alignment=ft.alignment.center,
                             bgcolor=C.PRIMARY_SOFT, ink=True, disabled=self.cooldown > 0,
                             opacity=0.5 if self.cooldown > 0 else 1, animate_opacity=FAST)

        def resend(e):
            if self.cooldown > 0:
                return
            try:
                self.cloud.recover(em)
            except remote.ApiError as ex:
                self._show("error", auth_error_text(ex))
                return
            app.toast("Пайванд дубора фиристода шуд")
            self._start_cooldown(label_, again)

        again.on_click = resend
        if self.cooldown > 0:
            self._start_cooldown(label_, again)
        return ft.Column([
            self._hero("Почтаро санҷед", "Агар ин почта сабт шуда бошад, пайванди иваз кардани парол фиристода шуд:",
                       "MARK_EMAIL_READ_OUTLINED"),
            ft.Container(ft.Text(em, size=16, weight=ft.FontWeight.W_800, color=C.PRIMARY, data="no-i18n"),
                         alignment=ft.alignment.center),
            self._banner(),
            app.enter(card(ft.Column([
                self._step(1, "Мактубро кушоед ва пайвандро пахш кунед."),
                self._step(2, "Пароли навро гузоред."),
                self._step(3, "Бо пароли нав ворид шавед."),
            ], spacing=12), padding=16), 3),
            app.enter(primary_button("Бозгашт ба воридшавӣ", lambda e: self.set_mode("login"), IC.LOGIN_ROUNDED), 4),
            app.enter(again, 5),
        ], spacing=14, horizontal_alignment=ft.CrossAxisAlignment.STRETCH)

    # ---------------------------------------------------------------- google
    def google(self):
        app = self.app
        try:
            url = self.cloud.google_start()
        except Exception as ex:  # noqa: BLE001
            self._show("error", auth_error_text(ex))
            return
        app._oauth_cancel = False

        def cancel(ev):
            app._oauth_cancel = True
            app._close(dlg)

        dlg = ft.AlertDialog(
            modal=True, bgcolor=C.SURFACE,
            title=ft.Text("Ворид шудан бо Google", weight=ft.FontWeight.W_800, color=C.TEXT),
            content=ft.Container(ft.Row([
                ft.ProgressRing(width=24, height=24, stroke_width=3, color=C.PRIMARY),
                ft.Text("Дар браузер ҳисоби Google-ро интихоб кунед, баъд ба ин ҷо баргардед.", size=14,
                        color=C.TEXT, expand=True)], spacing=14), width=360),
            actions=[ft.TextButton("Браузерро аз нав кушодан", on_click=lambda ev: app.open_url(url)),
                     ft.TextButton("Бекор", on_click=cancel)],
        )
        self.page.open(dlg)
        app.open_url(url)
        app.run_async(app._poll_google, dlg)

    def done(self):
        app = self.app
        self.form = {"name": "", "email": "", "password": "", "password2": "", "agree": False}
        self.mode = "login"
        self.notice = None
        app.dirty = True
        app.after_sign_in()

    # --------------------------------------------------------------- account
    def account_view(self):
        app = self.app
        IC = app.IC
        if not self.cloud.logged_in:
            self.mode = "login"
            return self.view()
        s = self.cloud.session or {}
        name_ = app.store.profile.get("name") or s.get("name") or ""
        email_ = s.get("email", "")
        google = s.get("provider") == "google"
        initials = "".join(w[0] for w in name_.split()[:2]).upper() or (email_[:1].upper() or "?")
        avatar = ft.Container(width=72, height=72, border_radius=36, bgcolor=C.PRIMARY, alignment=ft.alignment.center,
                              border=ft.border.all(1, C.ON_PRIMARY),
                              content=ft.Text(initials, size=28, weight=ft.FontWeight.W_600, color=C.ON_PRIMARY,
                                              font_family=SERIF))
        if s.get("avatar"):
            avatar.image = ft.DecorationImage(src=s["avatar"], fit=ft.ImageFit.COVER)
            avatar.content = None

        def badge_(text_, ic):
            return ft.Container(ft.Row([ft.Icon(ic, size=14, color=C.PRIMARY),
                                        ft.Text(text_, size=11, weight=ft.FontWeight.W_600, color=C.PRIMARY)],
                                       spacing=4, tight=True),
                                border=hairline(C.BORDER_FOCUS), border_radius=6,
                                padding=ft.padding.symmetric(horizontal=8, vertical=4))

        header = ft.Container(
            ft.Column([
                avatar,
                ft.Text(name_ or "Корбар", size=26, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF,
                        text_align=ft.TextAlign.CENTER),
                ft.Text(email_, size=13, color=C.SUB, data="no-i18n"),
                ft.Row([badge_("Google" if google else "Почта", IC.ACCOUNT_CIRCLE_OUTLINED),
                        badge_("Тасдиқшуда", IC.VERIFIED_ROUNDED)],
                       alignment=ft.MainAxisAlignment.CENTER, spacing=8),
            ], horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=8),
            gradient=ft.LinearGradient(begin=ft.alignment.top_left, end=ft.alignment.bottom_right,
                                       colors=HERO_GRADIENTS[0]),
            border_radius=12, padding=24, border=hairline(C.BORDER_FOCUS),
        )

        # ном
        name_f = field("Ному насаб", name_, None, IC.PERSON_OUTLINE_ROUNDED)

        def save_name(e):
            nm = (name_f.value or "").strip()
            if len(nm) < 2:
                name_f.error_text = "Номи худро нависед"
                self.update()
                return
            try:
                self.cloud.update_name(nm)
            except remote.ApiError as ex:
                app.toast(auth_error_text(ex), C.DANGER)
                return
            app.dirty = True
            app.toast("Ном нигоҳ дошта шуд")
            app.refresh()

        name_card = card(ft.Column([
            ft.Text("Маълумоти шахсӣ", size=15, weight=ft.FontWeight.W_800, color=C.TEXT), name_f,
            self._button("Нигоҳ доштан", save_name, IC.CHECK_ROUNDED),
        ], spacing=12), padding=16)

        # парол
        pw_card = ft.Container()
        if not google:
            pf = {"cur": "", "new": "", "new2": ""}

            def pset(k):
                def h(e):
                    pf[k] = e.control.value or ""
                    if e.control.error_text:
                        e.control.error_text = None
                        self.update()
                return h

            cur = field("Пароли ҷорӣ", "", pset("cur"), IC.LOCK_OUTLINE_ROUNDED)
            new = field("Пароли нав", "", pset("new"), IC.LOCK_RESET_ROUNDED)
            new2 = field("Такрори пароли нав", "", pset("new2"), IC.LOCK_RESET_ROUNDED)
            for f_ in (cur, new, new2):
                f_.password = True
                f_.can_reveal_password = True

            def change(e):
                bad = False
                if not pf["cur"]:
                    cur.error_text = "Пароли ҷориро нависед"
                    bad = True
                prob = password_problem(pf["new"])
                if prob:
                    new.error_text = prob
                    bad = True
                elif pf["new"] != pf["new2"]:
                    new2.error_text = "Паролҳо мувофиқ нестанд"
                    bad = True
                elif pf["new"] == pf["cur"]:
                    new.error_text = "Пароли нав бояд аз пароли ҷорӣ фарқ кунад"
                    bad = True
                if bad:
                    self.update()
                    return
                try:
                    self.cloud.change_password(pf["cur"], pf["new"])
                except remote.ApiError as ex:
                    app.toast(auth_error_text(ex), C.DANGER)
                    return
                app.toast("Парол иваз шуд")
                app.refresh()

            pw_card = card(ft.Column([
                ft.Text("Иваз кардани парол", size=15, weight=ft.FontWeight.W_800, color=C.TEXT),
                cur, new, new2, self._button("Иваз кардани парол", change, IC.KEY_ROUNDED),
            ], spacing=12), padding=16)

        def row(ic, lbl, on_click, sub=None, danger=False, trailing=None):
            color = C.DANGER if danger else C.TEXT
            return ft.Container(ft.Row([
                ft.Container(ft.Icon(ic, color=C.DANGER if danger else C.PRIMARY, size=20), width=42, height=42,
                             border_radius=12, bgcolor=C.DANGER_SOFT if danger else C.PRIMARY_SOFT,
                             alignment=ft.alignment.center),
                ft.Column([ft.Text(lbl, size=15, weight=ft.FontWeight.W_600, color=color)]
                          + ([ft.Text(sub, size=12, color=C.SUB)] if sub else []), spacing=1, expand=True),
                trailing or ft.Icon(IC.CHEVRON_RIGHT_ROUNDED, color=C.SUB),
            ], spacing=14), padding=ft.padding.symmetric(horizontal=12, vertical=10), on_click=on_click, ink=True,
                border_radius=12)

        lang_name = {c: n for c, n, _s in i18n.LANGS}[i18n.lang()]
        actions = card(ft.Column([
            row(IC.LANGUAGE_ROUNDED, "Забон", lambda e: self.language_sheet(), lang_name),
            row(IC.LOGOUT_ROUNDED, "Баромадан", lambda e: app.sign_out()),
            row(IC.DEVICES_OTHER_OUTLINED, "Баромадан аз ҳамаи дастгоҳҳо", lambda e: self.confirm_global()),
            row(IC.DELETE_FOREVER_OUTLINED, "Нест кардани ҳисоб", lambda e: self.delete_dialog(),
                "Дархост ба мағоза фиристода мешавад", danger=True),
        ], spacing=2), padding=6)

        body = app.wrap(
            app.enter(header, 0, kind="scale"),
            app.enter(name_card, 1),
            app.enter(pw_card, 2),
            app.enter(actions, 3),
            spacing=16, top=8,
        )
        return app.sub_view("/account", "Ҳисоби ман", body)

    def confirm_global(self):
        app = self.app

        def yes(e):
            app._close(dlg)
            self.cloud.logout_everywhere()
            app.dirty = True
            app.toast("Шумо аз ҳамаи дастгоҳҳо баромадед")
            app.go("/profile")

        dlg = ft.AlertDialog(
            title=ft.Text("Аз ҳамаи дастгоҳҳо баромадан?", color=C.TEXT, weight=ft.FontWeight.W_800),
            content=ft.Text("Дар ҳамаи телефонҳо ва компютерҳо бояд дубора ворид шавед.", color=C.TEXT),
            actions=[ft.TextButton("Не", on_click=lambda e: app._close(dlg)),
                     ft.TextButton("Ҳа, баромадан", on_click=yes, style=ft.ButtonStyle(color=C.DANGER))],
            bgcolor=C.SURFACE)
        self.page.open(dlg)

    def delete_dialog(self):
        app = self.app
        reason = field("Сабаб (ихтиёрӣ)", "", None, app.IC.EDIT_NOTE_ROUNDED, multiline=True)

        def yes(e):
            try:
                self.cloud.request_deletion(reason.value or "")
            except remote.ApiError as ex:
                app._close(dlg)
                app.toast(auth_error_text(ex), C.DANGER)
                return
            app._close(dlg)
            app.toast("Дархост фиристода шуд. Ҳисоб дар давоми 30 рӯз нест карда мешавад.")

        dlg = ft.AlertDialog(
            title=ft.Text("Нест кардани ҳисоб", color=C.TEXT, weight=ft.FontWeight.W_800),
            content=ft.Container(ft.Column([
                ft.Text("Ҳисоб ва маълумоти шахсии шумо нест карда мешаванд. Ин амалро бекор кардан мумкин нест.",
                        color=C.TEXT, size=14),
                reason], tight=True, spacing=12), width=360),
            actions=[ft.TextButton("Бекор", on_click=lambda e: app._close(dlg)),
                     ft.TextButton("Дархост фиристодан", on_click=yes, style=ft.ButtonStyle(color=C.DANGER))],
            bgcolor=C.SURFACE)
        self.page.open(dlg)

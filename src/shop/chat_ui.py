"""Чат бо мағоза: экрани мизоҷ ва қуттии паёмҳои админ.

Паёмҳо дар Supabase (ҷадвалҳои conversations / messages) бо RLS нигоҳ дошта мешаванд:
мизоҷ танҳо суҳбати худро мебинад, корманд — танҳо агар нақши дастгирӣ дошта бошад.
Паёмҳои нав ҳар чанд сония худкор гирифта мешаванд (танҳо вақте ки экрани чат кушода аст).
"""
import asyncio

import flet as ft

from . import config, remote
from .theme import FAST, SERIF, C, card, hairline, primary_button

POLL_SECONDS = 4


def _time(v):
    try:
        return str(v)[11:16]
    except Exception:  # noqa: BLE001
        return ""


def _date(v):
    try:
        y, m, d = str(v)[:10].split("-")
        return f"{d}.{m}.{y}"
    except Exception:  # noqa: BLE001
        return ""


class ChatScreens:
    def __init__(self, app):
        self.app = app
        self.conv_id = None
        self.items = []          # паёмҳои ҷорӣ
        self.last_id = 0
        self.poll_token = 0
        self.inbox = None
        self.unread = 0

    @property
    def cloud(self):
        return self.app.cloud

    @property
    def page(self):
        return self.app.page

    # ------------------------------------------------------------ bubbles
    def bubble(self, m, mine):
        """Ҳубобча: мизоҷ — зин-қаҳваранги торик; мағоза — коняк бо хати биринҷии чап."""
        store = m.get("sender_kind") == "staff"
        # матни паём ҳеҷ гоҳ тарҷума намешавад (data="no-i18n")
        body = ft.Text(m.get("body", ""), size=15, color=C.TEXT, selectable=True, data="no-i18n",
                       visible=bool(m.get("body")))
        photo = None
        if m.get("image_url"):
            def open_photo(e, path=m.get("image_url")):
                try:
                    self.page.launch_url(self.cloud.chat_image_url(path))
                except Exception as ex:  # noqa: BLE001
                    self.app.toast("Аксро кушодан нашуд", C.DANGER)
                    self.app.report("chat_photo", ex)
            photo = ft.TextButton(content=ft.Row([ft.Icon(self.app.IC.IMAGE_OUTLINED, size=18, color=C.PRIMARY),
                                                  ft.Text("Акс — кушодан", size=14, color=C.PRIMARY)],
                                                 spacing=6, tight=True), on_click=open_photo)
        meta = ft.Row([
            ft.Text(_time(m.get("created_at")), size=10, color=C.MUTED),
        ] + ([ft.Icon(self.app.IC.DONE_ALL_ROUNDED if m.get("read_at") else self.app.IC.DONE_ROUNDED, size=13,
                      color=C.PRIMARY if m.get("read_at") else C.MUTED)] if mine else []), spacing=3, tight=True,
            alignment=ft.MainAxisAlignment.END)
        box = ft.Container(
            ft.Column(([photo] if photo else []) + [body, meta], spacing=4, tight=True, horizontal_alignment=ft.CrossAxisAlignment.END),
            bgcolor=C.BUBBLE_STORE if store else C.BUBBLE_CUSTOMER,
            padding=ft.padding.only(left=14, right=12, top=10, bottom=8),
            border_radius=ft.border_radius.only(top_left=12, top_right=12, bottom_left=4 if not mine else 12,
                                                bottom_right=4 if mine else 12),
            border=ft.border.only(left=ft.BorderSide(1, C.PRIMARY)) if store else hairline(),
            opacity=0.6 if m.get("pending") else 1, animate_opacity=FAST,
        )
        return ft.Row([ft.Container(box, expand=False, width=None)],
                      alignment=ft.MainAxisAlignment.END if mine else ft.MainAxisAlignment.START)

    def _bubbles(self, mine_kind):
        out, day = [], None
        for m in self.items:
            d = _date(m.get("created_at"))
            if d and d != day:
                day = d
                out.append(ft.Row([ft.Container(ft.Text(d, size=10, color=C.MUTED,
                                                        style=ft.TextStyle(letter_spacing=1.2)),
                                                border=hairline(), border_radius=4,
                                                padding=ft.padding.symmetric(horizontal=10, vertical=3))],
                                  alignment=ft.MainAxisAlignment.CENTER))
            out.append(self.bubble(m, m.get("sender_kind") == mine_kind))
        return out

    # -------------------------------------------------------------- shared
    def _thread_view(self, route, heading, kind, intro, actions=None):
        """Экрани суҳбат: рӯйхати паёмҳо + майдони навиштан."""
        app = self.app
        IC = app.IC
        lv = ft.ListView(expand=True, spacing=8, auto_scroll=True,
                         padding=ft.padding.symmetric(horizontal=max(14, (app.width - 760) / 2), vertical=12))
        empty = ft.Container(ft.Column([
            ft.Container(ft.Icon(IC.CHAT_BUBBLE_OUTLINE_ROUNDED, size=36, color=C.PRIMARY), width=88, height=88,
                         border_radius=44, bgcolor=C.SURFACE, border=hairline(C.BORDER_FOCUS),
                         alignment=ft.alignment.center),
            ft.Text(intro[0], size=26, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF,
                    text_align=ft.TextAlign.CENTER),
            ft.Text(intro[1], size=14, color=C.SUB, text_align=ft.TextAlign.CENTER),
        ], horizontal_alignment=ft.CrossAxisAlignment.CENTER, spacing=12), padding=ft.padding.only(top=60),
            alignment=ft.alignment.center)
        loading = ft.Container(ft.ProgressRing(width=26, height=26, stroke_width=2.6, color=C.PRIMARY),
                               alignment=ft.alignment.center, padding=40)

        def paint():
            if self.conv_id is None:
                lv.controls = [loading]
            elif not self.items:
                lv.controls = [empty]
            else:
                lv.controls = self._bubbles(kind)

        paint()
        box = ft.TextField(hint_text="Паём нависед…", border_radius=8, filled=True, bgcolor=C.BG,
                           hint_style=ft.TextStyle(color=C.MUTED), color=C.TEXT, cursor_color=C.PRIMARY,
                           border_color=C.BORDER, focused_border_color=C.BORDER_FOCUS, multiline=True, min_lines=1,
                           max_lines=4, shift_enter=True, expand=True, text_size=15,
                           content_padding=ft.padding.symmetric(horizontal=18, vertical=12))
        send_btn = ft.Container(ft.Icon(IC.ARROW_UPWARD_ROUNDED, color=C.ON_PRIMARY, size=22), width=48, height=48,
                                border_radius=8, bgcolor=C.PRIMARY, alignment=ft.alignment.center, ink=True,
                                animate_scale=FAST, scale=1)

        def send(e=None):
            text_ = (box.value or "").strip()
            if not text_ or self.conv_id is None:
                return
            box.value = ""
            temp = {"id": -1, "body": text_, "sender_kind": kind, "created_at": _now_iso(), "pending": True}
            self.items.append(temp)
            paint()
            self.page.update()

            def work():
                try:
                    self.cloud.send_message(self.conv_id, text_, kind)
                except remote.ApiError as ex:
                    if temp in self.items:
                        self.items.remove(temp)
                    paint()
                    self.page.update()
                    app.toast(ex.message if ex.status else "Паём фиристода нашуд — интернетро санҷед", C.DANGER)
                    return
                self._pull(paint)

            app.bg(work)

        box.on_submit = send
        send_btn.on_click = send
        # ҷойи тугмаи акс барои оянда (ҳоло ғайрифаъол)
        attach = ft.Container(ft.Icon(IC.ATTACH_FILE_ROUNDED, color=C.MUTED, size=20), width=40, height=48,
                              alignment=ft.alignment.center, opacity=0.5, tooltip="Акс — ба зудӣ")
        bottom = ft.Row([attach, box, send_btn], spacing=8, vertical_alignment=ft.CrossAxisAlignment.END)
        view = app.sub_view(route, heading, lv, bottom, actions=actions)
        self._start_poll(route, paint)
        return view

    def _pull(self, paint):
        """Паёмҳои навро мегирад ва экранро нав мекунад."""
        if self.conv_id is None:
            return False
        try:
            rows = self.cloud.messages(self.conv_id, 0)
        except Exception:  # noqa: BLE001
            return False
        changed = [(r.get("id"), r.get("read_at")) for r in rows] != [
            (m.get("id"), m.get("read_at")) for m in self.items if not m.get("pending")] or any(
            m.get("pending") for m in self.items)
        if changed:
            self.items = rows
            self.last_id = rows[-1]["id"] if rows else 0
            paint()
            try:
                self.page.update()
            except Exception:  # noqa: BLE001
                pass
            self.cloud.mark_read(self.conv_id)
        return changed

    def _start_poll(self, route, paint):
        self.poll_token += 1
        token = self.poll_token
        app = self.app

        async def loop():
            while token == self.poll_token and (self.page.route or "") == route:
                await asyncio.sleep(POLL_SECONDS)
                if token != self.poll_token or (self.page.route or "") != route:
                    return
                await app.io(self._pull, paint)

        app.run_async(loop)

    # ----------------------------------------------------------- customer
    def customer_view(self):
        app = self.app
        IC = app.IC
        if not self.cloud.enabled or not self.cloud.logged_in:
            body = app.wrap(app.empty(IC.CHAT_BUBBLE_OUTLINE_ROUNDED, "Чат бо SHUMAN",
                                      "Барои навиштан ба мо ворид шавед — ҷавобҳо дар ҳамин ҷо ва дар ҳамаи "
                                      "дастгоҳҳои шумо нигоҳ дошта мешаванд.",
                                      "Ворид шудан", lambda e: app.require_login("/chat")), top=4)
            return app.sub_view("/chat", "Чат", body)
        first = self.conv_id is None or getattr(self, "_owner", None) != self.cloud.session.get("user_id")
        if first:
            self.conv_id, self.items = None, []
            self._owner = self.cloud.session.get("user_id")
        view = self._thread_view("/chat", "Чат бо SHUMAN", "customer",
                                 ("Салом! Чӣ хизмат?",
                                  "Дар бораи андоза, фармоиш ё расонидан нависед — мо ба зудӣ ҷавоб медиҳем."))
        if first:
            def open_conv():
                try:
                    self.conv_id = self.cloud.my_conversation("")
                except Exception as ex:  # noqa: BLE001
                    app.toast(getattr(ex, "message", "") or "Чат кушода нашуд", C.DANGER)
                    return
                self._pull(lambda: None)
                self.unread = 0
                app.dirty = True
                app.quiet_refresh()

            app.bg(open_conv)
        return view

    def refresh_unread(self):
        n = self.cloud.my_unread()
        if n != self.unread:
            self.unread = n
            return True
        return False

    # -------------------------------------------------------------- staff
    def inbox_view(self):
        app = self.app
        IC = app.IC
        flt = getattr(self, "inbox_filter", "all")
        if self.inbox is None:
            try:
                self.inbox = self.cloud.chat_inbox()
            except remote.ApiError as ex:
                return app.sub_view("/admin/chats", "Чатҳо", app.wrap(app.empty(
                    IC.LOCK_OUTLINE, "Дастрасӣ нест", ex.message or "Барои чат иҷозат лозим аст"), top=4))
        rows = self.inbox or []
        shown = [r for r in rows if flt == "all" or (flt == "unread" and r.get("staff_unread")) or
                 (flt == "resolved" and r.get("status") == "resolved")]

        def set_filter(k):
            self.inbox_filter = k
            app.refresh()

        chips = ft.Row([
            _pill("Ҳама", flt == "all", lambda e: set_filter("all")),
            _pill(f"Нохонда ({sum(1 for r in rows if r.get('staff_unread'))})", flt == "unread",
                  lambda e: set_filter("unread")),
            _pill("Ҳалшуда", flt == "resolved", lambda e: set_filter("resolved")),
        ], spacing=8, scroll=ft.ScrollMode.HIDDEN)
        items = [chips]
        if not shown:
            items.append(app.empty(IC.CHAT_BUBBLE_OUTLINE_ROUNDED, "Чат нест",
                                   "Вақте ки мизоҷон менависанд, суҳбатҳо дар ин ҷо пайдо мешаванд."))
        for r in shown:
            name = r.get("customer_name") or (r.get("customer_email") or "").split("@")[0] or "Мизоҷ"
            unread = int(r.get("staff_unread") or 0)
            items.append(card(ft.Row([
                ft.Container(ft.Text((name[:1] or "?").upper(), size=22, weight=ft.FontWeight.W_600,
                                     color=C.PRIMARY, font_family=SERIF), width=46, height=46, border_radius=23,
                             bgcolor=C.ACCENT_SOFT, border=hairline(C.BORDER_FOCUS), alignment=ft.alignment.center),
                ft.Column([
                    ft.Row([ft.Text(name, size=15, weight=ft.FontWeight.W_800, color=C.TEXT, expand=True,
                                    max_lines=1, overflow=ft.TextOverflow.ELLIPSIS),
                            ft.Text(_time(r.get("last_message_at")), size=11, color=C.SUB)]),
                    ft.Row([ft.Text(r.get("last_body") or "—", size=13, color=C.SUB, expand=True, max_lines=1,
                                    overflow=ft.TextOverflow.ELLIPSIS, data="no-i18n"),
                            ft.Container(ft.Text(str(unread), size=11, color=C.ON_PRIMARY,
                                                 weight=ft.FontWeight.W_700),
                                         bgcolor=C.PRIMARY, border_radius=4, visible=unread > 0,
                                         padding=ft.padding.symmetric(horizontal=7, vertical=2)),
                            ft.Icon(IC.CHECK_CIRCLE_OUTLINE, size=16, color=C.SUCCESS,
                                    visible=r.get("status") == "resolved")],
                           spacing=6),
                ], spacing=3, expand=True),
            ], spacing=12), padding=12, ink=True, on_click=lambda e, cid=r["id"]: self.open_thread(cid)))

        def reload(e=None):
            self.inbox = None
            app.refresh()

        return app.sub_view("/admin/chats", "Чатҳо", app.wrap(*items, spacing=10, top=4),
                            actions=[ft.IconButton(IC.REFRESH_ROUNDED, icon_color=C.PRIMARY, on_click=reload,
                                                   tooltip="Нав кардан")])

    def open_thread(self, cid):
        self.conv_id, self.items = int(cid), []
        self._owner = None
        self.app.go(f"/admin/chat/{cid}")

    def staff_thread_view(self, cid):
        app = self.app
        IC = app.IC
        cid = int(cid)
        row = next((r for r in (self.inbox or []) if r.get("id") == cid), {})
        name = row.get("customer_name") or (row.get("customer_email") or "").split("@")[0] or "Мизоҷ"
        if self.conv_id != cid or not self.items:
            self.conv_id = cid
            app.bg(lambda: self._pull(lambda: None) and app.quiet_refresh())
        resolved = row.get("status") == "resolved"

        def toggle(e):
            new = "open" if resolved else "resolved"

            def done():
                self.inbox = None
                app.toast("Суҳбат ҳал шуд ✓" if new == "resolved" else "Суҳбат боз кушода шуд")
                app.go("/admin/chats")

            app.admin.run(lambda: self.cloud.set_conversation_status(cid, new), reload=False, after=done)

        actions = [ft.IconButton(IC.TASK_ALT_ROUNDED if not resolved else IC.REPLAY_ROUNDED, icon_color=C.PRIMARY,
                                 tooltip="Ҳал шуд" if not resolved else "Боз кушодан", on_click=toggle)]
        return self._thread_view(f"/admin/chat/{cid}", name, "staff",
                                 ("Паём нест", "Суҳбат ҳоло холӣ аст."), actions=actions)


def _pill(label_, on, click):
    """Филтр: матн + хати биринҷии зери он барои интихобшуда."""
    return ft.Container(
        ft.Column([
            ft.Text(label_, size=13, weight=ft.FontWeight.W_600, color=C.PRIMARY if on else C.MUTED),
            ft.Container(height=1.5, width=None, bgcolor=C.PRIMARY if on else "#00000000", animate=FAST),
        ], spacing=6, tight=True, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        padding=ft.padding.symmetric(horizontal=12, vertical=8), on_click=click, ink=True, border_radius=6)


def _now_iso():
    import datetime as _dt

    return _dt.datetime.now(_dt.timezone.utc).isoformat()

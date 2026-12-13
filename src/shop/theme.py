"""SHUMAN — системаи тарҳ «Old Money Atelier»: рангҳо, ҳарфҳо, ҳаракат ва компонентҳо.

Палитра: эспрессо, чормағзи дуддодашуда, чарми коняк ва биринҷи кӯҳна. Ранги сабз умуман нест.
Ҳамаи рангҳо танҳо аз ҳамин ҷо гирифта мешаванд — дар дигар файлҳо рангҳои сахт навишта намешаванд.
"""
import flet as ft


class C:
    """Токенҳои ранг (номҳои кӯҳна барои мутобиқат нигоҳ дошта шудаанд)."""

    # заминаҳо
    BG = "#110F0D"            # --bg-canvas: Deep Espresso Obsidian
    SURFACE = "#191612"       # --bg-surface: Smoked Walnut
    SURFACE_2 = "#231E18"     # --bg-elevated: Dark Saddle
    # хатҳо
    BORDER = "#24D6C3A5"      # --border-subtle: rgba(214,195,165,.14)
    BORDER_FOCUS = "#8CC29B61"  # --border-focus: rgba(194,155,97,.55)
    # матн
    TEXT = "#F3ECE1"          # --text-primary: Warm Cashmere Ivory
    SUB = "#B5A895"           # --text-secondary: Muted Taupe
    MUTED = "#7E7263"         # --text-muted: Aged Stone
    # аксентҳо
    PRIMARY = "#C29B61"       # --accent-brass: Brushed Antique Brass
    PRIMARY_2 = "#9E7A45"     # --accent-brass-deep: Burnished Bronze
    ON_PRIMARY = "#110F0D"    # матн/икона рӯи биринҷ
    PRIMARY_SOFT = "#2A2219"  # заминаи нарми биринҷӣ (контейнерҳои икона)
    ACCENT = "#C29B61"
    ACCENT_SOFT = "#2F2419"   # биринҷ-коняк
    COGNAC = "#6E472B"        # --accent-cognac: Rich Cognac Leather
    # ҳолатҳо
    DANGER = "#D97A7A"        # матни Tailored Oxblood
    DANGER_FILL = "#8C2D2D"   # заминаи Tailored Oxblood
    DANGER_SOFT = "#2A1716"
    SUCCESS = "#C9B38C"       # --status-resolved: Warm Champagne (на сабз)
    SHADOW = "#33000000"
    # чат
    BUBBLE_CUSTOMER = "#231E18"
    BUBBLE_STORE = "#2F2419"
    # скелет
    SKELETON = "#272119"
    DARK = True


# Градиентҳои баннер: чарм, чормағз, коняк
HERO_GRADIENTS = [
    ["#2A2016", "#4A3420"],
    ["#231A12", "#6E472B"],
    ["#1B1713", "#3A2D20"],
]

# --- ҳарфҳо -----------------------------------------------------------------
SERIF = "Cormorant"   # сарлавҳаҳо, номи бренд, нархҳо (Cormorant Garamond)
SANS = "Inter"        # матн, формаҳо, навигатсия
FONTS = {
    "Cormorant": "fonts/Cormorant-SemiBold.ttf",
    "Inter": "fonts/Inter-Regular.otf",
}
LABEL_SPACING = 1.6   # ≈ 0.14em барои сарлавҳаҳои хурди ҳарфҳои калон

# --- андозаҳо ----------------------------------------------------------------
MAX_WIDTH = 1180
R_CARD = 12
R_CTRL = 8

# --- ҳаракат: cubic-bezier(0.22, 1, 0.36, 1) ≈ easeOutQuint, бе ҷаҳиш -----------
EASE = ft.AnimationCurve.EASE_OUT_QUINT
PRESS_MS = 140
ROUTE_MS = 260
FAST = ft.Animation(PRESS_MS, EASE)
NORMAL = ft.Animation(ROUTE_MS, EASE)
SPRING = ft.Animation(300, EASE)   # пештар ELASTIC — ҳоло бе ҷаҳиш


def set_dark(flag):  # noqa: ARG001 — як мавзӯи ягона; барои мутобиқат монд
    return None


def money(v):
    try:
        return f"{int(v):,}".replace(",", " ") + " смн"
    except (TypeError, ValueError):
        return "0 смн"


def _safe(cls, **kw):
    """Танҳо параметрҳоеро медиҳад, ки версияи насбшудаи Flet медонад."""
    import inspect

    try:
        params = inspect.signature(cls.__init__).parameters
        if not any(p.kind == p.VAR_KEYWORD for p in params.values()):
            kw = {k: v for k, v in kw.items() if k in params}
    except (TypeError, ValueError):
        pass
    return cls(**kw)


def app_theme():
    return _safe(
        ft.Theme,
        font_family=SANS,
        color_scheme_seed=C.PRIMARY,
        color_scheme=_safe(
            ft.ColorScheme,
            primary=C.PRIMARY, on_primary=C.ON_PRIMARY, secondary=C.COGNAC, on_secondary=C.TEXT,
            surface=C.SURFACE, on_surface=C.TEXT, error=C.DANGER, on_error=C.ON_PRIMARY,
            outline=C.BORDER, outline_variant=C.BORDER, surface_tint="#00000000",
            primary_container=C.ACCENT_SOFT, on_primary_container=C.TEXT,
            secondary_container=C.SURFACE_2, on_secondary_container=C.TEXT,
            surface_container_highest=C.SURFACE_2, inverse_surface=C.SURFACE_2, on_inverse_surface=C.TEXT,
        ),
        scaffold_bgcolor=C.BG,
        divider_color=C.BORDER,
        visual_density=ft.VisualDensity.COMFORTABLE,
        use_material3=True,
        page_transitions=ft.PageTransitionsTheme(   # гузариш: fade + андаке боло
            android=ft.PageTransitionTheme.FADE_UPWARDS,
            ios=ft.PageTransitionTheme.CUPERTINO,
            windows=ft.PageTransitionTheme.FADE_UPWARDS,
            macos=ft.PageTransitionTheme.FADE_UPWARDS,
            linux=ft.PageTransitionTheme.FADE_UPWARDS,
        ),
    )


def shadow(strength=1.0):
    """Баландии тоналӣ — сояи хеле нарм, на «неон»."""
    return [ft.BoxShadow(blur_radius=14 * strength, spread_radius=0, color=C.SHADOW,
                         offset=ft.Offset(0, 4 * strength))]


def hairline(color=None):
    return ft.border.all(1, color or C.BORDER)


# --- текст ------------------------------------------------------------------

def text(value, size=14, weight=None, color=None, **kw):
    return ft.Text(value, size=size, weight=weight, color=color or C.TEXT, **kw)


def title(value, size=22):
    """Сарлавҳаи таҳририяи serif."""
    return ft.Text(value, size=size + 4, weight=ft.FontWeight.W_600, color=C.TEXT, font_family=SERIF,
                   style=ft.TextStyle(letter_spacing=-0.3))


def serif(value, size=22, color=None, weight=ft.FontWeight.W_600, **kw):
    return ft.Text(value, size=size, weight=weight, color=color or C.TEXT, font_family=SERIF, **kw)


def label(value, color=None):
    """Сарлавҳаи хурди бахш: ҳарфҳои калон бо фосилаи ≈0.14em."""
    return ft.Text(value.upper(), size=11, weight=ft.FontWeight.W_600, color=color or C.PRIMARY,
                   style=ft.TextStyle(letter_spacing=LABEL_SPACING))


# --- тугмаҳо ----------------------------------------------------------------

def _btn(label_, on_click, icon, expand, height, bg, fg, border=None):
    return ft.Container(
        content=ft.Row(
            ([ft.Icon(icon, color=fg, size=19)] if icon else [])
            + [ft.Text(label_, color=fg, size=15, weight=ft.FontWeight.W_600,
                       style=ft.TextStyle(letter_spacing=0.3))],
            alignment=ft.MainAxisAlignment.CENTER, spacing=10, tight=not expand,
        ),
        bgcolor=bg, height=height, border_radius=R_CTRL, alignment=ft.alignment.center,
        on_click=on_click, ink=True, expand=expand, border=border,
        padding=ft.padding.symmetric(horizontal=22), animate=FAST, animate_scale=FAST, scale=1,
    )


def primary_button(label_, on_click, icon=None, expand=False, height=52):
    return _btn(label_, on_click, icon, expand, height, C.PRIMARY, C.ON_PRIMARY)


def ghost_button(label_, on_click, icon=None, expand=False, height=52, color=None):
    color = color or C.TEXT
    return _btn(label_, on_click, icon, expand, height, None, color, hairline())


def soft_button(label_, on_click, icon=None, expand=False, height=52):
    return _btn(label_, on_click, icon, expand, height, C.ACCENT_SOFT, C.PRIMARY, hairline(C.BORDER_FOCUS))


def danger_button(label_, on_click, icon=None, expand=False, height=52):
    return _btn(label_, on_click, icon, expand, height, C.DANGER_FILL, C.TEXT)


def circle_button(icon, on_click, size=44, bg=None, color=None, tooltip=None, badge=None):
    btn = ft.Container(
        ft.Icon(icon, color=color or C.TEXT, size=size * 0.46),
        width=size, height=size, border_radius=R_CTRL + 2, bgcolor=bg or C.SURFACE,
        alignment=ft.alignment.center, on_click=on_click, ink=True, tooltip=tooltip,
        border=hairline() if not bg else None,
    )
    if badge is None:
        return btn
    return ft.Stack([btn, ft.Container(badge, right=0, top=0)], width=size + 4, height=size + 4)


def chip(label_, selected, on_click, icon=None):
    fg = C.ON_PRIMARY if selected else C.SUB
    return ft.Container(
        content=ft.Row(([ft.Icon(icon, size=16, color=fg)] if icon else [])
                       + [ft.Text(label_, size=13, weight=ft.FontWeight.W_600, color=fg)], spacing=6, tight=True),
        bgcolor=C.PRIMARY if selected else C.SURFACE,
        border=hairline(C.PRIMARY if selected else C.BORDER),
        border_radius=R_CTRL, padding=ft.padding.symmetric(horizontal=14, vertical=9),
        on_click=on_click, ink=True, animate=FAST,
    )


def card(content, padding=16, radius=R_CARD, **kw):
    kw.setdefault("border", hairline())
    return ft.Container(content=content, bgcolor=C.SURFACE, border_radius=radius, padding=padding, **kw)


def badge(text_, bg, fg=None):
    return ft.Container(ft.Text(text_, size=10, weight=ft.FontWeight.W_700, color=fg or C.ON_PRIMARY,
                                style=ft.TextStyle(letter_spacing=1.0)),
                        bgcolor=bg, border_radius=4, padding=ft.padding.symmetric(horizontal=8, vertical=4))


def field(label_, value="", on_change=None, icon=None, keyboard=None, multiline=False, hint=None):
    return ft.TextField(
        label=label_, value=value, hint_text=hint, on_change=on_change, prefix_icon=icon,
        keyboard_type=keyboard, multiline=multiline, min_lines=2 if multiline else 1,
        max_lines=4 if multiline else 1, border_radius=R_CTRL, border_color=C.BORDER,
        focused_border_color=C.BORDER_FOCUS, filled=True, fill_color=C.SURFACE, text_size=15,
        cursor_color=C.PRIMARY, color=C.TEXT, label_style=ft.TextStyle(color=C.SUB),
        hint_style=ft.TextStyle(color=C.MUTED),
        content_padding=ft.padding.symmetric(horizontal=16, vertical=16),
    )


def skeleton(height=16, width=None, radius=R_CTRL):
    """Ҷойи холӣ ҳангоми бор шудан (ранги эспрессо → биринҷ)."""
    return ft.Container(height=height, width=width, border_radius=radius,
                        gradient=ft.LinearGradient(colors=[C.SURFACE, C.SKELETON, C.SURFACE]))

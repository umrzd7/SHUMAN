"""SHUMAN — системаи тарҳ: рангҳо (равшан / торик), аниматсияҳо ва компонентҳо."""
import flet as ft


class C:
    """Рангҳои ҷорӣ. set_dark() онҳоро иваз мекунад."""

    BG = "#F7F5F0"
    SURFACE = "#FFFFFF"
    SURFACE_2 = "#F0ECE3"
    TEXT = "#121614"
    SUB = "#6B726E"
    BORDER = "#E8E3D9"
    PRIMARY = "#103D2E"
    PRIMARY_2 = "#1F6B4F"
    ON_PRIMARY = "#FFFFFF"
    PRIMARY_SOFT = "#E2EDE6"
    ACCENT = "#C4964F"
    ACCENT_SOFT = "#F5EAD9"
    DANGER = "#C2412D"
    DANGER_SOFT = "#FBE6E1"
    SUCCESS = "#1E7B4F"
    SHADOW = "#14000000"
    DARK = False


_LIGHT = {k: v for k, v in vars(C).items() if k.isupper()}
_DARK = dict(
    BG="#0E1311", SURFACE="#171E1B", SURFACE_2="#212A26", TEXT="#F1EEE7", SUB="#9AA49F",
    BORDER="#27312D", PRIMARY="#5FBF8E", PRIMARY_2="#2E8A5F", ON_PRIMARY="#06120C",
    PRIMARY_SOFT="#1C3329", ACCENT="#D9AE6A", ACCENT_SOFT="#3A2F1F", DANGER="#F07A64",
    DANGER_SOFT="#3A1F1A", SUCCESS="#5FBF8E", SHADOW="#40000000", DARK=True,
)

# Градиентҳои баннер (ҳамеша торик — матни сафед)
HERO_GRADIENTS = [
    ["#0B2F23", "#1F6B4F"],
    ["#2A1D10", "#9C6B2F"],
    ["#14202B", "#2F5D7C"],
]

MAX_WIDTH = 1180
FAST = ft.Animation(180, ft.AnimationCurve.EASE_OUT)
NORMAL = ft.Animation(320, ft.AnimationCurve.EASE_OUT_CUBIC)
SPRING = ft.Animation(650, ft.AnimationCurve.ELASTIC_OUT)


def set_dark(flag):
    for k, v in (_DARK if flag else _LIGHT).items():
        setattr(C, k, v)


def money(v):
    try:
        return f"{int(v):,}".replace(",", " ") + " смн"
    except (TypeError, ValueError):
        return "0 смн"


def app_theme():
    return ft.Theme(
        color_scheme_seed=C.PRIMARY,
        color_scheme=ft.ColorScheme(primary=C.PRIMARY, secondary=C.ACCENT, surface=C.SURFACE,
                                    on_surface=C.TEXT),
        visual_density=ft.VisualDensity.COMFORTABLE,
        use_material3=True,
        page_transitions=ft.PageTransitionsTheme(
            android=ft.PageTransitionTheme.ZOOM,
            ios=ft.PageTransitionTheme.CUPERTINO,
            windows=ft.PageTransitionTheme.ZOOM,
            macos=ft.PageTransitionTheme.CUPERTINO,
            linux=ft.PageTransitionTheme.ZOOM,
        ),
    )


def shadow(strength=1.0):
    return [ft.BoxShadow(blur_radius=24 * strength, spread_radius=0, color=C.SHADOW,
                         offset=ft.Offset(0, 8 * strength))]


# --- текст ------------------------------------------------------------------

def text(value, size=14, weight=None, color=None, **kw):
    return ft.Text(value, size=size, weight=weight, color=color or C.TEXT, **kw)


def title(value, size=22):
    return ft.Text(value, size=size, weight=ft.FontWeight.W_800, color=C.TEXT)


def label(value, color=None):
    return ft.Text(value.upper(), size=11, weight=ft.FontWeight.W_700, color=color or C.ACCENT)


# --- тугмаҳо ----------------------------------------------------------------

def _btn(label_, on_click, icon, expand, height, bg, fg, border=None):
    return ft.Container(
        content=ft.Row(
            ([ft.Icon(icon, color=fg, size=20)] if icon else [])
            + [ft.Text(label_, color=fg, size=15, weight=ft.FontWeight.W_700)],
            alignment=ft.MainAxisAlignment.CENTER, spacing=10, tight=not expand,
        ),
        bgcolor=bg, height=height, border_radius=height / 2, alignment=ft.alignment.center,
        on_click=on_click, ink=True, expand=expand, border=border,
        padding=ft.padding.symmetric(horizontal=24), animate=FAST,
    )


def primary_button(label_, on_click, icon=None, expand=False, height=54):
    return _btn(label_, on_click, icon, expand, height, C.PRIMARY, C.ON_PRIMARY)


def ghost_button(label_, on_click, icon=None, expand=False, height=54, color=None):
    color = color or C.TEXT
    return _btn(label_, on_click, icon, expand, height, None, color, ft.border.all(1.5, C.BORDER))


def soft_button(label_, on_click, icon=None, expand=False, height=54):
    return _btn(label_, on_click, icon, expand, height, C.PRIMARY_SOFT, C.PRIMARY)


def circle_button(icon, on_click, size=44, bg=None, color=None, tooltip=None, badge=None):
    btn = ft.Container(
        ft.Icon(icon, color=color or C.TEXT, size=size * 0.48),
        width=size, height=size, border_radius=size / 2, bgcolor=bg or C.SURFACE,
        alignment=ft.alignment.center, on_click=on_click, ink=True, tooltip=tooltip,
        shadow=shadow(0.4) if not bg else None,
    )
    if badge is None:
        return btn
    return ft.Stack([btn, ft.Container(badge, right=0, top=0)], width=size + 4, height=size + 4)


def chip(label_, selected, on_click, icon=None):
    fg = C.ON_PRIMARY if selected else C.TEXT
    return ft.Container(
        content=ft.Row(([ft.Icon(icon, size=16, color=fg)] if icon else [])
                       + [ft.Text(label_, size=13, weight=ft.FontWeight.W_600, color=fg)], spacing=6, tight=True),
        bgcolor=C.PRIMARY if selected else C.SURFACE,
        border=ft.border.all(1, C.PRIMARY if selected else C.BORDER),
        border_radius=30, padding=ft.padding.symmetric(horizontal=16, vertical=10),
        on_click=on_click, ink=True, animate=FAST,
    )


def card(content, padding=16, radius=22, **kw):
    return ft.Container(content=content, bgcolor=C.SURFACE, border_radius=radius, padding=padding,
                        shadow=shadow(0.5), **kw)


def badge(text_, bg, fg=None):
    return ft.Container(ft.Text(text_, size=11, weight=ft.FontWeight.W_800, color=fg or "#FFFFFF"),
                        bgcolor=bg, border_radius=20, padding=ft.padding.symmetric(horizontal=9, vertical=4))


def field(label_, value="", on_change=None, icon=None, keyboard=None, multiline=False, hint=None):
    return ft.TextField(
        label=label_, value=value, hint_text=hint, on_change=on_change, prefix_icon=icon,
        keyboard_type=keyboard, multiline=multiline, min_lines=2 if multiline else 1,
        max_lines=4 if multiline else 1, border_radius=16, border_color=C.BORDER,
        focused_border_color=C.PRIMARY, filled=True, fill_color=C.SURFACE, text_size=15,
        cursor_color=C.PRIMARY, color=C.TEXT, label_style=ft.TextStyle(color=C.SUB),
        content_padding=ft.padding.symmetric(horizontal=16, vertical=16),
    )

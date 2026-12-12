"""Рангҳо ва услуби SHUMAN."""
import flet as ft

GREEN = "#0E3B28"
GREEN_2 = "#1C5A3E"
GREEN_SOFT = "#DCE6DF"
CREAM = "#F6F2EA"
SAND = "#ECE5D7"
CARD = "#FFFFFF"
INK = "#15201A"
MUTED = "#6F7A73"
LINE = "#E3DCCD"
GOLD = "#B8894A"
GOLD_SOFT = "#F3E7D3"
RED = "#B4412F"

MAX_WIDTH = 1180


def money(v):
    return f"{int(v):,}".replace(",", " ") + " смн"


def app_theme():
    return ft.Theme(
        color_scheme_seed=GREEN,
        color_scheme=ft.ColorScheme(primary=GREEN, secondary=GOLD, surface=CREAM),
        visual_density=ft.VisualDensity.COMFORTABLE,
        use_material3=True,
    )


def text(value, size=14, weight=None, color=INK, **kw):
    return ft.Text(value, size=size, weight=weight, color=color, **kw)


def title(value, size=20):
    return ft.Text(value, size=size, weight=ft.FontWeight.W_800, color=INK)


def primary_button(label, on_click, icon=None, expand=False, height=52):
    return ft.Container(
        content=ft.Row(
            ([ft.Icon(icon, color=CREAM, size=20)] if icon else [])
            + [ft.Text(label, color=CREAM, size=15, weight=ft.FontWeight.W_700)],
            alignment=ft.MainAxisAlignment.CENTER,
            spacing=10,
        ),
        bgcolor=GREEN,
        height=height,
        border_radius=14,
        alignment=ft.alignment.center,
        on_click=on_click,
        ink=True,
        expand=expand,
        padding=ft.padding.symmetric(horizontal=22),
    )


def ghost_button(label, on_click, icon=None, expand=False, height=52, color=GREEN):
    return ft.Container(
        content=ft.Row(
            ([ft.Icon(icon, color=color, size=20)] if icon else [])
            + [ft.Text(label, color=color, size=15, weight=ft.FontWeight.W_700)],
            alignment=ft.MainAxisAlignment.CENTER,
            spacing=10,
        ),
        border=ft.border.all(1.5, color),
        height=height,
        border_radius=14,
        alignment=ft.alignment.center,
        on_click=on_click,
        ink=True,
        expand=expand,
        padding=ft.padding.symmetric(horizontal=22),
    )


def chip(label, selected, on_click):
    return ft.Container(
        content=ft.Text(label, size=13, weight=ft.FontWeight.W_600, color=CREAM if selected else INK),
        bgcolor=GREEN if selected else CARD,
        border=ft.border.all(1, GREEN if selected else LINE),
        border_radius=30,
        padding=ft.padding.symmetric(horizontal=16, vertical=9),
        on_click=on_click,
        ink=True,
    )


def card(content, padding=16, **kw):
    return ft.Container(
        content=content,
        bgcolor=CARD,
        border_radius=18,
        padding=padding,
        border=ft.border.all(1, LINE),
        **kw,
    )


def field(label, value="", on_change=None, icon=None, keyboard=None, multiline=False, hint=None):
    return ft.TextField(
        label=label,
        value=value,
        hint_text=hint,
        on_change=on_change,
        prefix_icon=icon,
        keyboard_type=keyboard,
        multiline=multiline,
        min_lines=2 if multiline else 1,
        max_lines=4 if multiline else 1,
        border_radius=14,
        border_color=LINE,
        focused_border_color=GREEN,
        bgcolor=CARD,
        filled=True,
        fill_color=CARD,
        text_size=15,
        cursor_color=GREEN,
    )

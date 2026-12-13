"""SHUMAN — нуқтаи оғози барнома.

Иҷро кардан:   flet run src/main.py        (мизи корӣ)
               flet run --web src/main.py  (браузер)
"""
import flet as ft

from shop.app import main

if __name__ == "__main__":
    ft.app(target=main, assets_dir="assets")

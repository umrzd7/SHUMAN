"""SHUMAN — нуқтаи оғози барнома.

Иҷро кардан:   flet run src/main.py        (мизи корӣ)
               flet run --web src/main.py  (браузер)
"""
import os
import time

os.environ.setdefault("SHUMAN_T0", str(time.time()))  # вақти оғози Python (барои ченкунии суръати оғоз)

import flet as ft  # noqa: E402

from shop.app import main  # noqa: E402

if __name__ == "__main__":
    ft.app(target=main, assets_dir="assets")

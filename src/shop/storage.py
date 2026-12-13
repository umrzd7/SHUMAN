"""Нигоҳдории маҳаллӣ (client_storage) бе бастани экран.

Дар Android / Windows client_storage зуд кор мекунад ва мустақиман истифода мешавад.
Дар веб (Pyodide) даъвати синхронӣ то 5 сония интизор мешавад, бинобар ин дар оғоз
ҳамаи калидҳо асинхронӣ хонда мешаванд, баъд аз хотира истифода мешаванд ва навиштан
дар замина анҷом меёбад.
"""
import asyncio

from . import remote

KEYS = [
    "shuman.cart", "shuman.favs", "shuman.orders", "shuman.profile", "shuman.promo",
    "shuman.session", "shuman.pending_oauth", "shuman.cache.settings", "shuman.cache.products",
    "shuman.pref.dark", "shuman.cache.banners", "shuman.pref.lang", "shuman.promo_check", "shuman.cache.zones",
]


class KV:
    def __init__(self, page):
        self.page = page
        self.web = remote.IS_WEB
        self.cache = {}

    async def preload(self):
        if not self.web:
            return
        for k in KEYS:
            try:
                self.cache[k] = await self.page.client_storage.get_async(k)
            except Exception:
                self.cache[k] = None

    def get(self, key):
        if self.web:
            return self.cache.get(key)
        return self.page.client_storage.get(key)

    def set(self, key, value):
        if self.web:
            self.cache[key] = value
            self._spawn(self.page.client_storage.set_async(key, value))
            return True
        return self.page.client_storage.set(key, value)

    def remove(self, key):
        if self.web:
            self.cache[key] = None
            self._spawn(self.page.client_storage.remove_async(key))
            return True
        return self.page.client_storage.remove(key)

    @staticmethod
    def _spawn(coro):
        async def run():
            try:
                await coro
            except Exception:
                pass
        try:
            asyncio.ensure_future(run())
        except Exception:
            try:
                coro.close()
            except Exception:
                pass

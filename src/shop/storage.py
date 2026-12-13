"""Нигоҳдории маҳаллӣ (client_storage) бе бастани экран.

Даъвати синхронии `client_storage.get/set` дар Flet посухи клиентро интизор мешавад. Агар он аз дохили
корутина (масалан `async def main`) даъват шавад, ҳамон ҳалқаи asyncio-ро, ки бояд посухро қабул кунад,
мебандад — ҳар даъват то 5 сония «овезон» мемонад ва экран сафед мешавад.

Бинобар ин дар ҳамаи платформаҳо:
  • дар оғоз ҳамаи калидҳо ЯК БОР ва ҲАМЗАМОН асинхронӣ хонда мешаванд (preload);
  • баъд хондан аз хотира аст (фаврӣ);
  • навиштан ба хотира фавран ва ба дастгоҳ дар замина (бе интизорӣ) анҷом меёбад.
"""
import asyncio

from . import remote

KEYS = [
    "shuman.cart", "shuman.favs", "shuman.orders", "shuman.profile", "shuman.promo", "shuman.promo_check",
    "shuman.session", "shuman.pending_oauth", "shuman.cache.settings", "shuman.cache.products",
    "shuman.cache.banners", "shuman.cache.zones", "shuman.pref.dark", "shuman.pref.lang",
]


class KV:
    def __init__(self, page):
        self.page = page
        self.web = remote.IS_WEB
        self.cache = {}
        self.loaded = False

    async def preload(self, timeout=4.0):
        """Ҳамаи калидҳоро ҳамзамон мехонад (на якто-якто). Агар клиент ҷавоб надиҳад — бо холӣ идома."""
        async def one(k):
            try:
                return k, await self.page.client_storage.get_async(k)
            except Exception:  # noqa: BLE001
                return k, None

        try:
            pairs = await asyncio.wait_for(asyncio.gather(*(one(k) for k in KEYS)), timeout)
        except Exception:  # noqa: BLE001
            pairs = [(k, None) for k in KEYS]
        for k, v in pairs:
            self.cache.setdefault(k, v)
        self.loaded = True

    def get(self, key):
        if key in self.cache or self.loaded:
            return self.cache.get(key)
        # калиди номаълум ва ҳанӯз preload нашуда (масалан дар санҷишҳо) — мустақиман
        try:
            v = self.page.client_storage.get(key)
        except Exception:  # noqa: BLE001
            v = None
        self.cache[key] = v
        return v

    def set(self, key, value):
        self.cache[key] = value
        self._spawn(self.page.client_storage.set_async, key, value)
        return True

    def remove(self, key):
        self.cache[key] = None
        self._spawn(self.page.client_storage.remove_async, key)
        return True

    def _spawn(self, fn, *args):
        """Навиштан дар замина: аз ҳалқаи asyncio ё аз ҷараёни дигар — ҳеҷ гоҳ интизорӣ намекунад."""
        async def run():
            try:
                await fn(*args)
            except Exception:  # noqa: BLE001
                pass

        try:
            asyncio.get_running_loop()
            asyncio.ensure_future(run())
            return
        except RuntimeError:
            pass  # ҷараёни дигар (page.run_thread) — тавассути page.run_task
        try:
            self.page.run_task(run)
        except Exception:  # noqa: BLE001
            try:
                fn_sync = getattr(self.page.client_storage, fn.__name__.replace("_async", ""))
                fn_sync(*args)
            except Exception:  # noqa: BLE001
                pass

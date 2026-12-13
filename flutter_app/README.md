# SHUMAN 3 — Flutter (бета)

Барномаи мизоҷ бе Python: тезтар, APK хурдтар, сессия дар анбори рамзгузоришуда.
База ва ҳамаи қоидаҳои бехатарӣ — ҳамон Supabase (`supabase/migrations`).

## Дар компютер (VS Code)
1. `setup_flutter.bat`-ро (дар папкаи SHUMAN) ду бор пахш кунед — Git, VS Code, Android Studio, Flutter ва васлаҳо насб мешаванд.
2. Телефонро бо USB пайваст кунед (USB debugging), дар VS Code **F5** → барнома дар телефон кушода мешавад.
   Тағйир дар код → `r` (hot reload) — фавран дар телефон.

## Сохтори код
```
lib/
  main.dart        оғоз, Supabase, роҳҳо (routes)
  store.dart       ҳолат: каталог, сабад, дӯстдошта, фармоиш, ҳисоб
  models.dart      Product, Zone, Order, CartItem
  i18n.dart        се забон (assets/data/i18n.json — аз tools/export_flutter_data.py)
  theme.dart       рангҳо ва услуби «Old Money Atelier»
  widgets.dart     карточкаҳо, тугмаҳо, аниматсияҳо
  screens/         асосӣ, каталог, маҳсулот, сабад+фармоиш, фармоишҳо, профил, воридшавӣ, чат, саҳифаҳо
```
Тарҷумаҳоро дар `src/shop/i18n_data.py` илова кунед ва `python tools/export_flutter_data.py`-ро иҷро кунед.

## GitHub
Ҳар push ба `flutter_app/` → **Actions → SHUMAN 3 (Flutter)** → Releases → Latest: `SHUMAN.apk` ва `SHUMAN-windows.zip`.

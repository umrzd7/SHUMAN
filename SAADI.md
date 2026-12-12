# SAADI CLOUD — анбори аксҳои SHUMAN

SAADI CLOUD **анбори файлҳо** аст (Object Storage): файлҳоро дар дискҳои шумо нигоҳ
медорад. Базаи маълумот барои маҳсулот / фармоишҳо нест, бинобар ин тақсимот чунин аст:

| Чӣ | Дар куҷо |
|---|---|
| Аксҳои маҳсулот | **SAADI CLOUD** (агар пайваст бошад), вагарна Supabase Storage |
| Маҳсулот, фармоишҳо, танзимот, профилҳо | Supabase (PostgreSQL) |
| Воридшавӣ (почта, Google) | Supabase Auth — SAADI CLOUD ҳамин токенро қабул мекунад |

То пайваст кардани SAADI CLOUD аксҳо худкор ба Supabase Storage мераванд — ҳеҷ чиз кор
карданро бас намекунад. Баъд, вақте SAADI CLOUD дар сервер бошад, танҳо 3 сатрро пур кунед.

## Шартҳо
1. **SAADI CLOUD бояд аз интернет дастрас бошад** (HTTPS). Агар он танҳо дар компютер
   (`127.0.0.1`) бошад, телефонҳои мизоҷон аксҳоро дида наметавонанд.
   Роҳ: `deploy/compose.yaml` (Caddy + HTTPS) дар сервер / VPS бо домен, масалан `cloud.shuman.tj`.
2. Дар SAADI CLOUD ҳамон лоиҳаи Supabase-и SHUMAN-ро гузоред:
   ```
   SUPABASE_JWT_ISSUER   = https://<ref>.supabase.co/auth/v1
   SUPABASE_JWT_AUDIENCE = authenticated
   SUPABASE_JWKS_URL     = https://<ref>.supabase.co/auth/v1/.well-known/jwks.json
   ```
   (Supabase → Project Settings → JWT Keys: калиди асимметрӣ — ES256/RS256 — бояд фаъол бошад.)
3. `CORS_ALLOWED_ORIGINS` — сайти SHUMAN-ро илова кунед: `https://umrzd7.github.io`
   (бе он аксҳо дар версияи веб намебароянд; дар APK/EXE лозим нест).

## Қадамҳо
1. Дар дашборди SAADI CLOUD бо ҳамон почтаи админи SHUMAN ворид шавед.
2. Лоиҳа созед (масалан `SHUMAN`) → **ID**-и лоиҳаро нусха кунед.
3. Bucket созед: номаш `shuman-products`, **Public** ✔ (то мизоҷон аксҳоро бе ворид шудан бинанд).
4. Агар админи дигар ҳам бошад — ӯро ҳамчун узви лоиҳа бо нақши `developer` ё `admin` илова кунед.
5. Дар `src/shop/config.py`:
   ```python
   SAADI_URL = "https://cloud.shuman.tj"
   SAADI_PROJECT_ID = "…ID-и лоиҳа…"
   SAADI_BUCKET = "shuman-products"
   ```
6. Push ба GitHub → барномаи нав. Дар **Панели админ → Маҳсулот → Бор кардани акс**
   акс ба SAADI CLOUD меравад ва пайванди `…/api/v1/public/objects/<id>` худкор гузошта мешавад.

API-калиди SAADI (`saadi_…`) **дар барнома гузошта намешавад** — барнома токени админи
воридшударо истифода мебарад, чуноне ки дар `docs/api.md`-и SAADI CLOUD тавсия шудааст.

# Пайваст кардани сервер (Панели админ) — 5 дақиқа, ройгон

Пас аз ин шумо аз дохили барнома (**Профил → Панели админ**) метавонед:
- 📦 фармоишҳоро бинед ва ҳолаташонро иваз кунед (Тасдиқ шуд → Дар роҳ → Расонида шуд);
- 👕 маҳсулот илова кунед, нарх / ранг / андоза / аксро иваз кунед, пинҳон ё нест кунед;
- ☎️ WhatsApp, телефон, Telegram, Instagram, суроға, вақти корӣ;
- 🚚 нархи расонидан, рамзҳои тахфиф ва матни баннерро иваз кунед.

Тағйирот дар ҳамаи телефонҳо, Windows ва сайт **бе сохтани APK-и нав** пайдо мешавад.

## Қадамҳо
1. **supabase.com** → *Start your project* → бо GitHub ворид шавед → **New project**
   (номаш `shuman`, минтақа: *Singapore* ё *Frankfurt*, паролро нигоҳ доред).
2. **SQL Editor** → *New query* → тамоми файли `supabase.sql`-ро нусха кунед →
   дар сатри охир `YOUR_EMAIL@gmail.com`-ро ба почтаи худ иваз кунед → **Run**.
3. **Authentication → URL Configuration**:
   - *Site URL*: `https://umrzd7.github.io/SHUMAN/`
   - *Redirect URLs* → Add: `https://umrzd7.github.io/SHUMAN/**`
   (агар номи GitHub-и шумо дигар бошад — онро гузоред ва `AUTH_CALLBACK_URL`-ро дар config.py иваз кунед)
4. **Project Settings → API** (ё *Data API*): нусха кунед
   - **Project URL** (масалан `https://abcdxyz.supabase.co`)
   - **anon public** key (бо `eyJ...` сар мешавад) **ё** **Publishable key** (`sb_publishable_...`) —
     ҳардуяш кор мекунанд
5. Дар `src/shop/config.py`:
   ```python
   SUPABASE_URL = "https://abcdxyz.supabase.co"
   SUPABASE_ANON_KEY = "eyJ..."
   ```
6. `setup_git.bat`-ро ду бор пахш кунед — тағйиротро ба GitHub мефиристад.
   APK, EXE ва сайти нав худкор сохта мешаванд.
7. Барномаро кушоед → **Профил → Ворид шудан** → бо ҳамон почта сабт шавед (ё бо Google) →
   **Профил → Панели админ** →
   **Маҳсулот → «Бор кардани маҳсулоти намуна»** → баъд **Танзимот**-ро пур кунед.

## Воридшавӣ бо Google (ихтиёрӣ, 10 дақиқа)
1. **console.cloud.google.com** → лоиҳаи нав → *APIs & Services → OAuth consent screen*
   (External, номи барнома SHUMAN, почтаи шумо) → *Publish app*.
2. *Credentials → Create credentials → OAuth client ID → Web application*:
   - *Authorized redirect URIs*: `https://<ref>.supabase.co/auth/v1/callback`
     (дақиқ дар Supabase → Authentication → Providers → Google нишон дода шудааст)
3. *Client ID* ва *Client secret*-ро нусха кунед →
   Supabase → **Authentication → Providers → Google** → Enable → гузоред → Save.
4. Тамом. Дар барнома «Бо Google ворид шудан» браузерро мекушояд; пас аз интихоби ҳисоб
   саҳифаи `auth.html` «Тайёр!» менависад ва барнома худаш ворид мешавад.

Мизоҷон бо почта ҳам сабт шуда метавонанд. Агар нахоҳед, ки мактуби тасдиқ ояд:
Authentication → Providers → Email → *Confirm email* -ро хомӯш кунед.

## Аксҳо
Аз **Панели админ → Маҳсулот → Бор кардани акс** (дар барномаи Windows ё телефон).
Аксҳо ба SAADI CLOUD мераванд, агар пайваст бошад (**SAADI.md**), вагарна ба Supabase Storage
(bucket `products` — `supabase.sql` онро худаш месозад).

## Бехатарӣ
- Калиди **anon** кушода аст ва дар барнома будан метавонад — бе ворид шудан бо
  почтаи админ ҳеҷ кас маҳсулот, танзимот ё фармоишҳоро дида / иваз карда наметавонад.
- Калиди **service_role**-ро ҳеҷ гоҳ дар барнома нагузоред.
- Админ = почтае, ки дар ҷадвали `admins` аст. Админи дуюм: ӯ дар барнома сабт шавад, баъд дар SQL Editor:
  `insert into admins (email) values ('nav@gmail.com');`
- Агар сервер кор накунад ё интернет набошад, барнома бо маълумоти охирин кор мекунад.


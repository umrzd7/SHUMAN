-- =====================================================================
--  SHUMAN — базаи маълумот (Supabase → SQL Editor → New query → Run)
--  ⚠️  Дар охири файл почтаи (email) худро нависед — он почтаи АДМИН аст.
--  Ин файлро чанд бор иҷро кардан мумкин аст — маълумот нест намешавад.
-- =====================================================================

create table if not exists public.settings (
  key        text primary key,
  value      jsonb,
  updated_at timestamptz default now()
);

create table if not exists public.products (
  id          text primary key,
  name        text not null,
  category    text default 'tshirts',
  garment     text default 'tshirt',
  price       integer not null default 0,
  old_price   integer,
  colors      jsonb default '[]'::jsonb,
  sizes       jsonb default '[]'::jsonb,
  tags        jsonb default '[]'::jsonb,
  rating      numeric default 5,
  reviews     integer default 0,
  description text default '',
  image_url   text default '',
  active      boolean default true,
  sort        integer default 100,
  updated_at  timestamptz default now()
);

create table if not exists public.orders (
  id         bigint generated always as identity primary key,
  number     text unique not null,
  created_at timestamptz default now(),
  status     text default 'Қабул шуд',
  customer   jsonb,
  items      jsonb,
  subtotal   integer default 0,
  discount   integer default 0,
  promo      text default '',
  delivery   integer default 0,
  total      integer default 0
);

create table if not exists public.admins (
  email text primary key
);

-- Оё корбари ҳозира админ аст?
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

-- Мизоҷ ҳолати фармоишҳои худро аз рӯи рақам мебинад (на маълумоти дигаронро)
create or replace function public.order_statuses(nums text[])
returns table(number text, status text)
language sql stable security definer set search_path = public as $$
  select o.number, o.status from public.orders o where o.number = any(nums);
$$;

grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.order_statuses(text[]) to anon, authenticated;

alter table public.settings enable row level security;
alter table public.products enable row level security;
alter table public.orders   enable row level security;
alter table public.admins   enable row level security;

-- settings: ҳама мехонанд, танҳо админ иваз мекунад
drop policy if exists "settings_read"  on public.settings;
drop policy if exists "settings_admin" on public.settings;
create policy "settings_read"  on public.settings for select using (true);
create policy "settings_admin" on public.settings for all
  using (public.is_admin()) with check (public.is_admin());

-- products: ҳама маҳсулоти фаъолро мебинанд, админ ҳамаашро идора мекунад
drop policy if exists "products_read"  on public.products;
drop policy if exists "products_admin" on public.products;
create policy "products_read"  on public.products for select using (active or public.is_admin());
create policy "products_admin" on public.products for all
  using (public.is_admin()) with check (public.is_admin());

-- orders: ҳар кас фармоиш дода метавонад, танҳо админ мебинад ва иваз мекунад
drop policy if exists "orders_insert" on public.orders;
drop policy if exists "orders_admin"  on public.orders;
create policy "orders_insert" on public.orders for insert
  with check (status = 'Қабул шуд');
create policy "orders_admin"  on public.orders for all
  using (public.is_admin()) with check (public.is_admin());

-- admins: танҳо админ рӯйхатро мебинад (иловакунӣ — фақат аз ҳамин SQL Editor)
drop policy if exists "admins_read" on public.admins;
create policy "admins_read" on public.admins for select using (public.is_admin());

-- =====================  Ҳисобҳои мизоҷон  =====================
alter table public.orders add column if not exists user_id uuid default auth.uid()
  references auth.users (id) on delete set null;
create index if not exists orders_user_idx on public.orders (user_id);

drop policy if exists "orders_insert" on public.orders;
create policy "orders_insert" on public.orders for insert
  with check (status = 'Қабул шуд' and (user_id is null or user_id = auth.uid()));
drop policy if exists "orders_own" on public.orders;
create policy "orders_own" on public.orders for select using (user_id = auth.uid());

create table if not exists public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  name       text default '',
  phone      text default '',
  city       text default '',
  address    text default '',
  updated_at timestamptz default now()
);
alter table public.profiles enable row level security;
drop policy if exists "profiles_own"   on public.profiles;
drop policy if exists "profiles_admin" on public.profiles;
create policy "profiles_own" on public.profiles for all
  using (id = auth.uid()) with check (id = auth.uid());
create policy "profiles_admin" on public.profiles for select using (public.is_admin());

-- ============  Воридшавӣ бо Google дар барнома (PKCE handoff)  ============
-- Саҳифаи auth.html рамзи якдафъаинаро ин ҷо мегузорад, барнома онро мегирад.
-- Рамз бе "code_verifier"-и дохили барнома бефоида аст.
create table if not exists public.auth_handoff (
  sid        text primary key,
  code       text not null,
  created_at timestamptz default now()
);
alter table public.auth_handoff enable row level security;
drop policy if exists "handoff_insert" on public.auth_handoff;
create policy "handoff_insert" on public.auth_handoff for insert
  with check (length(sid) between 20 and 100 and length(code) between 8 and 300);

create or replace function public.take_auth_code(p_sid text) returns text
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  delete from public.auth_handoff where created_at < now() - interval '15 minutes';
  delete from public.auth_handoff where sid = p_sid returning code into c;
  return c;
end $$;
grant execute on function public.take_auth_code(text) to anon, authenticated;

-- ============  Аксҳо (Supabase Storage) — агар SAADI CLOUD набошад  ============
insert into storage.buckets (id, name, public) values ('products', 'products', true)
on conflict (id) do update set public = true;
drop policy if exists "shuman_products_admin" on storage.objects;
create policy "shuman_products_admin" on storage.objects for all to authenticated
  using (bucket_id = 'products' and public.is_admin())
  with check (bucket_id = 'products' and public.is_admin());

-- Дастрасии API (дар лоиҳаҳои нав худкор дода намешавад)
grant usage on schema public to anon, authenticated;
grant select on public.settings, public.products to anon, authenticated;
grant insert, update, delete on public.settings, public.products to authenticated;
grant select, insert on public.orders to anon, authenticated;
grant update, delete on public.orders to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select on public.admins to authenticated;
grant insert on public.auth_handoff to anon, authenticated;

-- ↓↓↓ ПОЧТАИ ХУДРО НАВИСЕД (ҳамон почтае, ки дар Authentication → Users илова мекунед) ↓↓↓
insert into public.admins (email) values ('saidusmonumarzoda5@gmail.com')
on conflict (email) do nothing;

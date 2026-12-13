-- =====================================================================
--  SHUMAN — Migration 002: RBAC, inventory, server-side orders, marketing,
--  support chat, notifications, reviews, legal pages, audit log.
--  Idempotent where practical. Applied on top of supabase.sql (001).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Private config (no client access at all)
-- ---------------------------------------------------------------------
create table if not exists public.app_config (key text primary key, value text not null);
alter table public.app_config enable row level security;
revoke all on public.app_config from anon, authenticated;
-- ⚠️ Дар лоиҳаи нав OWNER_EMAIL@example.com-ро ба почтаи соҳиби мағоза иваз кунед (дар репозиторий нагузоред).
insert into public.app_config (key, value) values ('owner_email', 'OWNER_EMAIL@example.com')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------
-- 1. Audit log
-- ---------------------------------------------------------------------
create table if not exists public.audit_logs (
  id          bigint generated always as identity primary key,
  actor       uuid,
  actor_email text,
  action      text not null,
  entity      text,
  entity_id   text,
  details     jsonb,
  created_at  timestamptz not null default now()
);
create index if not exists audit_logs_created_idx on public.audit_logs (created_at desc);
alter table public.audit_logs enable row level security;

create or replace function public.log_action(p_action text, p_entity text, p_entity_id text, p_details jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into audit_logs (actor, actor_email, action, entity, entity_id, details)
  values (auth.uid(), auth.jwt() ->> 'email', p_action, p_entity, p_entity_id, p_details);
end $$;
revoke all on function public.log_action(text, text, text, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. Roles (owner / super_admin / marketing)
-- ---------------------------------------------------------------------
create table if not exists public.user_roles (
  user_id        uuid primary key references auth.users (id) on delete cascade,
  role           text not null check (role in ('owner', 'super_admin', 'marketing')),
  suspended      boolean not null default false,
  support_access boolean not null default false,
  granted_by     uuid references auth.users (id) on delete set null,
  granted_at     timestamptz not null default now()
);
create unique index if not exists user_roles_one_owner on public.user_roles ((role)) where role = 'owner';
alter table public.user_roles enable row level security;

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from user_roles where user_id = auth.uid() and not suspended
$$;
create or replace function public.is_owner() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() = 'owner', false)
$$;
create or replace function public.is_super() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() in ('owner', 'super_admin'), false)
$$;
create or replace function public.is_marketing() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() in ('owner', 'super_admin', 'marketing'), false)
$$;
create or replace function public.can_support() returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_super() or exists (
    select 1 from user_roles where user_id = auth.uid() and not suspended
      and role = 'marketing' and support_access)
$$;
-- Compatibility: old policies and the app call is_admin() — it now means SUPER ADMIN (owner included).
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_super()
$$;
grant execute on function public.my_role(), public.is_owner(), public.is_super(), public.is_marketing(),
  public.can_support(), public.is_admin() to anon, authenticated;

drop policy if exists "roles_read" on public.user_roles;
create policy "roles_read" on public.user_roles for select using (user_id = auth.uid() or public.is_super());
-- No insert/update/delete policies: roles change only through the RPCs below.

-- The legacy email list no longer grants anything.
drop policy if exists "admins_read" on public.admins;
revoke all on public.admins from anon, authenticated;

-- Owner bootstrap: only a VERIFIED email equal to app_config.owner_email, only if no owner exists.
create or replace function public.bootstrap_owner() returns trigger
language plpgsql security definer set search_path = public as $$
declare oe text;
begin
  select value into oe from app_config where key = 'owner_email';
  if oe is not null and lower(new.email) = lower(oe) and new.email_confirmed_at is not null
     and not exists (select 1 from user_roles where role = 'owner') then
    insert into user_roles (user_id, role) values (new.id, 'owner')
    on conflict (user_id) do update set role = 'owner', suspended = false;
    insert into audit_logs (actor, actor_email, action, entity, entity_id, details)
    values (new.id, new.email, 'owner_bootstrap', 'user_roles', new.id::text, '{}'::jsonb);
  end if;
  return new;
end $$;
drop trigger if exists on_auth_user_owner on auth.users;
create trigger on_auth_user_owner after insert or update of email_confirmed_at, email on auth.users
for each row execute function public.bootstrap_owner();
-- If the owner already registered and confirmed earlier:
insert into public.user_roles (user_id, role)
select u.id, 'owner' from auth.users u, public.app_config c
where c.key = 'owner_email' and lower(u.email) = lower(c.value) and u.email_confirmed_at is not null
  and not exists (select 1 from public.user_roles where role = 'owner')
on conflict (user_id) do nothing;

-- Role management RPCs ---------------------------------------------------
create or replace function public.admin_set_role(p_email text, p_role text) returns void
language plpgsql security definer set search_path = public as $$
declare me text := public.my_role(); target uuid; cur text;
begin
  if me is null or me not in ('owner', 'super_admin') then raise exception 'forbidden'; end if;
  if p_role not in ('super_admin', 'marketing') then raise exception 'invalid_role'; end if;
  if p_role = 'super_admin' and me <> 'owner' then raise exception 'only_owner_can_grant_super_admin'; end if;
  select id into target from auth.users where lower(email) = lower(trim(p_email)) and email_confirmed_at is not null;
  if target is null then raise exception 'user_not_found_or_email_not_verified'; end if;
  if target = auth.uid() then raise exception 'cannot_change_own_role'; end if;
  select role into cur from user_roles where user_id = target;
  if cur = 'owner' then raise exception 'cannot_change_owner'; end if;
  if cur = 'super_admin' and me <> 'owner' then raise exception 'only_owner_can_change_super_admin'; end if;
  insert into user_roles (user_id, role, granted_by, suspended)
  values (target, p_role, auth.uid(), false)
  on conflict (user_id) do update set role = excluded.role, granted_by = excluded.granted_by,
    suspended = false, granted_at = now();
  perform public.log_action('role_granted', 'user_roles', target::text,
                            jsonb_build_object('email', p_email, 'role', p_role, 'previous', cur));
end $$;

create or replace function public.admin_revoke_role(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me text := public.my_role(); cur text;
begin
  if me is null or me not in ('owner', 'super_admin') then raise exception 'forbidden'; end if;
  select role into cur from user_roles where user_id = p_user;
  if cur is null then raise exception 'not_an_admin'; end if;
  if cur = 'owner' then raise exception 'cannot_revoke_owner'; end if;
  if cur = 'super_admin' and me <> 'owner' then raise exception 'only_owner_can_revoke_super_admin'; end if;
  delete from user_roles where user_id = p_user;
  perform public.log_action('role_revoked', 'user_roles', p_user::text, jsonb_build_object('role', cur));
end $$;

create or replace function public.admin_set_suspended(p_user uuid, p_suspended boolean) returns void
language plpgsql security definer set search_path = public as $$
declare me text := public.my_role(); cur text;
begin
  if me is null or me not in ('owner', 'super_admin') then raise exception 'forbidden'; end if;
  select role into cur from user_roles where user_id = p_user;
  if cur is null then raise exception 'not_an_admin'; end if;
  if cur = 'owner' then raise exception 'cannot_suspend_owner'; end if;
  if cur = 'super_admin' and me <> 'owner' then raise exception 'only_owner_can_suspend_super_admin'; end if;
  update user_roles set suspended = p_suspended where user_id = p_user;
  perform public.log_action(case when p_suspended then 'admin_suspended' else 'admin_reactivated' end,
                            'user_roles', p_user::text, jsonb_build_object('role', cur));
end $$;

create or replace function public.admin_set_support_access(p_user uuid, p_allowed boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'only_owner'; end if;
  update user_roles set support_access = p_allowed where user_id = p_user and role = 'marketing';
  if not found then raise exception 'not_a_marketing_admin'; end if;
  perform public.log_action('support_access_changed', 'user_roles', p_user::text,
                            jsonb_build_object('allowed', p_allowed));
end $$;

create or replace function public.admin_list_staff()
returns table (user_id uuid, email text, role text, suspended boolean, support_access boolean,
               granted_at timestamptz, granted_by_email text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_super() then raise exception 'forbidden'; end if;
  return query
    select r.user_id, u.email::text, r.role, r.suspended, r.support_access, r.granted_at, g.email::text
    from user_roles r join auth.users u on u.id = r.user_id left join auth.users g on g.id = r.granted_by
    order by case r.role when 'owner' then 0 when 'super_admin' then 1 else 2 end, r.granted_at;
end $$;

grant execute on function public.admin_set_role(text, text), public.admin_revoke_role(uuid),
  public.admin_set_suspended(uuid, boolean), public.admin_set_support_access(uuid, boolean),
  public.admin_list_staff() to authenticated;

-- ---------------------------------------------------------------------
-- 3. Profiles, addresses, account deletion requests
-- ---------------------------------------------------------------------
alter table public.profiles add column if not exists language text not null default 'tg'
  check (language in ('tg', 'ru', 'en'));
alter table public.profiles add column if not exists notify_orders boolean not null default true;
alter table public.profiles add column if not exists notify_promos boolean not null default false;
alter table public.profiles add column if not exists created_at timestamptz not null default now();

create table if not exists public.addresses (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  label      text not null default '' check (length(label) <= 60),
  city       text not null check (length(city) between 2 and 80),
  address    text not null check (length(address) between 4 and 300),
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.addresses enable row level security;
drop policy if exists "addresses_own" on public.addresses;
create policy "addresses_own" on public.addresses for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.addresses to authenticated;

create table if not exists public.deletion_requests (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  reason     text not null default '' check (length(reason) <= 1000),
  status     text not null default 'pending' check (status in ('pending', 'done', 'rejected')),
  created_at timestamptz not null default now()
);
alter table public.deletion_requests enable row level security;
drop policy if exists "deletion_own_insert" on public.deletion_requests;
drop policy if exists "deletion_read" on public.deletion_requests;
drop policy if exists "deletion_super_update" on public.deletion_requests;
create policy "deletion_own_insert" on public.deletion_requests for insert with check (user_id = auth.uid());
create policy "deletion_read" on public.deletion_requests for select using (user_id = auth.uid() or public.is_super());
create policy "deletion_super_update" on public.deletion_requests for update using (public.is_super());
grant select, insert on public.deletion_requests to authenticated;
grant update on public.deletion_requests to authenticated;

-- ---------------------------------------------------------------------
-- 4. Catalog: categories, collections, product extensions, variants (inventory)
-- ---------------------------------------------------------------------
create table if not exists public.categories (
  id      text primary key check (id ~ '^[a-z0-9_-]{2,40}$'),
  name    text not null,
  name_ru text not null default '',
  name_en text not null default '',
  icon    text not null default 'CHECKROOM',
  sort    integer not null default 100,
  active  boolean not null default true
);
insert into public.categories (id, name, name_ru, name_en, icon, sort) values
  ('tshirts', 'Футболкаҳо', 'Футболки', 'T-shirts', 'CHECKROOM', 10),
  ('shirts', 'Куртаҳо', 'Рубашки', 'Shirts', 'DRY_CLEANING', 20),
  ('hoodies', 'Худиҳо', 'Худи', 'Hoodies', 'AC_UNIT', 30),
  ('sweaters', 'Свитерҳо', 'Свитеры', 'Sweaters', 'WAVES', 40),
  ('jackets', 'Курткаҳо', 'Куртки', 'Jackets', 'SHIELD_MOON', 50),
  ('pants', 'Шимҳо', 'Брюки', 'Trousers', 'STRAIGHTEN', 60),
  ('accessories', 'Аксессуарҳо', 'Аксессуары', 'Accessories', 'STAR_OUTLINE', 70)
on conflict (id) do nothing;

create table if not exists public.collections (
  id          text primary key check (id ~ '^[a-z0-9_-]{2,40}$'),
  name        text not null,
  description text not null default '',
  image_url   text not null default '',
  sort        integer not null default 100,
  active      boolean not null default true
);

alter table public.products add column if not exists images jsonb not null default '[]'::jsonb;
alter table public.products add column if not exists video_url text not null default '';
alter table public.products add column if not exists collection text references public.collections (id) on delete set null;
alter table public.products add column if not exists specs text not null default '';
alter table public.products add column if not exists care text not null default '';
alter table public.products add column if not exists featured boolean not null default false;
alter table public.products add column if not exists publish_at timestamptz;
alter table public.products add column if not exists sold_count integer not null default 0;
alter table public.products drop constraint if exists products_price_check;
alter table public.products add constraint products_price_check check (price >= 0 and price <= 1000000);
alter table public.products drop constraint if exists products_old_price_check;
alter table public.products add constraint products_old_price_check check (old_price is null or old_price >= 0);

create table if not exists public.product_variants (
  id         bigint generated always as identity primary key,
  product_id text not null references public.products (id) on delete cascade,
  color      text not null check (length(color) between 1 and 40),
  size       text not null check (length(size) between 1 and 20),
  stock      integer not null default 0 check (stock >= 0),
  sku        text not null default '',
  unique (product_id, color, size)
);
create index if not exists product_variants_product_idx on public.product_variants (product_id);
-- Initial stock for the existing sample products (10 per colour/size; edit in the admin panel).
insert into public.product_variants (product_id, color, size, stock)
select p.id, c.value, s.value, 10
from public.products p, jsonb_array_elements_text(p.colors) c, jsonb_array_elements_text(p.sizes) s
on conflict (product_id, color, size) do nothing;

alter table public.categories enable row level security;
alter table public.collections enable row level security;
alter table public.product_variants enable row level security;
drop policy if exists "categories_read" on public.categories;
drop policy if exists "categories_admin" on public.categories;
create policy "categories_read" on public.categories for select using (active or public.is_super());
create policy "categories_admin" on public.categories for all using (public.is_super()) with check (public.is_super());
drop policy if exists "collections_read" on public.collections;
drop policy if exists "collections_admin" on public.collections;
create policy "collections_read" on public.collections for select using (active or public.is_marketing());
create policy "collections_admin" on public.collections for all using (public.is_super()) with check (public.is_super());
drop policy if exists "variants_read" on public.product_variants;
drop policy if exists "variants_admin" on public.product_variants;
create policy "variants_read" on public.product_variants for select using (true);
create policy "variants_admin" on public.product_variants for all using (public.is_super()) with check (public.is_super());
-- Products: hidden or not-yet-published products are invisible to the public.
drop policy if exists "products_read" on public.products;
create policy "products_read" on public.products for select
  using ((active and (publish_at is null or publish_at <= now())) or public.is_marketing());

grant select on public.categories, public.collections, public.product_variants to anon, authenticated;
grant insert, update, delete on public.categories, public.collections, public.product_variants to authenticated;

-- ---------------------------------------------------------------------
-- 5. Delivery zones and discount codes
-- ---------------------------------------------------------------------
create table if not exists public.delivery_zones (
  id        bigint generated always as identity primary key,
  name      text not null unique check (length(name) between 2 and 60),
  fee       integer not null default 0 check (fee >= 0),
  free_from integer not null default 0 check (free_from >= 0),
  active    boolean not null default true,
  sort      integer not null default 100
);
insert into public.delivery_zones (name, fee, free_from, sort) values
  ('Душанбе', 20, 500, 10), ('Хуҷанд', 45, 0, 20), ('Бохтар', 45, 0, 30), ('Кӯлоб', 45, 0, 40),
  ('Ҳисор', 45, 0, 50), ('Турсунзода', 45, 0, 60), ('Ваҳдат', 45, 0, 70), ('Истаравшан', 45, 0, 80),
  ('Панҷакент', 45, 0, 90), ('Хоруғ', 45, 0, 100), ('Дигар', 45, 0, 110)
on conflict (name) do nothing;
alter table public.delivery_zones enable row level security;
drop policy if exists "zones_read" on public.delivery_zones;
drop policy if exists "zones_admin" on public.delivery_zones;
create policy "zones_read" on public.delivery_zones for select using (active or public.is_super());
create policy "zones_admin" on public.delivery_zones for all using (public.is_super()) with check (public.is_super());
grant select on public.delivery_zones to anon, authenticated;
grant insert, update, delete on public.delivery_zones to authenticated;

create table if not exists public.discount_codes (
  code       text primary key check (code ~ '^[A-Z0-9_-]{3,30}$'),
  kind       text not null default 'percent' check (kind in ('percent', 'amount')),
  value      integer not null check (value > 0),
  min_total  integer not null default 0 check (min_total >= 0),
  max_uses   integer check (max_uses is null or max_uses > 0),
  used       integer not null default 0,
  starts_at  timestamptz,
  ends_at    timestamptz,
  active     boolean not null default true,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (kind <> 'percent' or value <= 90)
);
alter table public.discount_codes enable row level security;
drop policy if exists "codes_admin" on public.discount_codes;
create policy "codes_admin" on public.discount_codes for all using (public.is_super()) with check (public.is_super());
grant select, insert, update, delete on public.discount_codes to authenticated;

create or replace function public._discount_for(p_code text, p_subtotal integer, p_lock boolean)
returns integer language plpgsql security definer set search_path = public as $$
declare d discount_codes;
begin
  if p_code is null or trim(p_code) = '' then return 0; end if;
  if p_lock then
    select * into d from discount_codes where code = upper(trim(p_code)) for update;
  else
    select * into d from discount_codes where code = upper(trim(p_code));
  end if;
  if not found or not d.active or (d.starts_at is not null and d.starts_at > now())
     or (d.ends_at is not null and d.ends_at <= now())
     or (d.max_uses is not null and d.used >= d.max_uses) then
    raise exception 'promo_invalid';
  end if;
  if p_subtotal < d.min_total then raise exception 'promo_min_total:%', d.min_total; end if;
  if d.kind = 'percent' then return least(p_subtotal, round(p_subtotal * d.value / 100.0)::int); end if;
  return least(p_subtotal, d.value);
end $$;
revoke all on function public._discount_for(text, integer, boolean) from public, anon, authenticated;

create or replace function public.check_promo(p_code text, p_subtotal integer) returns integer
language sql stable security definer set search_path = public as $$
  select public._discount_for(p_code, greatest(p_subtotal, 0), false)
$$;
grant execute on function public.check_promo(text, integer) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 6. Orders: snapshots, status history, notes, payment collection
-- ---------------------------------------------------------------------
drop policy if exists "orders_insert" on public.orders;
drop policy if exists "orders_admin" on public.orders;
drop policy if exists "orders_own" on public.orders;
revoke insert, update, delete on public.orders from anon, authenticated;

alter table public.orders alter column status set default 'new';
update public.orders set status = 'new' where status not in
  ('new', 'confirmed', 'processing', 'packed', 'shipped', 'delivered', 'cancelled', 'returned');
alter table public.orders drop constraint if exists orders_status_check;
alter table public.orders add constraint orders_status_check check (status in
  ('new', 'confirmed', 'processing', 'packed', 'shipped', 'delivered', 'cancelled', 'returned'));
alter table public.orders add column if not exists client_token uuid unique;
alter table public.orders add column if not exists phone text not null default '';
alter table public.orders add column if not exists city text not null default '';
alter table public.orders add column if not exists payment_method text not null default 'cash';
alter table public.orders add column if not exists payment_status text not null default 'unpaid'
  check (payment_status in ('unpaid', 'paid', 'refunded'));
alter table public.orders add column if not exists amount_collected integer not null default 0;
alter table public.orders add column if not exists paid_at timestamptz;
alter table public.orders add column if not exists delivered_at timestamptz;
alter table public.orders add column if not exists cancelled_at timestamptz;
alter table public.orders add column if not exists updated_at timestamptz not null default now();
create unique index if not exists orders_number_uidx on public.orders (number);
create index if not exists orders_created_idx on public.orders (created_at desc);
create index if not exists orders_phone_idx on public.orders (phone);

create policy "orders_admin" on public.orders for select using (public.is_super());
create policy "orders_own" on public.orders for select using (user_id = auth.uid());

create table if not exists public.order_items (
  id         bigint generated always as identity primary key,
  order_id   bigint not null references public.orders (id) on delete cascade,
  product_id text,                       -- no FK: the snapshot survives product deletion
  name       text not null,
  color      text not null,
  size       text not null,
  unit_price integer not null,
  qty        integer not null check (qty > 0),
  line_total integer not null,
  image_url  text not null default ''
);
create index if not exists order_items_order_idx on public.order_items (order_id);
alter table public.order_items enable row level security;
drop policy if exists "order_items_read" on public.order_items;
create policy "order_items_read" on public.order_items for select using (
  public.is_super() or exists (select 1 from orders o where o.id = order_id and o.user_id = auth.uid()));
grant select on public.order_items to authenticated;

create table if not exists public.order_status_history (
  id          bigint generated always as identity primary key,
  order_id    bigint not null references public.orders (id) on delete cascade,
  from_status text,
  to_status   text not null,
  actor       uuid,
  actor_email text,
  note        text not null default '',
  created_at  timestamptz not null default now()
);
create index if not exists order_history_order_idx on public.order_status_history (order_id);
alter table public.order_status_history enable row level security;
drop policy if exists "order_history_read" on public.order_status_history;
create policy "order_history_read" on public.order_status_history for select using (
  public.is_super() or exists (select 1 from orders o where o.id = order_id and o.user_id = auth.uid()));
grant select on public.order_status_history to authenticated;

create table if not exists public.order_notes (
  id           bigint generated always as identity primary key,
  order_id     bigint not null references public.orders (id) on delete cascade,
  author       uuid default auth.uid(),
  author_email text default (auth.jwt() ->> 'email'),
  note         text not null check (length(note) between 1 and 2000),
  created_at   timestamptz not null default now()
);
alter table public.order_notes enable row level security;
drop policy if exists "order_notes_admin" on public.order_notes;
create policy "order_notes_admin" on public.order_notes for all using (public.is_super())
  with check (public.is_super() and author = auth.uid());
grant select, insert on public.order_notes to authenticated;

-- ---------------------------------------------------------------------
-- 7. Notifications
-- ---------------------------------------------------------------------
create table if not exists public.notifications (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  kind       text not null default 'info',
  title      text not null,
  body       text not null default '',
  link       text not null default '',
  read_at    timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_idx on public.notifications (user_id, created_at desc);
alter table public.notifications enable row level security;
drop policy if exists "notifications_own" on public.notifications;
create policy "notifications_own" on public.notifications for select using (user_id = auth.uid());
grant select on public.notifications to authenticated;

create or replace function public.notify_user(p_user uuid, p_kind text, p_title text, p_body text, p_link text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  insert into notifications (user_id, kind, title, body, link) values (p_user, p_kind, p_title, p_body, coalesce(p_link, ''));
end $$;
revoke all on function public.notify_user(uuid, text, text, text, text) from public, anon, authenticated;

create or replace function public.notify_staff(p_kind text, p_title text, p_body text, p_link text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into notifications (user_id, kind, title, body, link)
  select user_id, p_kind, p_title, p_body, coalesce(p_link, '') from user_roles
  where not suspended and role in ('owner', 'super_admin');
end $$;
revoke all on function public.notify_staff(text, text, text, text) from public, anon, authenticated;

create or replace function public.mark_notifications_read(p_ids bigint[]) returns void
language sql security definer set search_path = public as $$
  update notifications set read_at = now()
  where user_id = auth.uid() and read_at is null and (p_ids is null or id = any (p_ids))
$$;
grant execute on function public.mark_notifications_read(bigint[]) to authenticated;

-- ---------------------------------------------------------------------
-- 8. Order placement (server-side prices, stock locking, idempotency)
-- ---------------------------------------------------------------------
create or replace function public.status_label(p text) returns text language sql immutable as $$
  select case p when 'new' then 'Қабул шуд' when 'confirmed' then 'Тасдиқ шуд' when 'processing' then 'Омода мешавад'
    when 'packed' then 'Бастабандӣ шуд' when 'shipped' then 'Дар роҳ' when 'delivered' then 'Расонида шуд'
    when 'cancelled' then 'Бекор шуд' when 'returned' then 'Баргардонида шуд' else p end
$$;

create or replace function public.create_order(p_token uuid, p_items jsonb, p_customer jsonb, p_promo text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  existing orders; o_id bigint; o_number text; it jsonb; v product_variants; pr products;
  qty int; subtotal int := 0; discount int := 0; delivery int := 0; total int;
  zone delivery_zones; name_ text; phone_ text; digits text; city_ text; addr text; comment_ text; pay text;
  lines jsonb := '[]'::jsonb; attempts int := 0; recent int;
begin
  if p_token is null then raise exception 'token_required'; end if;
  select * into existing from orders where client_token = p_token;
  if found then  -- repeated click / network retry: return the same order
    return jsonb_build_object('number', existing.number, 'total', existing.total, 'subtotal', existing.subtotal,
      'discount', existing.discount, 'delivery', existing.delivery, 'status', existing.status, 'duplicate', true);
  end if;

  name_ := trim(coalesce(p_customer ->> 'name', ''));
  phone_ := trim(coalesce(p_customer ->> 'phone', ''));
  digits := regexp_replace(phone_, '\D', '', 'g');
  city_ := trim(coalesce(p_customer ->> 'city', ''));
  addr := trim(coalesce(p_customer ->> 'address', ''));
  comment_ := left(trim(coalesce(p_customer ->> 'comment', '')), 500);
  pay := coalesce(p_customer ->> 'payment', 'cash');
  if length(name_) not between 2 and 80 then raise exception 'invalid_name'; end if;
  if length(digits) not between 9 and 15 then raise exception 'invalid_phone'; end if;
  if length(addr) not between 4 and 300 then raise exception 'invalid_address'; end if;
  if pay <> 'cash' then raise exception 'invalid_payment'; end if;
  select * into zone from delivery_zones where name = city_ and active;
  if not found then raise exception 'invalid_city'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'invalid_items';
  end if;
  select count(*) into recent from orders where phone = digits and created_at > now() - interval '1 hour';
  if recent >= 5 then raise exception 'too_many_orders'; end if;

  -- Lock variants in a fixed order so simultaneous orders cannot oversell or deadlock.
  for it in
    select value from jsonb_array_elements(p_items)
    order by value ->> 'product_id', value ->> 'color', value ->> 'size'
  loop
    qty := coalesce((it ->> 'qty')::int, 0);
    if qty not between 1 and 20 then raise exception 'invalid_qty'; end if;
    select * into pr from products where id = it ->> 'product_id'
      and active and (publish_at is null or publish_at <= now());
    if not found then raise exception 'product_unavailable:%', it ->> 'product_id'; end if;
    select * into v from product_variants
      where product_id = pr.id and color = it ->> 'color' and size = it ->> 'size' for update;
    if not found or v.stock < qty then
      raise exception 'out_of_stock:% (%, %)', pr.name, it ->> 'color', it ->> 'size';
    end if;
    update product_variants set stock = stock - qty where id = v.id;
    update products set sold_count = sold_count + qty where id = pr.id;
    subtotal := subtotal + pr.price * qty;
    lines := lines || jsonb_build_object('product_id', pr.id, 'name', pr.name, 'color', v.color, 'size', v.size,
      'unit_price', pr.price, 'qty', qty, 'line_total', pr.price * qty,
      'image_url', coalesce(nullif(pr.image_url, ''), coalesce(pr.images ->> 0, '')));
  end loop;

  discount := public._discount_for(p_promo, subtotal, true);
  if discount > 0 then update discount_codes set used = used + 1 where code = upper(trim(p_promo)); end if;
  delivery := case when zone.free_from > 0 and subtotal - discount >= zone.free_from then 0 else zone.fee end;
  total := subtotal - discount + delivery;

  loop
    attempts := attempts + 1;
    o_number := 'SH-' || to_char(now() at time zone 'Asia/Dushanbe', 'YYMMDD') || '-'
                || lpad((floor(random() * 100000))::int::text, 5, '0');
    begin
      insert into orders (number, status, customer, items, subtotal, discount, promo, delivery, total,
                          client_token, phone, city, payment_method, user_id)
      values (o_number, 'new',
              jsonb_build_object('name', name_, 'phone', phone_, 'city', city_, 'address', addr,
                                 'comment', comment_, 'payment', pay),
              lines, subtotal, discount, upper(coalesce(trim(p_promo), '')), delivery, total,
              p_token, digits, city_, pay, auth.uid())
      returning id into o_id;
      exit;
    exception when unique_violation then
      if attempts > 5 then raise; end if;
      select * into existing from orders where client_token = p_token;
      if found then
        return jsonb_build_object('number', existing.number, 'total', existing.total, 'duplicate', true);
      end if;
    end;
  end loop;

  insert into order_items (order_id, product_id, name, color, size, unit_price, qty, line_total, image_url)
  select o_id, l ->> 'product_id', l ->> 'name', l ->> 'color', l ->> 'size', (l ->> 'unit_price')::int,
         (l ->> 'qty')::int, (l ->> 'line_total')::int, l ->> 'image_url'
  from jsonb_array_elements(lines) l;
  insert into order_status_history (order_id, from_status, to_status, actor, actor_email, note)
  values (o_id, null, 'new', auth.uid(), auth.jwt() ->> 'email', 'created');
  if auth.uid() is not null then
    update profiles set name = name_ where id = auth.uid() and coalesce(name, '') = '';
    perform public.notify_user(auth.uid(), 'order', 'Фармоиш қабул шуд', o_number || ' · ' || total || ' смн', '/orders');
  end if;
  perform public.notify_staff('order', 'Фармоиши нав ' || o_number, name_ || ' · ' || total || ' смн', '/admin/orders');
  return jsonb_build_object('number', o_number, 'total', total, 'subtotal', subtotal, 'discount', discount,
                            'delivery', delivery, 'status', 'new', 'duplicate', false);
end $$;
grant execute on function public.create_order(uuid, jsonb, jsonb, text) to anon, authenticated;

-- Guests track their orders with the secret client tokens stored on their device (not guessable numbers).
drop function if exists public.order_statuses(text[]);
create or replace function public.orders_by_tokens(p_tokens uuid[])
returns table (number text, status text, total integer, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select o.number, o.status, o.total, o.created_at from orders o where o.client_token = any (p_tokens[1:100])
$$;
grant execute on function public.orders_by_tokens(uuid[]) to anon, authenticated;

create or replace function public.admin_set_order_status(p_order bigint, p_status text, p_note text default '')
returns void language plpgsql security definer set search_path = public as $$
declare o orders; allowed text[];
begin
  if not public.is_super() then raise exception 'forbidden'; end if;
  select * into o from orders where id = p_order for update;
  if not found then raise exception 'order_not_found'; end if;
  allowed := case o.status
    when 'new' then array['confirmed', 'cancelled']
    when 'confirmed' then array['processing', 'packed', 'shipped', 'cancelled']
    when 'processing' then array['packed', 'shipped', 'cancelled']
    when 'packed' then array['shipped', 'cancelled']
    when 'shipped' then array['delivered', 'returned', 'cancelled']
    when 'delivered' then array['returned']
    else array[]::text[] end;
  if not (p_status = any (allowed)) then raise exception 'invalid_transition:%->%', o.status, p_status; end if;
  if p_status in ('cancelled', 'returned') then  -- give the stock back exactly once
    update product_variants v set stock = v.stock + i.qty
    from order_items i where i.order_id = o.id and v.product_id = i.product_id and v.color = i.color and v.size = i.size;
    update products p set sold_count = greatest(0, p.sold_count - s.q)
    from (select product_id, sum(qty) q from order_items where order_id = o.id group by product_id) s where p.id = s.product_id;
  end if;
  update orders set status = p_status, updated_at = now(),
    delivered_at = case when p_status = 'delivered' then now() else delivered_at end,
    cancelled_at = case when p_status = 'cancelled' then now() else cancelled_at end
  where id = o.id;
  insert into order_status_history (order_id, from_status, to_status, actor, actor_email, note)
  values (o.id, o.status, p_status, auth.uid(), auth.jwt() ->> 'email', coalesce(p_note, ''));
  perform public.log_action('order_status', 'orders', o.number, jsonb_build_object('from', o.status, 'to', p_status));
  perform public.notify_user(o.user_id, 'order', 'Фармоиш ' || o.number, public.status_label(p_status), '/orders');
end $$;

create or replace function public.admin_record_payment(p_order bigint, p_amount integer) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  if not public.is_super() then raise exception 'forbidden'; end if;
  if p_amount is null or p_amount < 0 then raise exception 'invalid_amount'; end if;
  select * into o from orders where id = p_order for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.status in ('cancelled', 'returned') then raise exception 'order_cancelled'; end if;
  update orders set amount_collected = p_amount, payment_status = case when p_amount > 0 then 'paid' else 'unpaid' end,
    paid_at = case when p_amount > 0 then now() else null end, updated_at = now() where id = o.id;
  perform public.log_action('payment_recorded', 'orders', o.number, jsonb_build_object('amount', p_amount));
end $$;
grant execute on function public.admin_set_order_status(bigint, text, text), public.admin_record_payment(bigint, integer)
  to authenticated;

-- ---------------------------------------------------------------------
-- 9. Statistics (real data only; COD revenue counted only when collected)
-- ---------------------------------------------------------------------
create or replace function public.admin_stats(p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.is_super() then raise exception 'forbidden'; end if;
  with o as (select * from orders where created_at >= p_from and created_at < p_to)
  select jsonb_build_object(
    'orders_total', (select count(*) from o),
    'by_status', (select coalesce(jsonb_object_agg(status, c), '{}'::jsonb) from (select status, count(*) c from o group by status) s),
    'placed_value', (select coalesce(sum(total), 0) from o where status not in ('cancelled', 'returned')),
    'delivered_value', (select coalesce(sum(total), 0) from o where status = 'delivered'),
    'collected', (select coalesce(sum(amount_collected), 0) from o where payment_status = 'paid'),
    'avg_order', (select coalesce(round(avg(total)), 0) from o where status not in ('cancelled', 'returned')),
    'customers_total', (select count(*) from auth.users u where not exists (select 1 from user_roles r where r.user_id = u.id)),
    'customers_new', (select count(*) from auth.users u where u.created_at >= p_from and u.created_at < p_to
                      and not exists (select 1 from user_roles r where r.user_id = u.id)),
    'products_total', (select count(*) from products),
    'products_active', (select count(*) from products where active),
    'low_stock', (select count(*) from product_variants where stock between 1 and 3),
    'out_of_stock', (select count(*) from product_variants where stock = 0),
    'active_banners', (select count(*) from banners where status = 'published' and active
                       and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now())),
    'daily', (select coalesce(jsonb_agg(d order by d ->> 'day'), '[]'::jsonb) from (
                select jsonb_build_object('day', to_char(date_trunc('day', created_at), 'YYYY-MM-DD'),
                  'orders', count(*), 'value', coalesce(sum(total) filter (where status not in ('cancelled', 'returned')), 0),
                  'collected', coalesce(sum(amount_collected) filter (where payment_status = 'paid'), 0)) d
                from o group by date_trunc('day', created_at)) x),
    'top_products', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (
                select i.name, sum(i.qty) qty, sum(i.line_total) value from order_items i join o on o.id = i.order_id
                where o.status not in ('cancelled', 'returned') group by i.name order by sum(i.qty) desc limit 10) t),
    'top_categories', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (
                select coalesce(p.category, '—') category, sum(i.qty) qty from order_items i join o on o.id = i.order_id
                left join products p on p.id = i.product_id where o.status not in ('cancelled', 'returned')
                group by p.category order by sum(i.qty) desc limit 10) t)
  ) into r;
  return r;
end $$;
grant execute on function public.admin_stats(timestamptz, timestamptz) to authenticated;

create or replace function public.admin_list_customers(p_search text default '')
returns table (user_id uuid, email text, name text, phone text, created_at timestamptz,
               orders_count bigint, orders_value bigint, last_order timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_super() then raise exception 'forbidden'; end if;
  return query
    select u.id, u.email::text, coalesce(p.name, ''), coalesce(p.phone, ''), u.created_at,
           count(o.id), coalesce(sum(o.total) filter (where o.status not in ('cancelled', 'returned')), 0)::bigint,
           max(o.created_at)
    from auth.users u left join profiles p on p.id = u.id left join orders o on o.user_id = u.id
    where coalesce(p_search, '') = '' or u.email ilike '%' || p_search || '%' or coalesce(p.name, '') ilike '%' || p_search || '%'
       or coalesce(p.phone, '') ilike '%' || p_search || '%'
    group by u.id, u.email, p.name, p.phone, u.created_at
    order by u.created_at desc limit 500;
end $$;
grant execute on function public.admin_list_customers(text) to authenticated;

-- ---------------------------------------------------------------------
-- 10. Marketing: banners / campaigns / announcements
-- ---------------------------------------------------------------------
create table if not exists public.banners (
  id          bigint generated always as identity primary key,
  kind        text not null default 'banner' check (kind in ('banner', 'announcement', 'campaign')),
  title       text not null check (length(title) between 1 and 120),
  subtitle    text not null default '' check (length(subtitle) <= 300),
  badge       text not null default '' check (length(badge) <= 40),
  image_url   text not null default '',
  cta_label   text not null default '' check (length(cta_label) <= 40),
  target      text not null default '' check (length(target) <= 300),
  position    text not null default 'home_top' check (position in ('home_top', 'home_middle', 'catalog_top', 'announcement')),
  priority    integer not null default 100,
  discount    text not null default '' check (length(discount) <= 60),
  starts_at   timestamptz,
  ends_at     timestamptz,
  status      text not null default 'draft' check (status in ('draft', 'published', 'archived')),
  active      boolean not null default true,
  impressions bigint not null default 0,
  clicks      bigint not null default 0,
  created_by  uuid default auth.uid() references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at)
);
alter table public.banners enable row level security;
drop policy if exists "banners_public" on public.banners;
drop policy if exists "banners_staff_read" on public.banners;
drop policy if exists "banners_insert" on public.banners;
drop policy if exists "banners_update" on public.banners;
drop policy if exists "banners_delete" on public.banners;
create policy "banners_public" on public.banners for select using (status = 'published' and active
  and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()));
create policy "banners_staff_read" on public.banners for select using (public.is_marketing());
create policy "banners_insert" on public.banners for insert with check (public.is_marketing() and created_by = auth.uid());
create policy "banners_update" on public.banners for update
  using (public.is_super() or (public.is_marketing() and created_by = auth.uid()))
  with check (public.is_super() or (public.is_marketing() and created_by = auth.uid()));
create policy "banners_delete" on public.banners for delete
  using (public.is_super() or (public.is_marketing() and created_by = auth.uid() and status <> 'published'));
grant select on public.banners to anon, authenticated;
grant insert, delete on public.banners to authenticated;
-- Counters are changed only by banner_track: clients may update every column except them.
revoke update on public.banners from authenticated;
grant update (kind, title, subtitle, badge, image_url, cta_label, target, position, priority, discount,
              starts_at, ends_at, status, active, updated_at) on public.banners to authenticated;

create or replace function public.banner_track(p_id bigint, p_kind text) returns void
language sql security definer set search_path = public as $$
  update banners set impressions = impressions + case when p_kind = 'view' then 1 else 0 end,
                     clicks = clicks + case when p_kind = 'click' then 1 else 0 end
  where id = p_id and status = 'published' and active
$$;
grant execute on function public.banner_track(bigint, text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 11. Company settings: only SUPER ADMIN; validated
-- ---------------------------------------------------------------------
create or replace function public.validate_setting() returns trigger
language plpgsql as $$
declare v text := case when jsonb_typeof(new.value) = 'string' then new.value #>> '{}' else null end;
begin
  if new.key in ('whatsapp', 'phone') and coalesce(v, '') <> '' then
    if length(regexp_replace(v, '\D', '', 'g')) not between 9 and 15 or v !~ '^[+0-9 ()-]+$' then
      raise exception 'invalid_phone:%', new.key;
    end if;
  elsif new.key in ('instagram', 'website') and coalesce(v, '') <> '' and v ~ '^https?://' then
    if v !~ '^https?://[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/.*)?$' then raise exception 'invalid_url:%', new.key; end if;
  elsif new.key = 'email' and coalesce(v, '') <> '' then
    if v !~ '^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$' then raise exception 'invalid_email'; end if;
  elsif new.key = 'telegram' and coalesce(v, '') <> '' then
    if v !~ '^(@?[A-Za-z0-9_]{4,32}|https://t\.me/[A-Za-z0-9_+/-]+)$' then raise exception 'invalid_telegram'; end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists settings_validate on public.settings;
create trigger settings_validate before insert or update on public.settings
for each row execute function public.validate_setting();

-- ---------------------------------------------------------------------
-- 12. Legal & information pages
-- ---------------------------------------------------------------------
create table if not exists public.pages (
  slug       text primary key check (slug ~ '^[a-z0-9-]{2,40}$'),
  title      text not null,
  body       text not null default '',
  updated_at timestamptz not null default now()
);
insert into public.pages (slug, title, body) values
  ('privacy', 'Сиёсати махфият', 'Мо маълумоти шахсии шуморо (ном, телефон, суроға, почта) танҳо барои иҷрои фармоиш ва тамос бо шумо истифода мебарем ва ба шахсони сеюм намедиҳем, ба истиснои хадамоти расонидан барои супоридани фармоиш. Барои нест кардани ҳисоб ва маълумот аз бахши «Профил» дархост фиристед.'),
  ('terms', 'Шартҳои истифода', 'Нархҳо бо сомонӣ (TJS) нишон дода шудаанд. Фармоиш пас аз тасдиқи менеҷер иҷро мешавад. Пардохт ҳангоми гирифтан анҷом дода мешавад.'),
  ('delivery', 'Сиёсати расонидан', 'Нархи расонидан аз шаҳр вобаста аст ва ҳангоми расмиятдарории фармоиш нишон дода мешавад. Менеҷер вақти расониданро бо шумо тасдиқ мекунад.'),
  ('returns', 'Иваз ва баргардонидан', 'Маҳсулотро дар давоми 14 рӯз, агар пӯшида нашуда бошад ва тамғаҳо боқӣ бошанд, иваз кардан ё баргардонидан мумкин аст. Барои ин бо мо тамос гиред.'),
  ('contacts', 'Тамос', 'Маълумоти тамос дар поёни ин саҳифа нишон дода мешавад.')
on conflict (slug) do nothing;
alter table public.pages enable row level security;
drop policy if exists "pages_read" on public.pages;
drop policy if exists "pages_admin" on public.pages;
create policy "pages_read" on public.pages for select using (true);
create policy "pages_admin" on public.pages for all using (public.is_super()) with check (public.is_super());
grant select on public.pages to anon, authenticated;
grant insert, update, delete on public.pages to authenticated;

-- ---------------------------------------------------------------------
-- 13. Reviews (verified buyers only, moderated)
-- ---------------------------------------------------------------------
create table if not exists public.product_reviews (
  id         bigint generated always as identity primary key,
  product_id text not null references public.products (id) on delete cascade,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  author     text not null default '' check (length(author) <= 60),
  rating     integer not null check (rating between 1 and 5),
  body       text not null default '' check (length(body) <= 2000),
  status     text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  unique (product_id, user_id)
);
alter table public.product_reviews enable row level security;
drop policy if exists "reviews_read" on public.product_reviews;
drop policy if exists "reviews_insert" on public.product_reviews;
drop policy if exists "reviews_moderate" on public.product_reviews;
drop policy if exists "reviews_delete" on public.product_reviews;
create policy "reviews_read" on public.product_reviews for select
  using (status = 'approved' or user_id = auth.uid() or public.is_super());
create policy "reviews_insert" on public.product_reviews for insert with check (
  user_id = auth.uid() and status = 'pending' and exists (
    select 1 from orders o join order_items i on i.order_id = o.id
    where o.user_id = auth.uid() and o.status = 'delivered' and i.product_id = product_reviews.product_id));
create policy "reviews_moderate" on public.product_reviews for update using (public.is_super()) with check (public.is_super());
create policy "reviews_delete" on public.product_reviews for delete using (public.is_super() or user_id = auth.uid());
grant select on public.product_reviews to anon, authenticated;
grant insert, update, delete on public.product_reviews to authenticated;

-- ---------------------------------------------------------------------
-- 14. Support chat
-- ---------------------------------------------------------------------
create table if not exists public.conversations (
  id              bigint generated always as identity primary key,
  customer_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  subject         text not null default '' check (length(subject) <= 120),
  status          text not null default 'open' check (status in ('open', 'resolved')),
  assigned_to     uuid references auth.users (id) on delete set null,
  order_number    text not null default '',
  created_at      timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  customer_unread integer not null default 0,
  staff_unread    integer not null default 0
);
create index if not exists conversations_customer_idx on public.conversations (customer_id);
create index if not exists conversations_last_idx on public.conversations (last_message_at desc);
alter table public.conversations enable row level security;
drop policy if exists "conv_read" on public.conversations;
drop policy if exists "conv_insert" on public.conversations;
drop policy if exists "conv_staff_update" on public.conversations;
create policy "conv_read" on public.conversations for select using (customer_id = auth.uid() or public.can_support());
create policy "conv_insert" on public.conversations for insert with check (customer_id = auth.uid() and status = 'open');
create policy "conv_staff_update" on public.conversations for update using (public.can_support()) with check (public.can_support());
grant select, insert, update on public.conversations to authenticated;

create table if not exists public.messages (
  id              bigint generated always as identity primary key,
  conversation_id bigint not null references public.conversations (id) on delete cascade,
  sender_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  sender_kind     text not null check (sender_kind in ('customer', 'staff')),
  body            text not null default '' check (length(body) <= 4000),
  image_url       text not null default '',
  created_at      timestamptz not null default now(),
  read_at         timestamptz,
  check (length(body) > 0 or image_url <> '')
);
create index if not exists messages_conv_idx on public.messages (conversation_id, created_at);
alter table public.messages enable row level security;
drop policy if exists "msg_read" on public.messages;
drop policy if exists "msg_insert" on public.messages;
create policy "msg_read" on public.messages for select using (exists (
  select 1 from conversations c where c.id = conversation_id and (c.customer_id = auth.uid() or public.can_support())));
create policy "msg_insert" on public.messages for insert with check (
  sender_id = auth.uid() and exists (select 1 from conversations c where c.id = conversation_id and (
    (sender_kind = 'customer' and c.customer_id = auth.uid()) or (sender_kind = 'staff' and public.can_support()))));
grant select, insert on public.messages to authenticated;

create or replace function public.on_message() returns trigger
language plpgsql security definer set search_path = public as $$
declare c conversations;
begin
  select * into c from conversations where id = new.conversation_id;
  if new.sender_kind = 'customer' then
    update conversations set last_message_at = new.created_at, staff_unread = staff_unread + 1, status = 'open'
    where id = c.id;
    if c.staff_unread = 0 then
      perform public.notify_staff('chat', 'Паёми нав аз мизоҷ', left(new.body, 120), '/admin/chats/' || c.id);
    end if;
  else
    update conversations set last_message_at = new.created_at, customer_unread = customer_unread + 1,
      assigned_to = coalesce(assigned_to, new.sender_id) where id = c.id;
    perform public.notify_user(c.customer_id, 'chat', 'Ҷавоб аз SHUMAN', left(new.body, 120), '/chat');
  end if;
  return new;
end $$;
drop trigger if exists messages_after_insert on public.messages;
create trigger messages_after_insert after insert on public.messages for each row execute function public.on_message();

create or replace function public.chat_mark_read(p_conversation bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c conversations;
begin
  select * into c from conversations where id = p_conversation;
  if not found then raise exception 'not_found'; end if;
  if c.customer_id = auth.uid() then
    update messages set read_at = now() where conversation_id = c.id and sender_kind = 'staff' and read_at is null;
    update conversations set customer_unread = 0 where id = c.id;
  elsif public.can_support() then
    update messages set read_at = now() where conversation_id = c.id and sender_kind = 'customer' and read_at is null;
    update conversations set staff_unread = 0 where id = c.id;
  else
    raise exception 'forbidden';
  end if;
end $$;
grant execute on function public.chat_mark_read(bigint) to authenticated;

-- Staff names visible in chats (email of the sender only; never another user's private data).
create or replace function public.chat_staff_names(p_ids uuid[])
returns table (user_id uuid, label text)
language sql stable security definer set search_path = public as $$
  select r.user_id, coalesce(nullif(p.name, ''), 'SHUMAN') from user_roles r left join profiles p on p.id = r.user_id
  where r.user_id = any (p_ids)
$$;
grant execute on function public.chat_staff_names(uuid[]) to authenticated;

-- ---------------------------------------------------------------------
-- 15. Audit triggers on sensitive tables
-- ---------------------------------------------------------------------
create or replace function public.audit_row() returns trigger
language plpgsql security definer set search_path = public as $$
declare rec jsonb; old_j jsonb; new_j jsonb; changed jsonb := '{}'::jsonb; k text; ident text;
begin
  -- Stock movements caused by customer orders are recorded in order history, not here.
  if tg_table_name = 'product_variants' and not public.is_marketing() then return coalesce(new, old); end if;
  new_j := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  old_j := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  rec := coalesce(new_j, old_j);
  ident := coalesce(rec ->> 'id', rec ->> 'key', rec ->> 'slug', rec ->> 'code', rec ->> 'user_id', '');
  if tg_op = 'UPDATE' then
    for k in select jsonb_object_keys(new_j) loop
      if k not in ('updated_at', 'impressions', 'clicks', 'sold_count') and (new_j -> k) is distinct from (old_j -> k) then
        changed := changed || jsonb_build_object(k, jsonb_build_object('from', old_j -> k, 'to', new_j -> k));
      end if;
    end loop;
    if changed = '{}'::jsonb then return new; end if;
  end if;
  insert into audit_logs (actor, actor_email, action, entity, entity_id, details)
  values (auth.uid(), auth.jwt() ->> 'email', lower(tg_op), tg_table_name, ident,
          case when tg_op = 'UPDATE' then changed else rec end);
  return coalesce(new, old);
end $$;

do $$
declare t text;
begin
  foreach t in array array['products', 'product_variants', 'settings', 'banners', 'discount_codes', 'delivery_zones',
                           'pages', 'categories', 'collections']
  loop
    execute format('drop trigger if exists audit_%1$s on public.%1$s', t);
    execute format('create trigger audit_%1$s after insert or update or delete on public.%1$s
                    for each row execute function public.audit_row()', t);
  end loop;
end $$;

drop policy if exists "audit_read" on public.audit_logs;
create policy "audit_read" on public.audit_logs for select using (public.is_super());
grant select on public.audit_logs to authenticated;

-- ---------------------------------------------------------------------
-- 16. Storage: limits and per-role write access
-- ---------------------------------------------------------------------
update storage.buckets set file_size_limit = 10485760,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'video/mp4']
where id = 'products';
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('banners', 'banners', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat', 'chat', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "shuman_banners_write" on storage.objects;
create policy "shuman_banners_write" on storage.objects for all to authenticated
  using (bucket_id = 'banners' and public.is_marketing())
  with check (bucket_id = 'banners' and public.is_marketing());
-- Chat images: path "<conversation_id>/<file>"; only the conversation's customer or support staff.
drop policy if exists "shuman_chat_rw" on storage.objects;
create policy "shuman_chat_rw" on storage.objects for all to authenticated
  using (bucket_id = 'chat' and exists (select 1 from public.conversations c
         where c.id::text = split_part(name, '/', 1) and (c.customer_id = auth.uid() or public.can_support())))
  with check (bucket_id = 'chat' and exists (select 1 from public.conversations c
         where c.id::text = split_part(name, '/', 1) and (c.customer_id = auth.uid() or public.can_support())));

-- ---------------------------------------------------------------------
-- 17. Settings: the old flat promo list is replaced by discount_codes
-- ---------------------------------------------------------------------
delete from public.settings where key = 'promo_codes';

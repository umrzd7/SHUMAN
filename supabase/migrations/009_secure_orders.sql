-- =====================================================================
--  SHUMAN — Migration 009: бехатарии фармоишҳо ва махфият
--   • фармоиш танҳо барои корбари воридшуда (почтаи тасдиқшуда)
--   • ҳар маҳсулот (ранг + андоза) ҳадди аксар 5 дона дар як фармоиш
--   • анбор ҳангоми фармоиш КАМ НАМЕШАВАД — танҳо пас аз тасдиқи пардохт
--   • ҳудуди фармоишҳои кушода / соатбайъ барои ҳар корбар
--   • ҳангоми бекоркунӣ рамзи тахфиф ва анбор бармегарданд
--   • banner_track: як бор дар як рӯз барои ҳар корбар (накрутка нест)
--   • client_errors: хатогиҳои барнома барои админ
--   • дастрасии anon танҳо ба витрина; индексҳо ва RLS тезтар
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Анбор: аломати «аз анбор кам шуд»
-- ---------------------------------------------------------------------
alter table public.orders add column if not exists stock_deducted boolean not null default false;
-- Фармоишҳои кӯҳна дар вақти сохтан аз анбор кам шуда буданд
update public.orders set stock_deducted = true
 where not stock_deducted and status not in ('cancelled', 'returned') and created_at < now();

-- ---------------------------------------------------------------------
-- 2. Сохтани фармоиш
-- ---------------------------------------------------------------------
create or replace function public.create_order(p_token uuid, p_items jsonb, p_customer jsonb, p_promo text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  existing orders; o_id bigint; o_number text; it jsonb; v product_variants; pr products; qty int;
  subtotal int := 0; discount int := 0; delivery int := 0; total int; zone delivery_zones;
  name_ text; phone_ text; digits text; city_ text; addr text; comment_ text; pay text;
  lines jsonb := '[]'::jsonb; attempts int := 0; recent int; open_n int; n_items int;
begin
  if me is null then raise exception 'login_required'; end if;
  if not exists (select 1 from auth.users u where u.id = me and u.email_confirmed_at is not null) then
    raise exception 'email_not_verified';
  end if;
  if p_token is null then raise exception 'token_required'; end if;

  select * into existing from orders where client_token = p_token;
  if found then
    if existing.user_id is distinct from me then raise exception 'token_conflict'; end if;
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

  n_items := case when jsonb_typeof(p_items) = 'array' then jsonb_array_length(p_items) else 0 end;
  if n_items not between 1 and 20 then raise exception 'invalid_items'; end if;
  -- як вариант дар як фармоиш танҳо як сатр
  if (select count(distinct (x ->> 'product_id', x ->> 'color', x ->> 'size')) from jsonb_array_elements(p_items) x) <> n_items then
    raise exception 'invalid_items';
  end if;

  -- ҳудудҳо: на зиёда аз 3 фармоиш дар соат ва 3 фармоиши пардохтнашудаи кушода
  select count(*) into recent from orders where user_id = me and created_at > now() - interval '1 hour';
  if recent >= 3 then raise exception 'too_many_orders'; end if;
  select count(*) into recent from orders where phone = digits and created_at > now() - interval '1 hour';
  if recent >= 5 then raise exception 'too_many_orders'; end if;
  select count(*) into open_n from orders
   where user_id = me and payment_status = 'unpaid' and status not in ('delivered', 'cancelled', 'returned');
  if open_n >= 3 then raise exception 'too_many_open_orders'; end if;

  for it in select value from jsonb_array_elements(p_items) order by value ->> 'product_id', value ->> 'color', value ->> 'size' loop
    qty := coalesce((it ->> 'qty')::int, 0);
    if qty not between 1 and 5 then raise exception 'invalid_qty'; end if;
    select * into pr from products where id = it ->> 'product_id' and active and (publish_at is null or publish_at <= now());
    if not found then raise exception 'product_unavailable:%', it ->> 'product_id'; end if;
    select * into v from product_variants where product_id = pr.id and color = it ->> 'color' and size = it ->> 'size';
    -- танҳо санҷиш: анбор пас аз тасдиқи пардохт кам мешавад
    if not found or v.stock < qty then
      raise exception 'out_of_stock:% (%, %)', pr.name, it ->> 'color', it ->> 'size';
    end if;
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
      insert into orders (number, status, customer, items, subtotal, discount, promo, delivery, total, client_token,
                          phone, city, payment_method, user_id, stock_deducted)
      values (o_number, 'new', jsonb_build_object('name', name_, 'phone', phone_, 'city', city_, 'address', addr,
              'comment', comment_, 'payment', pay), lines, subtotal, discount,
              case when discount > 0 then upper(trim(p_promo)) else '' end, delivery, total, p_token, digits, city_,
              pay, me, false)
      returning id into o_id;
      exit;
    exception when unique_violation then
      if attempts > 5 then raise; end if;
      select * into existing from orders where client_token = p_token;
      if found and existing.user_id = me then
        return jsonb_build_object('number', existing.number, 'total', existing.total, 'duplicate', true);
      end if;
    end;
  end loop;

  insert into order_items (order_id, product_id, name, color, size, unit_price, qty, line_total, image_url)
  select o_id, l ->> 'product_id', l ->> 'name', l ->> 'color', l ->> 'size', (l ->> 'unit_price')::int,
         (l ->> 'qty')::int, (l ->> 'line_total')::int, l ->> 'image_url'
    from jsonb_array_elements(lines) l;
  insert into order_status_history (order_id, from_status, to_status, actor, actor_email, note)
  values (o_id, null, 'new', me, auth.jwt() ->> 'email', 'created');
  perform public.notify_user(me, 'order', 'Фармоиш қабул шуд', o_number || ' · ' || total || ' смн', '/orders');
  perform public.notify_staff('order', 'Фармоиши нав ' || o_number, name_ || ' · ' || total || ' смн', '/admin/orders');
  return jsonb_build_object('number', o_number, 'total', total, 'subtotal', subtotal, 'discount', discount,
                            'delivery', delivery, 'status', 'new', 'duplicate', false);
end $$;
revoke all on function public.create_order(uuid, jsonb, jsonb, text) from public, anon;
grant execute on function public.create_order(uuid, jsonb, jsonb, text) to authenticated;

-- ---------------------------------------------------------------------
-- 3. Анбор: кам кардан / баргардонидан
-- ---------------------------------------------------------------------
create or replace function public._deduct_stock(p_order bigint) returns void
language plpgsql security definer set search_path = public as $$
declare i order_items; v product_variants;
begin
  for i in select * from order_items where order_id = p_order order by product_id, color, size loop
    select * into v from product_variants where product_id = i.product_id and color = i.color and size = i.size for update;
    if not found or v.stock < i.qty then
      raise exception 'out_of_stock:% (%, %)', i.name, i.color, i.size;
    end if;
    update product_variants set stock = stock - i.qty where id = v.id;
    update products set sold_count = sold_count + i.qty where id = i.product_id;
  end loop;
  update orders set stock_deducted = true where id = p_order;
end $$;

create or replace function public._restore_stock(p_order bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  update product_variants v set stock = v.stock + i.qty
    from order_items i where i.order_id = p_order and v.product_id = i.product_id and v.color = i.color and v.size = i.size;
  update products p set sold_count = greatest(0, p.sold_count - s.q)
    from (select product_id, sum(qty) q from order_items where order_id = p_order group by product_id) s
   where p.id = s.product_id;
  update orders set stock_deducted = false where id = p_order;
end $$;
revoke all on function public._deduct_stock(bigint), public._restore_stock(bigint) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 4. Пардохт: тасдиқ → анбор кам мешавад; бекор кардани пардохт → бармегардад
-- ---------------------------------------------------------------------
create or replace function public.admin_record_payment(p_order bigint, p_amount integer)
returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  if not public.is_super() then raise exception 'forbidden'; end if;
  if p_amount is null or p_amount < 0 or p_amount > 10000000 then raise exception 'invalid_amount'; end if;
  select * into o from orders where id = p_order for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.status in ('cancelled', 'returned') then raise exception 'order_cancelled'; end if;
  if p_amount > 0 and not o.stock_deducted then
    perform public._deduct_stock(o.id);
  elsif p_amount = 0 and o.stock_deducted and o.status <> 'delivered' then
    perform public._restore_stock(o.id);
  end if;
  update orders set amount_collected = p_amount,
         payment_status = case when p_amount > 0 then 'paid' else 'unpaid' end,
         paid_at = case when p_amount > 0 then coalesce(o.paid_at, now()) else null end,
         updated_at = now()
   where id = o.id;
  perform public.log_action('payment_recorded', 'orders', o.number, jsonb_build_object('amount', p_amount));
  if p_amount > 0 and o.payment_status <> 'paid' then
    perform public.notify_user(o.user_id, 'order', 'Фармоиш ' || o.number, 'Пардохт қабул шуд', '/orders');
  end if;
end $$;
revoke all on function public.admin_record_payment(bigint, integer) from public, anon;
grant execute on function public.admin_record_payment(bigint, integer) to authenticated;

-- ---------------------------------------------------------------------
-- 5. Ҳолати фармоиш: бекор / баргардонидан → анбор (агар кам шуда бошад) ва рамзи тахфиф бармегарданд
-- ---------------------------------------------------------------------
create or replace function public.admin_set_order_status(p_order bigint, p_status text, p_note text default '')
returns void
language plpgsql security definer set search_path = public as $$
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
  if p_status in ('cancelled', 'returned') then
    if o.stock_deducted then perform public._restore_stock(o.id); end if;
    if coalesce(o.promo, '') <> '' and o.discount > 0 then
      update discount_codes set used = greatest(0, used - 1) where code = o.promo;
    end if;
  end if;
  update orders set status = p_status, updated_at = now(),
         delivered_at = case when p_status = 'delivered' then now() else delivered_at end,
         cancelled_at = case when p_status = 'cancelled' then now() else cancelled_at end
   where id = o.id;
  insert into order_status_history (order_id, from_status, to_status, actor, actor_email, note)
  values (o.id, o.status, p_status, auth.uid(), auth.jwt() ->> 'email', left(coalesce(p_note, ''), 500));
  perform public.log_action('order_status', 'orders', o.number, jsonb_build_object('from', o.status, 'to', p_status));
  perform public.notify_user(o.user_id, 'order', 'Фармоиш ' || o.number, public.status_label(p_status), '/orders');
end $$;
revoke all on function public.admin_set_order_status(bigint, text, text) from public, anon;
grant execute on function public.admin_set_order_status(bigint, text, text) to authenticated;

-- ---------------------------------------------------------------------
-- 6. Фармоишҳои мизоҷ: танҳо фармоишҳои худ
-- ---------------------------------------------------------------------
create or replace function public.orders_by_tokens(p_tokens uuid[])
returns table(number text, status text, total integer, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select o.number, o.status, o.total, o.created_at from orders o
   where auth.uid() is not null
     and (o.user_id = auth.uid() or (o.user_id is null and o.client_token = any ((coalesce(p_tokens, '{}'::uuid[]))[1:100])))
   order by o.created_at desc limit 100
$$;
revoke all on function public.orders_by_tokens(uuid[]) from public, anon;
grant execute on function public.orders_by_tokens(uuid[]) to authenticated;

create or replace function public.order_timeline(p_tokens uuid[])
returns table(number text, status text, to_status text, at timestamptz)
language sql stable security definer set search_path = public as $$
  with mine as (
    select o.id, o.number, o.status, o.created_at from orders o
     where auth.uid() is not null
       and (o.user_id = auth.uid() or (o.user_id is null and o.client_token = any ((coalesce(p_tokens, '{}'::uuid[]))[1:100])))
     order by o.created_at desc limit 100)
  select number, status, to_status, at from (
    select m.number, m.status, 'new'::text to_status, m.created_at at from mine m
     where not exists (select 1 from order_status_history h where h.order_id = m.id and h.to_status = 'new')
    union all
    select m.number, m.status, h.to_status, h.created_at from mine m join order_status_history h on h.order_id = m.id
  ) t order by 1, 4
$$;
revoke all on function public.order_timeline(uuid[]) from public, anon;
grant execute on function public.order_timeline(uuid[]) to authenticated;

-- Санҷиши рамзи тахфиф — танҳо барои корбари воридшуда (на тахмин кардани рамзҳо бе ҳисоб)
revoke all on function public.check_promo(text, integer) from public, anon;
grant execute on function public.check_promo(text, integer) to authenticated;

-- ---------------------------------------------------------------------
-- 7. Баннерҳо: як намоиш / клик дар як рӯз барои ҳар корбари воридшуда
-- ---------------------------------------------------------------------
create table if not exists public.banner_hits (
  banner_id bigint not null references public.banners (id) on delete cascade,
  user_id   uuid   not null references auth.users (id) on delete cascade,
  kind      text   not null check (kind in ('view', 'click')),
  day       date   not null default (now() at time zone 'Asia/Dushanbe')::date,
  primary key (banner_id, user_id, kind, day)
);
alter table public.banner_hits enable row level security;
revoke all on public.banner_hits from public, anon, authenticated;
create index if not exists banner_hits_user_idx on public.banner_hits (user_id);

drop function if exists public.banner_track(bigint, text);
create function public.banner_track(p_id bigint, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null or p_kind not in ('view', 'click') then return; end if;
  if not exists (select 1 from banners where id = p_id and status = 'published' and active) then return; end if;
  insert into banner_hits (banner_id, user_id, kind) values (p_id, auth.uid(), p_kind) on conflict do nothing;
  get diagnostics n = row_count;
  if n = 0 then return; end if;
  update banners set impressions = impressions + case when p_kind = 'view' then 1 else 0 end,
                     clicks = clicks + case when p_kind = 'click' then 1 else 0 end
   where id = p_id;
end $$;
revoke all on function public.banner_track(bigint, text) from public, anon;
grant execute on function public.banner_track(bigint, text) to authenticated;

-- ---------------------------------------------------------------------
-- 8. Хатогиҳои барнома (барои админ), бо маҳдудият аз спам
-- ---------------------------------------------------------------------
create table if not exists public.client_errors (
  id         bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  user_id    uuid references auth.users (id) on delete set null,
  platform   text not null default '',
  version    text not null default '',
  place      text not null default '',
  message    text not null default ''
);
alter table public.client_errors enable row level security;
revoke all on public.client_errors from public, anon, authenticated;
grant select, delete on public.client_errors to authenticated;
drop policy if exists "client_errors_read" on public.client_errors;
create policy "client_errors_read" on public.client_errors for select using ((select public.is_super()));
drop policy if exists "client_errors_delete" on public.client_errors;
create policy "client_errors_delete" on public.client_errors for delete using ((select public.is_super()));
create index if not exists client_errors_created_idx on public.client_errors (created_at desc);
create index if not exists client_errors_user_idx on public.client_errors (user_id);

create or replace function public.log_client_error(p_place text, p_message text, p_platform text, p_version text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  -- на зиёда аз 200 хато дар 10 дақиқа (ҳама) ва 20 аз як корбар
  if (select count(*) from client_errors where created_at > now() - interval '10 minutes') >= 200 then return; end if;
  if auth.uid() is not null and (select count(*) from client_errors
       where user_id = auth.uid() and created_at > now() - interval '10 minutes') >= 20 then return; end if;
  insert into client_errors (user_id, platform, version, place, message)
  values (auth.uid(), left(coalesce(p_platform, ''), 20), left(coalesce(p_version, ''), 20),
          left(coalesce(p_place, ''), 120), left(coalesce(p_message, ''), 2000));
  delete from client_errors where created_at < now() - interval '60 days';
end $$;
revoke all on function public.log_client_error(text, text, text, text) from public;
grant execute on function public.log_client_error(text, text, text, text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 9. Расонидан — танҳо аз ҷадвали delivery_zones (на аз settings)
-- ---------------------------------------------------------------------
delete from public.settings where key in ('delivery_dushanbe', 'delivery_regions', 'free_delivery_from', 'promo_codes');

-- ---------------------------------------------------------------------
-- 10. Ҷадвали кӯҳнаи admins (почтаҳо) дигар истифода намешавад
-- ---------------------------------------------------------------------
drop table if exists public.admins;

-- ---------------------------------------------------------------------
-- 11. auth_handoff: сатрҳои кӯҳна ҳангоми ҳар илова тоза мешаванд
-- ---------------------------------------------------------------------
create or replace function public.purge_auth_handoff() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from auth_handoff where created_at < now() - interval '15 minutes';
  if (select count(*) from auth_handoff) > 500 then raise exception 'too_many_requests'; end if;
  return new;
end $$;
revoke all on function public.purge_auth_handoff() from public, anon, authenticated;
drop trigger if exists auth_handoff_purge on public.auth_handoff;
create trigger auth_handoff_purge before insert on public.auth_handoff
  for each row execute function public.purge_auth_handoff();

-- ---------------------------------------------------------------------
-- 12. Дастрасӣ: anon — танҳо витрина; ҳеҷ кас TRUNCATE / TRIGGER / REFERENCES надорад
-- ---------------------------------------------------------------------
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('revoke truncate, trigger, references on public.%I from anon, authenticated', t);
  end loop;
  for t in select unnest(array['addresses', 'audit_logs', 'conversations', 'deletion_requests', 'discount_codes',
                               'messages', 'notifications', 'order_items', 'order_notes', 'order_status_history',
                               'orders', 'profiles', 'user_roles', 'app_config']) loop
    if exists (select 1 from pg_tables where schemaname = 'public' and tablename = t) then
      execute format('revoke all on public.%I from anon', t);
    end if;
  end loop;
  -- витрина: танҳо хондан
  for t in select unnest(array['settings', 'products', 'product_variants', 'categories', 'collections',
                               'delivery_zones', 'pages', 'banners', 'product_reviews']) loop
    if exists (select 1 from pg_tables where schemaname = 'public' and tablename = t) then
      execute format('revoke insert, update, delete on public.%I from anon', t);
    end if;
  end loop;
  -- auth_handoff: anon танҳо илова мекунад (саҳифаи auth.html)
  revoke all on public.auth_handoff from anon, authenticated;
  grant insert on public.auth_handoff to anon, authenticated;
end $$;

-- ---------------------------------------------------------------------
-- 13. Суръат: auth.uid() дар RLS як бор ҳисоб шавад; индексҳо
-- ---------------------------------------------------------------------
do $$
declare p record; q text; c text;
begin
  for p in select schemaname, tablename, policyname, qual, with_check from pg_policies
            where schemaname = 'public' and (qual ~ 'auth\.uid\(\)' or with_check ~ 'auth\.uid\(\)') loop
    q := regexp_replace(p.qual, '(?<!SELECT )auth\.uid\(\)', '(select auth.uid())', 'g');
    c := regexp_replace(p.with_check, '(?<!SELECT )auth\.uid\(\)', '(select auth.uid())', 'g');
    if q is not null and c is not null then
      execute format('alter policy %I on %I.%I using (%s) with check (%s)', p.policyname, p.schemaname, p.tablename, q, c);
    elsif q is not null then
      execute format('alter policy %I on %I.%I using (%s)', p.policyname, p.schemaname, p.tablename, q);
    elsif c is not null then
      execute format('alter policy %I on %I.%I with check (%s)', p.policyname, p.schemaname, p.tablename, c);
    end if;
  end loop;
end $$;

drop index if exists public.orders_number_uidx;
create index if not exists addresses_user_idx on public.addresses (user_id);
create index if not exists banners_created_by_idx on public.banners (created_by);
create index if not exists conversations_assigned_idx on public.conversations (assigned_to);
create index if not exists deletion_requests_user_idx on public.deletion_requests (user_id);
create index if not exists discount_codes_created_by_idx on public.discount_codes (created_by);
create index if not exists messages_sender_idx on public.messages (sender_id);
create index if not exists order_notes_order_idx on public.order_notes (order_id);
create index if not exists product_reviews_user_idx on public.product_reviews (user_id);
create index if not exists products_collection_idx on public.products (collection);
create index if not exists user_roles_granted_by_idx on public.user_roles (granted_by);
create index if not exists orders_open_idx on public.orders (user_id, payment_status, status);

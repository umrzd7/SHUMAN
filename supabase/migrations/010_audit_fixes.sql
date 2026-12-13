-- 010: ислоҳҳо пас аз санҷиши 14.12.2026
--  • чат: мизоҷ акси магазинро нест карда наметавонад; акс танҳо дар папкаи ҳамон сӯҳбат
--  • журнали хатогиҳо: меҳмонон ҷои корбарони воридшударо пур карда наметавонанд
--  • profiles: «created_at»-ро иваз кардан мумкин нест
--  • сиёсатҳои такрории RLS якҷоя шуданд (тезтар)
--  • Realtime барои чат ва фармоишҳо (бе пурсиши ҳар 4–10 сония)

-- ---------------------------------------------------------------- чат: файлҳо
drop policy if exists shuman_chat_rw on storage.objects;
drop policy if exists shuman_chat_read on storage.objects;
drop policy if exists shuman_chat_insert on storage.objects;
drop policy if exists shuman_chat_delete on storage.objects;

create policy shuman_chat_read on storage.objects for select to authenticated
  using (bucket_id = 'chat' and exists (
    select 1 from public.conversations c
     where c.id::text = split_part(objects.name, '/', 1)
       and (c.customer_id = (select auth.uid()) or public.can_support())));

create policy shuman_chat_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'chat' and exists (
    select 1 from public.conversations c
     where c.id::text = split_part(objects.name, '/', 1)
       and (c.customer_id = (select auth.uid()) or public.can_support())));

-- нест кардан: танҳо файли худ ё кормандони дастгирӣ
create policy shuman_chat_delete on storage.objects for delete to authenticated
  using (bucket_id = 'chat' and (owner_id = (select auth.uid())::text or public.can_support()));

-- паём бо акс: роҳ бояд дар папкаи ҳамон сӯҳбат бошад
drop policy if exists msg_insert on public.messages;
create policy msg_insert on public.messages for insert with check (
  sender_id = (select auth.uid())
  and read_at is null
  and (image_url is null or image_url = ''
       or (image_url like conversation_id::text || '/%' and length(image_url) <= 200 and image_url not like '%..%'))
  and exists (
    select 1 from public.conversations c
     where c.id = messages.conversation_id
       and ((messages.sender_kind = 'customer' and c.customer_id = (select auth.uid()))
            or (messages.sender_kind = 'staff' and public.can_support()))));

-- ---------------------------------------------------------------- журнали хатогиҳо
create or replace function public.log_client_error(p_place text, p_message text, p_platform text, p_version text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    -- меҳмонон: ҳадди ҷудогона, то ҷои корбаронро пур накунанд
    if (select count(*) from client_errors where user_id is null and created_at > now() - interval '10 minutes') >= 100 then
      return;
    end if;
  else
    if (select count(*) from client_errors where user_id = auth.uid() and created_at > now() - interval '10 minutes') >= 20 then
      return;
    end if;
    if (select count(*) from client_errors where user_id is not null and created_at > now() - interval '10 minutes') >= 500 then
      return;
    end if;
  end if;
  insert into client_errors (user_id, platform, version, place, message)
  values (auth.uid(), left(coalesce(p_platform, ''), 20), left(coalesce(p_version, ''), 20),
          left(coalesce(p_place, ''), 120), left(coalesce(p_message, ''), 2000));
  delete from client_errors where created_at < now() - interval '60 days';
end $$;

-- ---------------------------------------------------------------- profiles: сутунҳо
revoke insert, update on public.profiles from authenticated, anon;
grant insert (id, name, phone, city, address, language, notify_orders, notify_promos) on public.profiles to authenticated;
grant update (id, name, phone, city, address, updated_at, language, notify_orders, notify_promos) on public.profiles to authenticated;

-- ---------------------------------------------------------------- RLS: як сиёсат барои ҳар амал
-- ALL → алоҳида insert/update/delete, то бо сиёсати хондан такрор нашавад
do $$
declare t record;
begin
  for t in select * from (values
      ('categories', 'categories_admin', 'public.is_super()'),
      ('collections', 'collections_admin', 'public.is_super()'),
      ('delivery_zones', 'zones_admin', 'public.is_super()'),
      ('pages', 'pages_admin', 'public.is_super()'),
      ('product_variants', 'variants_admin', 'public.is_super()'),
      ('products', 'products_admin', 'public.is_admin()'),
      ('settings', 'settings_admin', 'public.is_admin()')
    ) v(tbl, pol, cond)
  loop
    execute format('drop policy if exists %I on public.%I', t.pol, t.tbl);
    execute format('drop policy if exists %I on public.%I', t.pol || '_ins', t.tbl);
    execute format('drop policy if exists %I on public.%I', t.pol || '_upd', t.tbl);
    execute format('drop policy if exists %I on public.%I', t.pol || '_del', t.tbl);
    execute format('create policy %I on public.%I for insert to authenticated with check ((select %s))', t.pol || '_ins', t.tbl, t.cond);
    execute format('create policy %I on public.%I for update to authenticated using ((select %s)) with check ((select %s))', t.pol || '_upd', t.tbl, t.cond, t.cond);
    execute format('create policy %I on public.%I for delete to authenticated using ((select %s))', t.pol || '_del', t.tbl, t.cond);
  end loop;
end $$;

-- хондан: шартҳои админро дар худи сиёсати хондан нигоҳ медорем
drop policy if exists categories_read on public.categories;
create policy categories_read on public.categories for select using (active or (select public.is_super()));
drop policy if exists collections_read on public.collections;
create policy collections_read on public.collections for select using (active or (select public.is_marketing()));
drop policy if exists zones_read on public.delivery_zones;
create policy zones_read on public.delivery_zones for select using (active or (select public.is_super()));
drop policy if exists products_read on public.products;
create policy products_read on public.products for select
  using ((active and (publish_at is null or publish_at <= now())) or (select public.is_marketing()));

-- баннерҳо
drop policy if exists banners_public on public.banners;
drop policy if exists banners_staff_read on public.banners;
drop policy if exists banners_read on public.banners;
create policy banners_read on public.banners for select using (
  (status = 'published' and active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()))
  or (select public.is_marketing()));

-- фармоишҳо
drop policy if exists orders_admin on public.orders;
drop policy if exists orders_own on public.orders;
drop policy if exists orders_read on public.orders;
create policy orders_read on public.orders for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_super()));

-- профилҳо
drop policy if exists profiles_admin on public.profiles;
drop policy if exists profiles_own on public.profiles;
drop policy if exists profiles_read on public.profiles;
drop policy if exists profiles_ins on public.profiles;
drop policy if exists profiles_upd on public.profiles;
drop policy if exists profiles_del on public.profiles;
create policy profiles_read on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()));
create policy profiles_ins on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy profiles_upd on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy profiles_del on public.profiles for delete to authenticated using (id = (select auth.uid()));

-- ---------------------------------------------------------------- Realtime
do $$
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'orders') then
    alter publication supabase_realtime add table public.orders;
  end if;
end $$;

-- ---------------------------------------------------------------- огоҳӣ барои паёми акс
create or replace function public.on_message()
returns trigger language plpgsql security definer set search_path = public as $$
declare c conversations; preview text;
begin
  select * into c from conversations where id = new.conversation_id;
  preview := left(coalesce(nullif(new.body, ''), '📷 Акс'), 120);
  if new.sender_kind = 'customer' then
    update conversations set last_message_at = new.created_at, staff_unread = staff_unread + 1, status = 'open'
    where id = c.id;
    if c.staff_unread = 0 then
      perform public.notify_staff('chat', 'Паёми нав аз мизоҷ', preview, '/admin/chats/' || c.id);
    end if;
  else
    update conversations set last_message_at = new.created_at, customer_unread = customer_unread + 1,
      assigned_to = coalesce(assigned_to, new.sender_id) where id = c.id;
    perform public.notify_user(c.customer_id, 'chat', 'Ҷавоб аз SHUMAN', preview, '/chat');
  end if;
  return new;
end $$;

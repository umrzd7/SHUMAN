-- Ду намуди админ:
--   super_admin — ҳама чиз (ба ҷуз соҳиб ва нақшҳои супер-админ);
--   marketing («Корманд») — фармоишҳо (ҳолат, пардохт, қайдҳо), чат бо мизоҷон ва баннерҳо.
create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() in ('owner', 'super_admin', 'marketing'), false)
$$;
grant execute on function public.is_staff() to anon, authenticated; -- барои RLS (меҳмон — false)

-- чат: ҳамаи кормандон
create or replace function public.can_support() returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_staff()
$$;

-- фармоишҳо: дидан
drop policy if exists orders_read on public.orders;
create policy orders_read on public.orders for select
  using (user_id = (select auth.uid()) or (select public.is_staff()));
drop policy if exists order_items_read on public.order_items;
create policy order_items_read on public.order_items for select
  using ((select public.is_staff()) or exists (select 1 from public.orders o where o.id = order_items.order_id and o.user_id = (select auth.uid())));
drop policy if exists order_history_read on public.order_status_history;
create policy order_history_read on public.order_status_history for select
  using ((select public.is_staff()) or exists (select 1 from public.orders o where o.id = order_status_history.order_id and o.user_id = (select auth.uid())));
drop policy if exists order_notes_admin on public.order_notes;
create policy order_notes_admin on public.order_notes for all
  using ((select public.is_staff())) with check ((select public.is_staff()) and author = (select auth.uid()));

-- фармоишҳо: ҳолат ва пардохт
do $$
declare f text; d text;
begin
  foreach f in array array['public.admin_set_order_status(bigint,text,text)', 'public.admin_record_payment(bigint,integer)'] loop
    d := pg_get_functiondef(f::regprocedure);
    if position('if not public.is_super() then raise exception ''forbidden''' in d) = 0 then
      raise exception 'marker not found in %', f;
    end if;
    d := replace(d, 'if not public.is_super() then raise exception ''forbidden''',
                    'if not public.is_staff() then raise exception ''forbidden''');
    execute d;
  end loop;
end $$;

-- хабарҳо (фармоиши нав, паёми нав) — ба ҳамаи кормандон
create or replace function public.notify_staff(p_kind text, p_title text, p_body text, p_link text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into notifications (user_id, kind, title, body, link)
  select user_id, p_kind, p_title, p_body, coalesce(p_link, '') from user_roles
  where not suspended and role in ('owner', 'super_admin', 'marketing');
end $$;
revoke all on function public.notify_staff(text, text, text, text) from public, anon, authenticated;

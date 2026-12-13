create or replace function public.order_timeline(p_tokens uuid[])
returns table(number text, status text, to_status text, at timestamptz)
language sql stable security definer set search_path = public as $$
  with mine as (
    select o.id, o.number, o.status, o.created_at from orders o
     where o.client_token = any ((coalesce(p_tokens, '{}'::uuid[]))[1:100])
        or (auth.uid() is not null and o.user_id = auth.uid())
     order by o.created_at desc limit 100)
  select number, status, to_status, at from (
    select m.number, m.status, 'new'::text to_status, m.created_at at from mine m
     where not exists (select 1 from order_status_history h where h.order_id = m.id and h.to_status = 'new')
    union all
    select m.number, m.status, h.to_status, h.created_at from mine m join order_status_history h on h.order_id = m.id
  ) t order by 1, 4
$$;
revoke all on function public.order_timeline(uuid[]) from public;
grant execute on function public.order_timeline(uuid[]) to anon, authenticated;

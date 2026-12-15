-- Хабарҳо дар телефон, вақте барнома баста аст.
-- Телефон як калиди тасодуфии худро мегирад (register_device) ва ҳар ~15 дақиқа дар замина
-- хабарҳои навро бо ҳамин калид мепурсад (poll_notifications) — бе сессия ва бе Firebase.
create table if not exists public.device_tokens (
  token uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null default '',
  created_at timestamptz not null default now(),
  last_seen timestamptz
);
create index if not exists device_tokens_user_idx on public.device_tokens (user_id);
alter table public.device_tokens enable row level security; -- бе policy: танҳо тавассути функсияҳо

create or replace function public.register_device(p_platform text default '')
returns uuid language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  -- ҳадди аксар 10 дастгоҳ барои як ҳисоб (кӯҳнаҳо хориҷ мешаванд)
  delete from device_tokens where token in (
    select token from device_tokens where user_id = auth.uid()
     order by coalesce(last_seen, created_at) desc offset 9);
  insert into device_tokens (user_id, platform) values (auth.uid(), left(coalesce(p_platform, ''), 20))
  returning token into t;
  return t;
end $$;

create or replace function public.unregister_device(p_token uuid)
returns void language sql security definer set search_path = public as $$
  delete from device_tokens where token = p_token
$$;

create or replace function public.poll_notifications(p_token uuid, p_after bigint default 0)
returns table (id bigint, kind text, title text, body text, link text, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare u uuid;
begin
  update device_tokens d set last_seen = now() where d.token = p_token returning d.user_id into u;
  if u is null then return; end if;
  return query
    select n.id, n.kind, n.title, n.body, n.link, n.created_at from notifications n
     where n.user_id = u and n.id > coalesce(p_after, 0) and n.created_at > now() - interval '3 days'
     order by n.id desc limit 20;
end $$;

revoke all on function public.register_device(text) from public, anon;
grant execute on function public.register_device(text) to authenticated;
grant execute on function public.unregister_device(uuid) to anon, authenticated;
grant execute on function public.poll_notifications(uuid, bigint) to anon, authenticated;

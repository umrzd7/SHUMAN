create or replace function public.admin_save_variants(p_product text, p_items jsonb) returns integer
language plpgsql security definer set search_path = public as $$
declare it jsonb; n int := 0;
begin
  if not public.is_super() then raise exception 'forbidden'; end if;
  if not exists (select 1 from products where id = p_product) then raise exception 'product_not_found'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 300 then raise exception 'invalid_items'; end if;
  -- варианте, ки дигар нест, хориҷ мешавад (фармоишҳои кӯҳна нусхаи худро доранд)
  delete from product_variants v where v.product_id = p_product and not exists (
    select 1 from jsonb_array_elements(p_items) x where x ->> 'color' = v.color and x ->> 'size' = v.size);
  for it in select value from jsonb_array_elements(p_items) loop
    if coalesce((it ->> 'stock')::int, -1) < 0 or coalesce((it ->> 'stock')::int, 0) > 100000 then
      raise exception 'invalid_stock';
    end if;
    insert into product_variants (product_id, color, size, stock)
    values (p_product, it ->> 'color', it ->> 'size', (it ->> 'stock')::int)
    on conflict (product_id, color, size) do update set stock = excluded.stock;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.admin_save_variants(text, jsonb) from public, anon;
grant execute on function public.admin_save_variants(text, jsonb) to authenticated;

-- Шумораи паёмҳои нохонда барои мизоҷ (нишона дар профил)
create or replace function public.my_unread() returns integer
language sql stable security definer set search_path = public as $$
  select coalesce(sum(customer_unread), 0)::int from conversations where customer_id = auth.uid()
$$;
revoke execute on function public.my_unread() from public, anon;
grant execute on function public.my_unread() to authenticated;

-- Як суҳбат барои ҳар мизоҷ: агар кушода бошад, ҳамонро бармегардонад
create or replace function public.my_conversation(p_subject text default '') returns bigint
language plpgsql security definer set search_path = public as $$
declare cid bigint;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  select id into cid from conversations where customer_id = auth.uid() order by last_message_at desc limit 1;
  if cid is null then
    insert into conversations (customer_id, subject) values (auth.uid(), left(coalesce(p_subject, ''), 120))
    returning id into cid;
  end if;
  return cid;
end $$;
revoke execute on function public.my_conversation(text) from public, anon;
grant execute on function public.my_conversation(text) to authenticated;

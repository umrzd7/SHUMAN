-- Захираи анбор ҳангоми фармоиш: маҳсулот фавран аз анбор кам мешавад,
-- то ду мизоҷ як чизи охиринро фармоиш дода натавонанд. Бекор/баргардонидан — бармегардонад.
do $$
declare d text; old text;
begin
  d := pg_get_functiondef('public.create_order(uuid,jsonb,jsonb,text)'::regprocedure);
  if position('_deduct_stock(o_id)' in d) = 0 then
    old := 'perform public.notify_user(me, ''order'', ''Фармоиш қабул шуд''';
    if position(old in d) = 0 then raise exception 'create_order: marker not found'; end if;
    d := replace(d, old, 'perform public._deduct_stock(o_id); -- захира фавран' || chr(10) || '  ' || old);
    execute d;
  end if;

  d := pg_get_functiondef('public.admin_record_payment(bigint,integer)'::regprocedure);
  old := 'elsif p_amount = 0 and o.stock_deducted and o.status <> ''delivered'' then' || chr(10)
      || '    perform public._restore_stock(o.id);' || chr(10);
  if position(old in d) > 0 then
    -- пардохти 0 дигар захираро барнамегардонад; танҳо бекор/баргардонидан
    d := replace(d, old, '');
    execute d;
  end if;
end $$;

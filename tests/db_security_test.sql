-- SHUMAN — database security & business-rule tests.
-- Runs entirely inside one transaction and ALWAYS rolls back (it ends by raising the report),
-- so no test users, orders or changes remain in the database.
do $test$
declare
  owner_id uuid := gen_random_uuid(); super_id uuid := gen_random_uuid(); mk_id uuid := gen_random_uuid();
  cust_id uuid := gen_random_uuid(); cust2_id uuid := gen_random_uuid(); fake_id uuid := gen_random_uuid();
  rep text := ''; ok int := 0; bad int := 0; n int; r jsonb; r2 jsonb; tok uuid := gen_random_uuid();
  st int; st2 int; conv bigint; oid_ bigint; b_id bigint; t text;
begin
  -- helpers -------------------------------------------------------------
  create temp table _as (uid uuid, email text) on commit drop;

  -- users (unverified owner first)
  insert into auth.users (id, email, email_confirmed_at, aud, role) values
    (owner_id, 'owner_email@example.com', null, 'authenticated', 'authenticated'),
    (super_id, 'super.test@shuman.test', now(), 'authenticated', 'authenticated'),
    (mk_id, 'mk.test@shuman.test', now(), 'authenticated', 'authenticated'),
    (cust_id, 'cust.test@shuman.test', now(), 'authenticated', 'authenticated'),
    (cust2_id, 'cust2.test@shuman.test', now(), 'authenticated', 'authenticated'),
    (fake_id, 'Owner_Email@example.com.evil.test', now(), 'authenticated', 'authenticated');

  -- T1 unverified owner email gets nothing
  select count(*) into n from user_roles where user_id = owner_id;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T1 unverified owner email has no role';
  else bad := bad + 1; rep := rep || E'\nFAIL T1'; end if;
  -- T2 look-alike email gets nothing
  select count(*) into n from user_roles where user_id = fake_id;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T2 look-alike email has no role';
  else bad := bad + 1; rep := rep || E'\nFAIL T2'; end if;
  -- T3 verifying the owner email bootstraps OWNER
  update auth.users set email_confirmed_at = now() where id = owner_id;
  select count(*) into n from user_roles where user_id = owner_id and role = 'owner';
  if n = 1 then ok := ok + 1; rep := rep || E'\nPASS T3 verified owner email -> owner';
  else bad := bad + 1; rep := rep || E'\nFAIL T3'; end if;

  -- act as OWNER
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', json_build_object('sub', owner_id, 'email', 'owner_email@example.com', 'role', 'authenticated')::text, true);
  perform admin_set_role('super.test@shuman.test', 'super_admin');
  perform admin_set_role('mk.test@shuman.test', 'marketing');
  ok := ok + 1; rep := rep || E'\nPASS T4 owner granted super_admin and marketing';
  -- T5 owner cannot be demoted, even by self
  begin perform admin_revoke_role(owner_id); bad := bad + 1; rep := rep || E'\nFAIL T5';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T5 owner cannot revoke owner (' || sqlerrm || ')'; end;

  -- act as SUPER
  perform set_config('request.jwt.claims', json_build_object('sub', super_id, 'email', 'super.test@shuman.test', 'role', 'authenticated')::text, true);
  begin perform admin_set_role('cust.test@shuman.test', 'super_admin'); bad := bad + 1; rep := rep || E'\nFAIL T6';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T6 super cannot create super (' || sqlerrm || ')'; end;
  begin perform admin_revoke_role(owner_id); bad := bad + 1; rep := rep || E'\nFAIL T7';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T7 super cannot revoke owner (' || sqlerrm || ')'; end;
  begin update user_roles set role = 'owner' where user_id = super_id;
    get diagnostics n = row_count;
    if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T8 super cannot edit user_roles directly (0 rows)';
    else bad := bad + 1; rep := rep || E'\nFAIL T8'; end if;
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T8 super cannot edit user_roles directly (' || sqlerrm || ')'; end;
  update settings set value = '"+992 900 00 00 00"' where key = 'phone';
  get diagnostics n = row_count;
  if n = 1 then ok := ok + 1; rep := rep || E'\nPASS T9 super can edit company contacts';
  else bad := bad + 1; rep := rep || E'\nFAIL T9'; end if;
  begin update settings set value = '"abc"' where key = 'phone'; bad := bad + 1; rep := rep || E'\nFAIL T10';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T10 invalid phone rejected (' || sqlerrm || ')'; end;

  -- act as MARKETING
  perform set_config('request.jwt.claims', json_build_object('sub', mk_id, 'email', 'mk.test@shuman.test', 'role', 'authenticated')::text, true);
  update settings set value = '"+992 111 11 11 11"' where key = 'phone';
  get diagnostics n = row_count;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T11 marketing cannot edit contacts';
  else bad := bad + 1; rep := rep || E'\nFAIL T11'; end if;
  update products set price = 1 where id = 't01';
  get diagnostics n = row_count;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T12 marketing cannot edit products/prices';
  else bad := bad + 1; rep := rep || E'\nFAIL T12'; end if;
  begin perform admin_list_staff(); bad := bad + 1; rep := rep || E'\nFAIL T13';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T13 marketing cannot list admins'; end;
  begin perform admin_stats(now() - interval '30 days', now()); bad := bad + 1; rep := rep || E'\nFAIL T14';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T14 marketing cannot see finance stats'; end;
  select count(*) into n from audit_logs;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T15 marketing cannot read audit log';
  else bad := bad + 1; rep := rep || E'\nFAIL T15'; end if;
  insert into banners (title, status, created_by) values ('Test campaign', 'published', mk_id) returning id into b_id;
  ok := ok + 1; rep := rep || E'\nPASS T16 marketing can create and publish own banner';
  begin update banners set clicks = 999999 where id = b_id; bad := bad + 1; rep := rep || E'\nFAIL T17';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T17 marketing cannot fake banner stats'; end;
  select count(*) into n from orders;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T18 marketing cannot read orders';
  else bad := bad + 1; rep := rep || E'\nFAIL T18'; end if;
  select count(*) into n from discount_codes;
  begin insert into discount_codes (code, value) values ('HACK90', 90); bad := bad + 1; rep := rep || E'\nFAIL T19';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T19 marketing cannot create discount codes'; end;

  -- act as SUPER: banner edited by another admin is allowed for super; marketing cannot edit others'
  perform set_config('request.jwt.claims', json_build_object('sub', super_id, 'email', 'super.test@shuman.test', 'role', 'authenticated')::text, true);
  insert into discount_codes (code, kind, value, max_uses) values ('TEST10', 'percent', 10, 1);
  update product_variants set stock = 2 where product_id = 't01' and color = (select colors->>0 from products where id='t01')
     and size = (select sizes->>0 from products where id='t01');

  -- act as ANON customer
  execute 'reset role';
  execute 'set local role anon';
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  begin insert into orders (number, customer, items, subtotal, discount, delivery, total) values ('X', '{}', '[]', 0, 0, 0, 1);
    bad := bad + 1; rep := rep || E'\nFAIL T20';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T20 direct order insert blocked'; end;
  r := create_order(tok, jsonb_build_array(jsonb_build_object('product_id', 't01',
         'color', (select colors->>0 from products where id='t01'), 'size', (select sizes->>0 from products where id='t01'),
         'qty', 1, 'price', 1)),
       '{"name":"Тест Мизоҷ","phone":"+992 900 11 22 33","city":"Душанбе","address":"кӯчаи Рӯдакӣ 1","payment":"cash"}', 'TEST10');
  if (r ->> 'subtotal')::int = (select price from products where id='t01') and (r ->> 'discount')::int > 0 then
    ok := ok + 1; rep := rep || E'\nPASS T21 server computes price & promo, ignores client price: ' || r::text;
  else bad := bad + 1; rep := rep || E'\nFAIL T21 ' || r::text; end if;
  r2 := create_order(tok, '[]', '{}', '');
  if r2 ->> 'number' = r ->> 'number' and (r2 ->> 'duplicate')::boolean then
    ok := ok + 1; rep := rep || E'\nPASS T22 repeated submit returns same order (no duplicate)';
  else bad := bad + 1; rep := rep || E'\nFAIL T22'; end if;
  begin perform create_order(gen_random_uuid(), jsonb_build_array(jsonb_build_object('product_id', 't01',
         'color', (select colors->>0 from products where id='t01'), 'size', (select sizes->>0 from products where id='t01'), 'qty', 1)),
       '{"name":"Тест","phone":"+992 900 11 22 34","city":"Душанбе","address":"кӯчаи 2","payment":"cash"}', 'TEST10');
    bad := bad + 1; rep := rep || E'\nFAIL T23';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T23 promo usage limit enforced (' || sqlerrm || ')'; end;
  begin perform create_order(gen_random_uuid(), jsonb_build_array(jsonb_build_object('product_id', 't01',
         'color', (select colors->>0 from products where id='t01'), 'size', (select sizes->>0 from products where id='t01'), 'qty', 5)),
       '{"name":"Тест","phone":"+992 900 11 22 35","city":"Душанбе","address":"кӯчаи 3","payment":"cash"}', '');
    bad := bad + 1; rep := rep || E'\nFAIL T24';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T24 cannot order more than stock (' || sqlerrm || ')'; end;
  begin perform create_order(gen_random_uuid(), jsonb_build_array(jsonb_build_object('product_id', 't01',
         'color', 'NoSuchColor', 'size', 'XXXL', 'qty', 1)),
       '{"name":"Тест","phone":"+992 900 11 22 36","city":"Душанбе","address":"кӯчаи 4","payment":"cash"}', '');
    bad := bad + 1; rep := rep || E'\nFAIL T25';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T25 unavailable variant rejected'; end;
  begin perform create_order(gen_random_uuid(), jsonb_build_array(jsonb_build_object('product_id', 't02',
         'color', (select colors->>0 from products where id='t02'), 'size', (select sizes->>0 from products where id='t02'), 'qty', 1)),
       '{"name":"Т","phone":"12","city":"Марс","address":"","payment":"cash"}', '');
    bad := bad + 1; rep := rep || E'\nFAIL T26';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T26 invalid customer data rejected (' || sqlerrm || ')'; end;
  select count(*) into n from orders;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T27 anon cannot read orders table';
  else bad := bad + 1; rep := rep || E'\nFAIL T27'; end if;
  select count(*) into n from orders_by_tokens(array[tok]);
  select count(*) into st from orders_by_tokens(array[gen_random_uuid()]);
  if n = 1 and st = 0 then ok := ok + 1; rep := rep || E'\nPASS T28 order status only with secret token';
  else bad := bad + 1; rep := rep || E'\nFAIL T28'; end if;
  select count(*) into n from banners where id = b_id;
  if n = 1 then ok := ok + 1; rep := rep || E'\nPASS T29 published banner visible to public';
  else bad := bad + 1; rep := rep || E'\nFAIL T29'; end if;
  select count(*) into n from user_roles;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T30 anon cannot see roles';
  else bad := bad + 1; rep := rep || E'\nFAIL T30'; end if;
  begin perform 1 from app_config; bad := bad + 1; rep := rep || E'\nFAIL T31';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T31 app_config hidden from clients'; end;
  begin perform 1 from admins; bad := bad + 1; rep := rep || E'\nFAIL T32';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T32 legacy admins table hidden'; end;

  -- act as SUPER: status flow + stock restore + payment + stats
  execute 'reset role';
  select id into oid_ from orders where number = r ->> 'number';
  select stock into st from product_variants where product_id = 't01' and color = (select colors->>0 from products where id='t01')
     and size = (select sizes->>0 from products where id='t01');
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', json_build_object('sub', super_id, 'email', 'super.test@shuman.test', 'role', 'authenticated')::text, true);
  begin perform admin_set_order_status(oid_, 'delivered'); bad := bad + 1; rep := rep || E'\nFAIL T33';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T33 invalid status jump blocked (' || sqlerrm || ')'; end;
  perform admin_set_order_status(oid_, 'confirmed', 'tel ok');
  r2 := admin_stats(now() - interval '1 day', now() + interval '1 day');
  if (r2 ->> 'collected')::int = 0 and (r2 ->> 'placed_value')::int = (r ->> 'total')::int then
    ok := ok + 1; rep := rep || E'\nPASS T34 stats: placed counted, not-collected revenue = 0';
  else bad := bad + 1; rep := rep || E'\nFAIL T34 ' || r2::text; end if;
  perform admin_record_payment(oid_, (r ->> 'total')::int);
  r2 := admin_stats(now() - interval '1 day', now() + interval '1 day');
  if (r2 ->> 'collected')::int = (r ->> 'total')::int then ok := ok + 1; rep := rep || E'\nPASS T35 collected revenue after payment recorded';
  else bad := bad + 1; rep := rep || E'\nFAIL T35'; end if;
  perform admin_set_order_status(oid_, 'cancelled', 'test');
  execute 'reset role';
  select stock into st2 from product_variants where product_id = 't01' and color = (select colors->>0 from products where id='t01')
     and size = (select sizes->>0 from products where id='t01');
  if st2 = st + 1 then ok := ok + 1; rep := rep || E'\nPASS T36 cancel restores stock (' || st || '->' || st2 || ')';
  else bad := bad + 1; rep := rep || E'\nFAIL T36 ' || st || '->' || st2; end if;
  select count(*) into n from order_status_history where order_id = oid_ and actor = super_id;
  if n = 2 then ok := ok + 1; rep := rep || E'\nPASS T37 status history records who changed it';
  else bad := bad + 1; rep := rep || E'\nFAIL T37 ' || n; end if;
  select count(*) into n from audit_logs where actor in (owner_id, super_id, mk_id);
  if n >= 5 then ok := ok + 1; rep := rep || E'\nPASS T38 audit log written (' || n || ' entries)';
  else bad := bad + 1; rep := rep || E'\nFAIL T38 ' || n; end if;
  delete from products where id = 't01';
  select count(*) into n from order_items where order_id = oid_ and product_id = 't01';
  if n = 1 then ok := ok + 1; rep := rep || E'\nPASS T39 order snapshot survives product deletion';
  else bad := bad + 1; rep := rep || E'\nFAIL T39'; end if;

  -- chat: customer A, customer B, marketing without/with support access
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', json_build_object('sub', cust_id, 'email', 'cust.test@shuman.test', 'role', 'authenticated')::text, true);
  insert into conversations (subject) values ('Андоза') returning id into conv;
  insert into messages (conversation_id, sender_kind, body) values (conv, 'customer', 'Салом');
  begin insert into messages (conversation_id, sender_kind, body) values (conv, 'staff', 'I am staff');
    bad := bad + 1; rep := rep || E'\nFAIL T40';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T40 customer cannot impersonate staff'; end;
  perform set_config('request.jwt.claims', json_build_object('sub', cust2_id, 'email', 'cust2.test@shuman.test', 'role', 'authenticated')::text, true);
  select count(*) into n from messages where conversation_id = conv;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T41 other customer cannot read the chat';
  else bad := bad + 1; rep := rep || E'\nFAIL T41'; end if;
  begin insert into messages (conversation_id, sender_kind, body) values (conv, 'customer', 'hi');
    bad := bad + 1; rep := rep || E'\nFAIL T42';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T42 other customer cannot post into the chat'; end;
  perform set_config('request.jwt.claims', json_build_object('sub', mk_id, 'email', 'mk.test@shuman.test', 'role', 'authenticated')::text, true);
  select count(*) into n from messages where conversation_id = conv;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T43 marketing has no chat access by default';
  else bad := bad + 1; rep := rep || E'\nFAIL T43'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', owner_id, 'email', 'owner_email@example.com', 'role', 'authenticated')::text, true);
  perform admin_set_support_access(mk_id, true);
  perform set_config('request.jwt.claims', json_build_object('sub', mk_id, 'email', 'mk.test@shuman.test', 'role', 'authenticated')::text, true);
  insert into messages (conversation_id, sender_kind, body) values (conv, 'staff', 'Салом! Чӣ хизмат?');
  select count(*) into n from messages where conversation_id = conv;
  if n = 2 then ok := ok + 1; rep := rep || E'\nPASS T44 owner-granted support access works';
  else bad := bad + 1; rep := rep || E'\nFAIL T44'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', super_id, 'email', 'super.test@shuman.test', 'role', 'authenticated')::text, true);
  begin perform admin_set_support_access(mk_id, false); bad := bad + 1; rep := rep || E'\nFAIL T45';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T45 only owner manages support access'; end;
  perform set_config('request.jwt.claims', json_build_object('sub', cust_id, 'email', 'cust.test@shuman.test', 'role', 'authenticated')::text, true);
  select count(*) into n from notifications where user_id = cust_id and kind = 'chat';
  if n = 1 then ok := ok + 1; rep := rep || E'\nPASS T46 customer notified of staff reply';
  else bad := bad + 1; rep := rep || E'\nFAIL T46 ' || n; end if;
  begin insert into product_reviews (product_id, rating, body) values ('t02', 5, 'fake'); bad := bad + 1; rep := rep || E'\nFAIL T47';
  exception when others then ok := ok + 1; rep := rep || E'\nPASS T47 review requires a delivered purchase'; end;

  -- owner can revoke super; super is then powerless
  perform set_config('request.jwt.claims', json_build_object('sub', owner_id, 'email', 'owner_email@example.com', 'role', 'authenticated')::text, true);
  perform admin_revoke_role(super_id);
  perform set_config('request.jwt.claims', json_build_object('sub', super_id, 'email', 'super.test@shuman.test', 'role', 'authenticated')::text, true);
  update settings set value = '""' where key = 'phone';
  get diagnostics n = row_count;
  if n = 0 then ok := ok + 1; rep := rep || E'\nPASS T48 revoked admin loses access immediately';
  else bad := bad + 1; rep := rep || E'\nFAIL T48'; end if;

  execute 'reset role';
  raise exception 'TEST REPORT: % passed, % failed%', ok, bad, rep;
end $test$;

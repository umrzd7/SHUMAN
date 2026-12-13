alter table public.products add column if not exists name_ru text not null default '';
alter table public.products add column if not exists name_en text not null default '';
alter table public.products add column if not exists description_ru text not null default '';
alter table public.products add column if not exists description_en text not null default '';
alter table public.products drop constraint if exists products_i18n_len;
alter table public.products add constraint products_i18n_len check (length(name_ru) <= 120 and length(name_en) <= 120
  and length(description_ru) <= 4000 and length(description_en) <= 4000);

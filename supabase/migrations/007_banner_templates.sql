alter table public.banners add column if not exists style text not null default 'cognac' check (style ~ '^[a-z_]{2,30}$');
alter table public.banners add column if not exists icon text not null default '' check (length(icon) <= 60);
alter table public.banners add column if not exists template text not null default '' check (length(template) <= 40);
alter table public.banners add column if not exists title_ru text not null default '' check (length(title_ru) <= 160);
alter table public.banners add column if not exists title_en text not null default '' check (length(title_en) <= 160);
alter table public.banners add column if not exists subtitle_ru text not null default '' check (length(subtitle_ru) <= 300);
alter table public.banners add column if not exists subtitle_en text not null default '' check (length(subtitle_en) <= 300);
alter table public.banners add column if not exists badge_ru text not null default '' check (length(badge_ru) <= 40);
alter table public.banners add column if not exists badge_en text not null default '' check (length(badge_en) <= 40);
alter table public.banners add column if not exists cta_ru text not null default '' check (length(cta_ru) <= 40);
alter table public.banners add column if not exists cta_en text not null default '' check (length(cta_en) <= 40);
-- сарлавҳа то 2 сатр (бо \n), барои ҳамин 160
alter table public.banners drop constraint if exists banners_title_check;
alter table public.banners add constraint banners_title_check check (length(title) between 1 and 160);
revoke update on public.banners from anon, authenticated;
grant update (kind, title, subtitle, badge, image_url, cta_label, target, position, priority, discount,
              starts_at, ends_at, status, active, updated_at, style, icon, template,
              title_ru, title_en, subtitle_ru, subtitle_en, badge_ru, badge_en, cta_ru, cta_en)
  on public.banners to authenticated;
create index if not exists banners_live_idx on public.banners (status, active, priority);

-- =====================================================================
-- مساعد التسويق — المرحلة الأولى: المنشورات وتقويم المحتوى
-- المالك فقط يرى المنشورات ويعدّلها ويعتمدها.
-- =====================================================================

create table if not exists marketing_posts (
  id            uuid primary key default gen_random_uuid(),
  title         text not null default '',
  kind          text not null default 'offer' check (kind in ('offer', 'update', 'tip', 'general')),
  lang          text not null default 'ar' check (lang in ('ar', 'en')),
  format        text not null default 'square' check (format in ('square', 'story', 'wide')),
  template      text not null default 'navy',
  content       jsonb not null default '{}'::jsonb,   -- headline, subline, bullets[], cta, tag, source
  caption       text not null default '',             -- نص المنشور المرافق للصورة
  hashtags      text[] not null default '{}',
  status        text not null default 'draft' check (status in ('draft', 'approved', 'published')),
  scheduled_for date,
  published_at  timestamptz,
  created_by    uuid references profiles (id) on delete set null default auth.uid(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists marketing_posts_sched on marketing_posts (scheduled_for) where deleted_at is null;

alter table marketing_posts enable row level security;
drop policy if exists marketing_posts_owner on marketing_posts;
create policy marketing_posts_owner on marketing_posts for all to authenticated
  using (is_owner()) with check (is_owner());

create or replace function marketing_posts_touch() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  if new.status = 'published' and old.status is distinct from 'published' and new.published_at is null then
    new.published_at := now();
  end if;
  return new;
end $$;
drop trigger if exists marketing_posts_touch on marketing_posts;
create trigger marketing_posts_touch before update on marketing_posts
  for each row execute function marketing_posts_touch();

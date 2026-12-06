-- ذاكرة الترجمة التلقائية لما يكتبه المستخدمون (تُكتب وتُقرأ من الدالة translate فقط)
create table if not exists translations (
  hash        text primary key,           -- sha256(target + '\n' + النص)
  target      text not null check (target in ('ar', 'en')),
  translated  text not null,
  created_at  timestamptz not null default now()
);
alter table translations enable row level security;
revoke all on translations from anon, authenticated;
grant all on translations to service_role;

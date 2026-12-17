-- رقم مرجعي للاجتماعات: MTG-YY-MM-NN (سنة وشهر موعد الاجتماع عند إنشائه، ثم تسلسل داخل الشهر)
-- الرقم ثابت: لا يتغير إذا أُجّل الاجتماع أو عُدّل موعده.
alter table meetings add column if not exists ref text;

create table if not exists meeting_ref_counters (
  period text primary key,      -- 'YY-MM'
  last   int  not null default 0
);
alter table meeting_ref_counters enable row level security;  -- بلا سياسات: للدالة فقط

create or replace function next_meeting_ref(p_at timestamptz)
returns text language plpgsql security definer set search_path = public as $$
declare p text := to_char(coalesce(p_at, now()) at time zone 'Asia/Riyadh', 'YY-MM'); n int;
begin
  insert into meeting_ref_counters as c (period, last) values (p, 1)
  on conflict (period) do update set last = c.last + 1
  returning last into n;
  return 'MTG-' || p || '-' || lpad(n::text, 2, '0');
end $$;
revoke all on function next_meeting_ref(timestamptz) from public, anon, authenticated;

create or replace function set_meeting_ref() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.ref is null then new.ref := next_meeting_ref(new.start_at); end if;
  return new;
end $$;

drop trigger if exists meetings_set_ref on meetings;
create trigger meetings_set_ref before insert on meetings
  for each row execute function set_meeting_ref();

-- منع تعديل الرقم بعد إنشائه
create or replace function keep_meeting_ref() returns trigger language plpgsql as $$
begin
  if old.ref is not null then new.ref := old.ref; end if;
  return new;
end $$;
drop trigger if exists meetings_keep_ref on meetings;
create trigger meetings_keep_ref before update of ref on meetings
  for each row execute function keep_meeting_ref();

-- ترقيم الاجتماعات الحالية حسب موعدها
do $$ declare r record; begin
  for r in select id, start_at from meetings where ref is null order by start_at, created_at loop
    update meetings set ref = next_meeting_ref(r.start_at) where id = r.id;
  end loop;
end $$;

create unique index if not exists meetings_ref_key on meetings (ref);

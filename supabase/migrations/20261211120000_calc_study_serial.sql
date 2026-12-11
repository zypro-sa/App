-- الحاسبة العقارية: رقم تسلسلي سنوي للدراسات بصيغة RC-2026-0001، ونسخة محدثة بلاحقة -R1
alter table calc_studies
  add column if not exists serial_year int,
  add column if not exists serial_no int,
  add column if not exists revision int not null default 0;

create or replace function calc_studies_serial() returns trigger
language plpgsql security definer set search_path = public as $$
declare p record;
begin
  if new.parent_id is not null then
    select serial_year, serial_no into p from calc_studies where id = new.parent_id;
    if found and p.serial_no is not null then
      new.serial_year := p.serial_year;
      new.serial_no := p.serial_no;
      select coalesce(max(revision), 0) + 1 into new.revision
        from calc_studies where serial_year = p.serial_year and serial_no = p.serial_no;
      return new;
    end if;
  end if;
  new.serial_year := extract(year from (coalesce(new.created_at, now()) at time zone 'Asia/Riyadh'))::int;
  perform pg_advisory_xact_lock(hashtext('calc_studies_serial'), new.serial_year);
  select coalesce(max(serial_no), 0) + 1 into new.serial_no from calc_studies where serial_year = new.serial_year;
  new.revision := 0;
  return new;
end $$;
drop trigger if exists calc_studies_serial on calc_studies;
create trigger calc_studies_serial before insert on calc_studies
  for each row execute function calc_studies_serial();

-- ترقيم الدراسات الحالية بترتيب إنشائها
with numbered as (
  select id,
         extract(year from (created_at at time zone 'Asia/Riyadh'))::int as y,
         row_number() over (partition by extract(year from (created_at at time zone 'Asia/Riyadh')) order by created_at) as n
  from calc_studies where serial_no is null
)
update calc_studies s set serial_year = numbered.y, serial_no = numbered.n
from numbered where s.id = numbered.id;

create unique index if not exists calc_studies_serial_unique on calc_studies (serial_year, serial_no, revision);

-- الرقم التسلسلي ثابت كبقية بيانات الدراسة
create or replace function calc_studies_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if (new.kind, new.inputs, new.results, new.rule_versions, new.estimated, new.parent_id, new.created_by, new.created_at,
      new.serial_year, new.serial_no, new.revision)
     is distinct from
     (old.kind, old.inputs, old.results, old.rule_versions, old.estimated, old.parent_id, old.created_by, old.created_at,
      old.serial_year, old.serial_no, old.revision) then
    raise exception 'الدراسة المحفوظة لا تُعدّل؛ أعد الحساب لإنشاء نسخة جديدة';
  end if;
  if new.deleted_at is distinct from old.deleted_at then
    insert into calc_audit_events (entity, entity_id, action, before, after)
    values ('study', new.id::text, case when new.deleted_at is null then 'restore' else 'delete' end,
            jsonb_build_object('deleted_at', old.deleted_at), jsonb_build_object('deleted_at', new.deleted_at));
  end if;
  return new;
end $$;

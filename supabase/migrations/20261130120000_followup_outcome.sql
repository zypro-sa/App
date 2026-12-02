-- =====================================================================
-- تحسينات المتابعات
--  ١) نتيجة عند الإغلاق + إنشاء المتابعة التالية في خطوة واحدة
--  ٢) إغلاق متابعات الطلب المفتوحة تلقائيًا عند إغلاقه أو إلغائه
--  ٣) سلسلة متابعات الطلب (المفتوحة + آخر المنجزة بنتائجها) في شاشة الطلب
-- =====================================================================

alter table followups add column if not exists outcome text;
alter table followups add column if not exists completed_at timestamptz;

-- ١) إنهاء متابعة بنتيجة، واختياريًا إنشاء التالية لنفس الشخص ونفس الطلب
create or replace function complete_followup(
  p_id             uuid,
  p_outcome        text default null,
  p_next_title     text default null,
  p_next_due       timestamptz default null,
  p_next_direction text default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  f    followups%rowtype;
  nid  uuid;
  me   uuid := auth.uid();
begin
  select * into f from followups where id = p_id and deleted_at is null;
  if not found then raise exception 'followup_not_found'; end if;
  if not (f.owner_id = me or has_perm('followups.edit')) then
    raise exception 'not_allowed';
  end if;

  update followups
     set status = 'done',
         outcome = nullif(left(trim(coalesce(p_outcome, '')), 1000), ''),
         completed_at = now()
   where id = p_id;

  if nullif(trim(coalesce(p_next_title, '')), '') is not null and p_next_due is not null then
    insert into followups (title, direction, owner_id, counterpart, due_at, related_type, related_id, source, created_by)
    values (left(trim(p_next_title), 240),
            coalesce(nullif(p_next_direction, ''), f.direction::text)::followup_direction,
            f.owner_id, f.counterpart, p_next_due, f.related_type, f.related_id, 'manual', me)
    returning id into nid;
  end if;
  return nid;
end $$;
revoke all on function complete_followup(uuid, text, text, timestamptz, text) from public;
grant execute on function complete_followup(uuid, text, text, timestamptz, text) to authenticated;

-- ٢) إغلاق المتابعات اليدوية المرتبطة بالطلب عند إغلاقه أو إلغائه
create or replace function close_request_followups() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status in ('closed', 'cancelled') and old.status not in ('closed', 'cancelled') then
    update followups
       set status = 'done',
           completed_at = now(),
           outcome = coalesce(outcome, case when new.status = 'closed'
                                            then 'أُغلقت تلقائيًا بإغلاق الطلب'
                                            else 'أُغلقت تلقائيًا بإلغاء الطلب' end)
     where related_type = 'request' and related_id = new.id
       and status <> 'done' and deleted_at is null;
  end if;
  return new;
end $$;

drop trigger if exists close_request_followups on requests;
create trigger close_request_followups
  after update of status on requests
  for each row execute function close_request_followups();

-- ٣) متابعات الطلب: المفتوحة ثم آخر ١٠ منجزة
drop function if exists request_followups(uuid);
create function request_followups(p_request uuid)
returns table (id uuid, title text, due_at timestamptz, status followup_status, owner_id uuid,
               owner_name text, outcome text, completed_at timestamptz, direction followup_direction)
language sql stable security definer set search_path = public as $$
  with allowed as (
    select 1 from requests q
    where q.id = p_request and q.deleted_at is null
      and (has_perm('requests.view') or q.assignee_id = auth.uid()
           or exists (select 1 from followups x where x.related_id = p_request and x.owner_id = auth.uid()))
  )
  (select f.id, f.title, f.due_at, f.status, f.owner_id, p.name, f.outcome, f.completed_at, f.direction
     from followups f join profiles p on p.id = f.owner_id
    where exists (select 1 from allowed)
      and f.related_type = 'request' and f.related_id = p_request
      and f.deleted_at is null and f.status <> 'done'
    order by f.due_at)
  union all
  (select f.id, f.title, f.due_at, f.status, f.owner_id, p.name, f.outcome, f.completed_at, f.direction
     from followups f join profiles p on p.id = f.owner_id
    where exists (select 1 from allowed)
      and f.related_type = 'request' and f.related_id = p_request
      and f.deleted_at is null and f.status = 'done'
    order by coalesce(f.completed_at, f.updated_at) desc
    limit 10);
$$;
grant execute on function request_followups(uuid) to authenticated;

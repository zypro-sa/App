-- =====================================================================
-- إحالة طلب إلى متابعة لدى المسؤول عنه
-- من شاشة الطلب: تُنشأ متابعة مرتبطة بالطلب في شاشة «المتابعات»
-- لدى المسؤول (أو شخص يُختار)، ويصله إشعار.
-- يملكها: من يعدّل الطلبات، أو المسؤول عن الطلب نفسه.
-- =====================================================================

create or replace function refer_request_followup(
  p_request     uuid,
  p_title       text,
  p_due         timestamptz,
  p_direction   text default 'promised',
  p_counterpart text default null,
  p_owner       uuid default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  r     requests%rowtype;
  owner uuid;
  fid   uuid;
  me    uuid := auth.uid();
  t     text := left(trim(coalesce(p_title, '')), 240);
begin
  select * into r from requests where id = p_request and deleted_at is null;
  if not found then raise exception 'request_not_found'; end if;

  if not (has_perm('requests.add') or has_perm('requests.edit') or r.assignee_id = me) then
    raise exception 'not_allowed';
  end if;

  owner := coalesce(p_owner, r.assignee_id);
  if owner is null then raise exception 'no_assignee'; end if;
  if not exists (select 1 from profiles where id = owner and is_active) then
    raise exception 'owner_inactive';
  end if;
  if t = '' then t := 'متابعة الطلب #' || r.number || ': ' || r.title; end if;
  if p_due is null then raise exception 'missing_due'; end if;

  insert into followups (title, direction, owner_id, counterpart, due_at, related_type, related_id, source, created_by)
  values (t, coalesce(nullif(p_direction, ''), 'promised')::followup_direction, owner,
          nullif(left(trim(coalesce(p_counterpart, '')), 200), ''), p_due, 'request', r.id, 'manual', me)
  returning id into fid;

  if owner is distinct from me then
    perform notify_user(owner, 'assigned',
      case when user_is_en(owner) then 'New follow-up on request #' || r.number
           else 'متابعة جديدة على الطلب #' || r.number end,
      t, '/more/followups', 'followup', fid, null);
  end if;

  return fid;
end $$;

revoke all on function refer_request_followup(uuid, text, timestamptz, text, text, uuid) from public;
grant execute on function refer_request_followup(uuid, text, timestamptz, text, text, uuid) to authenticated;

-- المتابعات المفتوحة المرتبطة بطلب (لعرضها في شاشة الطلب)
create or replace function request_followups(p_request uuid)
returns table (id uuid, title text, due_at timestamptz, status followup_status, owner_id uuid, owner_name text)
language sql stable security definer set search_path = public as $$
  select f.id, f.title, f.due_at, f.status, f.owner_id, p.name
  from followups f join profiles p on p.id = f.owner_id
  where f.related_type = 'request' and f.related_id = p_request
    and f.deleted_at is null and f.status <> 'done'
    and exists (select 1 from requests q where q.id = p_request and q.deleted_at is null
                and (has_perm('requests.view') or q.assignee_id = auth.uid() or f.owner_id = auth.uid()))
  order by f.due_at;
$$;
grant execute on function request_followups(uuid) to authenticated;

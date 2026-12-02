-- =====================================================================
-- عرض السعر من دفترة ← يرتبط بطلبه في التطبيق (قبل تحويله لفاتورة)
-- تستدعيها مزامنة دفترة لكل عرض «مُرسل» غير مرتبط بطلب:
--  ١) إن كُتب رقم الطلب في ملاحظات العرض بدفترة (مثل: طلب 1023 أو #1023) يُربط به
--  ٢) وإلا: أحدث طلب مفتوح لنفس العميل بلا عرض سعر، وطلبات المتجر أولًا،
--     بشرط ألا يكون الطلب أحدث من تاريخ العرض
-- عند الربط: الطلب «جديد» يصبح «بانتظار العميل»، ويُشعَر المسؤول (أو المالك).
-- =====================================================================

create or replace function link_quote_request(p_quote uuid, p_hint int default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  q   quotes%rowtype;
  r   requests%rowtype;
  u   uuid;
  owners uuid[];
begin
  select * into q from quotes where id = p_quote and deleted_at is null;
  if not found or q.request_id is not null then
    return jsonb_build_object('linked', false);
  end if;

  if p_hint is not null then
    select * into r from requests where number = p_hint and deleted_at is null;
  end if;

  if r.id is null then
    select x.* into r
    from requests x
    where x.client_id = q.client_id
      and x.deleted_at is null
      and x.status in ('new', 'in_progress', 'waiting_client', 'on_hold')
      and x.created_at::date <= coalesce(q.sent_at, current_date) + 1
      and not exists (select 1 from quotes y where y.request_id = x.id and y.deleted_at is null)
    order by (x.custom ->> 'source' = 'store') desc nulls last, x.created_at desc
    limit 1;
  end if;

  if r.id is null then
    return jsonb_build_object('linked', false);
  end if;

  update quotes set request_id = r.id where id = q.id;
  if r.status = 'new' then
    update requests set status = 'waiting_client' where id = r.id;
  end if;

  if r.assignee_id is not null then
    owners := array[r.assignee_id];
  else
    select array_agg(id) into owners from profiles where is_active and role = 'owner';
  end if;
  foreach u in array coalesce(owners, '{}') loop
    perform notify_user(u, 'assigned',
      case when user_is_en(u) then 'Quote ' || q.number || ' issued for request #' || r.number
           else 'صدر عرض السعر ' || q.number || ' للطلب #' || r.number end,
      r.title, '/requests/' || r.id, 'request', r.id, null);
  end loop;

  return jsonb_build_object('linked', true, 'request', r.id, 'number', r.number);
end $$;

revoke all on function link_quote_request(uuid, int) from public;
grant execute on function link_quote_request(uuid, int) to service_role;

-- عروض الأسعار المرتبطة بالطلب (لعرضها في شاشة الطلب)
create or replace function request_quotes(p_request uuid)
returns table (id uuid, number text, amount numeric, status quote_status, sent_at date)
language sql stable security definer set search_path = public as $$
  select q.id, q.number, q.amount + q.vat_amount, q.status, q.sent_at
  from quotes q
  join requests r on r.id = q.request_id and r.deleted_at is null
  where q.request_id = p_request and q.deleted_at is null
    and (has_perm('requests.view') or r.assignee_id = auth.uid())
  order by q.sent_at desc nulls last, q.created_at desc;
$$;
grant execute on function request_quotes(uuid) to authenticated;

-- ربط العروض الحالية المعلّقة
do $$
declare x record;
begin
  for x in select id from quotes where request_id is null and deleted_at is null and status = 'sent' loop
    perform link_quote_request(x.id, null);
  end loop;
end $$;

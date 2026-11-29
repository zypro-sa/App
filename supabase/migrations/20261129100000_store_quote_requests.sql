-- =====================================================================
-- طلبات عرض السعر من متجر دفترة
-- يرسل المتجر (zypro.daftra.com) الطلب إلى دالة store-quote،
-- وهي تستدعي store_quote_request بمفتاح الخدمة فقط.
--  ١) تبحث عن العميل برقم الجوال (جهات الاتصال) ثم باسم المنشأة
--  ٢) وإلا تنشئ عميلًا محتملًا (lead، المصدر: الموقع) وجهة اتصال
--  ٣) تنشئ «طلبًا جديدًا» بقناة الموقع، فيه كل خدمة وملاحظاتها
--  ٤) تشعر المالك ومن يدير الطلبات
-- =====================================================================

-- سجل بسيط لمنع الإغراق (عدد الطلبات لكل عنوان IP)
create table if not exists store_quote_log (
  id          bigint generated always as identity primary key,
  ip_hash     text not null,
  request_id  uuid references requests (id) on delete set null,
  created_at  timestamptz not null default now()
);
create index if not exists store_quote_log_ip on store_quote_log (ip_hash, created_at desc);
alter table store_quote_log enable row level security;
-- لا سياسات: لا يقرأه ولا يكتبه إلا مفتاح الخدمة

create or replace function store_quote_request(p jsonb, p_ip_hash text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_company text := left(trim(coalesce(p->>'company', '')), 200);
  v_name    text := left(trim(coalesce(p->>'name', '')), 120);
  v_phone   text := regexp_replace(coalesce(p->>'phone', ''), '\D', '', 'g');
  v_email   text := left(lower(trim(coalesce(p->>'email', ''))), 200);
  v_city    text := left(trim(coalesce(p->>'city', '')), 80);
  v_notes   text := left(trim(coalesce(p->>'notes', '')), 3000);
  v_items   jsonb := coalesce(p->'items', '[]'::jsonb);
  tail9     text;
  cid       uuid;
  ctid      uuid;
  rid       uuid;
  rnum      int;
  how       text := 'matched';
  it        jsonb;
  names     text[] := '{}';
  descr     text := '';
  owner_ids uuid[];
  u         uuid;
  recent    int;
begin
  if v_name = '' or length(v_phone) < 9 then
    raise exception 'missing_contact';
  end if;
  if jsonb_typeof(v_items) <> 'array' or jsonb_array_length(v_items) = 0 then
    raise exception 'no_items';
  end if;
  if jsonb_array_length(v_items) > 30 then
    raise exception 'too_many_items';
  end if;

  -- منع الإغراق: ٥ طلبات كحد أقصى لكل IP خلال ساعة
  if p_ip_hash is not null then
    select count(*) into recent from store_quote_log
      where ip_hash = p_ip_hash and created_at > now() - interval '1 hour';
    if recent >= 5 then raise exception 'rate_limited'; end if;
  end if;

  tail9 := right(v_phone, 9);
  if v_company = '' then v_company := v_name; end if;

  -- ١) العميل عبر رقم الجوال
  select c.client_id, c.id into cid, ctid
  from contacts c join clients k on k.id = c.client_id
  where c.deleted_at is null and k.deleted_at is null
    and right(regexp_replace(coalesce(c.phone, ''), '\D', '', 'g'), 9) = tail9
  order by c.is_primary desc, c.created_at
  limit 1;

  -- ثم عبر اسم المنشأة
  if cid is null then
    select id into cid from clients
    where deleted_at is null and lower(trim(name)) = lower(v_company)
    order by created_at limit 1;
  end if;

  -- ٢) عميل جديد
  if cid is null then
    insert into clients (name, type, status, city, source, created_by)
    values (v_company, 'company', 'lead', nullif(v_city, ''), 'website', null)
    returning id into cid;
    how := 'new_client';
  end if;

  if ctid is null then
    insert into contacts (client_id, name, phone, email, is_primary, created_by)
    values (cid, v_name, v_phone, nullif(v_email, ''),
            not exists (select 1 from contacts where client_id = cid and deleted_at is null), null)
    returning id into ctid;
  end if;

  -- ٣) نص الطلب: كل خدمة وملاحظاتها
  for it in select * from jsonb_array_elements(v_items) loop
    names := names || left(trim(coalesce(it->>'name', '')), 150);
    descr := descr || '• ' || left(trim(coalesce(it->>'name', '')), 150)
      || case when coalesce(it->>'qty', '1') not in ('', '1') then ' ×' || left(it->>'qty', 4) else '' end
      || case when trim(coalesce(it->>'note', '')) <> '' then E'\n   ' || left(trim(it->>'note'), 1000) else '' end
      || E'\n';
  end loop;
  descr := descr
    || case when v_notes <> '' then E'\nملاحظات عامة:\n' || v_notes || E'\n' else '' end
    || E'\nالتواصل: ' || v_name || ' · ' || v_phone
    || case when v_email <> '' then ' · ' || v_email else '' end
    || case when v_city <> '' then ' · ' || v_city else '' end;

  insert into requests (title, description, client_id, contact_id, status, priority, channel, service_type, custom, created_by)
  values (
    left('طلب عرض سعر من المتجر: ' || array_to_string(names, '، '), 240),
    left(descr, 8000),
    cid, ctid, 'new', 'medium', 'website',
    left(names[1], 150),
    jsonb_build_object('source', 'store', 'items', v_items, 'email', nullif(v_email, ''),
                       'city', nullif(v_city, ''), 'phone', v_phone, 'company', v_company),
    null)
  returning id, number into rid, rnum;

  insert into store_quote_log (ip_hash, request_id) values (coalesce(p_ip_hash, 'none'), rid);

  -- ٤) الإشعار
  select array_agg(id) into owner_ids from profiles
    where is_active and (role = 'owner' or perm_of(id, 'requests.add') or perm_of(id, 'requests.edit'));
  foreach u in array coalesce(owner_ids, '{}') loop
    perform notify_user(u, 'assigned',
      case when user_is_en(u) then 'New quote request from the store #' || rnum
           else 'طلب عرض سعر جديد من المتجر #' || rnum end,
      v_company || ' · ' || array_to_string(names, '، '),
      '/requests/' || rid, 'request', rid, null);
  end loop;

  return jsonb_build_object('request', rid, 'number', rnum, 'how', how);
end $$;

revoke all on function store_quote_request(jsonb, text) from public;
grant execute on function store_quote_request(jsonb, text) to service_role;

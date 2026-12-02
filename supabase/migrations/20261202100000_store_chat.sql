-- =====================================================================
-- مساعد المتجر (بوت المحادثة في zypro.daftra.com)
-- دالة store-chat تستدعي هاتين الدالتين بمفتاح الخدمة فقط:
--  • store_chat_hit   : عدّاد منع الإغراق لكل عنوان IP
--  • store_chat_lead  : عندما يترك الزائر اسمه وجواله، يُسجَّل كعميل محتمل
--                       (أو يُربط بعميل موجود) ويُنشأ «طلب جديد» فيه ملخص المحادثة
-- =====================================================================

create table if not exists store_chat_log (
  id          bigint generated always as identity primary key,
  ip_hash     text not null,
  request_id  uuid references requests (id) on delete set null,
  created_at  timestamptz not null default now()
);
create index if not exists store_chat_log_ip on store_chat_log (ip_hash, created_at desc);
alter table store_chat_log enable row level security;
-- لا سياسات: لا يقرأه ولا يكتبه إلا مفتاح الخدمة

-- يسجل رسالة ويعيد false إذا تجاوز الزائر الحد (٤٠ رسالة في الساعة، ١٥٠ في اليوم)
create or replace function store_chat_hit(p_ip_hash text)
returns boolean
language plpgsql security definer set search_path = public as $$
declare h int; d int;
begin
  select count(*) filter (where created_at > now() - interval '1 hour'),
         count(*)
    into h, d
    from store_chat_log
   where ip_hash = p_ip_hash and request_id is null and created_at > now() - interval '1 day';
  if h >= 40 or d >= 150 then return false; end if;
  insert into store_chat_log (ip_hash) values (p_ip_hash);
  return true;
end $$;

create or replace function store_chat_lead(p jsonb, p_ip_hash text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_company text := left(trim(coalesce(p->>'company', '')), 200);
  v_name    text := left(trim(coalesce(p->>'name', '')), 120);
  v_phone   text := regexp_replace(coalesce(p->>'phone', ''), '\D', '', 'g');
  v_email   text := left(lower(trim(coalesce(p->>'email', ''))), 200);
  v_city    text := left(trim(coalesce(p->>'city', '')), 80);
  v_summary text := left(trim(coalesce(p->>'summary', '')), 2000);
  v_trans   text := left(coalesce(p->>'transcript', ''), 6000);
  v_items   jsonb := coalesce(p->'services', '[]'::jsonb);
  tail9     text;
  cid       uuid;
  ctid      uuid;
  rid       uuid;
  rnum      int;
  how       text := 'matched';
  names     text[] := '{}';
  it        jsonb;
  descr     text;
  owner_ids uuid[];
  u         uuid;
  recent    int;
begin
  if v_name = '' or length(v_phone) < 9 then
    raise exception 'missing_contact';
  end if;
  if jsonb_typeof(v_items) <> 'array' then v_items := '[]'::jsonb; end if;

  -- عميل محتمل واحد لكل IP كل ساعة يكفي (يمنع التكرار والإغراق)
  if p_ip_hash is not null then
    select count(*) into recent from store_chat_log
      where ip_hash = p_ip_hash and request_id is not null and created_at > now() - interval '1 hour';
    if recent >= 2 then raise exception 'rate_limited'; end if;
  end if;

  tail9 := right(v_phone, 9);
  if v_company = '' then v_company := v_name; end if;

  select c.client_id, c.id into cid, ctid
  from contacts c join clients k on k.id = c.client_id
  where c.deleted_at is null and k.deleted_at is null
    and right(regexp_replace(coalesce(c.phone, ''), '\D', '', 'g'), 9) = tail9
  order by c.is_primary desc, c.created_at
  limit 1;

  if cid is null then
    select id into cid from clients
    where deleted_at is null and lower(trim(name)) = lower(v_company)
    order by created_at limit 1;
  end if;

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

  for it in select * from jsonb_array_elements(v_items) loop
    if trim(coalesce(it->>'name', '')) <> '' then
      names := names || left(trim(it->>'name'), 150);
    end if;
  end loop;

  descr := 'استفسار عبر مساعد المتجر الإلكتروني' || E'\n\n'
    || 'الملخص:' || E'\n' || coalesce(nullif(v_summary, ''), '—') || E'\n'
    || case when array_length(names, 1) > 0
            then E'\nالخدمات المقترحة:\n• ' || array_to_string(names, E'\n• ') || E'\n' else '' end
    || E'\nالتواصل: ' || v_name || ' · ' || v_phone
    || case when v_email <> '' then ' · ' || v_email else '' end
    || case when v_city <> '' then ' · ' || v_city else '' end
    || case when v_trans <> '' then E'\n\n— نص المحادثة —\n' || v_trans else '' end;

  insert into requests (title, description, client_id, contact_id, status, priority, channel, service_type, custom, created_by)
  values (
    left('استفسار من مساعد المتجر: ' || coalesce(nullif(array_to_string(names, '، '), ''), left(v_summary, 120)), 240),
    left(descr, 8000),
    cid, ctid, 'new', 'medium', 'website',
    nullif(left(coalesce(names[1], ''), 150), ''),
    jsonb_build_object('source', 'store_chat', 'services', v_items, 'email', nullif(v_email, ''),
                       'city', nullif(v_city, ''), 'phone', v_phone, 'company', v_company),
    null)
  returning id, number into rid, rnum;

  insert into store_chat_log (ip_hash, request_id) values (coalesce(p_ip_hash, 'none'), rid);

  select array_agg(id) into owner_ids from profiles
    where is_active and (role = 'owner' or perm_of(id, 'requests.add') or perm_of(id, 'requests.edit'));
  foreach u in array coalesce(owner_ids, '{}') loop
    perform notify_user(u, 'assigned',
      case when user_is_en(u) then 'New enquiry from the store assistant #' || rnum
           else 'استفسار جديد من مساعد المتجر #' || rnum end,
      v_company || coalesce(' · ' || nullif(array_to_string(names, '، '), ''), ''),
      '/requests/' || rid, 'request', rid, null);
  end loop;

  return jsonb_build_object('request', rid, 'number', rnum, 'how', how);
end $$;

revoke all on function store_chat_hit(text) from public;
revoke all on function store_chat_lead(jsonb, text) from public;
grant execute on function store_chat_hit(text) to service_role;
grant execute on function store_chat_lead(jsonb, text) to service_role;

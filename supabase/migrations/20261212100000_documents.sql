-- =====================================================================
-- المستندات: تقارير ودراسات وخطابات وعقود بقالب Zypro المعتمد
--
-- - كل مستند يُكتب مسودةً ثم يُصدر؛ عند الإصدار يأخذ رقمًا مرجعيًا لا يتكرر
--   حسب النوع والسنة: RPT-2026-0001 (تقرير) · STD (دراسة) · LTR (خطاب) · CTR (عقد)
-- - المستند الصادر لا يُعدّل محتواه؛ التعديل يكون بنسخة جديدة بنفس الرقم ولاحقة -v2، -v3…
-- - العقد يُسجَّل «موقّعًا» وتُرفع نسخته الموقعة، ويصل تنبيه قبل انتهائه بالمدة المحددة
-- - المستند الصادر لا يُحذف؛ يُلغى فيبقى في السجل برقمه
--
-- الصلاحيات (تُمنح من «الفريق والصلاحيات»، والمالك يملكها كلها):
--   documents.view    رؤية كل المستندات
--   documents.add     إنشاء مستندات (ويرى ما أنشأه ويعدّل مسوداته دائمًا)
--   documents.edit    تعديل مسودات الآخرين
--   documents.issue   إصدار المستندات وإلغاؤها وتسجيل توقيع العقود
--   documents.delete  حذف المسودات
-- =====================================================================

create table if not exists documents (
  id                   uuid primary key default gen_random_uuid(),
  kind                 text not null check (kind in ('report', 'study', 'letter', 'contract')),
  lang                 text not null default 'ar' check (lang in ('ar', 'en', 'bi')),
  title                text not null default '',
  subject              text not null default '',
  client_id            uuid references clients (id) on delete set null,
  request_id           uuid references requests (id) on delete set null,
  doc_date             date not null default (now() at time zone 'Asia/Riyadh')::date,
  content              jsonb not null default '{}'::jsonb,
  status               text not null default 'draft' check (status in ('draft', 'issued', 'signed', 'cancelled')),
  -- الرقم المرجعي
  serial_year          int,
  serial_no            int,
  revision             int not null default 0,
  parent_id            uuid references documents (id) on delete set null,
  ref                  text,
  -- العقود
  contract_start       date,
  contract_end         date,
  contract_value       numeric(14, 2),
  renewal_notice_days  int not null default 30 check (renewal_notice_days between 0 and 365),
  signed_files         jsonb not null default '[]'::jsonb,   -- [{path, name, mime, uploaded_at}]
  signed_at            timestamptz,
  --
  issued_at            timestamptz,
  issued_by            uuid references profiles (id) on delete set null,
  cancelled_at         timestamptz,
  created_by           uuid references profiles (id) on delete set null default auth.uid(),
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  deleted_at           timestamptz,
  check (kind = 'contract' or lang <> 'bi')
);

create index if not exists documents_client on documents (client_id) where deleted_at is null;
create index if not exists documents_request on documents (request_id) where deleted_at is null;
create unique index if not exists documents_serial_unique on documents (kind, serial_year, serial_no, revision)
  where serial_no is not null;

create or replace function document_prefix(k text) returns text
language sql immutable as $$
  select case k when 'report' then 'RPT' when 'study' then 'STD' when 'letter' then 'LTR' when 'contract' then 'CTR' end
$$;

-- الرقم المرجعي: يُعطى عند الإصدار، والنسخة الجديدة ترث رقم الأصل وتزيد اللاحقة
create or replace function documents_serial() returns trigger
language plpgsql security definer set search_path = public as $$
declare p record;
begin
  if tg_op = 'INSERT' and new.parent_id is not null then
    select kind, serial_year, serial_no into p from documents where id = new.parent_id;
    if found and p.serial_no is not null then
      new.kind := p.kind;
      new.serial_year := p.serial_year;
      new.serial_no := p.serial_no;
      perform pg_advisory_xact_lock(hashtext('documents_serial_' || p.kind), p.serial_year * 100000 + p.serial_no);
      select coalesce(max(revision), 0) + 1 into new.revision
        from documents where kind = p.kind and serial_year = p.serial_year and serial_no = p.serial_no;
    end if;
  end if;
  if new.status <> 'draft' and new.serial_no is null then
    new.serial_year := extract(year from (now() at time zone 'Asia/Riyadh'))::int;
    perform pg_advisory_xact_lock(hashtext('documents_serial_' || new.kind), new.serial_year);
    select coalesce(max(serial_no), 0) + 1 into new.serial_no
      from documents where kind = new.kind and serial_year = new.serial_year;
    new.revision := 0;
  end if;
  if new.serial_no is not null then
    new.ref := document_prefix(new.kind) || '-' || new.serial_year || '-' || lpad(new.serial_no::text, 4, '0')
               || case when new.revision > 0 then '-v' || (new.revision + 1) else '' end;
  end if;
  return new;
end $$;

drop trigger if exists documents_serial on documents;
create trigger documents_serial before insert or update on documents
  for each row execute function documents_serial();

-- ما يحق لكل صلاحية، وقفل المستند الصادر
create or replace function documents_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare own boolean;
begin
  if auth.uid() is null then                       -- عمليات النظام
    new.updated_at := now();
    return new;
  end if;
  if tg_op = 'INSERT' then
    if new.status <> 'draft' and not has_perm('documents.issue') then
      raise exception 'إصدار المستندات يتطلب صلاحية «إصدار» في المستندات';
    end if;
    if new.status <> 'draft' then
      new.issued_at := now();
      new.issued_by := auth.uid();
    end if;
    new.created_by := auth.uid();
    return new;
  end if;

  own := old.created_by = auth.uid() and has_perm('documents.add');

  -- المحتوى يُعدّل في المسودة فقط
  if (new.kind, new.lang, new.title, new.subject, new.client_id, new.request_id, new.doc_date, new.content,
      new.contract_start, new.contract_end, new.contract_value, new.renewal_notice_days, new.parent_id)
     is distinct from
     (old.kind, old.lang, old.title, old.subject, old.client_id, old.request_id, old.doc_date, old.content,
      old.contract_start, old.contract_end, old.contract_value, old.renewal_notice_days, old.parent_id) then
    if old.status <> 'draft' then
      raise exception 'المستند الصادر لا يُعدّل؛ أنشئ نسخة جديدة منه';
    end if;
    if not (own or has_perm('documents.edit')) then
      raise exception 'تعديل هذا المستند يتطلب صلاحية «تعديل» في المستندات';
    end if;
  end if;

  if new.status is distinct from old.status then
    if not has_perm('documents.issue') then
      raise exception 'إصدار المستندات وتغيير حالتها يتطلب صلاحية «إصدار» في المستندات';
    end if;
    if old.status = 'draft' and new.status not in ('draft', 'issued') then
      raise exception 'المسودة تُصدر أولًا';
    end if;
    if old.status <> 'draft' and new.status = 'draft' then
      raise exception 'المستند الصادر لا يعود مسودة';
    end if;
    if new.status = 'signed' and old.kind <> 'contract' then
      raise exception 'التوقيع للعقود فقط';
    end if;
    if old.status = 'cancelled' then
      raise exception 'المستند الملغى لا تتغير حالته';
    end if;
    if old.status = 'draft' and new.status = 'issued' then
      new.issued_at := now();
      new.issued_by := auth.uid();
    end if;
    if new.status = 'signed' and new.signed_at is null then new.signed_at := now(); end if;
    if new.status = 'cancelled' then new.cancelled_at := now(); end if;
  end if;

  if new.signed_files is distinct from old.signed_files
     and not (has_perm('documents.issue') or own) then
    raise exception 'رفع النسخة الموقعة يتطلب صلاحية «إصدار» في المستندات';
  end if;

  if new.deleted_at is distinct from old.deleted_at then
    if old.status <> 'draft' then
      raise exception 'المستند الصادر لا يُحذف؛ يمكن إلغاؤه';
    end if;
    if not (has_perm('documents.delete') or own) then
      raise exception 'حذف المستندات يتطلب صلاحية «حذف» في المستندات';
    end if;
  end if;

  -- بيانات الإصدار والرقم ثابتة
  new.serial_year := old.serial_year;
  new.serial_no := coalesce(old.serial_no, new.serial_no);
  new.revision := old.revision;
  new.created_by := old.created_by;
  new.created_at := old.created_at;
  if old.issued_at is not null then
    new.issued_at := old.issued_at;
    new.issued_by := old.issued_by;
  end if;
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists documents_guard on documents;
-- يعمل قبل trigger الرقم (الترتيب الأبجدي لأسماء triggers)
create trigger documents_guard before insert or update on documents
  for each row execute function documents_guard();

alter table documents enable row level security;
drop policy if exists documents_select on documents;
drop policy if exists documents_insert on documents;
drop policy if exists documents_update on documents;

create policy documents_select on documents for select to authenticated
  using (has_perm('documents.view') or (created_by = auth.uid() and has_perm('documents.add')));
create policy documents_insert on documents for insert to authenticated
  with check (has_perm('documents.add'));
create policy documents_update on documents for update to authenticated
  using (has_perm('documents.view') and (has_perm('documents.edit') or has_perm('documents.issue') or has_perm('documents.delete'))
         or (created_by = auth.uid() and has_perm('documents.add')))
  with check (true);

grant select, insert, update on documents to authenticated;
grant all on documents to service_role;

-- النسخ الموقعة من العقود: ملفات خاصة لا تُفتح إلا لمن يرى المستندات
do $$
begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('documents', 'documents', false, 15728640,
            array['application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'image/heic'])
    on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;
    execute 'drop policy if exists documents_files_read on storage.objects';
    execute 'drop policy if exists documents_files_write on storage.objects';
    execute $p$create policy documents_files_read on storage.objects for select to authenticated
               using (bucket_id = 'documents' and (has_perm('documents.view') or has_perm('documents.add')))$p$;
    execute $p$create policy documents_files_write on storage.objects for insert to authenticated
               with check (bucket_id = 'documents' and (has_perm('documents.issue') or has_perm('documents.add')))$p$;
  end if;
end $$;

-- تنبيه تجديد العقود: قبل انتهاء العقد بالمدة المحددة، مرة واحدة لكل عقد،
-- لمنشئ العقد والمالكين
create or replace function document_notifications() returns integer
language plpgsql security definer set search_path = public as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  n_before integer;
  r record;
  u uuid;
  en boolean;
begin
  select count(*) into n_before from notifications;
  for r in
    select d.id, d.ref, d.title, d.contract_end, d.created_by, c.name as client
    from documents d left join clients c on c.id = d.client_id
    where d.deleted_at is null and d.kind = 'contract' and d.status in ('issued', 'signed')
      and d.contract_end is not null
      and d.contract_end >= today
      and d.contract_end - d.renewal_notice_days <= today
  loop
    for u in
      select r.created_by union select id from profiles where role = 'owner' and is_active
    loop
      en := user_is_en(u);
      perform notify_user(u, 'contract_renewal',
        case when en then 'Contract ends on ' || to_char(r.contract_end, 'DD/MM/YYYY')
             else 'ينتهي العقد في ' || to_char(r.contract_end, 'DD/MM/YYYY') end,
        coalesce(r.ref, '') || ' · ' || coalesce(nullif(r.title, ''), '') || coalesce(' · ' || r.client, ''),
        '/more/documents/' || r.id, null, r.id, '-infinity'::timestamptz);
    end loop;
  end loop;
  return (select count(*) from notifications) - n_before;
end $$;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'document-notifications';
    perform cron.schedule('document-notifications', '0 6 * * *', 'select public.document_notifications()');
  end if;
end $$;

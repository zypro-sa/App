-- =====================================================================
-- المستندات: مسودة ← تأشيرات ← حفظ بالتوقيع (صادر)
--
-- - «حفظ بالتوقيع» هو الإصدار نفسه: يأخذ المستند رقمه الصادر، ويُحفظ اسم من وقّع
--   وصفته الوظيفية وقت التوقيع (لا تتغير لاحقًا لو تغيّر ملفه)، ويظهران أسفل المستند.
-- - العقد: يختار معدّه من يمثّل الطرف الأول (Zypro) وقت الإعداد، ولا يوقّعه إلا هو أو المالك.
-- - التأشيرات: ملاحظات داخلية متسلسلة على المسودة (لا تُطبع في المستند).
--
-- الصلاحيات: documents.add «إعداد مسودة» · documents.annotate «إضافة تأشيرة» · documents.issue «حفظ بالتوقيع»
-- =====================================================================

alter table documents add column if not exists signer_id       uuid references profiles (id) on delete set null;
alter table documents add column if not exists signer_name     text;
alter table documents add column if not exists signer_title    text;
alter table documents add column if not exists signer_name_en  text;
alter table documents add column if not exists signer_title_en text;

-- المستندات الصادرة سابقًا: من أصدرها هو الموقّع
update documents d set signer_name = p.name, signer_title = p.job_title
from profiles p
where p.id = d.issued_by and d.status <> 'draft' and d.signer_name is null;

create or replace function documents_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare own boolean; me record; owner boolean;
begin
  if auth.uid() is null then                       -- عمليات النظام
    new.updated_at := now();
    return new;
  end if;
  select name, job_title, role into me from profiles where id = auth.uid();
  owner := me.role = 'owner';

  if tg_op = 'INSERT' then
    if new.status <> 'draft' and not has_perm('documents.issue') then
      raise exception 'الحفظ بالتوقيع يتطلب صلاحية «حفظ بالتوقيع» في المستندات';
    end if;
    if new.status <> 'draft' then
      if new.kind = 'contract' and new.signer_id is not null and new.signer_id <> auth.uid() and not owner then
        raise exception 'هذا العقد يوقّعه ممثل الطرف الأول المحدد فيه';
      end if;
      new.issued_at := now();
      new.issued_by := auth.uid();
      new.signer_name := me.name;
      new.signer_title := me.job_title;
    else
      new.signer_name := null; new.signer_title := null; new.signer_name_en := null; new.signer_title_en := null;
    end if;
    new.created_by := auth.uid();
    return new;
  end if;

  own := old.created_by = auth.uid() and has_perm('documents.add');

  -- المحتوى يُعدّل في المسودة فقط
  if (new.kind, new.lang, new.title, new.subject, new.client_id, new.request_id, new.doc_date, new.content,
      new.contract_start, new.contract_end, new.contract_value, new.renewal_notice_days, new.parent_id, new.signer_id)
     is distinct from
     (old.kind, old.lang, old.title, old.subject, old.client_id, old.request_id, old.doc_date, old.content,
      old.contract_start, old.contract_end, old.contract_value, old.renewal_notice_days, old.parent_id, old.signer_id) then
    if old.status <> 'draft' then
      raise exception 'المستند الصادر لا يُعدّل؛ أنشئ نسخة جديدة منه';
    end if;
    if not (own or has_perm('documents.edit')) then
      raise exception 'تعديل هذا المستند يتطلب صلاحية «تعديل» في المستندات';
    end if;
  end if;

  if new.status is distinct from old.status then
    if not has_perm('documents.issue') then
      raise exception 'الحفظ بالتوقيع وتغيير حالة المستند يتطلب صلاحية «حفظ بالتوقيع» في المستندات';
    end if;
    if old.status = 'draft' and new.status not in ('draft', 'issued') then
      raise exception 'المسودة تُحفظ بالتوقيع أولًا';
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
      if old.kind = 'contract' and old.signer_id is not null and old.signer_id <> auth.uid() and not owner then
        raise exception 'هذا العقد يوقّعه ممثل الطرف الأول المحدد فيه';
      end if;
      new.issued_at := now();
      new.issued_by := auth.uid();
      -- الموقّع نفسه يرسل اسمه وصفته بلغة المستند (مترجمة من ملفه)؛ وإلا تؤخذ من ملفه كما هي
      new.signer_name := coalesce(nullif(btrim(new.signer_name), ''), me.name);
      new.signer_title := coalesce(nullif(btrim(new.signer_title), ''), me.job_title);
    end if;
    if new.status = 'signed' and new.signed_at is null then new.signed_at := now(); end if;
    if new.status = 'cancelled' then new.cancelled_at := now(); end if;
  end if;

  -- بيانات الموقّع ثابتة خارج لحظة التوقيع
  if not (old.status = 'draft' and new.status = 'issued') then
    new.signer_name := old.signer_name;
    new.signer_title := old.signer_title;
    new.signer_name_en := old.signer_name_en;
    new.signer_title_en := old.signer_title_en;
  end if;

  if new.signed_files is distinct from old.signed_files
     and not (has_perm('documents.issue') or own) then
    raise exception 'رفع النسخة الموقعة يتطلب صلاحية «حفظ بالتوقيع» في المستندات';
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

-- ---------------------------------------------------------------------
-- التأشيرات
-- ---------------------------------------------------------------------
create table if not exists document_annotations (
  id          uuid primary key default gen_random_uuid(),
  document_id uuid not null references documents (id) on delete cascade,
  author_id   uuid references profiles (id) on delete set null default auth.uid(),
  body        text not null check (length(btrim(body)) between 1 and 2000),
  created_at  timestamptz not null default now()
);
create index if not exists document_annotations_doc on document_annotations (document_id, created_at);

alter table document_annotations enable row level security;
drop policy if exists document_annotations_select on document_annotations;
drop policy if exists document_annotations_insert on document_annotations;

create policy document_annotations_select on document_annotations for select to authenticated
  using (exists (select 1 from documents d where d.id = document_id
                 and (has_perm('documents.view') or (d.created_by = auth.uid() and has_perm('documents.add')))));
-- تُضاف على المسودة فقط، بصلاحية «إضافة تأشيرة» (أو معدّ المسودة على مسودته)
create policy document_annotations_insert on document_annotations for insert to authenticated
  with check (author_id = auth.uid() and exists (
    select 1 from documents d where d.id = document_id and d.status = 'draft' and d.deleted_at is null
      and ((has_perm('documents.annotate') and (has_perm('documents.view') or d.created_by = auth.uid()))
           or (d.created_by = auth.uid() and has_perm('documents.add')))));

grant select, insert on document_annotations to authenticated;
grant all on document_annotations to service_role;

-- تنبيه بالتأشيرة: لمعدّ المسودة، وممثل العقد المحدد، ومن يملك «حفظ بالتوقيع»
create or replace function document_annotation_notify() returns trigger
language plpgsql security definer set search_path = public as $$
declare d record; who text; u uuid; en boolean;
begin
  select id, ref, title, kind, created_by, signer_id into d from documents where id = new.document_id;
  select name into who from profiles where id = new.author_id;
  for u in
    select x from (
      select d.created_by as x union select d.signer_id
      union select p.id from profiles p where p.is_active and perm_of(p.id, 'documents.issue')
    ) s where x is not null and x is distinct from new.author_id
  loop
    en := user_is_en(u);
    perform notify_user(u, 'document_annotation',
      case when en then 'New note on a draft from ' || coalesce(who, '') else 'تأشيرة جديدة من ' || coalesce(who, '') || ' على مسودة' end,
      coalesce(nullif(d.title, ''), '') || ' · ' || left(new.body, 120),
      '/more/documents/' || d.id, null, d.id, null);
  end loop;
  return new;
end $$;

drop trigger if exists document_annotations_notify on document_annotations;
create trigger document_annotations_notify after insert on document_annotations
  for each row execute function document_annotation_notify();

-- من يملك «إنشاء» حاليًا يحصل على «إضافة تأشيرة»
update profiles set permissions = permissions || '{"documents.annotate": true}'::jsonb
where coalesce((permissions ->> 'documents.add')::boolean, false)
  and not (permissions ? 'documents.annotate');

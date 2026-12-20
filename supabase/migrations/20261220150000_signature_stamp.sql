-- =====================================================================
-- التوقيع والختم في المستندات
-- - كل عضو يرفع صورة توقيعه ويكتب اسمه الكامل (عربي/إنجليزي) من «حسابي».
-- - المالك يرفع ختم الشركة من الإعدادات.
-- - عند «حفظ بالتوقيع» تُثبَّت على المستند صورة توقيع الموقّع والختم الحاليان
--   (ملفات لا تُستبدل؛ تغيير التوقيع لاحقًا لا يغيّر المستندات الصادرة).
-- =====================================================================

alter table profiles add column if not exists full_name_ar   text;
alter table profiles add column if not exists full_name_en   text;
alter table profiles add column if not exists signature_path text;

create table if not exists org_settings (
  id         int primary key default 1 check (id = 1),
  stamp_path text,
  updated_at timestamptz not null default now()
);
insert into org_settings (id) values (1) on conflict do nothing;
alter table org_settings enable row level security;
drop policy if exists org_settings_select on org_settings;
drop policy if exists org_settings_update on org_settings;
create policy org_settings_select on org_settings for select to authenticated using (true);
create policy org_settings_update on org_settings for update to authenticated using (is_owner()) with check (is_owner());
grant select, update on org_settings to authenticated;

alter table documents add column if not exists signer_signature text;
alter table documents add column if not exists stamp_path       text;

-- ملفات التوقيعات والختم: مجلد كل عضو باسمه، ومجلد stamp للمالك
insert into storage.buckets (id, name, public) values ('signatures', 'signatures', false)
on conflict (id) do nothing;
drop policy if exists signatures_read on storage.objects;
drop policy if exists signatures_write on storage.objects;
create policy signatures_read on storage.objects for select to authenticated
  using (bucket_id = 'signatures' and (
    has_perm('documents.view') or has_perm('documents.add') or (storage.foldername(name))[1] = auth.uid()::text));
create policy signatures_write on storage.objects for insert to authenticated
  with check (bucket_id = 'signatures' and (
    (storage.foldername(name))[1] = auth.uid()::text or ((storage.foldername(name))[1] = 'stamp' and is_owner())));

-- تثبيت التوقيع والختم والاسم الكامل لحظة «حفظ بالتوقيع»
create or replace function documents_sign_marks() returns trigger
language plpgsql security definer set search_path = public as $$
declare me record;
begin
  if auth.uid() is null then return new; end if;
  if (tg_op = 'INSERT' and new.status <> 'draft')
     or (tg_op = 'UPDATE' and old.status = 'draft' and new.status = 'issued') then
    select name, full_name_ar, full_name_en, signature_path into me from profiles where id = auth.uid();
    new.signer_signature := me.signature_path;
    new.stamp_path := (select stamp_path from org_settings where id = 1);
    -- الاسم الكامل من الملف مقدَّم على الاسم المختصر
    if nullif(btrim(me.full_name_ar), '') is not null then
      new.signer_name := btrim(me.full_name_ar);
    end if;
    if nullif(btrim(me.full_name_en), '') is not null then
      new.signer_name_en := btrim(me.full_name_en);
    end if;
  elsif tg_op = 'UPDATE' then
    new.signer_signature := old.signer_signature;
    new.stamp_path := old.stamp_path;
  else
    new.signer_signature := null;
    new.stamp_path := null;
  end if;
  return new;
end $$;

-- بعد documents_guard (الترتيب أبجدي: documents_guard ثم documents_sign_marks)
drop trigger if exists documents_sign_marks on documents;
create trigger documents_sign_marks before insert or update on documents
  for each row execute function documents_sign_marks();

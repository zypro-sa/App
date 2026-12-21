-- حذف المستندات الملغاة (بصلاحية «حذف»)
CREATE OR REPLACE FUNCTION public.documents_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare own boolean; me record; owner boolean;
begin
  if auth.uid() is null then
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
      new.signer_name := coalesce(nullif(btrim(new.signer_name), ''), me.name);
      new.signer_title := coalesce(nullif(btrim(new.signer_title), ''), me.job_title);
    end if;
    if new.status = 'signed' and new.signed_at is null then new.signed_at := now(); end if;
    if new.status = 'cancelled' then new.cancelled_at := now(); end if;
  end if;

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
    -- المسودة والمستند الملغى يُحذفان؛ الصادر يُلغى أولًا (ورقمه لا يُعاد استخدامه)
    if old.status not in ('draft', 'cancelled') then
      raise exception 'المستند الصادر لا يُحذف؛ ألغِه أولًا';
    end if;
    if old.status = 'cancelled' and not has_perm('documents.delete') then
      raise exception 'حذف المستند الملغى يتطلب صلاحية «حذف» في المستندات';
    end if;
    if not (has_perm('documents.delete') or own) then
      raise exception 'حذف المستندات يتطلب صلاحية «حذف» في المستندات';
    end if;
  end if;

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
end $function$
;

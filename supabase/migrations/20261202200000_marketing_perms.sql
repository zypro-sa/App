-- =====================================================================
-- صلاحيات قسم التسويق (تُمنح من «الفريق والصلاحيات»)
--   marketing.view    عرض كل المنشورات
--   marketing.add     إنشاء منشورات وتوليدها بالذكاء الاصطناعي والفيديو (ويعدّل مسوداته)
--   marketing.edit    تعديل منشورات الآخرين
--   marketing.approve اعتماد المنشورات وتسجيل نشرها وإعادتها للمسودات
--   marketing.delete  حذف المنشورات
-- المالك يملكها كلها، وبقية الأدوار لا تملك شيئًا افتراضيًا.
-- =====================================================================

drop policy if exists marketing_posts_owner on marketing_posts;
drop policy if exists marketing_posts_select on marketing_posts;
drop policy if exists marketing_posts_insert on marketing_posts;
drop policy if exists marketing_posts_update on marketing_posts;

create policy marketing_posts_select on marketing_posts for select to authenticated
  using (has_perm('marketing.view') or (created_by = auth.uid() and has_perm('marketing.add')));
create policy marketing_posts_insert on marketing_posts for insert to authenticated
  with check (has_perm('marketing.add'));
create policy marketing_posts_update on marketing_posts for update to authenticated
  using (has_perm('marketing.edit') or has_perm('marketing.approve') or has_perm('marketing.delete')
         or (created_by = auth.uid() and has_perm('marketing.add')))
  with check (true);

-- تفصيل ما يحق لكل صلاحية تغييره
create or replace function marketing_posts_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  own boolean;
begin
  if auth.uid() is null then return new; end if;   -- عمليات النظام
  if tg_op = 'INSERT' then
    if new.status <> 'draft' and not has_perm('marketing.approve') then
      raise exception 'اعتماد المنشورات يتطلب صلاحية «اعتماد» في التسويق';
    end if;
    return new;
  end if;

  own := old.created_by = auth.uid() and has_perm('marketing.add');
  if new.deleted_at is distinct from old.deleted_at and not has_perm('marketing.delete') then
    raise exception 'حذف المنشورات يتطلب صلاحية «حذف» في التسويق';
  end if;
  if new.status is distinct from old.status and not has_perm('marketing.approve') then
    raise exception 'اعتماد المنشورات يتطلب صلاحية «اعتماد» في التسويق';
  end if;
  if (new.title, new.kind, new.lang, new.format, new.template, new.content, new.caption, new.hashtags, new.scheduled_for)
     is distinct from
     (old.title, old.kind, old.lang, old.format, old.template, old.content, old.caption, old.hashtags, old.scheduled_for)
     and not (has_perm('marketing.edit') or (own and old.status = 'draft')) then
    raise exception 'تعديل هذا المنشور يتطلب صلاحية «تعديل» في التسويق';
  end if;
  new.created_by := old.created_by;
  return new;
end $$;

drop trigger if exists marketing_posts_guard on marketing_posts;
create trigger marketing_posts_guard before insert or update on marketing_posts
  for each row execute function marketing_posts_guard();

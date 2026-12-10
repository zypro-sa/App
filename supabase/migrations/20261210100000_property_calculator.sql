-- =====================================================================
-- الحاسبة العقارية: عدد الوحدات السكنية والطاقة الاستيعابية للسكن الجماعي
-- وثيقة المتطلبات v1.1 — القسم 05 (قاعدة البيانات ومحرك القواعد)
--
--   calc_rule_sources  المراجع الرسمية
--   calc_rules         معاملات القواعد وحالتها (مسودة/قيد المراجعة/معتمدة/موقوفة)
--   calc_studies       الدراسات المحفوظة (ثابتة بعد الحفظ؛ إعادة الحساب = نسخة جديدة)
--   calc_audit_events  سجل تعديل القواعد واعتمادها
--
-- الصلاحيات (تُمنح من «الفريق والصلاحيات»، والمالك يملكها كلها):
--   calculator.view     استخدام الحاسبة وحفظ دراساته ورؤيتها
--   calculator.review   رؤية دراسات الجميع
--   calculator.rules    اقتراح تعديل القواعد
--   calculator.approve  اعتماد القواعد ونشرها (معتمد مستقل عن المقترح)
-- المعادلات دوال ثابتة في التطبيق؛ الجداول تحفظ المعاملات فقط.
-- =====================================================================

create table if not exists calc_rule_sources (
  code         text primary key,
  title        text not null,
  url          text not null default '',
  published_on date,
  verified_on  date,
  notes        text not null default ''
);

create table if not exists calc_rules (
  code            text primary key,
  value           numeric not null,
  unit            text not null default '',
  label           text not null default '',
  source_code     text references calc_rule_sources (code) on update cascade,
  pages           text not null default '',
  status          text not null default 'draft'
                  check (status in ('draft', 'under_review', 'approved', 'suspended')),
  effective_from  date,
  effective_to    date,
  version         int not null default 1,
  proposed_by     uuid references profiles (id) on delete set null,
  approved_by     uuid references profiles (id) on delete set null,
  approved_at     timestamptz,
  updated_at      timestamptz not null default now()
);

create table if not exists calc_studies (
  id            uuid primary key default gen_random_uuid(),
  kind          text not null check (kind in ('units', 'collective')),
  title         text not null default '',
  client_id     uuid references clients (id) on delete set null,
  inputs        jsonb not null,
  results       jsonb not null,
  rule_versions jsonb not null default '{}'::jsonb,   -- رمز القاعدة ← {value, status, version}
  estimated     boolean not null default true,
  parent_id     uuid references calc_studies (id) on delete set null,  -- إعادة الحساب
  created_by    uuid references profiles (id) on delete set null default auth.uid(),
  created_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists calc_studies_recent on calc_studies (created_at desc) where deleted_at is null;

create table if not exists calc_audit_events (
  id          bigint generated always as identity primary key,
  entity      text not null,
  entity_id   text not null,
  action      text not null,
  before      jsonb,
  after       jsonb,
  actor       uuid references profiles (id) on delete set null default auth.uid(),
  created_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- الصلاحيات (RLS)
-- ---------------------------------------------------------------------
alter table calc_rule_sources enable row level security;
alter table calc_rules enable row level security;
alter table calc_studies enable row level security;
alter table calc_audit_events enable row level security;

drop policy if exists calc_sources_select on calc_rule_sources;
create policy calc_sources_select on calc_rule_sources for select to authenticated
  using (has_perm('calculator.view') or has_perm('calculator.rules') or has_perm('calculator.approve'));
drop policy if exists calc_sources_write on calc_rule_sources;
create policy calc_sources_write on calc_rule_sources for all to authenticated
  using (has_perm('calculator.approve')) with check (has_perm('calculator.approve'));

drop policy if exists calc_rules_select on calc_rules;
create policy calc_rules_select on calc_rules for select to authenticated
  using (has_perm('calculator.view') or has_perm('calculator.rules') or has_perm('calculator.approve'));
drop policy if exists calc_rules_update on calc_rules;
create policy calc_rules_update on calc_rules for update to authenticated
  using (has_perm('calculator.rules') or has_perm('calculator.approve')) with check (true);
drop policy if exists calc_rules_insert on calc_rules;
create policy calc_rules_insert on calc_rules for insert to authenticated
  with check (has_perm('calculator.rules') or has_perm('calculator.approve'));

drop policy if exists calc_studies_select on calc_studies;
create policy calc_studies_select on calc_studies for select to authenticated
  using (has_perm('calculator.review') or (created_by = auth.uid() and has_perm('calculator.view')));
drop policy if exists calc_studies_insert on calc_studies;
create policy calc_studies_insert on calc_studies for insert to authenticated
  with check (has_perm('calculator.view') and created_by = auth.uid());
drop policy if exists calc_studies_update on calc_studies;
create policy calc_studies_update on calc_studies for update to authenticated
  using (has_perm('calculator.review') or (created_by = auth.uid() and has_perm('calculator.view')))
  with check (true);

drop policy if exists calc_audit_select on calc_audit_events;
create policy calc_audit_select on calc_audit_events for select to authenticated
  using (has_perm('calculator.approve') or has_perm('calculator.review'));

-- ---------------------------------------------------------------------
-- حماية القواعد: تعديل القيمة يعيدها «قيد المراجعة»، والاعتماد من معتمد مستقل
-- ---------------------------------------------------------------------
create or replace function calc_rules_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- عمليات النظام والترحيل
  if tg_op = 'INSERT' then
    if new.status = 'approved' and not has_perm('calculator.approve') then
      raise exception 'اعتماد القواعد يتطلب صلاحية «اعتماد» في الحاسبة';
    end if;
    new.proposed_by := auth.uid();
    return new;
  end if;

  if (new.value, new.unit, new.source_code, new.pages, new.effective_from, new.effective_to)
     is distinct from (old.value, old.unit, old.source_code, old.pages, old.effective_from, old.effective_to) then
    if not has_perm('calculator.rules') and not has_perm('calculator.approve') then
      raise exception 'تعديل القواعد يتطلب صلاحية «اقتراح» في الحاسبة';
    end if;
    new.version := old.version + 1;
    new.proposed_by := auth.uid();
    new.approved_by := null;
    new.approved_at := null;
    if new.status = 'approved' then new.status := 'under_review'; end if;
  end if;

  if new.status is distinct from old.status and new.status in ('approved', 'suspended') then
    if not has_perm('calculator.approve') then
      raise exception 'اعتماد القواعد أو إيقافها يتطلب صلاحية «اعتماد» في الحاسبة';
    end if;
    if new.status = 'approved' then
      if new.proposed_by = auth.uid() and not is_owner() then
        raise exception 'يعتمد القاعدة شخص غير من اقترح تعديلها';
      end if;
      new.approved_by := auth.uid();
      new.approved_at := now();
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists calc_rules_guard on calc_rules;
create trigger calc_rules_guard before insert or update on calc_rules
  for each row execute function calc_rules_guard();

create or replace function calc_rules_audit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into calc_audit_events (entity, entity_id, action, before, after)
  values ('rule', new.code, lower(tg_op),
          case when tg_op = 'UPDATE' then to_jsonb(old) end, to_jsonb(new));
  return new;
end $$;
drop trigger if exists calc_rules_audit on calc_rules;
create trigger calc_rules_audit after insert or update on calc_rules
  for each row execute function calc_rules_audit();

-- الدراسة ثابتة: يُعدّل العنوان والعميل والحذف المنطقي فقط
create or replace function calc_studies_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if (new.kind, new.inputs, new.results, new.rule_versions, new.estimated, new.parent_id, new.created_by, new.created_at)
     is distinct from
     (old.kind, old.inputs, old.results, old.rule_versions, old.estimated, old.parent_id, old.created_by, old.created_at) then
    raise exception 'الدراسة المحفوظة لا تُعدّل؛ أعد الحساب لإنشاء نسخة جديدة';
  end if;
  if new.deleted_at is distinct from old.deleted_at then
    insert into calc_audit_events (entity, entity_id, action, before, after)
    values ('study', new.id::text, case when new.deleted_at is null then 'restore' else 'delete' end,
            jsonb_build_object('deleted_at', old.deleted_at), jsonb_build_object('deleted_at', new.deleted_at));
  end if;
  return new;
end $$;
drop trigger if exists calc_studies_guard on calc_studies;
create trigger calc_studies_guard before update on calc_studies
  for each row execute function calc_studies_guard();

grant select, insert, update on calc_rule_sources, calc_rules, calc_studies to authenticated;
grant select on calc_audit_events to authenticated;
grant all on calc_rule_sources, calc_rules, calc_studies, calc_audit_events to service_role;

-- ---------------------------------------------------------------------
-- المراجع والقواعد الأولية (تطابق defaultRules في التطبيق)
-- ---------------------------------------------------------------------
insert into calc_rule_sources (code, title, url, published_on, verified_on, notes) values
  ('momah_residential_1446',
   'اشتراطات إنشاء المباني السكنية (1446هـ، القرار 1/4500943139)',
   'https://momah.gov.sa/sites/default/files/2024-07/ashtratat%20a%27nsha%20almbany%20alsknyt%20almnshwrt%20%60ly%20mwq%60%20alwzart%20.pdf',
   '2024-07-14', null, 'تسري على الرخص الإنشائية الجديدة من 8 محرم 1446هـ. أرقام الصفحات لم تُثبت بعد.'),
  ('momah_collective_2025',
   'الشروط الصحية والفنية والسلامة اللازم توافرها في المساكن الجماعية للأفراد',
   'https://momah.gov.sa/sites/default/files/2025-09/dlyl%20alshrwt%20alshyt%20walfnyt%20walslamt%20v3%2009.01.25.pdf',
   '2025-08-08', '2026-12-10', 'أم القرى 1447/2/14هـ. أرقام الصفحات من الدليل الرسمي (59 صفحة).')
on conflict (code) do nothing;

insert into calc_rules (code, value, unit, label, source_code, pages, status) values
  ('bld.ground_ratio', 0.65, 'ratio', 'نسبة بناء الدور الأرضي للعمائر', 'momah_residential_1446', '', 'under_review'),
  ('bld.typical_ratio', 0.75, 'ratio', 'نسبة بناء الأدوار المتكررة للعمائر', 'momah_residential_1446', '', 'under_review'),
  ('bld.annex_ratio', 0.70, 'ratio', 'الملحق العلوي من مساحة الدور أسفله', 'momah_residential_1446', '', 'under_review'),
  ('bld.parking_per_unit', 1.5, 'spaces/unit', 'مواقف لكل شقة', 'momah_residential_1446', '', 'under_review'),
  ('villa.ground_ratio', 0.75, 'ratio', 'نسبة بناء الدور الأرضي للفلل', 'momah_residential_1446', '', 'under_review'),
  ('villa.first_ratio', 0.75, 'ratio', 'نسبة بناء الدور الأول للفلل', 'momah_residential_1446', '', 'under_review'),
  ('villa.annex_ratio', 0.70, 'ratio', 'ملحق الفيلا من مساحة الدور أسفله', 'momah_residential_1446', '', 'under_review'),
  ('villa.frontage_detached', 12, 'm', 'أدنى واجهة لفصل أدوار الفيلا المنفصلة', 'momah_residential_1446', '', 'under_review'),
  ('villa.frontage_attached', 10, 'm', 'أدنى واجهة لفصل أدوار الفيلا المتصلة', 'momah_residential_1446', '', 'under_review'),
  ('villa.parking_small_plot_max', 400, 'm2', 'حد الأرض لموقف واحد للفيلا (موقفان فوقه)', 'momah_residential_1446', '', 'under_review'),
  ('unit.min_net_area', 25.5, 'm2', 'مجموع أصغر الفراغات: مجلس + نوم + مطبخ + حمام', 'momah_residential_1446', '', 'under_review'),
  ('ch.sleep_area_per_person', 4, 'm2/person', 'أدنى مساحة نوم للفرد', 'momah_collective_2025', '13، 47', 'approved'),
  ('ch.max_per_room', 10, 'persons', 'أقصى عدد في غرفة النوم', 'momah_collective_2025', '13، 47', 'approved'),
  ('ch.persons_per_sanitary', 8, 'persons', 'أفراد لكل مرحاض ومغسلة ومكان استحمام', 'momah_collective_2025', '13، 47', 'approved'),
  ('ch.rest_area_per_person', 0.7, 'm2/person', 'مساحة الاستراحة والطعام للفرد', 'momah_collective_2025', '13، 49', 'approved'),
  ('ch.cap_building', 500, 'persons', 'الحد الأقصى للمبنى السكني', 'momah_collective_2025', '13', 'approved'),
  ('ch.cap_compound', 10000, 'persons', 'الحد الأقصى للمجمع السكني', 'momah_collective_2025', '13', 'approved'),
  ('ch.cap_cabins', 10000, 'persons', 'الحد الأقصى للكبائن المتنقلة', 'momah_collective_2025', '13', 'approved'),
  ('ch.cars_inside', 40, 'persons/space', 'موقف سيارة داخل النطاق العمراني', 'momah_collective_2025', '19، 22', 'approved'),
  ('ch.cars_outside_building', 75, 'persons/space', 'موقف سيارة لمبنى خارج النطاق', 'momah_collective_2025', '26', 'approved'),
  ('ch.cars_outside_compound', 100, 'persons/space', 'موقف سيارة لمجمع خارج النطاق', 'momah_collective_2025', '28', 'approved'),
  ('ch.cabins_m2_per_car', 300, 'm2/space', 'موقف لكل مساحة سكن في الكبائن', 'momah_collective_2025', '31', 'approved'),
  ('ch.bus_shifts', 2, 'shifts', 'حافلات تتسع لـ50% من السكان على مناوبتين', 'momah_collective_2025', '19، 22، 26، 28، 31', 'approved'),
  ('ch.license_min', 20, 'persons', 'الطاقة التي يلزم عندها الترخيص التشغيلي', 'momah_collective_2025', '46، 51', 'approved'),
  ('ch.chute_above_floors', 4, 'floors', 'مرمى نفايات في المباني الأعلى من', 'momah_collective_2025', '33', 'approved'),
  ('ch.kitchens_per_floor', 2, 'kitchens', 'مطابخ لكل دور (ما لم تتوفر إعاشة أو مطبخ مركزي)', 'momah_collective_2025', '13، 49', 'approved'),
  ('ch.first_aid_over', 1000, 'persons', 'غرفة إسعافات بممرض فوق', 'momah_collective_2025', '49', 'approved'),
  ('ch.clinic_over', 5000, 'persons', 'عيادة بطبيب وممرض فوق', 'momah_collective_2025', '49', 'approved'),
  ('ch.open_space_compound', 0.20, 'ratio', 'المساحات المفتوحة للمجمعات', 'momah_collective_2025', '21، 28', 'approved'),
  ('ch.open_space_cabins', 0.10, 'ratio', 'المساحات المفتوحة للكبائن', 'momah_collective_2025', '31', 'approved'),
  ('ch.tree_per_m2', 100, 'm2/tree', 'شجرة لكل مساحة من الفراغات غير المبنية', 'momah_collective_2025', '19، 21، 26، 28', 'approved'),
  ('ch.min_site_outside_compound', 8000, 'm2', 'أرض المجمع المستقل خارج النطاق', 'momah_collective_2025', '27', 'approved'),
  ('ch.street_min', 20, 'm', 'عرض الطريق المؤدي للمدخل داخل النطاق', 'momah_collective_2025', '18، 20', 'approved'),
  ('ch.school_distance', 300, 'm', 'البعد عن المدارس والمستشفيات', 'momah_collective_2025', '18، 20', 'approved'),
  ('ch.max_height', 23, 'm', 'أقصى ارتفاع للمبنى السكني', 'momah_collective_2025', '12', 'approved')
on conflict (code) do nothing;

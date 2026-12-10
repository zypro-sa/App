-- الحاسبة العقارية: مبنى سكني / سكني تجاري، والميزانين ومواقف المحلات
insert into calc_rule_sources (code, title, url, published_on, verified_on, notes) values
  ('momah_commercial_definitions',
   'تعريف دور الميزانين في الاشتراطات البلدية للأنشطة التجارية (وزارة البلديات والإسكان)',
   'https://momah.gov.sa/sites/default/files/2024-12/office_rules.pdf',
   null, '2026-12-10', 'لا تتجاوز مساحته ثلث مساحة الطابق الموجود به، ويُسمح بالنصف مع نظام إطفاء آلي وإنذار صوتي معتمد.')
on conflict (code) do nothing;

insert into calc_rules (code, value, unit, label, source_code, pages, status) values
  ('comm.m2_per_space', 45, 'm2/space', 'موقف لكل مساحة تجارية (وموقف لكل محل على الأقل)', 'momah_residential_1446', '', 'approved'),
  ('comm.mezzanine_ratio', 0.3333333333, 'ratio', 'الميزانين من مساحة الدور الموجود به', 'momah_commercial_definitions', '', 'approved'),
  ('comm.mezzanine_ratio_fire', 0.5, 'ratio', 'الميزانين مع نظام إطفاء آلي وإنذار معتمد', 'momah_commercial_definitions', '', 'approved')
on conflict (code) do nothing;

-- نوع الفيلا أُزيل من الحاسبة
update calc_rules set status = 'suspended' where code like 'villa.%';

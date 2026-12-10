-- الحاسبة العقارية: أبعاد الموقف لحساب مواقف الارتداد المقابل للشارع (2.5 × 5.5 م)
insert into calc_rules (code, value, unit, label, source_code, pages, status) values
  ('park.stall_width', 2.5, 'm', 'عرض الموقف', 'momah_residential_prev', '', 'approved'),
  ('park.stall_depth', 5.5, 'm', 'عمق الموقف', 'momah_residential_prev', '', 'approved')
on conflict (code) do nothing;

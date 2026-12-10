-- الحاسبة العقارية: قواعد الارتدادات الآلية (الاشتراطات العامة السابقة).
-- تختلف حسب نظام البناء للشارع في كل بلدية؛ يعدّلها المستخدم لكل ضلع في الحاسبة.
insert into calc_rules (code, value, unit, label, source_code, pages, status) values
  ('sb.street_fraction', 0.2, 'ratio', 'الارتداد جهة الشارع من عرضه', 'momah_residential_prev', '', 'approved'),
  ('sb.street_min', 3, 'm', 'أدنى ارتداد جهة الشارع', 'momah_residential_prev', '', 'approved'),
  ('sb.street_max', 6, 'm', 'أقصى ارتداد جهة الشارع', 'momah_residential_prev', '', 'approved'),
  ('sb.neighbor', 2, 'm', 'الارتداد جهة الجار', 'momah_residential_prev', '', 'approved'),
  ('sb.walkway', 2, 'm', 'الارتداد جهة ممر المشاة', 'momah_residential_prev', '', 'approved'),
  ('sb.park', 3, 'm', 'الارتداد جهة الحديقة أو الساحة', 'momah_residential_prev', '', 'approved')
on conflict (code) do nothing;

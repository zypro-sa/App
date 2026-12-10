-- الحاسبة العقارية: العودة لاشتراطات المباني السكنية السابقة
-- أوقفت الوزارة بتعميم العمل بلائحة 1446هـ (القرار 08/01/1446) وأكدت العمل باللوائح السابقة.
insert into calc_rule_sources (code, title, url, published_on, verified_on, notes) values
  ('momah_residential_prev',
   'اشتراطات المباني السكنية السابقة (العمل بها بتعميم الوزارة الذي أوقف لائحة 1446هـ)',
   'https://www.okaz.com.sa/news/local/2197229',
   null, '2026-12-10',
   'العمائر السكنية والسكنية التجارية: الأرضي 60%، الأول والمتكرر 70%، الملحق 50% من الدور أسفله دون الحركة الرأسية، ويُضاف لها حتى 10% للدرج والمصاعد.')
on conflict (code) do update set title = excluded.title, url = excluded.url, verified_on = excluded.verified_on, notes = excluded.notes;

update calc_rules set value = 0.60, source_code = 'momah_residential_prev', version = version + 1, updated_at = now()
  where code = 'bld.ground_ratio';
update calc_rules set value = 0.70, source_code = 'momah_residential_prev', version = version + 1, updated_at = now()
  where code = 'bld.typical_ratio';
update calc_rules set value = 0.50, label = 'الملحق العلوي من مساحة الدور أسفله (دون الدرج والمصاعد)',
  source_code = 'momah_residential_prev', version = version + 1, updated_at = now()
  where code = 'bld.annex_ratio';

insert into calc_rules (code, value, unit, label, source_code, pages, status) values
  ('bld.annex_circulation', 0.10, 'ratio', 'إضافة الدرج والمصاعد للملحق العلوي (حد أقصى)', 'momah_residential_prev', '', 'approved')
on conflict (code) do nothing;

-- الحاسبة العقارية: موقف واحد لكل وحدة سكنية
update calc_rules set value = 1, source_code = 'momah_residential_prev', version = version + 1, updated_at = now()
  where code = 'bld.parking_per_unit';

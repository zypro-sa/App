-- الحاسبة العقارية: تُطبَّق القواعد كما في الأنظمة والاشتراطات (لا مراجعة ولا اعتماد داخل التطبيق)
update calc_rules set status = 'approved', approved_at = now()
where status <> 'approved' and source_code = 'momah_residential_1446';

# General services finder: agency -> main category -> sub-category -> service ids
# (ar, en, icon, [ (main_ar, main_en, [ (sub_ar, sub_en, [ids]) ]) ])
TAX = [
 ("وزارة الموارد البشرية والتنمية الاجتماعية", "Ministry of Human Resources (MHRSD)", "briefcase", [
   ("منصة قوى", "Qiwa", [
     ("المنشأة", "Establishment", [8, 45, 47, 41, 42, 43, 44]),
     ("العمالة والعقود", "Workforce & contracts", [9, 10, 11, 12, 39, 40, 46]),
   ]),
   ("منصة مدد", "Mudad", [
     ("حماية الأجور", "Wage protection", [118, 119, 121]),
     ("الاشتراك والبيانات", "Subscription & data", [120, 122, 123]),
     ("الحسابات البنكية", "Bank accounts", [124, 125]),
   ]),
 ]),
 ("المؤسسة العامة للتأمينات الاجتماعية", "General Organization for Social Insurance (GOSI)", "users", [
   ("خدمات التأمينات", "GOSI services", [
     ("بيانات المنشأة", "Establishment data", [106, 107, 108, 109, 110]),
     ("المشتركون", "Subscribers", [111, 112, 113, 114]),
     ("الشهادات والمستحقات", "Certificates & dues", [115, 116, 117]),
   ]),
 ]),
 ("وزارة الداخلية", "Ministry of Interior", "shield", [
   ("الأحوال المدنية", "Civil Affairs", [
     ("الهوية الوطنية", "National ID", [48, 49, 50, 51]),
     ("سجل الأسرة", "Family record", [53, 54, 55, 56]),
     ("المواليد والوفيات", "Births & deaths", [58, 59, 60, 63, 64]),
     ("تحديث البيانات", "Data updates", [52, 57, 61, 62]),
   ]),
   ("الجوازات", "Passports (Jawazat)", [
     ("المواطنون", "Citizens", [65, 66, 67, 68]),
     ("المقيمون – أبشر أعمال / مقيم", "Residents – Absher Business / Muqeem", [69, 70, 71, 72, 73, 74, 75, 76, 77, 78]),
   ]),
   ("المرور", "Traffic", [
     ("رخص القيادة", "Driving licenses", [79, 80]),
     ("المركبات", "Vehicles", [88, 89, 90, 91, 92, 93]),
     ("المخالفات والحوادث", "Violations & accidents", [84, 85, 86, 87]),
   ]),
   ("الأمن العام", "Public Security", [
     ("الخدمات الأمنية", "Security services", [81, 82, 83, 102]),
   ]),
   ("الدفاع المدني", "Civil Defense", [
     ("رخص السلامة", "Safety licenses", [97, 98, 99]),
     ("الشهادات والتقارير الفنية", "Certificates & technical reports", [100, 101]),
   ]),
 ]),
 ("وزارة البلديات والإسكان", "Ministry of Municipalities & Housing", "store", [
   ("منصة بلدي", "Balady", [
     ("الرخص التجارية", "Commercial licenses", [28, 29, 30, 31, 32, 38]),
     ("التصاريح", "Permits", [33, 34, 35, 36, 37]),
     ("رخص السكن الجماعي", "Labor accommodation licenses", [219]),
     ("خدمات أخرى", "Other services", [94, 95, 96]),
   ]),
 ]),
 ("وزارة التجارة", "Ministry of Commerce", "building", [
   ("السجل التجاري والشركات", "Commercial registry & companies", [
     ("المؤسسات الفردية", "Sole proprietorships", [165, 166, 167, 169, 172, 174]),
     ("الشركات", "Companies", [175, 176, 177, 178, 183, 184]),
     ("خدمات السجل للمؤسسات والشركات", "CR services for all entities", [168, 170, 171, 173]),
     ("خدمات أخرى", "Other services", [185, 186, 187]),
   ]),
 ]),
 ("وزارة العدل", "Ministry of Justice", "scale", [
   ("منصة ناجز", "Najiz", [
     ("الوكالات", "Powers of attorney", [103, 104]),
     ("العقارات", "Real estate", [105]),
   ]),
 ]),
 ("هيئة الزكاة والضريبة والجمارك", "Zakat, Tax and Customs Authority (ZATCA)", "receipt", [
   ("الزكاة والضريبة", "Zakat & tax", [
     ("التسجيل والبيانات", "Registration & data", [137, 143, 144, 145, 149]),
     ("الفوترة الإلكترونية", "E-invoicing", [216]),
     ("الإقرارات", "Returns", [138, 139, 140, 141]),
     ("الشهادات والاعتراضات", "Certificates & objections", [142, 146, 147, 148]),
   ]),
 ]),
 ("وزارة الخارجية", "Ministry of Foreign Affairs", "globe", [
   ("خدمات الخارجية", "Foreign Affairs services", [
     ("التصديقات", "Attestations", [150]),
     ("الزيارات", "Visits", [151, 152, 153]),
     ("التأشيرات", "Visas", [154]),
   ]),
 ]),
 ("هيئة الغذاء والدواء", "Saudi Food & Drug Authority (SFDA)", "flask", [
   ("خدمات الهيئة", "SFDA services", [
     ("المنشآت والتراخيص", "Establishments & licenses", [155, 156, 157, 162]),
     ("المنتجات", "Products", [158, 159, 160, 161]),
   ]),
 ]),
 ("الجهات البيئية", "Environmental authorities", "recycle", [
   ("المركز الوطني للرقابة على الالتزام البيئي", "National Center for Environmental Compliance (NCEC)", [
     ("التصاريح البيئية", "Environmental permits", [220, 221]),
   ]),
   ("المركز الوطني لإدارة النفايات", "National Center for Waste Management (MWAN)", [
     ("تراخيص النفايات", "Waste licenses", [126, 127, 128, 129]),
   ]),
 ]),
 ("الاعتماد المهني", "Professional accreditation", "check", [
   ("الهيئة السعودية للمهندسين", "Saudi Council of Engineers (SCE)", [
     ("الاعتماد المهني", "Professional accreditation", [217]),
   ]),
   ("الهيئة السعودية للتخصصات الصحية", "Saudi Commission for Health Specialties (SCFHS)", [
     ("التصنيف والتسجيل المهني", "Classification & registration", [218]),
   ]),
 ]),
]

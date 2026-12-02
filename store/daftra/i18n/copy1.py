# New service copy (AR + EN): (intro_ar, [bullets_ar], intro_en, [bullets_en])
C = {}
def c(i, ia, ba, ie, be): C[i] = (ia, ba, ie, be)

# ---- Featured: supplier registration & certificates ----
c(3, "نسجّل منشأتك موردًا معتمدًا لدى أرامكو السعودية عبر منصة SAP Ariba حتى استلام رقم المورد.",
  ["تجهيز المستندات ورفعها", "إنشاء الحساب واستكمال النماذج", "متابعة الطلب حتى الاعتماد", "دعم شهادة الأمن السيبراني CCC عند الحاجة"],
  "We register your company as an approved Saudi Aramco supplier on SAP Ariba, through to your Vendor ID.",
  ["Document preparation and upload", "Account setup and forms", "Follow-up until approval", "CCC cybersecurity certificate support if required"])
c(4, "نسجّل منشأتك في شبكة موردي سابك ونتابع الطلب حتى صدور رقم المورد.",
  ["إعداد الوثائق النظامية", "التسجيل في بوابة موردي سابك", "مواءمة الملف مع معايير التقييم", "تحديث البيانات عند الحاجة"],
  "We register your company in SABIC's supplier network and follow up until your vendor number is issued.",
  ["Statutory documents", "Registration on SABIC's supplier portal", "File aligned with evaluation criteria", "Data updates when needed"])
c(5, "نؤهّل منشأتك موردًا معتمدًا لدى الهيئة الملكية للجبيل وينبع للمشاركة في مشاريعها.",
  ["تجهيز المتطلبات الرسمية", "التسجيل في بوابة الموردين", "تنظيم الملف الفني والإداري", "المتابعة والتحديث الدوري"],
  "We qualify your company as an approved supplier to the Royal Commission for Jubail & Yanbu.",
  ["Official requirements", "Supplier portal registration", "Technical and administrative file", "Follow-up and periodic updates"])
c(6, "نرفع ملف منشأتك عبر منصة بلدي للحصول على شهادة تصنيف المقاولين المؤهلة للمشاريع الحكومية.",
  ["مراجعة المتطلبات الفنية والنظامية", "تحديد درجة التصنيف المناسبة", "التقديم عبر منصة بلدي", "المتابعة حتى صدور الشهادة"],
  "We file your application on Balady for a Contractor Classification Certificate that qualifies you for government projects.",
  ["Technical and statutory review", "Choosing the right grade", "Application on Balady", "Follow-up until issuance"])
c(7, "نفعّل منشأتك موردًا على منصة اعتماد للمشاركة في المناقصات والمشتريات الحكومية.",
  ["إنشاء الحساب وتفعيله", "رفع المستندات النظامية", "تنظيم البيانات المالية والتجارية", "الربط مع الجهات ذات العلاقة"],
  "We activate your company as a supplier on Etimad to bid on government tenders and procurement.",
  ["Account creation and activation", "Statutory documents", "Financial and commercial data", "Linking with relevant entities"])
c(130, "نسجّل منشأتك موردًا معتمدًا لدى وزارة الطاقة حتى صدور رقم المورد.",
  ["تجهيز الملف التعريفي والمستندات", "إنشاء الحساب على منصة الوزارة", "تقديم الطلب ومتابعته", "تحديث البيانات لاحقًا"],
  "We register your company as an approved Ministry of Energy supplier through to your supplier number.",
  ["Company profile and documents", "Account on the ministry platform", "Application and follow-up", "Later data updates"])
c(188, "نسجّل منشأتك موردًا معتمدًا لدى الشركة السعودية للكهرباء حتى صدور شهادة الاعتماد.",
  ["تجهيز المستندات والمتطلبات", "إنشاء الحساب واستكمال النماذج", "التقديم والمتابعة حتى الاعتماد", "الرد على أي ملاحظات"],
  "We register your company as an approved Saudi Electricity Company supplier through to accreditation.",
  ["Documents and requirements", "Account and online forms", "Application and follow-up", "Responding to any comments"])
c(189, "نسجّل منشأتك موردًا معتمدًا لدى شركة المياه الوطنية حتى صدور الشهادة.",
  ["تجهيز المستندات والنماذج", "إنشاء الحساب على منصة الموردين", "التقديم والمتابعة مع الشركة", "معالجة الملاحظات حتى الاعتماد"],
  "We register your company as an approved National Water Company supplier through to certification.",
  ["Documents and forms", "Supplier platform account", "Application and follow-up", "Resolving comments until approval"])
c(190, "نستخرج شهادة المحتوى المحلي المعتمدة من هيئة المحتوى المحلي لإثبات نسبة المكوّن المحلي في منشأتك.",
  ["تصنيف الأنشطة الاقتصادية", "إعداد المستندات المالية والفنية", "التقديم عبر المنصة الرسمية", "المتابعة حتى صدور الشهادة"],
  "We obtain your Local Content Certificate from the Local Content Authority to prove your local share.",
  ["Activity classification", "Financial and technical documents", "Application on the official platform", "Follow-up until issuance"])

# ---- Qiwa ----
c(8, "نسجّل منشأتك في منصة قوى أو نجدّد اشتراكها لتستفيد من جميع خدماتها.",
  ["التسجيل الأولي للمنشأة", "تجديد الاشتراك السنوي", "تفعيل الخدمات المرتبطة"],
  "We register your establishment on Qiwa or renew its subscription to unlock all services.",
  ["Initial registration", "Annual renewal", "Activating related services"])
c(9, "نصدر رخص العمل للعمالة الوافدة أو نجدّدها، وهي شرط لإصدار الإقامة وتجديدها.",
  ["التحقق من الأهلية ونطاقات المنشأة", "تجهيز البيانات والمستندات", "التقديم عبر قوى والربط مع الجوازات"],
  "We issue or renew work permits for expatriate staff — required for Iqama issuance and renewal.",
  ["Eligibility and Nitaqat check", "Data and documents", "Submission on Qiwa, linked to Jawazat"])
c(10, "نوثّق عقود العمل إلكترونيًا وفق النموذج المعتمد من وزارة الموارد البشرية.",
  ["إعداد بيانات العقد والوظيفة", "الرفع والتوثيق عبر قوى", "مطابقة العقد لنظام العمل"],
  "We create and authenticate employment contracts on Qiwa using the ministry-approved template.",
  ["Contract and job details", "Upload and authentication", "Labor Law compliance"])
c(11, "نعدّل مهنة الموظف لتتوافق مع نشاط المنشأة ومؤهلاته.",
  ["التحقق من شروط التغيير", "تجهيز المستندات", "التقديم والمتابعة عبر قوى"],
  "We change an employee's registered occupation to match their qualifications and your activity.",
  ["Eligibility check", "Supporting documents", "Submission and follow-up on Qiwa"])
c(12, "نعدّ عقد عمل موحّدًا بالبنود النظامية المعتمدة، مرتبطًا بنظام التوثيق في قوى.",
  ["استكمال البيانات الأساسية", "مواءمة البنود مع طبيعة الوظيفة", "إصدار العقد وربطه بقوى"],
  "We prepare a unified employment contract with all approved clauses, linked to Qiwa authentication.",
  ["Core details", "Clauses tailored to the role", "Issued and linked to Qiwa"])
c(39, "ننقل خدمات الموظف بين المنشآت بشكل نظامي وموثّق إلكترونيًا.",
  ["مراجعة بيانات الموظف والمنشأة الجديدة", "تقديم طلب النقل", "التنسيق بين المنشأتين وتحديث البيانات"],
  "We transfer an employee's services between establishments, officially and electronically documented.",
  ["Employee and new employer review", "Transfer request", "Coordination and data update"])
c(40, "نصدر تأشيرات العمل الفورية دون مراجعة، وفق التزامات التوطين.",
  ["التحقق من أهلية المنشأة", "تجهيز الطلب والمرفقات", "التقديم ومتابعة الإصدار"],
  "We issue instant work visas online, subject to Saudization obligations.",
  ["Eligibility check", "Application and attachments", "Submission and issuance follow-up"])
c(41, "نستكمل التقييم الذاتي الإلزامي لامتثال المنشأة لأنظمة العمل بدقة وفي موعده.",
  ["مراجعة بنود التقييم", "تعبئة النموذج وتقديمه", "توصيات لمعالجة الملاحظات"],
  "We complete your mandatory labor-compliance self-assessment accurately and on time.",
  ["Item-by-item review", "Form completion and submission", "Recommendations to close gaps"])
c(42, "نستخرج شهادة السعودة التي تثبت نسبة التوطين لدى الجهات الحكومية والخاصة.",
  ["التحقق من جاهزية المنشأة", "طلب الشهادة عبر المنصة", "تسليمها بصيغة إلكترونية معتمدة"],
  "We obtain your Saudization Certificate proving your localization rate.",
  ["Readiness check", "Online request", "Certified electronic copy"])
c(43, "نعدّ لائحة تنظيم العمل الداخلية ونعتمدها إلكترونيًا وفق النموذج النظامي أو بصيغة مخصّصة.",
  ["صياغة البنود بما يناسب نشاطك", "التقديم للاعتماد الرسمي", "ربطها بملفات الموظفين"],
  "We draft and approve your Work Regulations Bylaw online, standard or customized.",
  ["Clauses tailored to your activity", "Official approval", "Linked to employee files"])
c(44, "نعترض على مخالفات وزارة الموارد البشرية ونتابع التسوية إلكترونيًا.",
  ["دراسة المخالفة وأسبابها", "إعداد المستندات الداعمة", "تقديم الاعتراض ومتابعة النتيجة"],
  "We object to Ministry of Human Resources violations and follow up on settlement.",
  ["Violation review", "Supporting documents", "Objection and outcome follow-up"])
c(45, "نحدّث بيانات المنشأة في قوى: السجل والنشاط والترخيص ووسائل التواصل.",
  ["مراجعة البيانات الحالية", "تقديم طلب التحديث", "الربط مع الجهات ذات العلاقة"],
  "We update your establishment's CR, activity, license and contact details on Qiwa.",
  ["Current data review", "Update request", "Linked with related entities"])
c(46, "نحدّث بيانات الموظفين المسجلة كالمؤهل ورقم الجواز والحالة الاجتماعية.",
  ["تحديث البيانات المطلوبة", "رفع التعديلات للنظام", "مطابقتها مع المستندات الرسمية"],
  "We update registered employee data such as qualification, passport number and marital status.",
  ["Required changes", "System submission", "Matched with official documents"])
c(47, "نضيف مواقع العمل أو نعدّلها ونربط الموظفين بها لضمان الامتثال.",
  ["تحديث بيانات الفروع والمواقع", "ربطها بالنشاط إلكترونيًا", "تصحيح الأخطاء القائمة"],
  "We add or amend registered work locations and link employees to them.",
  ["Branch and location data", "Linked to your activity", "Error corrections"])

# ---- Insurance ----
c(13, "نوفّر التأمين الطبي لموظفيك عبر شركات مرخّصة، مع الربط في تأميني وقوى.",
  ["مقارنة عروض عدة شركات", "الإصدار أو التجديد إلكترونيًا", "الربط مع مجلس الضمان الصحي", "دعم المطالبات والشكاوى"],
  "Medical insurance for your staff through licensed insurers, linked to Tameeni and Qiwa.",
  ["Quotes from several insurers", "Online issuance or renewal", "Council of Health Insurance linkage", "Claims and complaints support"])
c(14, "نؤمّن مركباتك الخاصة والتجارية والأساطيل عبر شركات مرخّصة، مع الربط الآلي بالمرور.",
  ["عروض من عدة شركات", "اختيار التغطية: ضد الغير، شامل، أسطول", "إصدار الوثيقة أو تجديدها", "الربط مع أنظمة المرور"],
  "Insurance for private, commercial and fleet vehicles through licensed insurers, auto-linked to traffic systems.",
  ["Quotes from several insurers", "Third-party, comprehensive or fleet cover", "Policy issuance or renewal", "Traffic system linkage"])

# ---- Business solutions ----
c(15, "نراجع أنظمتك وسجلاتك للتحقق من امتثالها للأنظمة والتشريعات الحكومية.",
  ["مراجعة الأنظمة والسجلات الداخلية", "تقارير دورية بحالة الامتثال", "توصيات عملية للمعالجة"],
  "We review your systems and records for compliance with government regulations.",
  ["Internal systems and records review", "Periodic compliance reports", "Practical recommendations"])
c(16, "نعدّ اللوائح والسياسات الداخلية لبيئة عمل منظّمة ومتوافقة مع الأنظمة.",
  ["لائحة تنظيم العمل", "سياسات الموارد البشرية", "إجراءات التشغيل الداخلية", "دليل الموظف"],
  "We prepare internal bylaws and policies for an organized, compliant workplace.",
  ["Work regulations bylaw", "HR policies", "Operating procedures", "Employee handbook"])
c(17, "ندير برنامج حماية الأجور كاملًا لضمان صرف الرواتب في موعدها وتجنّب المخالفات.",
  ["إعداد ملفات الرواتب الشهرية", "الرفع والمتابعة عبر مدد", "معالجة الإشعارات والمخالفات"],
  "End-to-end Wage Protection System management so salaries are paid on time and penalties avoided.",
  ["Monthly payroll files", "Upload and follow-up on Mudad", "Notices and violations handled"])
c(18, "حلول عملية لخفض التكاليف ورفع الكفاءة التشغيلية دون التأثير على الأداء.",
  ["تحليل المصروفات التشغيلية", "إعادة جدولة الالتزامات", "بدائل أقل تكلفة", "الاستفادة من برامج الدعم الحكومي"],
  "Practical solutions to cut costs and improve efficiency without hurting performance.",
  ["Operating expense analysis", "Rescheduling obligations", "Lower-cost alternatives", "Government support programs"])
c(19, "ندير شؤون موظفيك بكفاءة: الملفات والحضور والعقود والإجراءات الحكومية.",
  ["ملفات الموظفين وبياناتهم", "الحضور والإجازات", "العقود والإجراءات في قوى ومدد والتأمينات", "تقييم الأداء والتقارير الشهرية"],
  "We run your HR efficiently: files, attendance, contracts and government procedures.",
  ["Employee files and data", "Attendance and leave", "Contracts on Qiwa, Mudad and GOSI", "Performance reviews and monthly reports"])
c(20, "نصمّم هيكلًا تنظيميًا يناسب نشاطك ويوضّح المسؤوليات ويدعم التوسع.",
  ["تحديد خطوط الصلاحيات", "توزيع المهام على الإدارات", "تسريع اتخاذ القرار", "دعم الحوكمة والتخطيط"],
  "We design an organizational structure that fits your activity, clarifies roles and supports growth.",
  ["Clear reporting lines", "Tasks across departments", "Faster decisions", "Governance and planning support"])
c(21, "استشارات تساعد رواد الأعمال على اتخاذ قرارات استراتيجية مدروسة.",
  ["دراسات الجدوى وتحليل السوق", "نماذج الأعمال وخطط النمو", "تحسين الأداء التشغيلي", "التوجيه في التأسيس والتوسع"],
  "Consulting that helps business owners make well-founded strategic decisions.",
  ["Feasibility studies and market analysis", "Business models and growth plans", "Operational improvement", "Formation and expansion guidance"])
c(22, "استشارات قانونية في نظام العمل السعودي لحماية منشأتك وتجنّب المخالفات.",
  ["تفسير نظام العمل ولوائحه", "صياغة العقود ومراجعتها", "حلول النزاعات العمالية", "الامتثال لنسب التوطين"],
  "Legal advice on Saudi Labor Law to protect your business and avoid violations.",
  ["Labor Law interpretation", "Contract drafting and review", "Labor dispute solutions", "Saudization compliance"])
c(23, "نرافقك في إطلاق مشروعك السياحي من الفكرة إلى التشغيل وفق اشتراطات وزارة السياحة.",
  ["تحليل الفكرة وهوية المشروع", "متطلبات الترخيص", "خطة العمل ونموذج التشغيل", "دراسات أولية للسوق والجدوى"],
  "We guide your tourism project from idea to operation, in line with Ministry of Tourism requirements.",
  ["Idea and project identity", "Licensing requirements", "Business plan and operating model", "Preliminary market and feasibility studies"])
c(24, "استشارات عقارية تساعدك على قرارات استثمار مبنية على دراسات واقعية.",
  ["تحليل فرص الاستثمار", "تقييم العقارات وجدواها", "دراسة المواقع الأعلى عائدًا", "دعم الإجراءات النظامية"],
  "Real estate advice for investment decisions based on realistic studies.",
  ["Investment opportunity analysis", "Property valuation and feasibility", "High-return locations", "Regulatory procedures support"])

# ---- Investors ----
c(25, "نؤسس شركتك بجميع أنواع الأنشطة حتى تصبح كيانًا مرخّصًا جاهزًا للعمل.",
  ["اختيار الكيان القانوني المناسب", "السجل التجاري وعقد التأسيس", "فتح الملفات الحكومية", "التراخيص وحجز الاسم التجاري"],
  "We incorporate your company for any activity until it is a licensed entity ready to operate.",
  ["Choosing the right legal entity", "CR and articles of association", "Government files opened", "Licenses and trade name reservation"])
c(26, "نستخرج ترخيص الاستثمار للمستثمر المحلي أو الأجنبي عبر وزارة الاستثمار.",
  ["مراجعة متطلبات النشاط", "إنشاء الحساب واستكمال النماذج", "التقديم والمتابعة حتى الإصدار"],
  "We obtain an investment license for local or foreign investors from the Ministry of Investment.",
  ["Activity requirements", "Account and forms", "Submission and follow-up"])
c(131, "نجدّد ترخيص الاستثمار قبل انتهائه لضمان استمرار نشاطك نظاميًا.",
  ["التحقق من صلاحية الترخيص", "تحديث البيانات والمرفقات", "التقديم واستلام الترخيص المجدد"],
  "We renew your investment license before it expires so you keep operating legally.",
  ["Validity check", "Data and attachments update", "Renewal and delivery"])
c(132, "نعدّل بيانات ترخيص الاستثمار كالنشاط والاسم التجاري والشركاء.",
  ["تحديد نوع التعديل والمستندات", "التقديم عبر بوابة الوزارة", "المتابعة حتى صدور الترخيص المعدّل"],
  "We amend investment license details such as activity, trade name or partners.",
  ["Amendment type and documents", "Submission on the ministry portal", "Follow-up until reissued"])
c(133, "نلغي ترخيص الاستثمار وننهي العلاقة مع الوزارة بشكل رسمي.",
  ["تجهيز طلب الإلغاء والمستندات", "التقديم والمتابعة", "استلام إشعار الإلغاء"],
  "We cancel your investment license and formally close the relationship with the ministry.",
  ["Cancellation request and documents", "Submission and follow-up", "Cancellation notice"])
c(134, "نستكمل التحديث السنوي الإلزامي لبيانات الترخيص للحفاظ على سريانه.",
  ["مراجعة المتطلبات السنوية", "تحديث البيانات والمستندات", "التقديم والمتابعة حتى القبول"],
  "We complete the mandatory annual license update to keep it valid.",
  ["Annual requirements review", "Data and documents update", "Submission and follow-up"])
c(135, "نتقدّم بطلب موافقة تملّك أو بيع العقار للمستثمر الأجنبي أو المرخّص.",
  ["مراجعة الشروط والضوابط", "تجهيز الطلب والمرفقات", "التقديم ومتابعة الموافقة"],
  "We apply for approval for a licensed or foreign investor to own or sell property.",
  ["Rules and conditions review", "Application and attachments", "Submission and approval follow-up"])
c(136, "نحدّث بيانات المنشأة المرتبطة بترخيص الاستثمار.",
  ["مراجعة البيانات المطلوب تعديلها", "تجهيز المستندات والتقديم", "المتابعة حتى التحديث"],
  "We update establishment data linked to your investment license.",
  ["Data review", "Documents and submission", "Follow-up until updated"])

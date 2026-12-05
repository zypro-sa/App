import json, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from names import NAMES_EN, NAMES_AR, SUBCATS, CATS, ICON_OVERRIDE, AGENCY
from taxonomy import TAX
import copy1, copy2, copy3
from catcopy import CATCOPY

HERE = os.path.dirname(__file__)
products = json.load(open(os.path.join(HERE, "products.json")))
# خدمات موقوفة في دفترة (غير نشطة): لا تظهر في المتجر ولا في دليل المساعد
HIDDEN = {48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64,  # الأحوال المدنية (أفراد)
          65, 66, 67, 68,                                                      # الجوازات السعودية
          79, 80, 84, 87, 89,                                                  # المرور الشخصي
          76, 151, 153,                                                        # عمالة منزلية وزيارات شخصية
          82, 83,                                                              # خارج النطاق
          92, 94,                                                              # بنود بسيطة
          179, 180, 181, 182,                                                  # مدموجة في 168/170/171/173
          8, 9, 10, 11, 12, 39, 40, 41, 42, 43, 44, 45, 46, 47,                # منصة قوى
          118, 119, 120, 121, 122, 123, 124, 125,                              # منصة مدد
          106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117,          # التأمينات الاجتماعية
          69, 70, 71, 72, 73, 74, 75, 77, 78,                                  # أبشر أعمال / مقيم
          81, 85, 86, 88, 90, 91, 93,                                          # المرور
          102,                                                                 # الأمن العام
          103, 104, 105,                                                       # منصة ناجز
          137, 138, 139, 140, 141, 142, 143, 144, 145, 146, 147, 148, 149}     # الزكاة والضريبة (عدا الفوترة 216)
products = [p for p in products if p[0] not in HIDDEN]
for _a in TAX:
    for _m in _a[3]:
        _m[2][:] = [[x[0], x[1], [i for i in x[2] if i not in HIDDEN]] for x in _m[2]]
        _m[2][:] = [x for x in _m[2] if x[2]]
    _a[3][:] = [m for m in _a[3] if m[2]]
TAX[:] = [a for a in TAX if a[3]]
COPY = {}
for m in (copy1, copy2, copy3): COPY.update(m.C)

missing_n = [p[0] for p in products if p[0] not in NAMES_EN]
missing_d = [p[0] for p in products if p[0] not in COPY]
assert not missing_n, missing_n
assert not missing_d, missing_d

# 24px line icons (stroke paths)
ICONS = {
 "doc": '<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5M10 13h6M10 17h4"/>',
 "star": '<path d="M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8-4.3-4.1 5.9-.9z"/>',
 "briefcase": '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V5a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v2M3 13h18M11 13v2h2v-2"/>',
 "umbrella": '<path d="M3 12a9 9 0 0 1 18 0z"/><path d="M12 12v6a2 2 0 0 0 4 0M12 3v0"/>',
 "layers": '<path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/>',
 "chat": '<path d="M4 5h16v11H9l-5 4z"/><path d="M8 9.5h8M8 12.5h5"/>',
 "trend": '<path d="M3 17l6-6 4 4 8-8"/><path d="M15 7h6v6"/>',
 "store": '<path d="M4 9l1.5-5h13L20 9"/><path d="M4 9v11h16V9M4 9a2.7 2.7 0 0 0 5.3 0 2.7 2.7 0 0 0 5.4 0 2.7 2.7 0 0 0 5.3 0"/><path d="M10 20v-5h4v5"/>',
 "idcard": '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="11" r="2.2"/><path d="M5.8 16a3.5 3.5 0 0 1 6.4 0M14.5 10h4M14.5 13.5h3"/>',
 "passport": '<rect x="5" y="3" width="14" height="18" rx="2"/><circle cx="12" cy="10" r="3.2"/><path d="M8.8 10h6.4M12 6.8c1.2 1.6 1.2 4.8 0 6.4M12 6.8c-1.2 1.6-1.2 4.8 0 6.4M9 17h6"/>',
 "car": '<path d="M5 16h14v-4l-2-5H7l-2 5z"/><path d="M5 12h14"/><circle cx="8" cy="16.5" r="1.6"/><circle cx="16" cy="16.5" r="1.6"/><path d="M5 16v3M19 16v3"/>',
 "shield": '<path d="M12 3l8 3v6c0 4.5-3.4 7.7-8 9-4.6-1.3-8-4.5-8-9V6z"/><path d="M9 12l2 2 4-4"/>',
 "flame": '<path d="M12 21c-3.9 0-6.5-2.6-6.5-6 0-3.6 3-5.6 3.6-9 2.3 1.2 3.6 3.3 3.8 5.4.9-.7 1.5-1.8 1.6-3 2.3 1.9 4 4.3 4 6.6 0 3.4-2.6 6-6.5 6z"/>',
 "scale": '<path d="M12 4v16M7 20h10M5 7h14"/><path d="M5 7l-3 6a3 3 0 0 0 6 0zM19 7l-3 6a3 3 0 0 0 6 0z"/>',
 "users": '<circle cx="9" cy="8" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0"/><circle cx="17" cy="9" r="2.4"/><path d="M15.5 14.2A4.5 4.5 0 0 1 21 18.5"/>',
 "wallet": '<path d="M4 7h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a1 1 0 0 1-1-1z"/><path d="M4 7l11-3v3M16 13.5h2"/>',
 "recycle": '<path d="M7 10l-3 5 2.5 4H11"/><path d="M14 19h3.5L20 15l-1.5-2.5M10 5.5L12 2.5l2.5 4 1.5 2.5"/><path d="M5.5 10.5L7 10l.5 1.6M17.6 13.4l.9-.9.6 1.5M13 6.5l1.5 0 .3-1.6"/>',
 "receipt": '<path d="M6 3h12v18l-2-1.5L14 21l-2-1.5L10 21l-2-1.5L6 21z"/><path d="M9 8h6M9 11.5h6M9 15h3.5"/>',
 "globe": '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.6 2.5 15.4 0 18M12 3c-2.5 2.6-2.5 15.4 0 18"/>',
 "flask": '<path d="M9 3h6M10 3v6l-5 9a2 2 0 0 0 1.7 3h10.6a2 2 0 0 0 1.7-3l-5-9V3"/><path d="M7.5 14h9"/>',
 "building": '<path d="M4 21V5l8-2v18M12 8h8v13M2 21h20"/><path d="M7 8h2M7 12h2M7 16h2M15 12h2M15 16h2"/>',
 "box": '<path d="M3 8l9-5 9 5v8l-9 5-9-5z"/><path d="M3 8l9 5 9-5M12 13v8M7.5 5.5l9 5"/>',
 "grid": '<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><rect x="13" y="13" width="7" height="7" rx="1.5"/>',
 "handshake": '<path d="M2 11l4-4 4 2 3-2 3 1 6 3"/><path d="M6 7v7l5 4 1.5-1.5M10 9l-2 2a1.5 1.5 0 0 0 2 2l2.5-2 5 4.5M14 17l1.5 1.5M16.5 15l1.5 1.5M22 10l-3 5"/>',
 "crane": '<path d="M6 21V4M4 21h6M6 4h14l-3 4M6 8h11M17 8v6"/><path d="M15.5 14h3l-1.5 3z"/><path d="M6 4l4 4"/>',
 "flag": '<path d="M5 21V4M5 4h12l-2 4 2 4H5"/>',
 "heart": '<path d="M12 20s-7.5-4.5-7.5-10A4.3 4.3 0 0 1 12 7.5 4.3 4.3 0 0 1 19.5 10c0 5.5-7.5 10-7.5 10z"/><path d="M8.5 12.5h2l1-2 1.5 4 1-2h1.5"/>',
 "check": '<rect x="4" y="3" width="16" height="18" rx="2"/><path d="M8.5 12l2.5 2.5 4.5-5"/>',
 "sitemap": '<rect x="9" y="3" width="6" height="5" rx="1"/><rect x="3" y="16" width="6" height="5" rx="1"/><rect x="15" y="16" width="6" height="5" rx="1"/><path d="M12 8v4M6 16v-2h12v2"/>',
}

prod_cat, prod_icon = {}, {}
for pid, name, cats, _ in products:
    first = None
    for c in [x.strip() for x in cats.split(",") if x.strip()]:
        if c in SUBCATS: first = c; break
    prod_cat[str(pid)] = first or ""
    prod_icon[str(pid)] = ICON_OVERRIDE.get(pid) or (SUBCATS[first][1] if first else "doc")

cat_by_name = {"البـاقـات": "Packages", "الباقات": "Packages", "الخدمات العامة": "General Services", "خدمات مميزة": "Featured Services",
               "حلول الأعمال": "Business Solutions", "خدمات المستثمرين": "Investor Services", "خدمات التأمين": "Insurance Services",
               "الاستشارات": "Consulting", "جميع التصنيفات": "All Categories", "إتصل بنا": "Contact Us", "اتصل بنا": "Contact Us",
               "الخدمات المميزة": "Featured Services", "الرئيسية": "Home", "كل المنتجات": "All Services"}

for _cid, (_ta, _da, _te, _de) in CATCOPY.items():
    cat_by_name.setdefault(_ta, _te)
cat_by_name.update({"خدمات عامة": "General Services", "خدمات وزارة الداخلية": "Ministry of Interior Services", "أبشر أفراد": "Absher Individuals", "خدمات أجير": "Ajeer Services", "خدمات الالتزام البيئي": "Environmental Compliance"})

UI = {
 # header & nav
 "طلب عرض السعر": "Request a Quote", "يشمل:": "Includes:",
 "عرض الكل": "View all", "ابحث…": "Search…", "لا توجد نتائج": "No results",
 "الخدمات العامة: اختر خدمتك": "General services: find your service",
 "حدّد الجهة ثم التصنيف ثم الخدمة، أو ابحث مباشرة. يمكنك إضافة أكثر من خدمة ومن أكثر من جهة.": "Choose the government entity, then the category and the service — or search directly. You can add several services from several entities.",
 "ابحث باسم الخدمة، مثل: تجديد الإقامة": "Search by service name, e.g. Iqama renewal", "ابحث باسم الخدمة": "Search by service name",
 "أضف الخدمة": "Add service", "الخدمات المختارة": "Selected services", "أضف المختارة لسلة الطلب": "Add selected to basket",
 "اطلب عرض السعر": "Request a quote", "الجهة": "Government entity", "اختر الجهة": "Choose entity",
 "التصنيف الرئيسي": "Main category", "اختر التصنيف": "Choose category", "التصنيف الفرعي": "Sub-category",
 "اختر التصنيف الفرعي": "Choose sub-category", "الخدمة المطلوبة": "Service", "اختر الخدمة": "Choose service", "إضافة": "Add", "دخول": "Log in", "خروج": "Log out", "ابحث عن خدمة": "Search services",
 "لوحة التحكم": "Dashboard", "سلة طلب عرض السعر": "Quote basket", "القائمة الرئيسية": "Main menu", "القائمة": "Menu",
 "مرحباً": "Welcome",
 # hero
 "خدمات الأعمال في المملكة": "Business services across Saudi Arabia",
 "كل ما تحتاجه منشأتك من تسجيل وتصنيف وشهادات، في مكان واحد": "Everything your business needs — registrations, classifications and certificates — in one place",
 "اختر الخدمات التي تحتاجها، أضف تفاصيل طلبك، ويصلك عرض سعر مخصص من فريق Zypro.": "Choose the services you need, add your details, and receive a tailored quote from the Zypro team.",
 "تصفح الخدمات": "Browse services", "تواصل واتساب": "Chat on WhatsApp", "كيف تطلب خدمتك": "How it works",
 "اختر الخدمات": "Choose services", "أضف خدمة أو أكثر إلى سلة الطلب": "Add one or more services to your basket",
 "اكتب التفاصيل": "Add your details", "ملاحظاتك لكل خدمة وبيانات التواصل": "Notes for each service and your contact info",
 "استلم عرض السعر": "Receive your quote", "نراجع طلبك ونرسل لك العرض": "We review your request and send you a quote",
 "١": "1", "٢": "2", "٣": "3",
 # sections
 "تصفح حسب الفئة": "Browse by category", "الخدمات المميزة": "Featured services",
 "أضف ما تحتاجه إلى سلة الطلب، ثم اطلب عرض سعر واحد لكل الخدمات.": "Add what you need to your basket, then request a single quote for all services.",
 "لماذا Zypro": "Why Zypro", "الاحترافية": "Professionalism", "الشفافية": "Transparency", "السرعة": "Speed", "حلول تناسبك": "Solutions that fit",
 "نلتزم بأعلى معايير الجودة في تنفيذ خدماتنا، بفريق متخصص في الأنظمة والمنصات الحكومية.": "We deliver to the highest quality standards, with a team specialized in government systems and platforms.",
 "نتعامل بوضوح في كل ما نقدمه، مع تقارير دورية وتواصل مستمر حتى إنجاز طلبك.": "Clear in everything we do, with regular updates and ongoing communication until your request is complete.",
 "ننجز في الوقت المناسب وبكفاءة عالية، مع متابعة دقيقة لكل خطوة.": "We deliver on time and efficiently, with close follow-up at every step.",
 "حلول مخصصة لجميع أحجام المنشآت، ودعم تشغيلي كامل تحت منصة واحدة.": "Tailored solutions for businesses of every size, with full operational support under one roof.",
 "لا تعرف أي خدمة تحتاج؟": "Not sure which service you need?",
 "اكتب لنا وضع منشأتك ونقترح عليك الخدمات المناسبة.": "Tell us about your business and we'll recommend the right services.",
 "تحدث معنا عبر واتساب": "Talk to us on WhatsApp",
 # cards & lists
 "يثق بنا": "Trusted by", "منشآت نفخر بخدمتها في مختلف القطاعات": "Companies we are proud to serve across sectors",
 "عرض كل الخدمات": "View all services", "الخدمات": "Services", "الاستشارات": "Consulting", "إتصل بنا": "Contact us", "اتصل بنا": "Contact us",
 "مساعد Zypro": "Zypro Assistant", "يجيب عن أسئلتك حول خدماتنا": "Answers your questions about our services",
 "اكتب سؤالك هنا…": "Type your question…", "إرسال": "Send", "مساعد آلي بالذكاء الاصطناعي وقد يخطئ. للتأكيد": "AI assistant — it can make mistakes. To confirm,",
 "أهلاً بك! أنا مساعد Zypro. اسألني عن أي خدمة أو اكتب وضع منشأتك وأقترح عليك الخدمات المناسبة.": "Welcome! I'm the Zypro assistant. Ask me about any service, or describe your business and I'll suggest what you need.",
 "أحتاج تسجيل مورد في أرامكو": "I need Saudi Aramco supplier registration", "ما الخدمات التي تحتاجها منشأة جديدة؟": "What does a new business need?",
 "أريد تجديد إقامة موظف": "Renew an employee's Iqama", "ما الفرق بين الباقات؟": "How do the packages differ?",
 "سجّلنا طلبك": "Request registered", "سيتواصل معك فريقنا قريباً": "our team will contact you shortly",
 "وصلت للحد المسموح من الرسائل مؤقتاً. حاول لاحقاً أو تواصل معنا عبر واتساب.": "You've reached the message limit for now. Please try later or contact us on WhatsApp.",
 "تعذر الرد الآن. حاول مرة أخرى أو تواصل معنا عبر واتساب.": "Couldn't reply right now. Please try again or contact us on WhatsApp.",
 "قبل أن نبدأ، عرّفنا بنفسك:": "Before we start, tell us who you are:", "اسم الشركة / المؤسسة": "Company / establishment name",
 "اكتب الاسم واسم الشركة أو المؤسسة.": "Please enter your name and company name.", "ابدأ المحادثة": "Start chat",
 "أهلاً بك في Zypro! أنا المساعد الآلي، أجيب عن أسئلتك حول خدماتنا وأقترح عليك المناسب لمنشأتك.": "Welcome to Zypro! I'm the virtual assistant — I answer questions about our services and suggest what fits your business.",
 "أهلاً": "Hi", "اسألني عن أي خدمة أو اكتب وضع منشأتك وأقترح عليك الخدمات المناسبة.": "Ask me about any service, or describe your business and I'll suggest what you need.",
 "أضف للسلة": "Add to basket", "التفاصيل": "Details", "السلة": "Basket", "في السلة": "In basket",
 "المفضلة": "Favorites", "أضف للمفضلة": "Add to favorites", "في المفضلة": "In favorites", "حذف من المفضلة": "Remove from favorites",
 "أُضيفت إلى المفضلة": "Added to favorites", "أُزيلت من المفضلة": "Removed from favorites", "إغلاق": "Close",
 "لا توجد خدمات في المفضلة بعد.": "No saved services yet.", "اضغط على القلب في أي خدمة لحفظها هنا.": "Tap the heart on any service to save it here.",
 "أضف الكل للسلة": "Add all to basket", "أُضيفت الخدمات إلى السلة": "Services added to your basket",
 "ترتيب حسب:": "Sort by:", "ظهور:": "Show:", "لا يوجد منتجات": "No services found", "صفحة:": "Page:",
 "← الرجوع إلى الصفحة السابقة": "← Back", "← الرجوع إلى القائمة السابقة": "← Back", "بدون صورة": "No image",
 "الاسم": "Name", "الأحدث": "Newest", "الأقدم": "Oldest", "الإسم": "Name", "العربة فارغة": "Your basket is empty",
 # footer
 "روابط": "Links", "كل الخدمات": "All services", "طلب عرض سعر": "Request a quote", "تواصل معنا": "Contact us", "واتساب": "WhatsApp",
 "Zypro لخدمات وحلول الأعمال، منشأة سعودية متخصصة في حلول متكاملة لدعم نمو الشركات وامتثالها: المعاملات الحكومية، الموارد البشرية، التأمينات، الامتثال، والاستشارات.":
   "Zypro Business Services & Solutions is a Saudi firm providing integrated solutions that support business growth and compliance: government transactions, human resources, social insurance, compliance and consulting.",
 "مكتب 403، برج 101 للأعمال، طريق الملك عبدالعزيز، الجبيل": "Office 403, 101 Business Tower, King Abdulaziz Rd., Jubail",
 "Zypro لخدمات وحلول الأعمال. جميع الحقوق محفوظة.": "Zypro Business Services & Solutions. All rights reserved.",
 # quote page
 "سلة طلب عرض السعر فارغة": "Your quote basket is empty",
 "أضف خدمة أو أكثر من صفحة الخدمات، ثم ارجع هنا لإرسال طلب عرض السعر.": "Add one or more services, then come back here to send your quote request.",
 "حذف الخدمة": "Remove service", "تفاصيل وملاحظات هذه الخدمة": "Details and notes for this service",
 "مثال: أول تسجيل، أو لدينا حساب سابق ونحتاج تحديثه": "e.g. first-time registration, or we have an existing account that needs updating",
 "اكتب تفاصيل كل خدمة وبيانات التواصل، ويصلك عرض سعر واحد لكل الخدمات.": "Add details for each service and your contact information, and you'll receive one quote for all of them.",
 "الخدمات المطلوبة": "Requested services", "أضف خدمة": "Add a service", "بيانات التواصل": "Contact details",
 "نتواصل معك بعرض السعر على الجوال والبريد": "We'll send your quote by mobile and email",
 "اسم المنشأة": "Company name", "الاسم *": "Name *", "الجوال *": "Mobile *", "المدينة": "City", "البريد الإلكتروني": "Email",
 "ملاحظات عامة": "General notes", "أي تفاصيل تساعدنا في تجهيز العرض": "Anything that helps us prepare your quote",
 "إرسال طلب عرض السعر": "Send quote request", "لا يلزم دفع الآن. يصلك العرض للموافقة أولاً.": "No payment now — you'll receive the quote for approval first.",
 "اكتب الاسم.": "Please enter your name.", "اكتب رقم جوال صحيح.": "Please enter a valid mobile number.", "جارٍ الإرسال...": "Sending…",
 "وصلنا طلبك": "We've received your request", "رقم الطلب": "Request number",
 "سنراجع التفاصيل ونتواصل معك بعرض السعر قريباً.": "We'll review the details and get back to you with a quote shortly.",
 "العودة للرئيسية": "Back to home", "تابع عبر واتساب": "Follow up on WhatsApp",
 "أرسلت عدة طلبات خلال وقت قصير. حاول لاحقاً أو تواصل معنا عبر واتساب.": "You've sent several requests in a short time. Please try later or contact us on WhatsApp.",
 "تعذر إرسال الطلب. حاول مرة أخرى أو تواصل معنا عبر واتساب.": "We couldn't send your request. Please try again or contact us on WhatsApp.",
}
UI.update(cat_by_name)

data = {
 "icons": ICONS,
 "nameEn": {str(k): v for k, v in NAMES_EN.items()},
 "nameAr": {str(p[0]): NAMES_AR.get(p[0], p[1].strip()) for p in products},  # أسماء دفترة بالإنجليزية؛ المتجر يعرض الأسماء العربية من هنا
 "copy": {str(k): [v[0], v[1], v[2], v[3]] for k, v in COPY.items()},
 "catCopy": {str(k): list(v) for k, v in CATCOPY.items()},
 "subcats": {k: [v[0], v[1]] for k, v in SUBCATS.items()},
 "cats": {str(k): [v[0], v[1]] for k, v in CATS.items()},
 "catByName": cat_by_name,
 "prodIcon": prod_icon, "prodCat": prod_cat,
 "agency": {str(k): list(v) for k, v in AGENCY.items()},
 "ui": UI,
 "tax": [[a[0], a[1], a[2], [[m[0], m[1], [[x[0], x[1], x[2]] for x in m[2]]] for m in a[3]]] for a in TAX],
 "nameBase": {str(p[0]): p[1] for p in products},
}
_tax_ids = [i for a in TAX for m in a[3] for x in m[2] for i in x[2]]
assert len(_tax_ids) == len(set(_tax_ids)), "duplicate id in taxonomy"
for i in _tax_ids: assert any(p[0] == i for p in products), i
for k in data["prodIcon"].values(): assert k in ICONS, k

# ---- catalog for the store chat assistant (read by the store-chat edge function) ----
_path = {}
for a in TAX:
    for m in a[3]:
        for x in m[2]:
            for i in x[2]: _path[i] = a[0] + " › " + m[0] + " › " + x[0]
_lines = []
for pid, base, cat, _img in products:
    k = str(pid); cp = COPY[pid]
    ar = NAMES_AR.get(pid, base); en = NAMES_EN[pid]
    where = _path.get(pid) or cat
    _lines.append(f"[{pid}] {ar} | {en} | {where}\n  {cp[0]} يشمل: {'، '.join(cp[1])}")
_cats = [f"- {CATCOPY[k][0]} ({v[0]}): {CATCOPY[k][1]}" for k, v in CATS.items() if k in CATCOPY]
open(os.path.join(HERE, "chat_catalog.txt"), "w").write("الفئات:\n" + "\n".join(_cats) + "\n\nالخدمات (رقم الخدمة بين القوسين):\n" + "\n".join(_lines) + "\n")

# ---- service tree for the app's marketing assistant (entity/category › main › sub › service) ----
_TOP = {"الباقة الأساسية": ("الباقات", "Packages"), "الباقة المتقدمة": ("الباقات", "Packages"), "الباقة المميزة": ("الباقات", "Packages"),
        "خدمات مميزة": ("خدمات مميزة", "Featured Services"), "خدمات المستثمرين": ("خدمات المستثمرين", "Investor Services"),
        "حلول الأعمال": ("حلول الأعمال", "Business Solutions"), "الاستشارات المتخصصة": ("الاستشارات", "Consulting"),
        "خدمات التأمين": ("خدمات التأمين", "Insurance Services")}
_tpath = {}
for a in TAX:
    for m in a[3]:
        for x in m[2]:
            for i in x[2]: _tpath[i] = ([a[0], m[0], x[0]], [a[1], m[1], x[1]])
_tree = []
for pid, base, cat, _img in products:
    if pid in _tpath:
        pa, pe = _tpath[pid]
    else:
        top = _TOP[cat]
        pa, pe = ([top[0], cat], [top[1], NAMES_EN[pid].split(" – ")[0]]) if top[0] == "الباقات" else ([top[0]], [top[1]])
    _tree.append({"id": pid, "ar": NAMES_AR.get(pid, base), "en": NAMES_EN[pid], "p": pa, "pe": pe})
_app_data = os.path.join(HERE, "..", "..", "..", "app", "assets", "data")
os.makedirs(_app_data, exist_ok=True)
open(os.path.join(_app_data, "services_tree.json"), "w").write(json.dumps(_tree, ensure_ascii=False, separators=(",", ":")))
core = open(os.path.join(HERE, "zy-core.js")).read() + "\n" + open(os.path.join(HERE, "zy-home.js")).read()
out = "window.ZYD=" + json.dumps(data, ensure_ascii=False, separators=(",", ":")) + ";\n" + core
dst = sys.argv[1]
open(dst, "w").write(out)
print("ok", len(out), "bytes", len(products), "products")

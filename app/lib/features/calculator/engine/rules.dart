// قواعد الحاسبة العقارية: قيم رقمية موثقة بمصدرها وحالتها.
// المعادلات دوال ثابتة في المحرك؛ القواعد هنا معاملات فقط (وثيقة المتطلبات، القسم 05).

/// حالة القاعدة. لا تُعلن مطابقة بقاعدة غير معتمدة.
enum RuleStatus {
  draft('draft', 'مسودة'),
  underReview('under_review', 'قيد المراجعة'),
  approved('approved', 'معتمدة'),
  suspended('suspended', 'موقوفة');

  const RuleStatus(this.db, this.labelAr);
  final String db;
  final String labelAr;

  static RuleStatus from(String? v) =>
      RuleStatus.values.firstWhere((s) => s.db == v, orElse: () => RuleStatus.draft);
}

/// مرجع رسمي.
class RuleSource {
  const RuleSource(this.code, this.titleAr, this.url);
  final String code;
  final String titleAr;
  final String url;
}

class Rule {
  const Rule(this.code, this.value, this.unit, this.labelAr, this.sourceCode,
      {this.pages = '', this.status = RuleStatus.approved});
  final String code;
  final double value;
  final String unit;
  final String labelAr;
  final String sourceCode;
  final String pages;
  final RuleStatus status;

  Rule copyWith({double? value, RuleStatus? status, String? pages}) => Rule(
      code, value ?? this.value, unit, labelAr, sourceCode,
      pages: pages ?? this.pages, status: status ?? this.status);
}

class RuleCodes {
  // الوحدات السكنية (اشتراطات إنشاء المباني السكنية 1446هـ)
  static const bldGroundRatio = 'bld.ground_ratio';
  static const bldTypicalRatio = 'bld.typical_ratio';
  static const bldAnnexRatio = 'bld.annex_ratio';
  static const bldAnnexCirculation = 'bld.annex_circulation';
  static const bldParkingPerUnit = 'bld.parking_per_unit';
  static const unitMinNet = 'unit.min_net_area';
  static const commM2PerSpace = 'comm.m2_per_space';
  static const mezzanineRatio = 'comm.mezzanine_ratio';
  static const mezzanineRatioFire = 'comm.mezzanine_ratio_fire';
  // الارتدادات (الاشتراطات العامة؛ تختلف حسب نظام البناء للشارع)
  static const sbStreetFraction = 'sb.street_fraction';
  static const sbStreetMin = 'sb.street_min';
  static const sbStreetMax = 'sb.street_max';
  static const sbNeighbor = 'sb.neighbor';
  static const sbWalkway = 'sb.walkway';
  static const sbPark = 'sb.park';
  // أبعاد المواقف (تصميمية) لحساب مواقف الارتداد المقابل للشارع
  static const parkStallWidth = 'park.stall_width';
  static const parkStallDepth = 'park.stall_depth';
  static const parkSidewalk = 'park.sidewalk'; // عمق إضافي أمام الارتداد يُحتسب للمواقف

  // السكن الجماعي (الدليل الرسمي، سبتمبر 2025)
  static const chSleepArea = 'ch.sleep_area_per_person';
  static const chMaxPerRoom = 'ch.max_per_room';
  static const chPerSanitary = 'ch.persons_per_sanitary';
  static const chRestArea = 'ch.rest_area_per_person';
  static const chCapBuilding = 'ch.cap_building';
  static const chCapCompound = 'ch.cap_compound';
  static const chCapCabins = 'ch.cap_cabins';
  static const chCarsInside = 'ch.cars_inside';
  static const chCarsOutsideBuilding = 'ch.cars_outside_building';
  static const chCarsOutsideCompound = 'ch.cars_outside_compound';
  static const chCabinsM2PerCar = 'ch.cabins_m2_per_car';
  static const chBusShifts = 'ch.bus_shifts';
  static const chLicenseMin = 'ch.license_min';
  static const chChuteAboveFloors = 'ch.chute_above_floors';
  static const chKitchensPerFloor = 'ch.kitchens_per_floor';
  static const chFirstAidOver = 'ch.first_aid_over';
  static const chClinicOver = 'ch.clinic_over';
  static const chOpenCompound = 'ch.open_space_compound';
  static const chOpenCabins = 'ch.open_space_cabins';
  static const chTreeM2 = 'ch.tree_per_m2';
  static const chMinSiteOutsideCompound = 'ch.min_site_outside_compound';
  static const chStreetMin = 'ch.street_min';
  static const chSchoolDistance = 'ch.school_distance';
  static const chMaxHeight = 'ch.max_height';
}

const sourceResidential = RuleSource(
  'momah_residential_1446',
  'اشتراطات إنشاء المباني السكنية (1446هـ، القرار 1/4500943139)',
  'https://momah.gov.sa/sites/default/files/2024-07/ashtratat%20a%27nsha%20almbany%20alsknyt%20almnshwrt%20%60ly%20mwq%60%20alwzart%20.pdf',
);
const sourceResidentialPrev = RuleSource(
  'momah_residential_prev',
  'اشتراطات المباني السكنية السابقة (العمل بها بتعميم الوزارة الذي أوقف لائحة 1446هـ)',
  'https://www.okaz.com.sa/news/local/2197229',
);
const sourceCollective = RuleSource(
  'momah_collective_2025',
  'الشروط الصحية والفنية والسلامة للمساكن الجماعية للأفراد (سبتمبر 2025، أم القرى 1447/2/14هـ)',
  'https://momah.gov.sa/sites/default/files/2025-09/dlyl%20alshrwt%20alshyt%20walfnyt%20walslamt%20v3%2009.01.25.pdf',
);
const sourceMezzanine = RuleSource(
  'momah_commercial_definitions',
  'تعريف دور الميزانين في الاشتراطات البلدية للأنشطة التجارية (وزارة البلديات والإسكان)',
  'https://momah.gov.sa/sites/default/files/2024-12/office_rules.pdf',
);
const ruleSources = {
  'momah_residential_1446': sourceResidential,
  'momah_residential_prev': sourceResidentialPrev,
  'momah_commercial_definitions': sourceMezzanine,
  'momah_collective_2025': sourceCollective,
};

const _r = 'momah_residential_1446';
const _p = 'momah_residential_prev';
const _c = 'momah_collective_2025';

/// القواعد المضمّنة. تطابق ما يُزرع في جدول calc_rules، وتُستخدم إن تعذّر تحميله.
const defaultRules = <Rule>[
  Rule(RuleCodes.bldGroundRatio, 0.60, 'ratio', 'نسبة بناء الدور الأرضي للعمائر', _p),
  Rule(RuleCodes.bldTypicalRatio, 0.70, 'ratio', 'نسبة بناء الأدوار المتكررة للعمائر', _p),
  Rule(RuleCodes.bldAnnexRatio, 0.50, 'ratio', 'الملحق العلوي من مساحة الدور أسفله (دون الدرج والمصاعد)', _p),
  Rule(RuleCodes.bldAnnexCirculation, 0.10, 'ratio', 'إضافة الدرج والمصاعد للملحق العلوي (حد أقصى)', _p),
  Rule(RuleCodes.bldParkingPerUnit, 1.5, 'spaces/unit', 'مواقف لكل شقة', _r),
  Rule(RuleCodes.commM2PerSpace, 45, 'm2/space', 'موقف لكل مساحة تجارية (وموقف لكل محل على الأقل)', _r),
  Rule(RuleCodes.mezzanineRatio, 1 / 3, 'ratio', 'الميزانين من مساحة الدور الموجود به', 'momah_commercial_definitions'),
  Rule(RuleCodes.mezzanineRatioFire, 0.5, 'ratio', 'الميزانين مع نظام إطفاء آلي وإنذار معتمد', 'momah_commercial_definitions'),
  Rule(RuleCodes.sbStreetFraction, 0.2, 'ratio', 'الارتداد جهة الشارع من عرضه', _p),
  Rule(RuleCodes.sbStreetMin, 3, 'm', 'أدنى ارتداد جهة الشارع', _p),
  Rule(RuleCodes.sbStreetMax, 6, 'm', 'أقصى ارتداد جهة الشارع', _p),
  Rule(RuleCodes.sbNeighbor, 2, 'm', 'الارتداد جهة الجار', _p),
  Rule(RuleCodes.sbWalkway, 2, 'm', 'الارتداد جهة ممر المشاة', _p),
  Rule(RuleCodes.sbPark, 3, 'm', 'الارتداد جهة الحديقة أو الساحة', _p),
  Rule(RuleCodes.parkStallWidth, 2.5, 'm', 'عرض الموقف', _p),
  Rule(RuleCodes.parkStallDepth, 5.5, 'm', 'عمق الموقف', _p),
  Rule(RuleCodes.parkSidewalk, 2.5, 'm', 'عمق إضافي للمواقف أمام الارتداد', _p),
  Rule(RuleCodes.unitMinNet, 25.5, 'm2', 'مجموع أصغر الفراغات: مجلس + نوم + مطبخ + حمام', _r),
  Rule(RuleCodes.chSleepArea, 4, 'm2/person', 'أدنى مساحة نوم للفرد', _c, pages: '13، 47'),
  Rule(RuleCodes.chMaxPerRoom, 10, 'persons', 'أقصى عدد في غرفة النوم', _c, pages: '13، 47'),
  Rule(RuleCodes.chPerSanitary, 8, 'persons', 'أفراد لكل مرحاض ومغسلة ومكان استحمام', _c, pages: '13، 47'),
  Rule(RuleCodes.chRestArea, 0.7, 'm2/person', 'مساحة الاستراحة والطعام للفرد', _c, pages: '13، 49'),
  Rule(RuleCodes.chCapBuilding, 500, 'persons', 'الحد الأقصى للمبنى السكني', _c, pages: '13'),
  Rule(RuleCodes.chCapCompound, 10000, 'persons', 'الحد الأقصى للمجمع السكني', _c, pages: '13'),
  Rule(RuleCodes.chCapCabins, 10000, 'persons', 'الحد الأقصى للكبائن المتنقلة', _c, pages: '13'),
  Rule(RuleCodes.chCarsInside, 40, 'persons/space', 'موقف سيارة داخل النطاق العمراني', _c, pages: '19، 22'),
  Rule(RuleCodes.chCarsOutsideBuilding, 75, 'persons/space', 'موقف سيارة لمبنى خارج النطاق', _c, pages: '26'),
  Rule(RuleCodes.chCarsOutsideCompound, 100, 'persons/space', 'موقف سيارة لمجمع خارج النطاق', _c, pages: '28'),
  Rule(RuleCodes.chCabinsM2PerCar, 300, 'm2/space', 'موقف لكل مساحة سكن في الكبائن', _c, pages: '31'),
  Rule(RuleCodes.chBusShifts, 2, 'shifts', 'حافلات تتسع لـ50% من السكان على مناوبتين', _c, pages: '19، 22، 26، 28، 31'),
  Rule(RuleCodes.chLicenseMin, 20, 'persons', 'الطاقة التي يلزم عندها الترخيص التشغيلي', _c, pages: '46، 51'),
  Rule(RuleCodes.chChuteAboveFloors, 4, 'floors', 'مرمى نفايات في المباني الأعلى من', _c, pages: '33'),
  Rule(RuleCodes.chKitchensPerFloor, 2, 'kitchens', 'مطابخ لكل دور (ما لم تتوفر إعاشة أو مطبخ مركزي)', _c, pages: '13، 49'),
  Rule(RuleCodes.chFirstAidOver, 1000, 'persons', 'غرفة إسعافات بممرض فوق', _c, pages: '49'),
  Rule(RuleCodes.chClinicOver, 5000, 'persons', 'عيادة بطبيب وممرض فوق', _c, pages: '49'),
  Rule(RuleCodes.chOpenCompound, 0.20, 'ratio', 'المساحات المفتوحة للمجمعات', _c, pages: '21، 28'),
  Rule(RuleCodes.chOpenCabins, 0.10, 'ratio', 'المساحات المفتوحة للكبائن', _c, pages: '31'),
  Rule(RuleCodes.chTreeM2, 100, 'm2/tree', 'شجرة لكل مساحة من الفراغات غير المبنية', _c, pages: '19، 21، 26، 28'),
  Rule(RuleCodes.chMinSiteOutsideCompound, 8000, 'm2', 'أرض المجمع المستقل خارج النطاق', _c, pages: '27'),
  Rule(RuleCodes.chStreetMin, 20, 'm', 'عرض الطريق المؤدي للمدخل داخل النطاق', _c, pages: '18، 20'),
  Rule(RuleCodes.chSchoolDistance, 300, 'm', 'البعد عن المدارس والمستشفيات', _c, pages: '18، 20'),
  Rule(RuleCodes.chMaxHeight, 23, 'm', 'أقصى ارتفاع للمبنى السكني', _c, pages: '12'),
];

/// مجموعة القواعد المستخدمة في حساب واحد.
class RuleSet {
  RuleSet(Iterable<Rule> rules, {this.version = 'bundled'}) : _m = {for (final r in rules) r.code: r};
  factory RuleSet.defaults() => RuleSet(defaultRules);

  final Map<String, Rule> _m;
  final String version;

  Rule rule(String code) {
    final r = _m[code];
    if (r == null) throw StateError('قاعدة غير معرّفة: $code');
    return r;
  }

  double v(String code) => rule(code).value;
  Iterable<Rule> get all => _m.values;

  /// الحالة الأضعف بين القواعد المستخدمة.
  bool allApproved(Iterable<String> codes) =>
      codes.every((c) => _m[c]?.status == RuleStatus.approved);
}

/// أدوات تقريب آمنة من أخطاء الفاصلة العائمة (210 ÷ 0.7 قد تعطي 299.999…).
int floorSafe(double x) => (x + 1e-9).floor();
int ceilSafe(double x) => (x - 1e-9).ceil();

/// حالة بند تحقق.
enum CheckStatus {
  met('مستوفى'),
  unmet('غير مستوفى'),
  notApplicable('غير منطبق'),
  unverified('غير متحقق');

  const CheckStatus(this.labelAr);
  final String labelAr;
}

/// بند تحقق. النصوص عربية بمواضع {0}، {1}… تُملأ من [args] و[detailArgs] عند العرض والترجمة.
class CalcCheck {
  const CalcCheck(this.labelAr, this.status,
      {this.detailAr = '', this.ruleCode, this.args = const [], this.detailArgs = const []});
  final String labelAr;
  final CheckStatus status;
  final String detailAr;
  final String? ruleCode;
  final List<Object?> args;
  final List<Object?> detailArgs;

  String get label => fillArgs(labelAr, args);
  String get detail => fillArgs(detailAr, detailArgs);
}

/// يملأ {0}، {1}… بالقيم (للاختبارات والنص العربي).
String fillArgs(String s, List<Object?> args) {
  var out = s;
  for (var i = 0; i < args.length; i++) {
    out = out.replaceAll('{$i}', '${args[i] ?? ''}');
  }
  return out;
}

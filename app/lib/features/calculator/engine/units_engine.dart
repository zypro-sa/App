// حاسبة الوحدات — دوال نقية بلا واجهة ولا قاعدة بيانات.
// المدخلات: نوع الاستخدام، بيانات الأرض وحدودها، نظام البناء (النسبة وعدد الأدوار)، مساحات الوحدات، والخيارات.
// المخرجات: الارتدادات حسب عرض الشارع، ومسطحات البناء، وعدد الوحدات، والمواقف المطلوبة والمتاحة والعجز.
// المواقف لا تُنقص عدد الوحدات؛ يظهر العجز فقط.
import 'rules.dart';

/// نوع الاستخدام.
enum LandUse {
  residential('residential', 'سكني'),
  commercial('commercial', 'تجاري'),
  mixed('mixed', 'سكني تجاري'),
  industrial('industrial', 'صناعي');

  const LandUse(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static LandUse? from(String? v) {
    for (final u in LandUse.values) {
      if (u.db == v) return u;
    }
    return null;
  }

  bool get hasShops => this == LandUse.commercial || this == LandUse.mixed;
  bool get hasResidential => this == LandUse.residential || this == LandUse.mixed;
  bool get hasOptions => this != LandUse.industrial;
}

/// ما يحد الضلع.
enum BoundaryKind {
  street('street', 'شارع'),
  neighbor('neighbor', 'جار'),
  walkway('walkway', 'ممر مشاة'),
  park('park', 'حديقة أو ساحة');

  const BoundaryKind(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static BoundaryKind? from(String? v) {
    for (final k in BoundaryKind.values) {
      if (k.db == v) return k;
    }
    return null;
  }
}

/// اتجاه الضلع.
enum Direction {
  north('north', 'شمال'),
  east('east', 'شرق'),
  south('south', 'جنوب'),
  west('west', 'غرب');

  const Direction(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static Direction? from(String? v) {
    for (final d in Direction.values) {
      if (d.db == v) return d;
    }
    return null;
  }
}

/// أبرز مدن المنطقة الشرقية.
const easternCities = [
  'الدمام',
  'الخبر',
  'الظهران',
  'القطيف',
  'سيهات',
  'صفوى',
  'رأس تنورة',
  'الجبيل',
  'الأحساء',
  'بقيق',
  'النعيرية',
  'قرية العليا',
  'حفر الباطن',
  'الخفجي',
];

/// ضلع من حدود الأرض بالترتيب حولها.
/// [setback] ارتداد يدخله المستخدم حسب نظام البناء للشارع، ويتقدم على الحساب الآلي.
class Boundary {
  const Boundary({required this.kind, required this.length, this.direction, this.streetWidth, this.setback});
  final BoundaryKind? kind;
  final Direction? direction;
  final double length;
  final double? streetWidth;
  final double? setback;

  Map<String, dynamic> toJson() => {
        'kind': kind?.db,
        'direction': direction?.db,
        'length': length,
        'street_width': streetWidth,
        'setback': setback,
      };
  factory Boundary.fromJson(Map<String, dynamic> m) => Boundary(
        kind: BoundaryKind.from(m['kind'] as String?),
        direction: Direction.from(m['direction'] as String?),
        length: (m['length'] as num?)?.toDouble() ?? 0,
        streetWidth: (m['street_width'] as num?)?.toDouble(),
        setback: (m['setback'] as num?)?.toDouble(),
      );
}

/// تقدير مواقف القبو أو الأرضي المخصص للمواقف: مساحة الموقف مع الممرات (تقدير تصميمي، ليس اشتراطًا).
const parkingM2PerSpace = 30.0;

class UnitsInput {
  const UnitsInput({
    required this.use,
    this.city = '',
    this.district = '',
    this.street = '',
    this.plotNumber = '',
    required this.landArea,
    this.boundaries = const [],
    required this.buildRatio,
    required this.floors,
    this.residentialUnitArea,
    this.shopArea,
    this.officeArea,
    this.industrialUnitArea,
    this.servicesRatio = 0.15,
    this.basementFloors = 0,
    this.groundParking = false,
    this.mezzanine = false,
    this.mezzanineFireSystem = false,
    this.annex = false,
    this.annexRatio,
  });
  final LandUse? use;
  final String city;
  final String district;
  final String street;
  final String plotNumber; // رقم الأرض في المخطط
  final double landArea;
  final List<Boundary> boundaries;
  final double buildRatio; // نسبة البناء القصوى من مساحة الأرض (0–1)
  final int floors; // عدد الأدوار شامل الأرضي، بدون الملحق والقبو
  final double? residentialUnitArea; // الحد الأدنى لمساحة الوحدة السكنية
  final double? shopArea; // مساحة الوحدة التجارية (المحل)
  final double? officeArea; // مساحة الوحدة الإدارية
  final double? industrialUnitArea;
  final double servicesRatio; // الخدمات المشتركة: الدرج والممرات والمصاعد
  final int basementFloors; // 0 = بلا قبو
  final bool groundParking; // الأرضي مواقف
  final bool mezzanine;
  final bool mezzanineFireSystem; // نظام إطفاء آلي وإنذار معتمد يرفع الميزانين إلى النصف
  final bool annex;
  final double? annexRatio; // نسبة بناء الملحق من الدور أسفله؛ null = حسب القواعد

  bool get industrial => use == LandUse.industrial;
  bool get _opts => use?.hasOptions ?? false;
  bool get hasBasement => _opts && basementFloors > 0;
  bool get hasGroundParking => _opts && groundParking;
  bool get hasAnnex => _opts && annex;

  /// الأرضي محلات: تجاري أو سكني تجاري، ما لم يكن الأرضي مواقف.
  bool get groundShops => (use?.hasShops ?? false) && !hasGroundParking;
  bool get hasMezzanine => groundShops && mezzanine;

  /// في السكني التجاري: إدخال مساحة الوحدة الإدارية يجعل الدور الأول مكاتب.
  bool get mixedOffices => use == LandUse.mixed && (officeArea ?? 0) > 0;

  Map<String, dynamic> toJson() => {
        'version': 2,
        'use': use?.db,
        'city': city,
        'district': district,
        'street': street,
        'plot_number': plotNumber,
        'land_area': landArea,
        'boundaries': [for (final b in boundaries) b.toJson()],
        'build_ratio': buildRatio,
        'floors': floors,
        'residential_unit_area': residentialUnitArea,
        'shop_area': shopArea,
        'office_area': officeArea,
        'industrial_unit_area': industrialUnitArea,
        'services_ratio': servicesRatio,
        'basement_floors': basementFloors,
        'ground_parking': groundParking,
        'mezzanine': mezzanine,
        'mezzanine_fire_system': mezzanineFireSystem,
        'annex': annex,
        'annex_ratio': annexRatio,
      };

  factory UnitsInput.fromJson(Map<String, dynamic> m) {
    double? d(String k) => (m[k] as num?)?.toDouble();
    if (m['version'] != 2) {
      // دراسة بالنموذج السابق: يُستعاد ما يمكن، وتُكمل البقية من الشاشة.
      final old = (m['floors'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final kind = m['kind'] as String?;
      return UnitsInput(
        use: kind == 'mixed' ? LandUse.mixed : LandUse.residential,
        landArea: d('land_area') ?? 0,
        buildRatio: old.isEmpty ? 0 : ((old.first['ratio'] as num?)?.toDouble() ?? 0),
        floors: old.where((f) => f['kind'] != 'annex').length,
        residentialUnitArea: d('unit_area'),
        servicesRatio: d('services_ratio') ?? 0.15,
        basementFloors: (m['basement_floors'] as num?)?.toInt() ?? 0,
        mezzanine: m['mezzanine'] == true,
        mezzanineFireSystem: m['mezzanine_fire_system'] == true,
        annex: old.any((f) => f['kind'] == 'annex'),
      );
    }
    return UnitsInput(
      use: LandUse.from(m['use'] as String?),
      city: m['city'] as String? ?? '',
      district: m['district'] as String? ?? '',
      street: m['street'] as String? ?? '',
      plotNumber: m['plot_number'] as String? ?? '',
      landArea: d('land_area') ?? 0,
      boundaries: [
        for (final b in (m['boundaries'] as List? ?? const [])) Boundary.fromJson(Map<String, dynamic>.from(b as Map)),
      ],
      buildRatio: d('build_ratio') ?? 0,
      floors: (m['floors'] as num?)?.toInt() ?? 0,
      residentialUnitArea: d('residential_unit_area'),
      shopArea: d('shop_area'),
      officeArea: d('office_area'),
      industrialUnitArea: d('industrial_unit_area'),
      servicesRatio: d('services_ratio') ?? 0.15,
      basementFloors: (m['basement_floors'] as num?)?.toInt() ?? 0,
      groundParking: m['ground_parking'] == true,
      mezzanine: m['mezzanine'] == true,
      mezzanineFireSystem: m['mezzanine_fire_system'] == true,
      annex: m['annex'] == true,
      annexRatio: d('annex_ratio'),
    );
  }
}

/// نوع الوحدات في الدور.
enum SpaceUse {
  residential('سكني', 'وحدة سكنية'),
  shops('تجاري', 'محل'),
  offices('إداري', 'وحدة إدارية'),
  industrial('صناعي', 'وحدة صناعية'),
  parking('مواقف', 'موقف');

  const SpaceUse(this.labelAr, this.unitAr);
  final String labelAr;
  final String unitAr;
}

class SetbackResult {
  const SetbackResult(this.index, this.boundary, this.setback,
      {required this.manual, this.basis = '', this.basisArgs = const [], this.parking = 0});
  final int index;
  final Boundary boundary;
  final double setback;
  final bool manual; // أدخله المستخدم
  final String basis; // أساس الارتداد النظامي، بمواضع {0}
  final List<Object?> basisArgs;
  final int parking; // مواقف في الارتداد المقابل للشارع
}

/// أساس الارتداد النظامي للضلع.
(String, List<Object?>) setbackBasis(Boundary b, RuleSet rules) {
  switch (b.kind) {
    case BoundaryKind.street:
      final w = b.streetWidth ?? 0;
      final v = w * rules.v(RuleCodes.sbStreetFraction);
      final min = rules.v(RuleCodes.sbStreetMin);
      final max = rules.v(RuleCodes.sbStreetMax);
      final frac = '1/${(1 / rules.v(RuleCodes.sbStreetFraction)).round()}';
      if (v < min) return ('{0} عرض الشارع = {1} م، والحد الأدنى {2} م', [frac, fmtArg(v), fmtArg(min)]);
      if (v > max) return ('{0} عرض الشارع = {1} م، والحد الأقصى {2} م', [frac, fmtArg(v), fmtArg(max)]);
      return ('{0} عرض الشارع {1} م', [frac, fmtArg(w)]);
    case BoundaryKind.neighbor:
      return ('الحد الأدنى جهة الجار', const []);
    case BoundaryKind.walkway:
      return ('الحد الأدنى جهة ممر المشاة', const []);
    case BoundaryKind.park:
      return ('الحد الأدنى جهة الحديقة أو الساحة', const []);
    case null:
      return ('', const []);
  }
}

/// مواقف الارتداد المقابل للشارع حسب طول الضلع: موقف 2.5 × 5.5 م، ولا مواقف إن قل الارتداد عن عمق الموقف.
int streetParking(Boundary b, double setback, RuleSet rules) {
  if (b.kind != BoundaryKind.street) return 0;
  final depth = setback + rules.v(RuleCodes.parkSidewalk);
  if (depth + 1e-9 < rules.v(RuleCodes.parkStallDepth)) return 0;
  return floorSafe(b.length / rules.v(RuleCodes.parkStallWidth));
}

class FloorResult {
  const FloorResult({
    required this.name,
    required this.use,
    required this.area,
    required this.netArea,
    required this.units,
    required this.remainder,
    this.number = 0,
    this.limitedBySetback = false,
  });
  final String name; // قد يحوي {0} = [number]
  final int number;
  final SpaceUse use;
  final double area; // المسطح المسموح
  final double netArea; // بعد الخدمات المشتركة
  final int units; // عدد الوحدات، أو المواقف لدور المواقف
  final double remainder;
  final bool limitedBySetback;
}

/// بند مواقف: نوع الوحدات وعددها والمطلوب لها.
class ParkingLine {
  const ParkingLine(this.use, this.units, this.required, {this.basis = '', this.basisArgs = const []});
  final SpaceUse use;
  final int units;
  final int? required; // null = لا يُحسب (الصناعي)
  final String basis; // طريقة الحساب، بمواضع {0}
  final List<Object?> basisArgs;
}

class UnitsResult {
  const UnitsResult({
    required this.setbacks,
    required this.shape,
    required this.buildableArea,
    required this.floors,
    required this.mezzanineArea,
    required this.basementArea,
    required this.totalArea,
    required this.unitCounts,
    required this.parkingLines,
    required this.parkingRequired,
    required this.parkingAvailable,
    required this.basementSpaces,
    required this.groundSpaces,
    this.streetSpaces = 0,
    this.internalSpaces = 0,
    this.openArea = 0,
    this.ratioArea = 0,
    required this.parkingDeficit,
    required this.basementFloorsToCover,
    required this.estimated,
    required this.checks,
    required this.ruleCodes,
    required this.errors,
  });

  factory UnitsResult.failed(List<String> errors, List<String> codes) => UnitsResult(
        setbacks: const [], shape: '', buildableArea: null, floors: const [], mezzanineArea: 0, basementArea: 0,
        totalArea: 0, unitCounts: const {}, parkingLines: const [], parkingRequired: 0, parkingAvailable: 0,
        basementSpaces: 0, groundSpaces: 0, parkingDeficit: 0, basementFloorsToCover: null, estimated: true,
        checks: const [], ruleCodes: codes, errors: errors,
      );

  final List<SetbackResult> setbacks;
  final String shape;
  final double? buildableArea; // المساحة داخل الارتدادات
  final List<FloorResult> floors;
  final double mezzanineArea;
  final double basementArea;
  final double totalArea; // مسطح البناء فوق الأرض مع الميزانين
  final Map<SpaceUse, int> unitCounts;
  final List<ParkingLine> parkingLines;
  final int parkingRequired;
  final int parkingAvailable;
  final int basementSpaces;
  final int groundSpaces;
  final int streetSpaces; // مواقف الارتداد المقابل للشارع
  final int internalSpaces; // مواقف داخلية في المساحة الفارغة
  final double openArea; // مساحة الأرض غير المبنية
  final double ratioArea; // مسطح الدور حسب نسبة البناء قبل قيد الارتدادات
  final int parkingDeficit;
  final int? basementFloorsToCover; // أدوار قبو تقريبية تغطي العجز
  final bool estimated;
  final List<CalcCheck> checks;
  final List<String> ruleCodes;
  final List<String> errors;

  bool get ok => errors.isEmpty;
  int get residentialUnits => unitCounts[SpaceUse.residential] ?? 0;
  int get totalUnits => unitCounts.entries.where((e) => e.key != SpaceUse.parking).fold(0, (s, e) => s + e.value);

  Map<String, dynamic> toJson() => {
        'shape': shape,
        'buildable_area': buildableArea,
        'setbacks': [
          for (final s in setbacks) {'side': s.index + 1, 'kind': s.boundary.kind?.db, 'setback': s.setback},
        ],
        'floors': [
          for (final f in floors) {'name': f.name, 'use': f.use.name, 'area': f.area, 'net': f.netArea, 'units': f.units},
        ],
        'mezzanine_area': mezzanineArea,
        'basement_area': basementArea,
        'total_area': totalArea,
        'units': {for (final e in unitCounts.entries) e.key.name: e.value},
        'total_units': totalUnits,
        'residential_units': residentialUnits,
        'parking_required': parkingRequired,
        'parking_available': parkingAvailable,
        'street_parking': streetSpaces,
        'internal_parking': internalSpaces,
        'open_area': openArea,
        'parking_deficit': parkingDeficit,
        'estimated': estimated,
      };
}

/// الارتداد الآلي حسب ما يحد الضلع: الشارع خمس عرضه بين حد أدنى وأقصى، والجار والممر والحديقة بحد أدنى.
double autoSetback(Boundary b, RuleSet rules) {
  switch (b.kind) {
    case BoundaryKind.street:
      final w = b.streetWidth ?? 0;
      final v = w * rules.v(RuleCodes.sbStreetFraction);
      final min = rules.v(RuleCodes.sbStreetMin);
      final max = rules.v(RuleCodes.sbStreetMax);
      return v < min ? min : (v > max ? max : v);
    case BoundaryKind.neighbor:
      return rules.v(RuleCodes.sbNeighbor);
    case BoundaryKind.walkway:
      return rules.v(RuleCodes.sbWalkway);
    case BoundaryKind.park:
      return rules.v(RuleCodes.sbPark);
    case null:
      return 0;
  }
}

/// شكل الأرض من أضلاعها.
String shapeOf(List<Boundary> b) {
  if (b.length == 3) return 'مثلث';
  if (b.length == 4) {
    bool eq(double x, double y) => (x - y).abs() <= 0.05 * (x > y ? x : y);
    if (eq(b[0].length, b[2].length) && eq(b[1].length, b[3].length)) {
      return eq(b[0].length, b[1].length) ? 'مربع' : 'مستطيل';
    }
    return 'رباعي غير منتظم';
  }
  return 'مضلع من {0} أضلاع';
}

/// يرتب الأضلاع شمال، شرق، جنوب، غرب إن كانت أربعة باتجاهات مختلفة، وإلا يبقيها بترتيب الإدخال.
List<SetbackResult> orderedSides(List<SetbackResult> s) {
  final dirs = s.map((x) => x.boundary.direction).toSet();
  if (s.length != 4 || dirs.length != 4 || dirs.contains(null)) return s;
  return [for (final d in Direction.values) s.firstWhere((x) => x.boundary.direction == d)];
}

/// المساحة داخل الارتدادات: المساحة − Σ(طول الضلع × ارتداده) + Σ(ارتدادي كل ضلعين متجاورين).
/// دقيقة للمستطيل، وتقريبية للأشكال القريبة منه.
double insetFromSides(double area, List<Boundary> b, List<double> sb) {
  var a = area;
  for (var i = 0; i < b.length; i++) {
    a -= b[i].length * sb[i];
    a += sb[i] * sb[(i + 1) % b.length];
  }
  return a < 0 ? 0 : a;
}

UnitsResult calculateUnits(UnitsInput i, RuleSet rules) {
  final use = i.use;
  final errors = <String>[];
  if (use == null) errors.add('اختر نوع الاستخدام');
  if (i.landArea <= 0) errors.add('أدخل مساحة الأرض');
  if (i.boundaries.length < 3) errors.add('أدخل حدود الأرض (ثلاثة أضلاع على الأقل)');
  for (final b in i.boundaries) {
    if (b.kind == null || b.length <= 0) {
      errors.add('أكمل ما يحد كل ضلع وطوله');
      break;
    }
    if (b.kind == BoundaryKind.street && (b.streetWidth ?? 0) <= 0 && b.setback == null) {
      errors.add('أدخل عرض كل شارع');
      break;
    }
    if ((b.setback ?? 0) < 0) {
      errors.add('القيم لا تكون سالبة');
      break;
    }
  }
  if (i.buildRatio <= 0 || i.buildRatio > 1) errors.add('نسبة البناء بين 1% و100%');
  if (i.floors <= 0) errors.add('أدخل عدد الأدوار');
  if (i.hasAnnex && i.annexRatio != null && (i.annexRatio! <= 0 || i.annexRatio! > 1)) {
    errors.add('نسبة بناء الملحق بين 1% و100%');
  }
  if (i.servicesRatio < 0 || i.servicesRatio >= 1) errors.add('نسبة الخدمات يجب أن تكون بين 0% و99%');
  if (i.basementFloors < 0) errors.add('القيم لا تكون سالبة');

  // الوحدات المطلوبة حسب الاستخدام والأدوار
  final upper = i.floors - 1 + (i.hasAnnex ? 1 : 0); // أدوار فوق الأرضي
  bool need(double? v) => v == null || v <= 0;
  if (use == LandUse.residential && need(i.residentialUnitArea)) errors.add('أدخل مساحة الوحدة السكنية');
  if (use == LandUse.industrial && need(i.industrialUnitArea)) errors.add('أدخل مساحة الوحدة الصناعية');
  if (use != null && use.hasShops && i.groundShops && need(i.shopArea)) errors.add('أدخل مساحة الوحدة التجارية');
  if (use == LandUse.commercial && upper > 0 && need(i.officeArea)) errors.add('أدخل مساحة الوحدة الإدارية');
  if (use == LandUse.mixed && (upper - (i.mixedOffices ? 1 : 0)) > 0 && need(i.residentialUnitArea)) {
    errors.add('أدخل مساحة الوحدة السكنية');
  }
  if (use == LandUse.mixed && i.hasGroundParking && upper <= 0) errors.add('أدخل عدد الأدوار');

  final codes = <String>[
    RuleCodes.sbStreetFraction,
    RuleCodes.sbStreetMin,
    RuleCodes.sbStreetMax,
    RuleCodes.sbNeighbor,
    RuleCodes.sbWalkway,
    RuleCodes.sbPark,
    if (i.hasAnnex && i.annexRatio == null) RuleCodes.bldAnnexRatio,
    if (i.hasAnnex && i.annexRatio == null) RuleCodes.bldAnnexCirculation,
    if (use?.hasResidential ?? false) RuleCodes.bldParkingPerUnit,
    if (use?.hasResidential ?? false) RuleCodes.unitMinNet,
    if (use?.hasShops ?? false) RuleCodes.commM2PerSpace,
    if (i.hasMezzanine) i.mezzanineFireSystem ? RuleCodes.mezzanineRatioFire : RuleCodes.mezzanineRatio,
  ];
  if (errors.isNotEmpty) return UnitsResult.failed(errors.toSet().toList(), codes);
  final u = use!;

  // ١. الارتدادات والمساحة داخلها
  final setbacks = <SetbackResult>[];
  for (var k = 0; k < i.boundaries.length; k++) {
    final b = i.boundaries[k];
    final sb = b.setback ?? autoSetback(b, rules);
    final basis = setbackBasis(b, rules);
    setbacks.add(SetbackResult(k, b, sb,
        manual: b.setback != null, basis: basis.$1, basisArgs: basis.$2, parking: streetParking(b, sb, rules)));
  }
  // الحساب الهندسي يحتاج الأضلاع بالترتيب حول الأرض: إن حُددت الاتجاهات الأربعة رُتبت شمال، شرق، جنوب، غرب.
  final ordered = orderedSides(setbacks);
  final sides = [for (final s in ordered) s.boundary];
  final buildable = insetFromSides(i.landArea, sides, [for (final s in ordered) s.setback]);
  // مسطح الدور حسب نسبة البناء من مساحة الأرض؛ والباقي مساحة فارغة
  final byRatio = i.landArea * i.buildRatio;
  const limited = false;
  final floorArea = byRatio;
  final overSetback = byRatio > buildable + 1e-6;
  final openArea = i.landArea - floorArea;

  // ٢. الأدوار
  double? unitAreaOf(SpaceUse s) => switch (s) {
        SpaceUse.residential => i.residentialUnitArea,
        SpaceUse.shops => i.shopArea,
        SpaceUse.offices => i.officeArea,
        SpaceUse.industrial => i.industrialUnitArea,
        SpaceUse.parking => null,
      };
  FloorResult floor(String name, SpaceUse s, double area, {bool lim = false, int no = 0}) {
    if (s == SpaceUse.parking) {
      return FloorResult(name: name, use: s, area: area, netArea: area, units: floorSafe(area / parkingM2PerSpace),
          remainder: 0, number: no, limitedBySetback: lim);
    }
    // المحلات بلا خصم خدمات مشتركة: تُفتح على الشارع مباشرة
    final net = s == SpaceUse.shops ? area : area * (1 - i.servicesRatio);
    final ua = unitAreaOf(s) ?? 0;
    final n = ua <= 0 ? 0 : floorSafe(net / ua); // لا تُجمع بواقي الأدوار
    return FloorResult(name: name, use: s, area: area, netArea: net, units: n, remainder: net - n * ua,
        number: no, limitedBySetback: lim);
  }

  SpaceUse upperUse(int n) => switch (u) {
        LandUse.residential => SpaceUse.residential,
        LandUse.commercial => SpaceUse.offices,
        LandUse.mixed => (n == 1 && i.mixedOffices) ? SpaceUse.offices : SpaceUse.residential,
        LandUse.industrial => SpaceUse.industrial,
      };
  final groundUse = i.hasGroundParking
      ? SpaceUse.parking
      : switch (u) {
          LandUse.residential => SpaceUse.residential,
          LandUse.commercial || LandUse.mixed => SpaceUse.shops,
          LandUse.industrial => SpaceUse.industrial,
        };

  final floors = <FloorResult>[floor('الدور الأرضي', groundUse, floorArea, lim: limited)];
  for (var n = 1; n < i.floors; n++) {
    floors.add(floor(n == 1 ? 'الدور الأول' : 'الدور {0}', upperUse(n), floorArea, lim: limited, no: n));
  }
  if (i.hasAnnex) {
    final ratio = i.annexRatio ?? (rules.v(RuleCodes.bldAnnexRatio) + rules.v(RuleCodes.bldAnnexCirculation));
    // الملحق امتداد لاستخدام الدور الذي تحته
    floors.add(floor('الملحق العلوي', i.floors > 1 ? upperUse(i.floors - 1) : upperUse(i.floors), floorArea * ratio));
  }
  final shopsGround = floors.first.use == SpaceUse.shops ? floors.first : null;
  final mezzRatio = i.hasMezzanine
      ? rules.v(i.mezzanineFireSystem ? RuleCodes.mezzanineRatioFire : RuleCodes.mezzanineRatio)
      : 0.0;
  final mezzArea = (shopsGround?.area ?? 0) * mezzRatio;
  final basementArea = i.hasBasement ? i.landArea * i.basementFloors : 0.0;
  final total = floors.fold<double>(0, (s, f) => s + f.area) + mezzArea;

  // ٣. الوحدات والمواقف المطلوبة (لا تُنقص الوحدات)
  final counts = <SpaceUse, int>{};
  final areas = <SpaceUse, double>{};
  for (final f in floors.where((f) => f.use != SpaceUse.parking)) {
    counts[f.use] = (counts[f.use] ?? 0) + f.units;
    areas[f.use] = (areas[f.use] ?? 0) + f.area;
  }
  final m2 = rules.v(RuleCodes.commM2PerSpace);
  final lines = <ParkingLine>[];
  if (counts.containsKey(SpaceUse.residential)) {
    final n = counts[SpaceUse.residential]!;
    final per = rules.v(RuleCodes.bldParkingPerUnit);
    lines.add(ParkingLine(SpaceUse.residential, n, ceilSafe(n * per),
        basis: '{0} وحدة × {1} موقف', basisArgs: [n, fmtArg(per)]));
  }
  if (counts.containsKey(SpaceUse.shops)) {
    final n = counts[SpaceUse.shops]!;
    final byArea = ceilSafe((areas[SpaceUse.shops]! + mezzArea) / m2);
    final req = n > byArea ? n : byArea;
    lines.add(mezzArea > 0
        ? ParkingLine(SpaceUse.shops, n, req,
            basis: '({0} م² محلات + {1} م² ميزانين) ÷ {2} = {3}، والحد الأدنى موقف لكل محل = {4}',
            basisArgs: [fmtArg(areas[SpaceUse.shops]!), fmtArg(mezzArea), fmtArg(m2), byArea, n])
        : ParkingLine(SpaceUse.shops, n, req,
            basis: '{0} م² ÷ {1} = {2}، والحد الأدنى موقف لكل محل = {3}',
            basisArgs: [fmtArg(areas[SpaceUse.shops]!), fmtArg(m2), byArea, n]));
  }
  if (counts.containsKey(SpaceUse.offices)) {
    final n = counts[SpaceUse.offices]!;
    final byArea = ceilSafe(areas[SpaceUse.offices]! / m2);
    final req = n > byArea ? n : byArea;
    lines.add(ParkingLine(SpaceUse.offices, n, req,
        basis: '{0} م² ÷ {1} = {2}، والحد الأدنى موقف لكل وحدة = {3}',
        basisArgs: [fmtArg(areas[SpaceUse.offices]!), fmtArg(m2), byArea, n]));
  }
  if (counts.containsKey(SpaceUse.industrial)) {
    lines.add(ParkingLine(SpaceUse.industrial, counts[SpaceUse.industrial]!, null));
  }
  final required = lines.fold<int>(0, (s, l) => s + (l.required ?? 0));

  // ٤. المواقف المتاحة: القبو بكامل مسطح الأرض، والأرضي إن خُصص للمواقف
  final perBasement = floorSafe(i.landArea / parkingM2PerSpace);
  final basementSpaces = i.hasBasement ? perBasement * i.basementFloors : 0;
  final groundSpaces = floors.first.use == SpaceUse.parking ? floors.first.units : 0;
  final streetSpaces = setbacks.fold<int>(0, (s, x) => s + x.parking);
  // مواقف داخلية في المساحة الفارغة داخل حدود الارتدادات
  final innerOpen = buildable - floorArea;
  final internalSpaces = innerOpen > 0 ? floorSafe(innerOpen / parkingM2PerSpace) : 0;
  final available = basementSpaces + groundSpaces + streetSpaces + internalSpaces;
  final deficit = required > available ? required - available : 0;
  final toCover = deficit > 0 && perBasement > 0 ? ceilSafe(deficit / perBasement) : null;

  // ٥. التحقق
  final minNet = rules.v(RuleCodes.unitMinNet);
  final anyAuto = setbacks.any((s) => !s.manual);
  final rectCheck = sides.length == 4 && shapeOf(sides) != 'رباعي غير منتظم';
  final rectArea = rectCheck ? sides[0].length * sides[1].length : null;
  final checks = <CalcCheck>[
    if (u.hasResidential && (i.residentialUnitArea ?? 0) > 0)
      CalcCheck(
        'مساحة الوحدة السكنية لا تقل عن مجموع أصغر الفراغات ({0} م² صافي)',
        i.residentialUnitArea! >= minNet ? CheckStatus.met : CheckStatus.unmet,
        args: [minNet.toStringAsFixed(1)],
        ruleCode: RuleCodes.unitMinNet,
      ),
    CalcCheck(
      'المواقف المتاحة تكفي المطلوب',
      deficit == 0 ? CheckStatus.met : CheckStatus.unmet,
      detailAr: deficit == 0 ? '' : 'العجز {0} موقفًا',
      detailArgs: [deficit],
    ),
    if (streetSpaces > 0)
      CalcCheck('مواقف الارتداد حسب طول الضلع المقابل للشارع', CheckStatus.unverified,
          detailAr: 'موقف كل {0} م، دون خصم مداخل المبنى', detailArgs: [fmtArg(rules.v(RuleCodes.parkStallWidth))]),
    if (basementSpaces + groundSpaces > 0)
      CalcCheck('مواقف القبو والأرضي تقديرية', CheckStatus.unverified,
          detailAr: 'حُسبت بـ {0} م² للموقف مع الممرات', detailArgs: [fmtArg(parkingM2PerSpace)]),
    if (overSetback)
      CalcCheck('مسطح البناء أكبر من المساحة داخل الارتدادات', CheckStatus.unmet,
          detailAr: 'النسبة تعطي {0} م² والمساحة داخل الارتدادات {1} م²',
          detailArgs: [fmtArg(byRatio), fmtArg(buildable)]),
    if (internalSpaces > 0)
      CalcCheck('المواقف الداخلية تقديرية', CheckStatus.unverified,
          detailAr: 'حُسبت بـ {0} م² للموقف مع الممرات', detailArgs: [fmtArg(parkingM2PerSpace)]),
    if (counts.containsKey(SpaceUse.offices))
      const CalcCheck('مواقف المكاتب بمعدل المساحات التجارية', CheckStatus.unverified),
    if (u == LandUse.industrial)
      const CalcCheck('مواقف الصناعي حسب اشتراطات النشاط', CheckStatus.unverified),
    if (rectArea != null && (rectArea - i.landArea).abs() > 0.03 * i.landArea)
      CalcCheck('مساحة الأرض لا تطابق أطوال الأضلاع', CheckStatus.unmet,
          detailAr: 'الأطوال تعطي {0} م²', detailArgs: [fmtArg(rectArea)]),
    if (!rectCheck)
      const CalcCheck('المساحة داخل الارتدادات تقريبية لشكل الأرض', CheckStatus.unverified),
    CalcCheck(
      'الارتدادات حسب نظام البناء للشارع في البلدية',
      anyAuto ? CheckStatus.unverified : CheckStatus.met,
      detailAr: anyAuto ? 'حُسبت من الاشتراطات العامة؛ عدّلها إن اختلف نظام الشارع' : '',
    ),
    const CalcCheck('عدد الأدوار ونسبة البناء حسب نظام البناء للشارع', CheckStatus.unverified),
  ];

  return UnitsResult(
    setbacks: setbacks,
    shape: shapeOf(sides),
    buildableArea: buildable,
    floors: floors,
    mezzanineArea: mezzArea,
    basementArea: basementArea,
    totalArea: total,
    unitCounts: counts,
    parkingLines: lines,
    parkingRequired: required,
    parkingAvailable: available,
    basementSpaces: basementSpaces,
    groundSpaces: groundSpaces,
    streetSpaces: streetSpaces,
    internalSpaces: internalSpaces,
    openArea: openArea,
    ratioArea: byRatio,
    parkingDeficit: deficit,
    basementFloorsToCover: toCover,
    estimated: !rectCheck || !rules.allApproved(codes),
    checks: checks,
    ruleCodes: codes,
    errors: const [],
  );
}

String fmtArg(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

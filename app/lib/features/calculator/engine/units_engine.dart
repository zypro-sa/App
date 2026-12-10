// حاسبة الوحدات السكنية — دوال نقية بلا واجهة ولا قاعدة بيانات.
// نوعان: مبنى سكني، ومبنى سكني تجاري (الأرضي محلات). خيارات: قبو للمواقف، وميزانين للمحلات.
import 'polygon.dart';
import 'rules.dart';

enum BuildingKind {
  residential('residential', 'مبنى سكني'),
  mixed('mixed', 'مبنى سكني تجاري');

  const BuildingKind(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static BuildingKind from(String? v) => v == 'mixed' ? BuildingKind.mixed : BuildingKind.residential;
}

enum FloorKind { ground, typical, annex }

/// دور واحد. [ratio] نسبة البناء من مساحة الأرض (للملحق: من مساحة الدور أسفله).
/// [setbackArea] المساحة داخل الارتدادات إن أدخلها المستخدم.
/// [directArea] مسطح مبنى قائم يُدخل مباشرة ويتقدم على غيره.
class FloorInput {
  const FloorInput({
    required this.name,
    required this.kind,
    required this.ratio,
    this.setbackArea,
    this.directArea,
  });
  final String name;
  final FloorKind kind;
  final double ratio;
  final double? setbackArea;
  final double? directArea;

  Map<String, dynamic> toJson() => {
        'name': name,
        'kind': kind.name,
        'ratio': ratio,
        'setback_area': setbackArea,
        'direct_area': directArea,
      };
  factory FloorInput.fromJson(Map<String, dynamic> m) => FloorInput(
        name: m['name'] as String? ?? '',
        kind: FloorKind.values.firstWhere((k) => k.name == m['kind'], orElse: () => FloorKind.typical),
        ratio: (m['ratio'] as num?)?.toDouble() ?? 0,
        setbackArea: (m['setback_area'] as num?)?.toDouble(),
        directArea: (m['direct_area'] as num?)?.toDouble(),
      );
}

/// تقدير مواقف القبو عند عدم إدخال عددها: مساحة الموقف مع الممرات (تقدير تصميمي، ليس اشتراطًا).
const basementM2PerSpace = 30.0;

class UnitsInput {
  const UnitsInput({
    required this.kind,
    required this.landArea,
    required this.floors,
    required this.unitArea,
    this.servicesRatio = 0.15,
    this.availableParking,
    this.localUnitCap,
    this.landPolygon,
    this.edgeSetbacks,
    this.basementFloors = 0,
    this.basementSpaces,
    this.mezzanine = false,
    this.mezzanineFireSystem = false,
    this.shops,
  });
  final BuildingKind kind;
  final double landArea;
  final List<FloorInput> floors;
  final double unitArea; // المساحة الإجمالية لنموذج الوحدة
  final double servicesRatio; // خصم الخدمات والجدران المشتركة
  final int? availableParking; // مواقف سطحية/أرضية؛ null = غير معروف
  final int? localUnitCap; // حد عددي محلي معتمد إن وجد
  final List<Pt>? landPolygon; // رؤوس الأرض غير المنتظمة بالمتر
  final List<double>? edgeSetbacks; // ارتداد كل ضلع (الضلع i من الرأس i إلى التالي)
  final int basementFloors; // 0 = بلا قبو
  final int? basementSpaces; // مواقف القبو من التصميم؛ null = تقدير
  final bool mezzanine; // ميزانين فوق المحلات (سكني تجاري)
  final bool mezzanineFireSystem; // نظام إطفاء آلي وإنذار معتمد يرفع الميزانين إلى النصف
  final int? shops; // عدد المحلات (موقف لكل محل على الأقل)

  bool get mixed => kind == BuildingKind.mixed;
  bool get hasPolygon => (landPolygon?.length ?? 0) >= 3;

  /// مساحة الأرض: من المضلع إن أُدخل، وإلا القيمة المدخلة.
  double get effectiveLand => hasPolygon ? polygonArea(landPolygon!) : landArea;

  /// يبني الأدوار من القواعد: الأرضي (سكني أو محلات)، والمتكرر، والملحق.
  static List<FloorInput> quickFloors(BuildingKind kind, RuleSet rules, {int typicalFloors = 3, bool annex = true}) => [
        FloorInput(
          name: kind == BuildingKind.mixed ? 'الدور الأرضي (محلات)' : 'الدور الأرضي',
          kind: FloorKind.ground,
          ratio: rules.v(RuleCodes.bldGroundRatio),
        ),
        for (var i = 1; i <= typicalFloors; i++)
          FloorInput(name: 'الدور المتكرر $i', kind: FloorKind.typical, ratio: rules.v(RuleCodes.bldTypicalRatio)),
        // الملحق: النسبة دون الدرج والمصاعد + الإضافة المسموحة للحركة الرأسية
        if (annex)
          FloorInput(
            name: 'الملحق العلوي',
            kind: FloorKind.annex,
            ratio: rules.v(RuleCodes.bldAnnexRatio) + rules.v(RuleCodes.bldAnnexCirculation),
          ),
      ];

  Map<String, dynamic> toJson() => {
        'kind': kind.db,
        'land_area': landArea,
        'floors': [for (final f in floors) f.toJson()],
        'unit_area': unitArea,
        'services_ratio': servicesRatio,
        'available_parking': availableParking,
        'local_unit_cap': localUnitCap,
        'land_polygon': landPolygon == null ? null : [for (final p in landPolygon!) p.toJson()],
        'edge_setbacks': edgeSetbacks,
        'basement_floors': basementFloors,
        'basement_spaces': basementSpaces,
        'mezzanine': mezzanine,
        'mezzanine_fire_system': mezzanineFireSystem,
        'shops': shops,
      };

  factory UnitsInput.fromJson(Map<String, dynamic> m) => UnitsInput(
        kind: BuildingKind.from(m['kind'] as String?),
        landArea: (m['land_area'] as num?)?.toDouble() ?? 0,
        floors: [
          for (final f in (m['floors'] as List? ?? const [])) FloorInput.fromJson(Map<String, dynamic>.from(f as Map)),
        ],
        unitArea: (m['unit_area'] as num?)?.toDouble() ?? 0,
        servicesRatio: (m['services_ratio'] as num?)?.toDouble() ?? 0.15,
        availableParking: (m['available_parking'] as num?)?.toInt(),
        localUnitCap: (m['local_unit_cap'] as num?)?.toInt(),
        landPolygon: (m['land_polygon'] as List?)
            ?.map((e) => Pt.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        edgeSetbacks: (m['edge_setbacks'] as List?)?.map((e) => (e as num).toDouble()).toList(),
        basementFloors: (m['basement_floors'] as num?)?.toInt() ?? 0,
        basementSpaces: (m['basement_spaces'] as num?)?.toInt(),
        mezzanine: m['mezzanine'] == true,
        mezzanineFireSystem: m['mezzanine_fire_system'] == true,
        shops: (m['shops'] as num?)?.toInt(),
      );
}

class FloorResult {
  const FloorResult(this.input, this.allowedArea, this.netArea, this.units, this.remainder, this.limitedBySetback,
      {this.commercial = false});
  final FloorInput input;
  final double allowedArea;
  final double netArea;
  final int units;
  final double remainder;
  final bool limitedBySetback;
  final bool commercial; // أرضي المحلات لا يدخل في عدد الوحدات
}

enum UnitsLimit { area, parking, local, none }

class UnitsResult {
  const UnitsResult({
    required this.floors,
    required this.grossArea,
    required this.netArea,
    required this.unitsByArea,
    required this.unitsByParking,
    required this.units,
    required this.limit,
    required this.parkingRequired,
    required this.parkingDeficit,
    required this.estimated,
    required this.checks,
    required this.ruleCodes,
    required this.errors,
    this.commercialArea = 0,
    this.mezzanineArea = 0,
    this.commercialParking = 0,
    this.basementSpaces = 0,
    this.basementEstimated = false,
    this.parkingAvailable,
  });
  final List<FloorResult> floors;
  final double grossArea; // المسطح السكني
  final double netArea;
  final int unitsByArea;
  final int? unitsByParking; // null إن لم تُعرف المواقف المتاحة
  final int units;
  final UnitsLimit limit;
  final int parkingRequired; // سكني + تجاري للعدد النهائي
  final int? parkingDeficit;
  final bool estimated;
  final List<CalcCheck> checks;
  final List<String> ruleCodes;
  final List<String> errors;
  final double commercialArea; // الأرضي التجاري (بدون الميزانين)
  final double mezzanineArea;
  final int commercialParking;
  final int basementSpaces;
  final bool basementEstimated;
  final int? parkingAvailable; // سطحي + قبو

  bool get ok => errors.isEmpty;

  Map<String, dynamic> toJson() => {
        'gross_area': grossArea,
        'net_area': netArea,
        'units_by_area': unitsByArea,
        'units_by_parking': unitsByParking,
        'units': units,
        'limit': limit.name,
        'parking_required': parkingRequired,
        'parking_deficit': parkingDeficit,
        'parking_available': parkingAvailable,
        'commercial_area': commercialArea,
        'mezzanine_area': mezzanineArea,
        'commercial_parking': commercialParking,
        'basement_spaces': basementSpaces,
        'estimated': estimated,
        'floors': [
          for (final f in floors)
            {'name': f.input.name, 'allowed': f.allowedArea, 'net': f.netArea, 'units': f.units, 'remainder': f.remainder},
        ],
      };
}

UnitsResult calculateUnits(UnitsInput i, RuleSet rules) {
  final errors = <String>[];
  final land = i.effectiveLand;
  if (land <= 0) errors.add('أدخل مساحة الأرض');
  if (i.hasPolygon && (i.edgeSetbacks?.length ?? 0) != i.landPolygon!.length) {
    errors.add('أدخل ارتداد كل ضلع من أضلاع الأرض');
  }
  if (i.unitArea <= 0) errors.add('أدخل مساحة نموذج الوحدة');
  if (i.servicesRatio < 0 || i.servicesRatio >= 1) errors.add('نسبة الخدمات يجب أن تكون بين 0% و99%');
  if ((i.availableParking ?? 0) < 0 || (i.basementSpaces ?? 0) < 0 || i.basementFloors < 0 || (i.shops ?? 0) < 0) {
    errors.add('القيم لا تكون سالبة');
  }
  if (i.floors.isEmpty) errors.add('أضف دورًا واحدًا على الأقل');
  for (final f in i.floors) {
    if (f.ratio < 0 || (f.setbackArea ?? 0) < 0 || (f.directArea ?? 0) < 0) {
      errors.add('قيم الأدوار لا تكون سالبة');
      break;
    }
  }
  final codes = <String>[
    RuleCodes.bldGroundRatio,
    RuleCodes.bldTypicalRatio,
    RuleCodes.bldAnnexRatio,
    RuleCodes.bldAnnexCirculation,
    RuleCodes.bldParkingPerUnit,
    RuleCodes.unitMinNet,
    if (i.mixed) RuleCodes.commM2PerSpace,
    if (i.mixed && i.mezzanine) i.mezzanineFireSystem ? RuleCodes.mezzanineRatioFire : RuleCodes.mezzanineRatio,
  ];

  if (errors.isNotEmpty) {
    return UnitsResult(
      floors: const [], grossArea: 0, netArea: 0, unitsByArea: 0, unitsByParking: null, units: 0,
      limit: UnitsLimit.none, parkingRequired: 0, parkingDeficit: null, estimated: true,
      checks: const [], ruleCodes: codes, errors: errors,
    );
  }

  // ١. مسطح كل دور = الأصغر بين (الأرض × النسبة) والمساحة داخل الارتدادات
  final floors = <FloorResult>[];
  double below = 0;
  var anySetbackKnown = false;
  final double? polyInset = i.hasPolygon ? insetArea(i.landPolygon!, i.edgeSetbacks!) : null;
  for (final f in i.floors) {
    double allowed;
    var bySetback = false;
    if (f.directArea != null) {
      allowed = f.directArea!;
      anySetbackKnown = true;
    } else {
      final byRatio = f.kind == FloorKind.annex ? below * f.ratio : land * f.ratio;
      allowed = byRatio;
      final setback = f.setbackArea ?? (f.kind == FloorKind.annex ? null : polyInset);
      if (setback != null) {
        anySetbackKnown = true;
        if (setback < byRatio) {
          allowed = setback;
          bySetback = true;
        }
      }
    }
    final commercial = i.mixed && f.kind == FloorKind.ground;
    final net = commercial ? allowed : allowed * (1 - i.servicesRatio);
    // لا تُجمع بواقي الأدوار
    final units = commercial ? 0 : floorSafe(net / i.unitArea);
    floors.add(FloorResult(f, allowed, net, units, commercial ? 0 : net - units * i.unitArea, bySetback,
        commercial: commercial));
    below = allowed;
  }
  final residential = floors.where((f) => !f.commercial);
  final gross = residential.fold<double>(0, (s, f) => s + f.allowedArea);
  final netTotal = residential.fold<double>(0, (s, f) => s + f.netArea);
  final byArea = residential.fold<int>(0, (s, f) => s + f.units);

  // ٢. المحلات والميزانين: موقف لكل 45 م² تجاري، وموقف لكل محل على الأقل
  final double commercialArea =
      i.mixed ? floors.where((f) => f.commercial).fold<double>(0, (s, f) => s + f.allowedArea) : 0.0;
  final double mezzRatio = i.mixed && i.mezzanine
      ? rules.v(i.mezzanineFireSystem ? RuleCodes.mezzanineRatioFire : RuleCodes.mezzanineRatio)
      : 0.0;
  final mezzArea = commercialArea * mezzRatio;
  int commercialParking = 0;
  if (i.mixed) {
    commercialParking = ceilSafe((commercialArea + mezzArea) / rules.v(RuleCodes.commM2PerSpace));
    if ((i.shops ?? 0) > commercialParking) commercialParking = i.shops!;
  }

  // ٣. المواقف المتاحة: سطحية + القبو (العدد المدخل، أو تقدير بكامل مسطح الأرض)
  final basementEstimated = i.basementFloors > 0 && i.basementSpaces == null;
  final int basement = i.basementFloors <= 0
      ? 0
      : (i.basementSpaces ?? i.basementFloors * floorSafe(land / basementM2PerSpace));
  final int? available =
      (i.availableParking == null && i.basementFloors <= 0) ? null : (i.availableParking ?? 0) + basement;

  final perUnit = rules.v(RuleCodes.bldParkingPerUnit);
  int? byParking;
  if (available != null) {
    final left = available - commercialParking;
    byParking = left <= 0 ? 0 : floorSafe(left / perUnit);
  }

  var units = byArea;
  var limit = UnitsLimit.area;
  if (byParking != null && byParking < units) {
    units = byParking;
    limit = UnitsLimit.parking;
  }
  if (i.localUnitCap != null && i.localUnitCap! < units) {
    units = i.localUnitCap!;
    limit = UnitsLimit.local;
  }
  final parkingRequired = ceilSafe(units * perUnit) + commercialParking;
  final requiredForArea = ceilSafe(byArea * perUnit) + commercialParking;
  int? deficit;
  if (available != null) deficit = requiredForArea - available > 0 ? requiredForArea - available : 0;

  // ٤. التحقق
  final minNet = rules.v(RuleCodes.unitMinNet);
  final checks = <CalcCheck>[
    CalcCheck(
      'مساحة نموذج الوحدة لا تقل عن مجموع أصغر الفراغات ({0} م² صافي)',
      i.unitArea >= minNet ? CheckStatus.met : CheckStatus.unmet,
      args: [minNet.toStringAsFixed(1)],
      detailAr: 'تضاف الجدران والممرات الداخلية؛ هذا ليس حدًا نظاميًا لمساحة الشقة',
      ruleCode: RuleCodes.unitMinNet,
    ),
    CalcCheck(
      'المواقف المتاحة تكفي العدد حسب المساحة',
      available == null ? CheckStatus.unverified : (deficit == 0 ? CheckStatus.met : CheckStatus.unmet),
      detailAr: deficit == null || deficit == 0 ? '' : 'العجز {0} موقفًا',
      detailArgs: [deficit],
    ),
    if (basementEstimated)
      CalcCheck('مواقف القبو تقديرية', CheckStatus.unverified,
          detailAr: 'حُسبت بـ {0} م² للموقف مع الممرات؛ أدخل العدد من التصميم',
          detailArgs: [fmtArg(basementM2PerSpace)]),
    if (i.mixed && i.mezzanine)
      CalcCheck(
        i.mezzanineFireSystem ? 'الميزانين نصف مساحة المحلات' : 'الميزانين ثلث مساحة المحلات',
        i.mezzanineFireSystem ? CheckStatus.unverified : CheckStatus.met,
        detailAr: i.mezzanineFireSystem ? 'بشرط نظام إطفاء آلي وإنذار صوتي معتمد' : '',
        ruleCode: i.mezzanineFireSystem ? RuleCodes.mezzanineRatioFire : RuleCodes.mezzanineRatio,
      ),
    if (i.hasPolygon && polyInset == null)
      const CalcCheck('الأرض غير محدّبة', CheckStatus.unverified,
          detailAr: 'لا تُحسب الارتدادات آليًا لهذا الشكل؛ أدخل المساحة داخل الارتدادات لكل دور'),
    CalcCheck(
      'الشكل الهندسي والارتدادات',
      anySetbackKnown ? CheckStatus.met : CheckStatus.unverified,
      detailAr: anySetbackKnown ? '' : 'لم تُدخل المساحة داخل الارتدادات؛ النتيجة تقديرية',
    ),
    const CalcCheck('عدد الأدوار والارتفاع حسب المخطط المعتمد', CheckStatus.unverified),
  ];

  return UnitsResult(
    floors: floors,
    grossArea: gross,
    netArea: netTotal,
    unitsByArea: byArea,
    unitsByParking: byParking,
    units: units,
    limit: limit,
    parkingRequired: parkingRequired,
    parkingDeficit: deficit,
    estimated: !anySetbackKnown || basementEstimated || !rules.allApproved(codes),
    checks: checks,
    ruleCodes: codes,
    errors: const [],
    commercialArea: commercialArea,
    mezzanineArea: mezzArea,
    commercialParking: commercialParking,
    basementSpaces: basement,
    basementEstimated: basementEstimated,
    parkingAvailable: available,
  );
}

String fmtArg(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

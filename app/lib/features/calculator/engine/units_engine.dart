// حاسبة الوحدات السكنية — دوال نقية بلا واجهة ولا قاعدة بيانات.
// وثيقة المتطلبات: القسمان 01 و02.
import 'polygon.dart';
import 'rules.dart';

enum BuildingKind {
  apartments('apartments', 'عمارة سكنية'),
  villa('villa', 'فيلا (فصل الأدوار)');

  const BuildingKind(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static BuildingKind from(String? v) =>
      BuildingKind.values.firstWhere((k) => k.db == v, orElse: () => BuildingKind.apartments);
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

class UnitsInput {
  const UnitsInput({
    required this.kind,
    required this.landArea,
    required this.floors,
    required this.unitArea,
    this.servicesRatio = 0.15,
    this.availableParking,
    this.frontage,
    this.villaAttached = false,
    this.localUnitCap,
    this.landPolygon,
    this.edgeSetbacks,
  });
  final BuildingKind kind;
  final double landArea;
  final List<FloorInput> floors;
  final double unitArea; // المساحة الإجمالية لنموذج الوحدة
  final double servicesRatio; // خصم الخدمات والجدران المشتركة (افتراض المستخدم)
  final int? availableParking; // null = غير معروف
  final double? frontage; // للفلل
  final bool villaAttached;
  final int? localUnitCap; // حد عددي محلي معتمد إن وجد
  final List<Pt>? landPolygon; // رؤوس الأرض غير المنتظمة بالمتر
  final List<double>? edgeSetbacks; // ارتداد كل ضلع (الضلع i من الرأس i إلى التالي)

  bool get hasPolygon => (landPolygon?.length ?? 0) >= 3;

  /// مساحة الأرض: من المضلع إن أُدخل، وإلا القيمة المدخلة.
  double get effectiveLand => hasPolygon ? polygonArea(landPolygon!) : landArea;

  /// يبني الأدوار في الحساب السريع من القواعد.
  static List<FloorInput> quickFloors(BuildingKind kind, RuleSet rules,
      {int typicalFloors = 3, bool annex = true}) {
    if (kind == BuildingKind.villa) {
      return [
        FloorInput(name: 'الدور الأرضي', kind: FloorKind.ground, ratio: rules.v(RuleCodes.villaGroundRatio)),
        FloorInput(name: 'الدور الأول', kind: FloorKind.typical, ratio: rules.v(RuleCodes.villaFirstRatio)),
        if (annex)
          FloorInput(name: 'الملحق العلوي', kind: FloorKind.annex, ratio: rules.v(RuleCodes.villaAnnexRatio)),
      ];
    }
    return [
      FloorInput(name: 'الدور الأرضي', kind: FloorKind.ground, ratio: rules.v(RuleCodes.bldGroundRatio)),
      for (var i = 1; i <= typicalFloors; i++)
        FloorInput(name: 'الدور المتكرر $i', kind: FloorKind.typical, ratio: rules.v(RuleCodes.bldTypicalRatio)),
      if (annex) FloorInput(name: 'الملحق العلوي', kind: FloorKind.annex, ratio: rules.v(RuleCodes.bldAnnexRatio)),
    ];
  }

  Map<String, dynamic> toJson() => {
        'kind': kind.db,
        'land_area': landArea,
        'floors': [for (final f in floors) f.toJson()],
        'unit_area': unitArea,
        'services_ratio': servicesRatio,
        'available_parking': availableParking,
        'frontage': frontage,
        'villa_attached': villaAttached,
        'local_unit_cap': localUnitCap,
        'land_polygon': landPolygon == null ? null : [for (final p in landPolygon!) p.toJson()],
        'edge_setbacks': edgeSetbacks,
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
        frontage: (m['frontage'] as num?)?.toDouble(),
        villaAttached: m['villa_attached'] == true,
        localUnitCap: (m['local_unit_cap'] as num?)?.toInt(),
        landPolygon: (m['land_polygon'] as List?)
            ?.map((e) => Pt.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        edgeSetbacks: (m['edge_setbacks'] as List?)?.map((e) => (e as num).toDouble()).toList(),
      );
}

class FloorResult {
  const FloorResult(this.input, this.allowedArea, this.netArea, this.units, this.remainder, this.limitedBySetback);
  final FloorInput input;
  final double allowedArea;
  final double netArea;
  final int units;
  final double remainder;
  final bool limitedBySetback;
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
  });
  final List<FloorResult> floors;
  final double grossArea;
  final double netArea;
  final int unitsByArea;
  final int? unitsByParking; // null إن لم تُعرف المواقف المتاحة
  final int units;
  final UnitsLimit limit;
  final int parkingRequired;
  final int? parkingDeficit;
  final bool estimated; // تقديرية: قواعد غير معتمدة أو شكل الأرض غير محقق
  final List<CalcCheck> checks;
  final List<String> ruleCodes;
  final List<String> errors;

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
  if ((i.availableParking ?? 0) < 0) errors.add('عدد المواقف لا يكون سالبًا');
  if (i.floors.isEmpty) errors.add('أضف دورًا واحدًا على الأقل');
  for (final f in i.floors) {
    if (f.ratio < 0 || (f.setbackArea ?? 0) < 0 || (f.directArea ?? 0) < 0) {
      errors.add('قيم الأدوار لا تكون سالبة');
    }
  }
  final villa = i.kind == BuildingKind.villa;
  final codes = villa
      ? [RuleCodes.villaGroundRatio, RuleCodes.villaFirstRatio, RuleCodes.villaAnnexRatio,
         RuleCodes.villaFrontageDetached, RuleCodes.villaFrontageAttached, RuleCodes.villaParkingSmallPlot]
      : [RuleCodes.bldGroundRatio, RuleCodes.bldTypicalRatio, RuleCodes.bldAnnexRatio, RuleCodes.bldParkingPerUnit];
  codes.add(RuleCodes.unitMinNet);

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
    final net = allowed * (1 - i.servicesRatio);
    // لا تُجمع بواقي الأدوار
    final units = villa ? 0 : floorSafe(net / i.unitArea);
    floors.add(FloorResult(f, allowed, net, units, villa ? net : net - units * i.unitArea, bySetback));
    below = allowed;
  }
  final gross = floors.fold<double>(0, (s, f) => s + f.allowedArea);
  final netTotal = floors.fold<double>(0, (s, f) => s + f.netArea);
  final checks = <CalcCheck>[];
  final minNet = rules.v(RuleCodes.unitMinNet);

  int byArea;
  int parkingRequired;
  int? byParking;
  if (villa) {
    // كل دور وحدة مستقلة بشرط الواجهة والموافقة؛ وإلا فيلا واحدة
    final minFront = rules.v(i.villaAttached ? RuleCodes.villaFrontageAttached : RuleCodes.villaFrontageDetached);
    final CheckStatus frontStatus;
    if (i.frontage == null) {
      frontStatus = CheckStatus.unverified;
    } else {
      frontStatus = i.frontage! >= minFront ? CheckStatus.met : CheckStatus.unmet;
    }
    checks.add(CalcCheck('واجهة القطعة {0} م على الأقل لفصل الأدوار', frontStatus,
        args: [minFront.toStringAsFixed(0)],
        ruleCode: i.villaAttached ? RuleCodes.villaFrontageAttached : RuleCodes.villaFrontageDetached));
    checks.add(const CalcCheck('موافقة الأمانة أو البلدية ومدخل مستقل لكل وحدة', CheckStatus.unverified));
    final eligible = floors.where((f) => f.netArea >= minNet).length;
    byArea = frontStatus == CheckStatus.unmet ? 1 : (eligible == 0 ? 1 : eligible);
    final small = rules.v(RuleCodes.villaParkingSmallPlot);
    parkingRequired = byArea > 1 ? byArea : (land <= small ? 1 : 2);
    byParking = i.availableParking == null
        ? null
        : (byArea > 1 ? i.availableParking! : (i.availableParking! >= parkingRequired ? 1 : 0));
  } else {
    byArea = floors.fold<int>(0, (s, f) => s + f.units);
    final perUnit = rules.v(RuleCodes.bldParkingPerUnit);
    byParking = i.availableParking == null ? null : floorSafe(i.availableParking! / perUnit);
    parkingRequired = 0; // يُحسب بعد معرفة العدد النهائي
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
  if (!villa) parkingRequired = ceilSafe(units * rules.v(RuleCodes.bldParkingPerUnit));
  final requiredForAreaLimit =
      villa ? parkingRequired : ceilSafe(byArea * rules.v(RuleCodes.bldParkingPerUnit));
  final deficit = i.availableParking == null
      ? null
      : (requiredForAreaLimit - i.availableParking!).clamp(0, 1 << 30).toInt();

  if (!villa) {
    checks.add(CalcCheck(
      'مساحة نموذج الوحدة لا تقل عن مجموع أصغر الفراغات ({0} م² صافي)',
      i.unitArea >= minNet ? CheckStatus.met : CheckStatus.unmet,
      args: [minNet.toStringAsFixed(1)],
      detailAr: 'تضاف الجدران والممرات الداخلية؛ هذا ليس حدًا نظاميًا لمساحة الشقة',
      ruleCode: RuleCodes.unitMinNet,
    ));
  }
  checks.add(CalcCheck(
    'المواقف المتاحة تكفي العدد حسب المساحة',
    i.availableParking == null ? CheckStatus.unverified : (deficit == 0 ? CheckStatus.met : CheckStatus.unmet),
    detailAr: deficit == null || deficit == 0 ? '' : 'العجز {0} موقفًا',
    detailArgs: [deficit],
  ));
  if (i.hasPolygon && polyInset == null) {
    checks.add(const CalcCheck('الأرض غير محدّبة', CheckStatus.unverified,
        detailAr: 'لا تُحسب الارتدادات آليًا لهذا الشكل؛ أدخل المساحة داخل الارتدادات لكل دور'));
  }
  checks.add(CalcCheck(
    'الشكل الهندسي والارتدادات',
    anySetbackKnown ? CheckStatus.met : CheckStatus.unverified,
    detailAr: anySetbackKnown ? '' : 'لم تُدخل المساحة داخل الارتدادات؛ النتيجة تقديرية',
  ));
  checks.add(const CalcCheck('عدد الأدوار والارتفاع حسب المخطط المعتمد', CheckStatus.unverified));

  final estimated = !anySetbackKnown || !rules.allApproved(codes);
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
    estimated: estimated,
    checks: checks,
    ruleCodes: codes,
    errors: const [],
  );
}

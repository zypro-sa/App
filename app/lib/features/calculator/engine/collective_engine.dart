// حاسبة السكن الجماعي للأفراد — دوال نقية.
// وثيقة المتطلبات: القسمان 03 و04، ومراجع الدليل الرسمي (سبتمبر 2025).
import 'rules.dart';

enum HousingCategory {
  building('building', 'فئة (أ) مبنى سكني'),
  compound('compound', 'فئة (ب) مجمع سكني'),
  cabins('cabins', 'فئة (ج) كبائن متنقلة');

  const HousingCategory(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static HousingCategory from(String? v) =>
      HousingCategory.values.firstWhere((c) => c.db == v, orElse: () => HousingCategory.building);
}

enum UrbanScope {
  inside('inside', 'داخل النطاق العمراني'),
  outside('outside', 'خارج النطاق العمراني');

  const UrbanScope(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static UrbanScope from(String? v) => v == 'outside' ? UrbanScope.outside : UrbanScope.inside;
}

/// مجموعة غرف بالمساحة نفسها.
class RoomGroup {
  const RoomGroup(this.count, this.area);
  final int count;
  final double area;
  Map<String, dynamic> toJson() => {'count': count, 'area': area};
  factory RoomGroup.fromJson(Map<String, dynamic> m) =>
      RoomGroup((m['count'] as num?)?.toInt() ?? 0, (m['area'] as num?)?.toDouble() ?? 0);
}

/// المدخلات. الحقول الاختيارية null تعني «غير معروف» ولا تُعامل كصفر.
class CollectiveInput {
  const CollectiveInput({
    required this.category,
    this.scope = UrbanScope.inside,
    this.targetPersons,
    this.rooms = const [],
    this.toilets,
    this.sinks,
    this.showers,
    this.restArea,
    this.beds,
    this.lockers,
    this.carSpaces,
    this.busCapacities,
    this.plannedBusCapacity = 50,
    this.floors = 1,
    this.buildings = 1,
    this.catering = false,
    this.kitchens,
    this.housingArea,
    this.siteArea,
    this.openArea,
    this.unbuiltArea,
    this.trees,
    this.streetWidth,
    this.independentSite = false,
  });

  final HousingCategory category;
  final UrbanScope scope;
  final int? targetPersons; // وضع العدد المستهدف إن وُجد
  final List<RoomGroup> rooms;
  final int? toilets, sinks, showers;
  final double? restArea;
  final int? beds, lockers;
  final int? carSpaces;
  final List<int>? busCapacities; // سعة كل حافلة دون السائق
  final int plannedBusCapacity; // لحساب المطلوب في وضع العدد المستهدف
  final int floors;
  final int buildings;
  final bool catering; // خدمة إعاشة أو مطبخ مركزي
  final int? kitchens;
  final double? housingArea; // للكبائن
  final double? siteArea, openArea, unbuiltArea;
  final int? trees;
  final double? streetWidth;
  final bool independentSite; // مجمع على موقع مستقل خارج النطاق

  bool get targetMode => targetPersons != null;

  Map<String, dynamic> toJson() => {
        'category': category.db,
        'scope': scope.db,
        'target_persons': targetPersons,
        'rooms': [for (final r in rooms) r.toJson()],
        'toilets': toilets,
        'sinks': sinks,
        'showers': showers,
        'rest_area': restArea,
        'beds': beds,
        'lockers': lockers,
        'car_spaces': carSpaces,
        'bus_capacities': busCapacities,
        'planned_bus_capacity': plannedBusCapacity,
        'floors': floors,
        'buildings': buildings,
        'catering': catering,
        'kitchens': kitchens,
        'housing_area': housingArea,
        'site_area': siteArea,
        'open_area': openArea,
        'unbuilt_area': unbuiltArea,
        'trees': trees,
        'street_width': streetWidth,
        'independent_site': independentSite,
      };

  factory CollectiveInput.fromJson(Map<String, dynamic> m) {
    int? i(String k) => (m[k] as num?)?.toInt();
    double? d(String k) => (m[k] as num?)?.toDouble();
    return CollectiveInput(
      category: HousingCategory.from(m['category'] as String?),
      scope: UrbanScope.from(m['scope'] as String?),
      targetPersons: i('target_persons'),
      rooms: [for (final r in (m['rooms'] as List? ?? const [])) RoomGroup.fromJson(Map<String, dynamic>.from(r as Map))],
      toilets: i('toilets'),
      sinks: i('sinks'),
      showers: i('showers'),
      restArea: d('rest_area'),
      beds: i('beds'),
      lockers: i('lockers'),
      carSpaces: i('car_spaces'),
      busCapacities: (m['bus_capacities'] as List?)?.map((e) => (e as num).toInt()).toList(),
      plannedBusCapacity: i('planned_bus_capacity') ?? 50,
      floors: i('floors') ?? 1,
      buildings: i('buildings') ?? 1,
      catering: m['catering'] == true,
      kitchens: i('kitchens'),
      housingArea: d('housing_area'),
      siteArea: d('site_area'),
      openArea: d('open_area'),
      unbuiltArea: d('unbuilt_area'),
      trees: i('trees'),
      streetWidth: d('street_width'),
      independentSite: m['independent_site'] == true,
    );
  }
}

/// قيد واحد على الطاقة. [capacity] null = غير معروف.
class CapacityLimit {
  const CapacityLimit(this.labelAr, this.capacity, {this.ruleCode});
  final String labelAr;
  final int? capacity;
  final String? ruleCode;
}

/// متطلب واحد: المطلوب مقابل المتوفر.
class Requirement {
  const Requirement(this.labelAr, this.required, {this.available, this.unit = '', this.ruleCode, this.args = const []});
  final String labelAr;
  final List<Object?> args;
  String get label => fillArgs(labelAr, args);
  final num required;
  final num? available;
  final String unit;
  final String? ruleCode;
  @override
  String toString() => label;

  num? get deficit => available == null ? null : (required - available!) > 0 ? required - available! : 0;
}

class CollectiveResult {
  const CollectiveResult({
    required this.capacity,
    required this.partial,
    required this.governing,
    required this.limits,
    required this.requirements,
    required this.checks,
    required this.ruleCodes,
    required this.errors,
  });
  final int capacity; // في وضع العدد المستهدف = العدد المستهدف
  final bool partial; // قيود مجهولة
  final CapacityLimit? governing;
  final List<CapacityLimit> limits;
  final List<Requirement> requirements;
  final List<CalcCheck> checks;
  final List<String> ruleCodes;
  final List<String> errors;

  bool get ok => errors.isEmpty;

  Map<String, dynamic> toJson() => {
        'capacity': capacity,
        'partial': partial,
        'governing': governing?.labelAr,
        'limits': [for (final l in limits) {'label': l.labelAr, 'capacity': l.capacity}],
        'requirements': [
          for (final r in requirements) {'label': r.labelAr, 'required': r.required, 'available': r.available},
        ],
      };
}

/// جدول 2 (ص22): مواقف ذوي الإعاقة ضمن إجمالي المواقف.
int accessibleSpaces(int total) {
  if (total <= 0) return 0;
  const steps = [(25, 1), (50, 2), (75, 3), (100, 4), (150, 5), (200, 6), (300, 7), (400, 8), (500, 9)];
  for (final (max, n) in steps) {
    if (total <= max) return n;
  }
  if (total <= 1000) return ceilSafe(total * 0.02);
  return ceilSafe(total / 100);
}

int capOf(HousingCategory c, RuleSet r) => switch (c) {
      HousingCategory.building => r.v(RuleCodes.chCapBuilding).round(),
      HousingCategory.compound => r.v(RuleCodes.chCapCompound).round(),
      HousingCategory.cabins => r.v(RuleCodes.chCapCabins).round(),
    };

String? carRuleCode(HousingCategory c, UrbanScope s) => switch ((c, s)) {
      (HousingCategory.cabins, _) => null,
      (_, UrbanScope.inside) => RuleCodes.chCarsInside,
      (HousingCategory.building, UrbanScope.outside) => RuleCodes.chCarsOutsideBuilding,
      (HousingCategory.compound, UrbanScope.outside) => RuleCodes.chCarsOutsideCompound,
    };

int sleepCapacityOfRoom(double area, RuleSet r) {
  if (area <= 0) return 0;
  final byArea = floorSafe(area / r.v(RuleCodes.chSleepArea));
  final max = r.v(RuleCodes.chMaxPerRoom).round();
  return byArea < max ? byArea : max;
}

CollectiveResult calculateCollective(CollectiveInput i, RuleSet r) {
  final errors = <String>[];
  bool neg(num? v) => v != null && v < 0;
  if ([i.toilets, i.sinks, i.showers, i.restArea, i.beds, i.lockers, i.carSpaces, i.housingArea, i.siteArea,
      i.openArea, i.unbuiltArea, i.trees, i.kitchens, i.targetPersons].any(neg) ||
      i.rooms.any((g) => g.count < 0 || g.area < 0) ||
      (i.busCapacities ?? const []).any((c) => c < 0)) {
    errors.add('القيم لا تكون سالبة');
  }
  if (i.floors < 1 || i.buildings < 1) errors.add('عدد الأدوار والمباني لا يقل عن 1');
  if (i.plannedBusCapacity <= 0) errors.add('سعة الحافلة يجب أن تكون أكبر من صفر');
  if (!i.targetMode && i.rooms.isEmpty) errors.add('أضف غرف النوم أو اختر وضع العدد المستهدف');

  final capCode = switch (i.category) {
    HousingCategory.building => RuleCodes.chCapBuilding,
    HousingCategory.compound => RuleCodes.chCapCompound,
    HousingCategory.cabins => RuleCodes.chCapCabins,
  };
  final codes = <String>[
    RuleCodes.chSleepArea, RuleCodes.chMaxPerRoom, RuleCodes.chPerSanitary, RuleCodes.chRestArea,
    RuleCodes.chBusShifts, RuleCodes.chLicenseMin, RuleCodes.chKitchensPerFloor, capCode,
  ];
  final carCode = carRuleCode(i.category, i.scope);
  codes.add(carCode ?? RuleCodes.chCabinsM2PerCar);

  if (errors.isNotEmpty) {
    return CollectiveResult(
        capacity: 0, partial: true, governing: null, limits: const [], requirements: const [],
        checks: const [], ruleCodes: codes, errors: errors);
  }

  final per8 = r.v(RuleCodes.chPerSanitary);
  final shifts = r.v(RuleCodes.chBusShifts);
  final cap = capOf(i.category, r);
  final limits = <CapacityLimit>[];

  // ---- الطاقة من القيود (وضع المبنى القائم) ----
  if (!i.targetMode) {
    final sleep = i.rooms.fold<int>(0, (s, g) => s + g.count * sleepCapacityOfRoom(g.area, r));
    limits.add(CapacityLimit('غرف النوم', sleep, ruleCode: RuleCodes.chSleepArea));
    int? san(int? n) => n == null ? null : floorSafe(n * per8);
    limits.add(CapacityLimit('المراحيض', san(i.toilets), ruleCode: RuleCodes.chPerSanitary));
    limits.add(CapacityLimit('المغاسل', san(i.sinks), ruleCode: RuleCodes.chPerSanitary));
    limits.add(CapacityLimit('أماكن الاستحمام', san(i.showers), ruleCode: RuleCodes.chPerSanitary));
    limits.add(CapacityLimit('الاستراحة والطعام',
        i.restArea == null ? null : floorSafe(i.restArea! / r.v(RuleCodes.chRestArea)),
        ruleCode: RuleCodes.chRestArea));
    limits.add(CapacityLimit('الأسرّة', i.beds));
    limits.add(CapacityLimit('الخزائن', i.lockers));
    if (carCode != null) {
      limits.add(CapacityLimit('مواقف السيارات',
          i.carSpaces == null ? null : floorSafe(i.carSpaces! * r.v(carCode)), ruleCode: carCode));
    }
    final seats = i.busCapacities?.fold<int>(0, (s, c) => s + c);
    limits.add(CapacityLimit('الحافلات', seats == null ? null : floorSafe(seats * shifts),
        ruleCode: RuleCodes.chBusShifts));
    limits.add(CapacityLimit('حد التصنيف', cap, ruleCode: capCode));
  }

  // ---- أصغر القيود المعروفة ----
  CapacityLimit? governing;
  var partial = false;
  int capacity;
  if (i.targetMode) {
    capacity = i.targetPersons!;
  } else {
    for (final l in limits) {
      if (l.capacity == null) {
        partial = true;
      } else if (governing == null || l.capacity! < governing.capacity!) {
        governing = l;
      }
    }
    capacity = governing?.capacity ?? 0;
  }
  final n = capacity;

  // ---- المتطلبات لعدد n ----
  final reqs = <Requirement>[];
  final sleepAvail = i.targetMode ? null : i.rooms.fold<double>(0, (s, g) => s + g.count * g.area);
  final roomsAvail = i.targetMode ? null : i.rooms.fold<int>(0, (s, g) => s + g.count);
  reqs.add(Requirement('مساحة النوم', n * r.v(RuleCodes.chSleepArea), available: sleepAvail, unit: 'م²',
      ruleCode: RuleCodes.chSleepArea));
  reqs.add(Requirement('غرف النوم (حد أدنى)', ceilSafe(n / r.v(RuleCodes.chMaxPerRoom)), available: roomsAvail,
      ruleCode: RuleCodes.chMaxPerRoom));
  final sanReq = ceilSafe(n / per8);
  reqs.add(Requirement('مراحيض', sanReq, available: i.toilets, ruleCode: RuleCodes.chPerSanitary));
  reqs.add(Requirement('مغاسل', sanReq, available: i.sinks, ruleCode: RuleCodes.chPerSanitary));
  reqs.add(Requirement('أماكن استحمام', sanReq, available: i.showers, ruleCode: RuleCodes.chPerSanitary));
  reqs.add(Requirement('مساحة الاستراحة والطعام', n * r.v(RuleCodes.chRestArea), available: i.restArea, unit: 'م²',
      ruleCode: RuleCodes.chRestArea));
  reqs.add(Requirement('أسرّة', n, available: i.beds));
  reqs.add(Requirement('خزائن تُقفل', n, available: i.lockers));
  int? carsReq;
  if (carCode != null) {
    carsReq = ceilSafe(n / r.v(carCode));
    reqs.add(Requirement('مواقف سيارات', carsReq, available: i.carSpaces, ruleCode: carCode));
  } else if (i.housingArea != null) {
    carsReq = ceilSafe(i.housingArea! / r.v(RuleCodes.chCabinsM2PerCar));
    reqs.add(Requirement('مواقف سيارات (حسب مساحة السكن)', carsReq, available: i.carSpaces,
        ruleCode: RuleCodes.chCabinsM2PerCar));
  }
  final carsTotal = i.carSpaces ?? carsReq;
  if (carsTotal != null && carsTotal > 0) {
    reqs.add(Requirement('مواقف ذوي الإعاقة (ضمن الإجمالي)', accessibleSpaces(carsTotal)));
  }
  final busCap = (i.busCapacities != null && i.busCapacities!.isNotEmpty)
      ? (i.busCapacities!.reduce((a, b) => a + b) / i.busCapacities!.length)
      : i.plannedBusCapacity.toDouble();
  final busesReq = n == 0 ? 0 : ceilSafe(n / (shifts * busCap));
  reqs.add(Requirement('حافلات ومواقفها', busesReq, available: i.busCapacities?.length,
      ruleCode: RuleCodes.chBusShifts));
  if (!i.catering && i.category != HousingCategory.cabins) {
    reqs.add(Requirement('مطابخ ({0} لكل دور)',
        i.floors * i.buildings * r.v(RuleCodes.chKitchensPerFloor).round(),
        available: i.kitchens, ruleCode: RuleCodes.chKitchensPerFloor,
        args: [r.v(RuleCodes.chKitchensPerFloor).round()]));
  }
  if (i.category != HousingCategory.building && i.siteArea != null) {
    final code = i.category == HousingCategory.cabins ? RuleCodes.chOpenCabins : RuleCodes.chOpenCompound;
    reqs.add(Requirement('مساحات مفتوحة', i.siteArea! * r.v(code), available: i.openArea, unit: 'م²', ruleCode: code));
  }
  if (i.unbuiltArea != null) {
    reqs.add(Requirement('أشجار', ceilSafe(i.unbuiltArea! / r.v(RuleCodes.chTreeM2)), available: i.trees,
        ruleCode: RuleCodes.chTreeM2));
  }

  // ---- قائمة التحقق ----
  final checks = <CalcCheck>[];
  checks.add(CalcCheck('ضمن الحد الأقصى للفئة ({0} فرد)', n > cap ? CheckStatus.unmet : CheckStatus.met,
      ruleCode: capCode, args: [cap]));
  final licenseMin = r.v(RuleCodes.chLicenseMin).round();
  checks.add(CalcCheck(
    n >= licenseMin ? 'يلزم ترخيص تشغيلي (الطاقة {0} فردًا فأكثر)' : 'لا يلزم ترخيص تشغيلي (أقل من {0} فردًا)',
    n >= licenseMin ? CheckStatus.unverified : CheckStatus.notApplicable,
    args: [licenseMin],
    ruleCode: RuleCodes.chLicenseMin,
  ));
  final chuteAbove = r.v(RuleCodes.chChuteAboveFloors).round();
  checks.add(CalcCheck('مرمى نفايات مفتوح في كل دور',
      i.floors > chuteAbove ? CheckStatus.unverified : CheckStatus.notApplicable,
      detailAr: i.floors > chuteAbove ? 'مطلوب لأن المبنى أعلى من {0} أدوار' : '',
      detailArgs: [chuteAbove],
      ruleCode: RuleCodes.chChuteAboveFloors));
  checks.add(CalcCheck('غرفة إسعافات بممرض',
      n > r.v(RuleCodes.chFirstAidOver) ? CheckStatus.unverified : CheckStatus.notApplicable,
      ruleCode: RuleCodes.chFirstAidOver));
  checks.add(CalcCheck('عيادة بطبيب وممرض',
      n > r.v(RuleCodes.chClinicOver) ? CheckStatus.unverified : CheckStatus.notApplicable,
      ruleCode: RuleCodes.chClinicOver));
  if (i.category != HousingCategory.cabins && i.scope == UrbanScope.inside) {
    final minStreet = r.v(RuleCodes.chStreetMin);
    checks.add(CalcCheck('المدخل على طريق لا يقل عرضه عن {0} م', args: [minStreet.round()],
        i.streetWidth == null ? CheckStatus.unverified : (i.streetWidth! >= minStreet ? CheckStatus.met : CheckStatus.unmet),
        ruleCode: RuleCodes.chStreetMin));
    checks.add(CalcCheck('يبعد {0} م عن المدارس والمستشفيات (السكن المستقل)', CheckStatus.unverified,
        ruleCode: RuleCodes.chSchoolDistance, args: [r.v(RuleCodes.chSchoolDistance).round()]));
  }
  if (i.category == HousingCategory.compound && i.scope == UrbanScope.outside && i.independentSite) {
    final minSite = r.v(RuleCodes.chMinSiteOutsideCompound);
    checks.add(CalcCheck('أرض المجمع المستقل لا تقل عن {0} م²', args: [minSite.round()],
        i.siteArea == null ? CheckStatus.unverified : (i.siteArea! >= minSite ? CheckStatus.met : CheckStatus.unmet),
        ruleCode: RuleCodes.chMinSiteOutsideCompound));
  }
  if (i.category == HousingCategory.compound) {
    checks.add(const CalcCheck('دراسة تأثير مروري من مكتب هندسي', CheckStatus.unverified));
    checks.add(const CalcCheck('مصلى', CheckStatus.unverified));
  }
  if (i.category == HousingCategory.building) {
    checks.add(CalcCheck('ارتفاع المبنى لا يتجاوز {0} م', CheckStatus.unverified,
        ruleCode: RuleCodes.chMaxHeight, args: [r.v(RuleCodes.chMaxHeight).round()]));
  }
  for (final s in const [
    'مشرف سعودي متفرغ مسؤول عن السكن',
    'غرفة عزل مجهزة',
    'غرفة أو خدمة غسيل الملابس',
    'فصل سكن الرجال عن النساء بمداخل ومرافق مستقلة',
    'موافقة الدفاع المدني',
    'المناطق المحظورة في بلدي',
    'التكييف والتدفئة ومياه الشرب والصرف',
    'النظافة والصيانة ومكافحة الآفات',
  ]) {
    checks.add(CalcCheck(s, CheckStatus.unverified));
  }
  for (final q in reqs) {
    if (q.available != null && (q.deficit ?? 0) > 0) {
      checks.add(CalcCheck('{0}: عجز {1}', CheckStatus.unmet,
          ruleCode: q.ruleCode, args: [q, '${_fmt(q.deficit!)}${q.unit.isEmpty ? '' : ' ${q.unit}'}']));
    }
  }

  return CollectiveResult(
    capacity: capacity,
    partial: partial,
    governing: governing,
    limits: limits,
    requirements: reqs,
    checks: checks,
    ruleCodes: codes,
    errors: const [],
  );
}

String _fmt(num v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

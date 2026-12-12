// السكن الجماعي بالمباني: لكل مبنى عدد أفراد الغرفة ونظام دورات المياه.
// طريقتان: الطاقة الاستيعابية لعقار قائم، ومتطلبات عدد أفراد محدد.
// القواعد من دليل السكن الجماعي (سبتمبر 2025)، والمتطلبات المشتركة (الحافلات والمواقف والأسرّة)
// من [calculateCollective].
import 'collective_engine.dart';
import 'rules.dart';

enum CollectiveMode {
  existing('existing', 'عقار قائم'),
  target('target', 'عدد أفراد محدد');

  const CollectiveMode(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static CollectiveMode from(String? v) => v == 'target' ? CollectiveMode.target : CollectiveMode.existing;
}

/// نظام دورات المياه في المبنى.
enum BathSystem {
  shared('shared', 'دورات مياه مشتركة'),
  ensuite('ensuite', 'غرفة بحمام');

  const BathSystem(this.db, this.labelAr);
  final String db;
  final String labelAr;
  static BathSystem? from(String? v) {
    for (final b in BathSystem.values) {
      if (b.db == v) return b;
    }
    return null;
  }
}

/// تقديرات تصميمية لمسطح البناء في طريقة العدد المحدد (ليست اشتراطات).
const ensuiteBathArea = 3.5; // حمام الغرفة
const sharedSetArea = 3.8; // مرحاض + مكان استحمام + مغسلة
const kitchenArea = 12.0;
const circulationRatio = 0.20; // الممرات والدرج والخدمات
const storeyHeight = 3.5; // ارتفاع الدور لتقدير أقصى عدد أدوار للمبنى السكني (23 م)

/// مبنى واحد. الحقول غير المدخلة null.
class HousingBlock {
  const HousingBlock({
    this.floors,
    this.personsPerRoom,
    this.bath,
    this.rooms,
    this.roomArea,
    this.toilets,
    this.sinks,
    this.showers,
    this.kitchens,
    this.restArea,
    this.persons,
  });
  final int? floors;
  final int? personsPerRoom;
  final BathSystem? bath;
  // عقار قائم
  final int? rooms;
  final double? roomArea;
  final int? toilets, sinks, showers;
  final int? kitchens;
  final double? restArea;
  // عدد محدد
  final int? persons;

  Map<String, dynamic> toJson() => {
        'floors': floors,
        'persons_per_room': personsPerRoom,
        'bath': bath?.db,
        'rooms': rooms,
        'room_area': roomArea,
        'toilets': toilets,
        'sinks': sinks,
        'showers': showers,
        'kitchens': kitchens,
        'rest_area': restArea,
        'persons': persons,
      };

  factory HousingBlock.fromJson(Map<String, dynamic> m) {
    int? i(String k) => (m[k] as num?)?.toInt();
    double? d(String k) => (m[k] as num?)?.toDouble();
    return HousingBlock(
      floors: i('floors'),
      personsPerRoom: i('persons_per_room'),
      bath: BathSystem.from(m['bath'] as String?),
      rooms: i('rooms'),
      roomArea: d('room_area'),
      toilets: i('toilets'),
      sinks: i('sinks'),
      showers: i('showers'),
      kitchens: i('kitchens'),
      restArea: d('rest_area'),
      persons: i('persons'),
    );
  }
}

class CollectiveStudyInput {
  const CollectiveStudyInput({
    required this.mode,
    required this.category,
    this.scope = UrbanScope.inside,
    this.catering = false,
    this.blocks = const [],
    this.carSpaces,
    this.buses,
    this.busCapacity,
    this.city = '',
    this.district = '',
    this.plotNumber = '',
    this.landArea,
    this.buildRatio,
    this.targetTotal,
  });
  final CollectiveMode mode;
  final int? targetTotal; // عدد محدد: إجمالي الأفراد المطلوب سكنهم
  final HousingCategory? category;
  final UrbanScope scope;
  final bool catering; // إعاشة أو مطبخ مركزي
  final List<HousingBlock> blocks;
  final int? carSpaces; // عقار قائم
  final int? buses; // عقار قائم: عدد الحافلات
  final int? busCapacity; // سعة الحافلة دون السائق
  final String city, district, plotNumber;
  final double? landArea;
  final double? buildRatio;

  Map<String, dynamic> toJson() => {
        'version': 2,
        'mode': mode.db,
        'category': category?.db,
        'scope': scope.db,
        'catering': catering,
        'blocks': [for (final b in blocks) b.toJson()],
        'car_spaces': carSpaces,
        'buses': buses,
        'bus_capacity': busCapacity,
        'city': city,
        'district': district,
        'plot_number': plotNumber,
        'land_area': landArea,
        'build_ratio': buildRatio,
        'target_total': targetTotal,
      };

  factory CollectiveStudyInput.fromJson(Map<String, dynamic> m) {
    int? i(String k) => (m[k] as num?)?.toInt();
    double? d(String k) => (m[k] as num?)?.toDouble();
    if (m['version'] != 2) {
      // دراسة بالنموذج السابق: مبنى واحد بغرف بمقاس واحد إن أمكن
      final old = CollectiveInput.fromJson(m);
      final g = old.rooms.isEmpty ? null : old.rooms.first;
      return CollectiveStudyInput(
        mode: old.targetMode ? CollectiveMode.target : CollectiveMode.existing,
        category: old.category,
        scope: old.scope,
        catering: old.catering,
        carSpaces: old.carSpaces,
        buses: old.busCapacities?.length,
        busCapacity: old.busCapacities == null || old.busCapacities!.isEmpty ? null : old.busCapacities!.first,
        blocks: [
          HousingBlock(
            floors: old.floors,
            bath: BathSystem.shared,
            rooms: old.rooms.fold<int>(0, (s, x) => s + x.count),
            roomArea: g?.area,
            toilets: old.toilets,
            sinks: old.sinks,
            showers: old.showers,
            kitchens: old.kitchens,
            restArea: old.restArea,
            persons: old.targetPersons,
          ),
        ],
      );
    }
    return CollectiveStudyInput(
      mode: CollectiveMode.from(m['mode'] as String?),
      category: m['category'] == null ? null : HousingCategory.from(m['category'] as String?),
      scope: UrbanScope.from(m['scope'] as String?),
      catering: m['catering'] == true,
      blocks: [for (final b in (m['blocks'] as List? ?? const [])) HousingBlock.fromJson(Map<String, dynamic>.from(b as Map))],
      carSpaces: i('car_spaces'),
      buses: i('buses'),
      busCapacity: i('bus_capacity'),
      city: m['city'] as String? ?? '',
      district: m['district'] as String? ?? '',
      plotNumber: m['plot_number'] as String? ?? '',
      landArea: d('land_area'),
      buildRatio: d('build_ratio'),
      targetTotal: i('target_total'),
    );
  }
}

/// زيادة مطلوبة لرفع الطاقة إلى ما تسمح به غرف النوم.
class Upgrade {
  const Upgrade(this.labelAr, this.add);
  final String labelAr;
  final num add;
}

class BlockResult {
  const BlockResult({
    required this.index,
    required this.persons,
    required this.personsPerRoom,
    required this.bath,
    required this.rooms,
    required this.roomArea,
    required this.floors,
    this.sleepCapacity,
    this.limits = const [],
    this.governing,
    this.partial = false,
    required this.toiletsReq,
    required this.sinksReq,
    required this.showersReq,
    this.toiletsAvail,
    this.sinksAvail,
    this.showersAvail,
    required this.kitchensReq,
    this.kitchensAvail,
    required this.restReq,
    this.restAvail,
    this.builtArea,
    this.upgrades = const [],
    this.floorsGiven = true,
  });
  final int index;
  final int persons; // الطاقة (قائم) أو العدد المحدد
  final int personsPerRoom; // أفراد الغرفة المعتمد في الحساب
  final BathSystem bath;
  final int rooms;
  final double roomArea;
  final int floors;
  final int? sleepCapacity; // ما تسمح به غرف النوم (قائم)
  final List<CapacityLimit> limits;
  final CapacityLimit? governing;
  final bool partial;
  final int toiletsReq, sinksReq, showersReq; // في نظام «غرفة بحمام» = حمام لكل غرفة
  final int? toiletsAvail, sinksAvail, showersAvail; // عقار قائم بدورات مشتركة
  final int kitchensReq;
  final int? kitchensAvail;
  final double restReq;
  final double? restAvail;
  final double? builtArea; // تقديري (عدد محدد)
  final List<Upgrade> upgrades;
  final bool floorsGiven; // عدد محدد: أُدخل عدد الأدوار

  int get roomsPerFloor => floors <= 0 ? rooms : ceilSafe(rooms / floors);
  int get bathrooms => bath == BathSystem.ensuite ? toiletsReq : 0;
}

class CollectiveStudyResult {
  const CollectiveStudyResult({
    required this.mode,
    required this.capacity,
    required this.blocks,
    required this.governing,
    required this.partial,
    required this.shared,
    required this.totalBuilt,
    required this.footprint,
    required this.landNeeded,
    required this.landFits,
    required this.checks,
    required this.ruleCodes,
    required this.errors,
    this.facilities = const [],
    this.unbuiltArea,
    this.category,
    this.recommended,
    this.recommendReason = '',
    this.roomOptions = const [],
    this.suggestedFloors,
    this.maxFloors,
  });

  factory CollectiveStudyResult.failed(CollectiveMode m, List<String> errors, List<String> codes) =>
      CollectiveStudyResult(
        mode: m, capacity: 0, blocks: const [], governing: null, partial: true, shared: const [], totalBuilt: null,
        footprint: null, landNeeded: null, landFits: null, checks: const [], ruleCodes: codes, errors: errors,
      );

  final CollectiveMode mode;
  final int capacity;
  final List<BlockResult> blocks;
  final String? governing; // ما يحد الطاقة الإجمالية (قائم)
  final bool partial;
  final List<Requirement> shared; // الأسرّة والخزائن والمواقف والحافلات…
  final double? totalBuilt; // تقديري (عدد محدد)
  final double? footprint; // مسطح الدور الأرضي لكل المباني (تقديري)
  final double? landNeeded; // أقل مساحة أرض بنسبة البناء المدخلة
  final bool? landFits;
  final List<CalcCheck> checks;
  final List<String> ruleCodes;
  final List<String> errors;
  final List<String> facilities; // مرافق وخدمات أساسية مطلوبة
  final double? unbuiltArea; // الفراغات غير المبنية
  final HousingCategory? category; // الفئة المستخدمة في الحساب
  final HousingCategory? recommended; // الأنسب للعدد المحدد
  final String recommendReason;
  final List<RoomOption> roomOptions; // خيارات أفراد الغرفة للعدد المحدد
  final int? suggestedFloors; // أقل عدد أدوار على الأرض المدخلة (حين لم يُدخل)
  final int? maxFloors; // أقصى أدوار المبنى السكني (ارتفاع 23 م)
  int get minRooms => roomOptions.isEmpty ? 0 : roomOptions.first.rooms;

  bool get ok => errors.isEmpty;
  int get rooms => blocks.fold(0, (s, b) => s + b.rooms);
  int get toilets => blocks.fold(0, (s, b) => s + b.toiletsReq);
  int get kitchens => blocks.fold(0, (s, b) => s + b.kitchensReq);
  double get rest => blocks.fold(0.0, (s, b) => s + b.restReq);

  Map<String, dynamic> toJson() => {
        'mode': mode.db,
        'capacity': capacity,
        'governing': governing,
        'partial': partial,
        'blocks': [
          for (final b in blocks)
            {
              'persons': b.persons,
              'per_room': b.personsPerRoom,
              'bath': b.bath.db,
              'rooms': b.rooms,
              'toilets': b.toiletsReq,
              'kitchens': b.kitchensReq,
              'rest': b.restReq,
              'built': b.builtArea,
            },
        ],
        'shared': [for (final q in shared) {'label': q.labelAr, 'required': q.required, 'available': q.available}],
        'total_built': totalBuilt,
        'land_needed': landNeeded,
        'facilities': facilities,
      };
}

CollectiveStudyResult calculateCollectiveStudy(CollectiveStudyInput i, RuleSet r) {
  final errors = <String>[];
  final target = i.mode == CollectiveMode.target;
  final maxRoom = r.v(RuleCodes.chMaxPerRoom).round();
  final perPerson = r.v(RuleCodes.chSleepArea);

  // عدد محدد: الفئة الأنسب، وتوزيع العدد على المباني
  HousingCategory? recommended;
  var reason = '';
  var category = i.category;
  var blocksIn = i.blocks;
  final total0 = i.targetTotal ?? 0;
  if (target) {
    final capB = r.v(RuleCodes.chCapBuilding).round();
    final capC = r.v(RuleCodes.chCapCompound).round();
    if (total0 <= 0) errors.add('أدخل عدد الأفراد');
    if (total0 > capC) errors.add('العدد يتجاوز الحد الأقصى للمجمع السكني (10,000 فرد)؛ قسّمه على أكثر من مجمع');
    if (total0 <= capB) {
      recommended = HousingCategory.building;
      reason = 'العدد لا يتجاوز {0} فرد، فيكفيه مبنى سكني واحد';
    } else {
      recommended = HousingCategory.compound;
      reason = 'العدد يتجاوز {0} فرد (الحد الأقصى للمبنى السكني)، فيلزمه مجمع سكني';
    }
    category ??= recommended;
    if (category == HousingCategory.building && total0 > capB) {
      errors.add('العدد يتجاوز الحد الأقصى للمبنى السكني (500 فرد)؛ الأنسب مجمع سكني');
    }
    if (blocksIn.isEmpty) blocksIn = const [HousingBlock()];
    if (blocksIn.length == 1) {
      final b = blocksIn.first;
      blocksIn = [
        HousingBlock(
          floors: b.floors,
          personsPerRoom: b.personsPerRoom ?? (b.roomArea == null ? maxRoom : null),
          bath: b.bath ?? BathSystem.shared,
          roomArea: b.roomArea,
          persons: total0,
        ),
      ];
    } else {
      blocksIn = [
        for (final b in blocksIn)
          HousingBlock(
            floors: b.floors,
            personsPerRoom: b.personsPerRoom,
            bath: b.bath ?? BathSystem.shared,
            roomArea: b.roomArea,
            persons: b.persons,
          ),
      ];
      final sum = blocksIn.fold<int>(0, (s, b) => s + (b.persons ?? 0));
      if (total0 > 0 && sum != total0) errors.add('مجموع أفراد المباني لا يساوي العدد المطلوب');
    }
  } else if (category == null) {
    errors.add('اختر الفئة');
  }
  final multi = blocksIn.length > 1;
  if (blocksIn.isEmpty) errors.add('أضف مبنى واحدًا على الأقل');
  if (category == HousingCategory.building && blocksIn.length > 1) {
    errors.add('المبنى السكني مبنى واحد؛ اختر المجمع السكني لأكثر من مبنى');
  }
  final cabinsCat = category == HousingCategory.cabins;
  for (final b in blocksIn) {
    if (!target && !cabinsCat && (b.floors ?? 0) <= 0) errors.add('أدخل عدد أدوار كل مبنى');
    if (b.bath == null) errors.add('اختر نظام دورات المياه لكل مبنى');
    if (multi && (b.personsPerRoom ?? 0) <= 0) errors.add('أدخل عدد الأفراد في الغرفة لكل مبنى');
    if ((b.personsPerRoom ?? 1) > maxRoom) errors.add('أفراد الغرفة لا يزيدون على 10');
    if (i.mode == CollectiveMode.existing) {
      if ((b.rooms ?? 0) <= 0) errors.add('أدخل عدد الغرف لكل مبنى');
      if ((b.roomArea ?? 0) <= 0) errors.add('أدخل مساحة الغرفة لكل مبنى');
    } else {
      if ((b.persons ?? 0) <= 0) errors.add('أدخل عدد الأفراد لكل مبنى');
      final ppr = b.personsPerRoom;
      if (ppr != null && b.roomArea != null && b.roomArea! < ppr * perPerson) {
        errors.add('مساحة الغرفة أقل من 4 م² للفرد');
      }
    }
    for (final v in [b.rooms, b.toilets, b.sinks, b.showers, b.kitchens, b.persons, b.personsPerRoom]) {
      if (v != null && v < 0) errors.add('القيم لا تكون سالبة');
    }
    if ((b.roomArea ?? 0) < 0 || (b.restArea ?? 0) < 0) errors.add('القيم لا تكون سالبة');
  }
  if ((i.landArea ?? 0) < 0 || (i.buildRatio ?? 0) < 0 || (i.buildRatio ?? 0) > 1) {
    errors.add('نسبة البناء بين 1% و100%');
  }

  final cat = category ?? HousingCategory.building;
  final capCode = switch (cat) {
    HousingCategory.building => RuleCodes.chCapBuilding,
    HousingCategory.compound => RuleCodes.chCapCompound,
    HousingCategory.cabins => RuleCodes.chCapCabins,
  };
  final codes = <String>[
    RuleCodes.chSleepArea, RuleCodes.chMaxPerRoom, RuleCodes.chPerSanitary, RuleCodes.chRestArea,
    RuleCodes.chKitchensPerFloor, RuleCodes.chBusShifts, capCode,
  ];
  if (errors.isNotEmpty) return CollectiveStudyResult.failed(i.mode, errors.toSet().toList(), codes);

  final per8 = r.v(RuleCodes.chPerSanitary).round();
  final restPer = r.v(RuleCodes.chRestArea);
  final kitchensPerFloor = r.v(RuleCodes.chKitchensPerFloor).round();
  final cap = capOf(cat, r);
  final noKitchens = i.catering || cat == HousingCategory.cabins;

  final blocks = <BlockResult>[];
  for (var k = 0; k < blocksIn.length; k++) {
    final b = blocksIn[k];
    final floorsGiven = cabinsCat || (b.floors ?? 0) > 0;
    final floors = cabinsCat ? 1 : (b.floors ?? 1);
    final ensuite = b.bath == BathSystem.ensuite;
    final kitchensReq = noKitchens ? 0 : floors * kitchensPerFloor;

    if (i.mode == CollectiveMode.existing) {
      final area = b.roomArea!;
      // طاقة الغرفة: 4 م² للفرد، وبحد أقصى 10، وبعدد الأفراد المحدد إن أُدخل، و8 لحمام الغرفة
      var perRoom = floorSafe(area / perPerson);
      if (perRoom > maxRoom) perRoom = maxRoom;
      if (b.personsPerRoom != null && b.personsPerRoom! < perRoom) perRoom = b.personsPerRoom!;
      if (ensuite && perRoom > per8) perRoom = per8;
      final sleep = b.rooms! * perRoom;
      final limits = <CapacityLimit>[CapacityLimit('غرف النوم', sleep, ruleCode: RuleCodes.chSleepArea)];
      if (!ensuite) {
        int? san(int? n) => n == null ? null : n * per8;
        limits.add(CapacityLimit('المراحيض', san(b.toilets), ruleCode: RuleCodes.chPerSanitary));
        limits.add(CapacityLimit('المغاسل', san(b.sinks), ruleCode: RuleCodes.chPerSanitary));
        limits.add(CapacityLimit('أماكن الاستحمام', san(b.showers), ruleCode: RuleCodes.chPerSanitary));
      }
      limits.add(CapacityLimit('الاستراحة والطعام',
          b.restArea == null ? null : floorSafe(b.restArea! / restPer), ruleCode: RuleCodes.chRestArea));
      CapacityLimit? gov;
      var partial = false;
      for (final l in limits) {
        if (l.capacity == null) {
          partial = true;
        } else if (gov == null || l.capacity! < gov.capacity!) {
          gov = l;
        }
      }
      final n = gov?.capacity ?? 0;
      // ما يلزم لتصل الطاقة إلى ما تسمح به الغرف
      final ups = <Upgrade>[];
      final needSan = ceilSafe(sleep / per8);
      if (!ensuite) {
        for (final (label, have) in [('مراحيض', b.toilets), ('مغاسل', b.sinks), ('أماكن استحمام', b.showers)]) {
          if (have != null && have < needSan) ups.add(Upgrade(label, needSan - have));
        }
      }
      if (b.restArea != null && b.restArea! < sleep * restPer) {
        ups.add(Upgrade('مساحة استراحة (م²)', double.parse((sleep * restPer - b.restArea!).toStringAsFixed(1))));
      }
      blocks.add(BlockResult(
        index: k,
        persons: n,
        personsPerRoom: perRoom,
        bath: b.bath!,
        rooms: b.rooms!,
        roomArea: area,
        floors: floors,
        sleepCapacity: sleep,
        limits: limits,
        governing: gov,
        partial: partial,
        toiletsReq: ensuite ? b.rooms! : ceilSafe(n / per8),
        sinksReq: ensuite ? b.rooms! : ceilSafe(n / per8),
        showersReq: ensuite ? b.rooms! : ceilSafe(n / per8),
        toiletsAvail: ensuite ? null : b.toilets,
        sinksAvail: ensuite ? null : b.sinks,
        showersAvail: ensuite ? null : b.showers,
        kitchensReq: kitchensReq,
        kitchensAvail: b.kitchens,
        restReq: n * restPer,
        restAvail: b.restArea,
        upgrades: ups,
      ));
    } else {
      final n = b.persons!;
      var ppr = b.personsPerRoom;
      if (ppr == null) {
        ppr = b.roomArea == null ? 4 : floorSafe(b.roomArea! / perPerson);
        if (ppr > maxRoom) ppr = maxRoom;
        if (ppr < 1) ppr = 1;
      }
      final roomArea = b.roomArea ?? ppr * perPerson;
      final rooms = ceilSafe(n / ppr);
      final perRoomBaths = ceilSafe(ppr / per8);
      final san = ensuite ? rooms * perRoomBaths : ceilSafe(n / per8);
      final rest = n * restPer;
      final net = rooms * roomArea +
          (ensuite ? san * ensuiteBathArea : san * sharedSetArea) +
          kitchensReq * kitchenArea +
          rest;
      final built = net / (1 - circulationRatio);
      blocks.add(BlockResult(
        index: k,
        persons: n,
        personsPerRoom: ppr,
        bath: b.bath!,
        rooms: rooms,
        roomArea: roomArea,
        floors: floors,
        toiletsReq: san,
        sinksReq: san,
        showersReq: san,
        kitchensReq: kitchensReq,
        restReq: rest,
        builtArea: built,
        floorsGiven: floorsGiven,
      ));
    }
  }

  // الطاقة الإجمالية وحد الفئة
  var total = blocks.fold<int>(0, (s, b) => s + b.persons);
  String? governing;
  final partial = blocks.any((b) => b.partial);
  if (i.mode == CollectiveMode.existing) {
    final govs = {for (final b in blocks) b.governing?.labelAr}..remove(null);
    governing = govs.length == 1 ? govs.first : null;
  }

  // المتطلبات المشتركة من محرك السكن الجماعي (المواقف والحافلات والأسرّة والخزائن…)
  final carCode = carRuleCode(cat, i.scope);
  if (i.mode == CollectiveMode.existing) {
    if (carCode != null && i.carSpaces != null) {
      final byCars = floorSafe(i.carSpaces! * r.v(carCode));
      if (byCars < total) {
        total = byCars;
        governing = 'مواقف السيارات';
      }
    }
    if (i.buses != null && i.busCapacity != null) {
      final byBus = floorSafe(i.buses! * i.busCapacity! * r.v(RuleCodes.chBusShifts));
      if (byBus < total) {
        total = byBus;
        governing = 'الحافلات';
      }
    }
  }
  if (total > cap) {
    total = cap;
    governing = 'حد التصنيف';
  }
  final n = total;
  final floorsMax = blocks.map((b) => b.floors).reduce((a, b) => a > b ? a : b);

  // الأرض: مسطح الأرضي (تقديري في العدد المحدد، وبنسبة البناء في العقار القائم) والفراغات غير المبنية
  double? totalBuilt, footprint, landNeeded, unbuilt;
  bool? landFits;
  final ratio = i.buildRatio;
  final land = i.landArea;
  int? suggestedFloors;
  int? maxFloors;
  if (i.mode == CollectiveMode.target && cat == HousingCategory.building) {
    maxFloors = (r.v(RuleCodes.chMaxHeight) / storeyHeight).floor();
  }
  if (i.mode == CollectiveMode.target &&
      blocks.length == 1 &&
      !blocks.first.floorsGiven &&
      cat != HousingCategory.cabins &&
      land != null && land > 0 && ratio != null && ratio > 0) {
    // أقل عدد أدوار يتسع له المسطح على هذه الأرض (المطابخ تزيد بعدد الأدوار)
    final b = blocks.first;
    final avail = land * ratio;
    var f = 1;
    var built = b.builtArea ?? 0;
    for (var pass = 0; pass < 3; pass++) {
      final kitchens = noKitchens ? 0 : f * kitchensPerFloor;
      built = (b.builtArea ?? 0) + (kitchens - b.kitchensReq) * kitchenArea / (1 - circulationRatio);
      final need = ceilSafe(built / avail);
      if (need <= f) break;
      f = need;
    }
    if (maxFloors != null && f > maxFloors) f = maxFloors;
    suggestedFloors = f;
    final kitchens = noKitchens ? 0 : f * kitchensPerFloor;
    blocks[0] = BlockResult(
      index: b.index, persons: b.persons, personsPerRoom: b.personsPerRoom, bath: b.bath, rooms: b.rooms,
      roomArea: b.roomArea, floors: f, toiletsReq: b.toiletsReq, sinksReq: b.sinksReq, showersReq: b.showersReq,
      kitchensReq: kitchens, restReq: b.restReq,
      builtArea: (b.builtArea ?? 0) + (kitchens - b.kitchensReq) * kitchenArea / (1 - circulationRatio),
      floorsGiven: true,
    );
  }
  if (i.mode == CollectiveMode.target) {
    totalBuilt = blocks.fold<double>(0, (s, b) => s + (b.builtArea ?? 0));
    footprint = blocks.every((b) => b.floorsGiven)
        ? blocks.fold<double>(0, (s, b) => s + (b.builtArea ?? 0) / b.floors)
        : null;
    if (footprint != null && ratio != null && ratio > 0) {
      landNeeded = footprint / ratio;
      if (land != null && land > 0) landFits = land + 1e-6 >= landNeeded;
    }
  } else if (land != null && land > 0 && ratio != null && ratio > 0) {
    footprint = land * ratio;
  }
  if (land != null && land > 0 && footprint != null) {
    unbuilt = land - footprint;
    if (unbuilt < 0) unbuilt = 0;
  }
  final housingArea = blocks.fold<double>(0, (s, b) => s + b.rooms * b.roomArea);

  // المتطلبات المشتركة من محرك السكن الجماعي (المواقف والحافلات والأسرّة والخزائن والمساحات المفتوحة والأشجار)
  final engine = calculateCollective(
    CollectiveInput(
      category: cat,
      scope: i.scope,
      targetPersons: n,
      floors: floorsMax,
      buildings: blocks.length,
      catering: i.catering,
      carSpaces: i.mode == CollectiveMode.existing ? i.carSpaces : null,
      busCapacities: i.mode == CollectiveMode.existing && i.buses != null && i.busCapacity != null
          ? List.filled(i.buses!, i.busCapacity!)
          : null,
      plannedBusCapacity: i.busCapacity ?? 50,
      housingArea: cat == HousingCategory.cabins ? housingArea : null,
      siteArea: land != null && land > 0 ? land : null,
      unbuiltArea: unbuilt,
    ),
    r,
  );
  const dropped = {
    'مساحة النوم', 'غرف النوم (حد أدنى)', 'مراحيض', 'مغاسل', 'أماكن استحمام', 'مساحة الاستراحة والطعام',
    'مطابخ ({0} لكل دور)',
  };
  final shared = [for (final q in engine.requirements) if (!dropped.contains(q.labelAr)) q];
  final checks = [
    for (final c in engine.checks)
      if (!c.labelAr.endsWith(': عجز {1}')) c,
  ];
  for (final b in blocks) {
    if (b.kitchensAvail != null && b.kitchensAvail! < b.kitchensReq) {
      checks.add(CalcCheck('المبنى {0}: المطابخ أقل من المطلوب ({1})', CheckStatus.unmet,
          args: [b.index + 1, b.kitchensReq], ruleCode: RuleCodes.chKitchensPerFloor));
    }
  }
  codes.addAll(engine.ruleCodes.where((c) => !codes.contains(c)));
  if (cat == HousingCategory.building) {
    final h = blocks.map((b) => b.floors).reduce((a, b) => a > b ? a : b) * storeyHeight;
    checks.add(CalcCheck('ارتفاع المبنى السكني لا يتجاوز {0} م', h <= r.v(RuleCodes.chMaxHeight) ? CheckStatus.met : CheckStatus.unmet,
        args: [r.v(RuleCodes.chMaxHeight).round()], detailAr: 'بتقدير {0} م للدور', detailArgs: [storeyHeight],
        ruleCode: RuleCodes.chMaxHeight));
  }

  // المرافق والخدمات الأساسية (جدول 1 ص13، والفصل السادس)
  final facilities = <String>[
    'مشرف سعودي متفرغ مسؤول عن السكن',
    if (cat == HousingCategory.cabins || i.catering) 'مطبخ مركزي أو خدمة إعاشة',
    'غرفة عزل صحي مجهزة',
    'غرفة لغسيل الملابس أو خدمة غسيل',
    'التكييف والتدفئة في غرف النوم',
    'مياه شرب صحية وشبكة لتصريف المياه',
    'خدمة النظافة والصيانة ومكافحة الحشرات',
    if (cat == HousingCategory.compound) 'مصلى',
    if (cat == HousingCategory.cabins) 'مكان مناسب للصلاة إن لم يوجد مسجد قريب',
    if (cat != HousingCategory.building && n > r.v(RuleCodes.chFirstAidOver)) 'غرفة إسعافات بها ممرض',
    if (cat != HousingCategory.building && n > r.v(RuleCodes.chClinicOver)) 'عيادة طبية بها طبيب وممرض',
    if (floorsMax > r.v(RuleCodes.chChuteAboveFloors)) 'مرمى نفايات في كل دور',
    if (n >= r.v(RuleCodes.chLicenseMin)) 'ترخيص تشغيلي للسكن الجماعي',
  ];

  final options = <RoomOption>[];
  if (target) {
    final ensuite = blocks.isNotEmpty && blocks.every((b) => b.bath == BathSystem.ensuite);
    for (final ppr in const [10, 8, 6, 4, 2, 1]) {
      if (ppr > maxRoom) continue;
      final rooms = ceilSafe(n / ppr);
      options.add(RoomOption(ppr, rooms, ppr * perPerson,
          ensuite ? rooms * ceilSafe(ppr / per8) : ceilSafe(n / per8), ensuite: ensuite));
    }
  }

  return CollectiveStudyResult(
    mode: i.mode,
    capacity: n,
    blocks: blocks,
    governing: governing,
    partial: partial,
    shared: shared,
    totalBuilt: totalBuilt,
    footprint: footprint,
    landNeeded: landNeeded,
    landFits: landFits,
    checks: checks,
    ruleCodes: codes,
    errors: const [],
    facilities: facilities,
    unbuiltArea: unbuilt,
    category: cat,
    recommended: recommended,
    recommendReason: reason,
    roomOptions: options,
    suggestedFloors: suggestedFloors,
    maxFloors: maxFloors,
  );
}

/// خيار لعدد أفراد الغرفة: الغرف المطلوبة ومساحتها ودورات المياه.
class RoomOption {
  const RoomOption(this.personsPerRoom, this.rooms, this.roomArea, this.bathrooms, {this.ensuite = false});
  final int personsPerRoom;
  final int rooms;
  final double roomArea; // أقل مساحة للغرفة
  final int bathrooms; // دورات المياه (مشتركة: لكل 8 أفراد، أو حمام لكل غرفة)
  final bool ensuite;
  double get sleepArea => rooms * roomArea;
}

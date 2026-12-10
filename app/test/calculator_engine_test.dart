// اختبارات القبول من وثيقة متطلبات الحاسبة العقارية (القسم 07).
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/features/calculator/engine/collective_engine.dart';
import 'package:personal_assistant/features/calculator/engine/rules.dart';
import 'package:personal_assistant/features/calculator/engine/units_engine.dart';

void main() {
  final rules = RuleSet.defaults();

  List<FloorInput> example01() => const [
        FloorInput(name: 'أرضي', kind: FloorKind.ground, ratio: 0.65), // 390
        FloorInput(name: 'متكرر 1', kind: FloorKind.typical, ratio: 0.75), // 450
        FloorInput(name: 'متكرر 2', kind: FloorKind.typical, ratio: 0.75),
        FloorInput(name: 'متكرر 3', kind: FloorKind.typical, ratio: 0.75),
        FloorInput(name: 'ملحق', kind: FloorKind.annex, ratio: 0.70), // 315
      ];

  group('الوحدات السكنية', () {
    test('اختبار 01: 2055 م²، 22 وحدة قبل المواقف، 13 وحدة عند 20 موقفًا', () {
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.apartments, landArea: 600, floors: example01(), unitArea: 70),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.grossArea, closeTo(2055, 1e-6));
      expect([for (final f in r.floors) f.units], [4, 5, 5, 5, 3]);
      expect(r.unitsByArea, 22);
      expect(r.parkingRequired, 33);
      expect(r.limit, UnitsLimit.area);

      final p = calculateUnits(
        UnitsInput(kind: BuildingKind.apartments, landArea: 600, floors: example01(), unitArea: 70, availableParking: 20),
        rules,
      );
      expect(p.units, 13);
      expect(p.limit, UnitsLimit.parking);
      expect(p.parkingDeficit, 13); // 33 - 20
    });

    test('بواقي الأدوار لا تُجمع كوحدة إضافية', () {
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.apartments, landArea: 600, floors: example01(), unitArea: 70),
        rules,
      );
      // مجموع الصافي 1746.75 ÷ 70 = 24.9 لو جُمعت البواقي
      expect(r.netArea / 70, greaterThan(24));
      expect(r.unitsByArea, 22);
    });

    test('اختبار 02: المساحة داخل الارتدادات 300 والنسبة تسمح بـ390 ← 300', () {
      final r = calculateUnits(
        const UnitsInput(
          kind: BuildingKind.apartments,
          landArea: 600,
          floors: [FloorInput(name: 'أرضي', kind: FloorKind.ground, ratio: 0.65, setbackArea: 300)],
          unitArea: 70,
        ),
        rules,
      );
      expect(r.floors.single.allowedArea, 300);
      expect(r.floors.single.limitedBySetback, isTrue);
    });

    test('بدون شكل الأرض تظهر النتيجة تقديرية', () {
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.apartments, landArea: 600, floors: example01(), unitArea: 70),
        rules,
      );
      expect(r.estimated, isTrue);
    });

    test('اختبار 07: القيم السالبة والقسمة على صفر', () {
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.apartments, landArea: -1, floors: example01(), unitArea: 0),
        rules,
      );
      expect(r.ok, isFalse);
      expect(r.units, 0);
    });

    test('الفيلا: واجهة أقل من 12 م = وحدة واحدة', () {
      final floors = UnitsInput.quickFloors(BuildingKind.villa, rules);
      final narrow = calculateUnits(
        UnitsInput(kind: BuildingKind.villa, landArea: 400, floors: floors, unitArea: 1, frontage: 11),
        rules,
      );
      expect(narrow.units, 1);
      expect(narrow.parkingRequired, 1);
      final wide = calculateUnits(
        UnitsInput(kind: BuildingKind.villa, landArea: 400, floors: floors, unitArea: 1, frontage: 15),
        rules,
      );
      expect(wide.units, 3);
      expect(wide.parkingRequired, 3);
    });

    test('القواعد قيد المراجعة تمنع إعلان النتيجة نهائية', () {
      final floors = [
        for (final f in example01())
          FloorInput(name: f.name, kind: f.kind, ratio: f.ratio, setbackArea: 10000),
      ];
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.apartments, landArea: 600, floors: floors, unitArea: 70),
        rules,
      );
      expect(r.estimated, isTrue); // قواعد العمائر «قيد المراجعة»
      final approved = RuleSet([for (final x in defaultRules) x.copyWith(status: RuleStatus.approved)]);
      expect(calculateUnits(
        UnitsInput(kind: BuildingKind.apartments, landArea: 600, floors: floors, unitArea: 70),
        approved,
      ).estimated, isFalse);
    });

    test('الإدخال يُحفظ ويُستعاد', () {
      final i = UnitsInput(kind: BuildingKind.apartments, landArea: 600, floors: example01(), unitArea: 70, availableParking: 20);
      final back = UnitsInput.fromJson(i.toJson());
      expect(calculateUnits(back, rules).units, 13);
    });
  });

  group('السكن الجماعي', () {
    test('اختبار 03: غرف 12 و24 و50 م² ← 3 + 6 + 10 = 19', () {
      expect(sleepCapacityOfRoom(12, rules), 3);
      expect(sleepCapacityOfRoom(24, rules), 6);
      expect(sleepCapacityOfRoom(50, rules), 10);
      expect(sleepCapacityOfRoom(3.9, rules), 0);
      final r = calculateCollective(
        const CollectiveInput(
          category: HousingCategory.building,
          rooms: [RoomGroup(1, 12), RoomGroup(1, 24), RoomGroup(1, 50)],
        ),
        rules,
      );
      expect(r.limits.first.capacity, 19);
      expect(r.partial, isTrue); // بقية القيود مجهولة
    });

    test('اختبار 04: 300 فرد داخل النطاق وحافلة 50', () {
      final r = calculateCollective(
        const CollectiveInput(category: HousingCategory.building, targetPersons: 300, plannedBusCapacity: 50),
        rules,
      );
      num req(String label) => r.requirements.firstWhere((q) => q.labelAr.startsWith(label)).required;
      expect(req('مساحة النوم'), 1200);
      expect(req('غرف النوم'), 30);
      expect(req('مراحيض'), 38);
      expect(req('مغاسل'), 38);
      expect(req('أماكن استحمام'), 38);
      expect(req('مساحة الاستراحة'), closeTo(210, 1e-9));
      expect(req('مواقف سيارات'), 8);
      expect(req('حافلات'), 3);
    });

    test('اختبار 05: الحافلات تحكم الطاقة عند 200', () {
      final r = calculateCollective(
        const CollectiveInput(
          category: HousingCategory.building,
          rooms: [RoomGroup(50, 40)], // 500
          toilets: 35, // 280
          sinks: 100,
          showers: 100,
          restArea: 180, // 257
          beds: 500,
          lockers: 500,
          carSpaces: 20, // 800
          busCapacities: [50, 50], // 200
        ),
        rules,
      );
      final cap = {for (final l in r.limits) l.labelAr: l.capacity};
      expect(cap['المراحيض'], 280);
      expect(cap['الاستراحة والطعام'], 257);
      expect(cap['الحافلات'], 200);
      expect(r.capacity, 200);
      expect(r.governing?.labelAr, 'الحافلات');
      expect(r.partial, isFalse);
    });

    test('اختبار 06: حدود المواقف والحافلات', () {
      num cars(int n) => calculateCollective(
              CollectiveInput(category: HousingCategory.building, targetPersons: n), rules)
          .requirements
          .firstWhere((q) => q.labelAr == 'مواقف سيارات')
          .required;
      num buses(int n) => calculateCollective(
              CollectiveInput(category: HousingCategory.building, targetPersons: n, plannedBusCapacity: 50), rules)
          .requirements
          .firstWhere((q) => q.labelAr.startsWith('حافلات'))
          .required;
      expect(cars(40), 1);
      expect(cars(41), 2);
      expect(buses(100), 1);
      expect(buses(101), 2);
    });

    test('جدول مواقف ذوي الإعاقة (ص22)', () {
      expect(accessibleSpaces(0), 0);
      expect(accessibleSpaces(25), 1);
      expect(accessibleSpaces(26), 2);
      expect(accessibleSpaces(75), 3);
      expect(accessibleSpaces(100), 4);
      expect(accessibleSpaces(150), 5);
      expect(accessibleSpaces(200), 6);
      expect(accessibleSpaces(300), 7);
      expect(accessibleSpaces(400), 8);
      expect(accessibleSpaces(500), 9);
      expect(accessibleSpaces(501), 11);
      expect(accessibleSpaces(1000), 20);
      expect(accessibleSpaces(1500), 15);
    });

    test('اختبار 06ب: الترخيص ومرمى النفايات والمطابخ ومواقف خارج النطاق', () {
      CalcCheck check(CollectiveResult r, String start) => r.checks.firstWhere((c) => c.labelAr.startsWith(start));
      final r19 = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: 19), rules);
      final r20 = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: 20), rules);
      expect(check(r19, 'لا يلزم ترخيص').status, CheckStatus.notApplicable);
      expect(check(r20, 'يلزم ترخيص').status, CheckStatus.unverified);

      final f5 = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: 100, floors: 5), rules);
      final f4 = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: 100, floors: 4), rules);
      expect(check(f5, 'مرمى نفايات').status, CheckStatus.unverified);
      expect(check(f4, 'مرمى نفايات').status, CheckStatus.notApplicable);

      final k3 = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: 100, floors: 3), rules);
      expect(k3.requirements.firstWhere((q) => q.labelAr.startsWith('مطابخ')).required, 6);
      final cat = calculateCollective(
          const CollectiveInput(category: HousingCategory.building, targetPersons: 100, floors: 3, catering: true), rules);
      expect(cat.requirements.any((q) => q.labelAr.startsWith('مطابخ')), isFalse);

      num cars(CollectiveInput i) =>
          calculateCollective(i, rules).requirements.firstWhere((q) => q.labelAr == 'مواقف سيارات').required;
      expect(cars(const CollectiveInput(category: HousingCategory.compound, scope: UrbanScope.outside, targetPersons: 1000)), 10);
      expect(cars(const CollectiveInput(category: HousingCategory.building, scope: UrbanScope.outside, targetPersons: 150)), 2);
    });

    test('اختبار 07: تجاوز حد التصنيف والقيم السالبة والصفر', () {
      final over = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: 501), rules);
      expect(over.checks.first.status, CheckStatus.unmet);
      final neg = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: -1), rules);
      expect(neg.ok, isFalse);
      final zero = calculateCollective(const CollectiveInput(category: HousingCategory.building, targetPersons: 0), rules);
      expect(zero.ok, isTrue);
      expect(zero.requirements.firstWhere((q) => q.labelAr.startsWith('حافلات')).required, 0);
    });

    test('الكبائن: المواقف حسب مساحة السكن', () {
      final r = calculateCollective(
        const CollectiveInput(category: HousingCategory.cabins, targetPersons: 200, housingArea: 3000),
        rules,
      );
      expect(r.requirements.firstWhere((q) => q.labelAr.startsWith('مواقف سيارات')).required, 10);
    });

    test('الإدخال يُحفظ ويُستعاد', () {
      const i = CollectiveInput(category: HousingCategory.compound, scope: UrbanScope.outside, rooms: [RoomGroup(10, 16)], busCapacities: [30]);
      final back = CollectiveInput.fromJson(i.toJson());
      expect(back.category, HousingCategory.compound);
      expect(back.scope, UrbanScope.outside);
      expect(back.rooms.single.area, 16);
      expect(back.busCapacities, [30]);
    });
  });
}

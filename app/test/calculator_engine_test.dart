// اختبارات القبول من وثيقة متطلبات الحاسبة العقارية (القسم 07).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:personal_assistant/features/calculator/calc_report.dart';
import 'package:personal_assistant/features/calculator/calc_widgets.dart';
import 'package:personal_assistant/features/calculator/calculator_repository.dart';
import 'package:personal_assistant/features/calculator/engine/collective_blocks.dart';
import 'package:personal_assistant/features/calculator/engine/collective_engine.dart';
import 'package:personal_assistant/features/calculator/engine/polygon.dart';
import 'package:personal_assistant/features/calculator/engine/rules.dart';
import 'package:personal_assistant/features/calculator/engine/units_engine.dart';

void main() {
  final rules = RuleSet.defaults();

  const street = BoundaryKind.street;
  const neighbor = BoundaryKind.neighbor;
  // أرض 20 × 30 على شارع 20 م من جهة واحدة
  const sides = [
    Boundary(kind: street, length: 20, streetWidth: 20),
    Boundary(kind: neighbor, length: 30),
    Boundary(kind: neighbor, length: 20),
    Boundary(kind: neighbor, length: 30),
  ];
  UnitsInput res({double ratio = 0.6, int floors = 4, bool annex = true, int basement = 0}) => UnitsInput(
        use: LandUse.residential, city: 'الجبيل', district: 'الفيحاء', street: 'شارع 12', plotNumber: '125',
        landArea: 600, boundaries: sides, buildRatio: ratio, floors: floors, residentialUnitArea: 70,
        annex: annex, basementFloors: basement,
      );

  group('الوحدات', () {
    test('سكني: الارتدادات والمسطحات والوحدات والعجز دون تنقيص الوحدات', () {
      final r = calculateUnits(res(), rules);
      expect(r.ok, isTrue);
      expect([for (final s in r.setbacks) s.setback], [4, 2, 2, 2]); // خمس عرض الشارع
      expect(r.shape, 'مستطيل');
      expect(r.buildableArea, closeTo(384, 1e-6)); // 16 × 24
      expect(r.floors.first.area, closeTo(360, 1e-6)); // 60% من مساحة الأرض
      expect(r.openArea, closeTo(240, 1e-6));
      expect(r.internalSpaces, 0); // (384 − 360) ÷ 30
      expect([for (final f in r.floors) f.units], [4, 4, 4, 4, 2]);
      expect(r.floors.last.area, closeTo(216, 1e-6)); // الملحق (50% + 10%) × 360
      expect(r.residentialUnits, 18);
      expect(r.parkingRequired, 18); // موقف لكل وحدة
      expect(r.setbacks.first.parking, 8); // 20 ÷ 2.5
      expect(r.parkingAvailable, 8);
      expect(r.parkingDeficit, 10);
      expect(r.basementFloorsToCover, 1); // 20 موقفًا لكل دور قبو
      final b = calculateUnits(res(basement: 1), rules);
      expect(b.residentialUnits, 18); // المواقف لا تُنقص الوحدات
      expect(b.parkingAvailable, 28);
      expect(b.parkingDeficit, 0);
      expect(b.basementFloorsToCover, isNull);
      expect(r.totalArea, closeTo(360 * 4 + 216, 1e-6));
    });

    test('مواقف الارتداد العمودية حسب طول الضلع المقابل للشارع', () {
      const b = Boundary(kind: street, length: 20, streetWidth: 30);
      expect(autoSetback(b, rules), 6);
      expect(streetParking(b, 6, rules), 8); // 20 ÷ 2.5
      expect(streetParking(const Boundary(kind: neighbor, length: 20), 6, rules), 0);
      expect(streetParking(b, 3, rules), 8); // الارتداد 3 م يكفي للمواقف
      expect(streetParking(b, 2, rules), 0);
      expect(setbackBasis(const Boundary(kind: street, length: 20, streetWidth: 40), rules).$1, contains('الحد الأقصى'));
      expect(setbackBasis(const Boundary(kind: street, length: 20, streetWidth: 10), rules).$1, contains('الحد الأدنى'));
    });

    test('نسبة البناء تحكم المسطح، والمساحة الفارغة داخل الارتدادات مواقف داخلية', () {
      final r = calculateUnits(res(ratio: 1), rules);
      expect(r.floors.first.area, closeTo(600, 1e-6));
      expect(r.checks.any((c) => c.labelAr == 'مسطح البناء أكبر من المساحة داخل الارتدادات'), isTrue);
      final half = calculateUnits(res(ratio: 0.4), rules);
      expect(half.internalSpaces, 4); // (384 − 240) ÷ 30
    });

    test('الارتداد الآلي بين الحد الأدنى والأقصى، والمدخل يتقدم', () {
      expect(autoSetback(const Boundary(kind: street, length: 1, streetWidth: 40), rules), 6);
      expect(autoSetback(const Boundary(kind: street, length: 1, streetWidth: 10), rules), 3);
      expect(autoSetback(const Boundary(kind: BoundaryKind.park, length: 1), rules), 3);
      final r = calculateUnits(
        UnitsInput(
          use: LandUse.residential, landArea: 600, buildRatio: 1, floors: 1, residentialUnitArea: 70,
          boundaries: const [
            Boundary(kind: street, length: 20, streetWidth: 20, setback: 0),
            Boundary(kind: neighbor, length: 30, setback: 0),
            Boundary(kind: neighbor, length: 20, setback: 0),
            Boundary(kind: neighbor, length: 30, setback: 0),
          ],
        ),
        rules,
      );
      expect(r.buildableArea, 600);
      expect(r.setbacks.every((s) => s.manual), isTrue);
    });

    test('سكني تجاري: محلات وميزانين ومكاتب اختيارية', () {
      UnitsInput mixed({double? office}) => UnitsInput(
            use: LandUse.mixed, landArea: 600, boundaries: sides, buildRatio: 0.6, floors: 4,
            residentialUnitArea: 70, shopArea: 40, officeArea: office, mezzanine: true,
          );
      final r = calculateUnits(mixed(), rules);
      expect(r.ok, isTrue);
      expect(r.floors.first.use, SpaceUse.shops);
      expect(r.unitCounts[SpaceUse.shops], 9); // 360 ÷ 40 بلا خصم خدمات
      expect(r.mezzanineArea, closeTo(120, 1e-6));
      expect(r.residentialUnits, 12);
      expect(r.parkingLines.map((l) => l.required), [12, 11]); // سكني ثم تجاري (480 ÷ 45)
      expect(r.parkingLines[1].basis, contains('ميزانين'));
      expect(r.parkingLines[1].basisArgs, ['360', '120', '45', 11, 9]);
      expect(r.parkingRequired, 23);
      final o = calculateUnits(mixed(office: 100), rules);
      expect(o.floors[1].use, SpaceUse.offices);
      expect(o.unitCounts[SpaceUse.offices], 3);
      expect(o.residentialUnits, 8);
      expect(o.parkingRequired, 8 + 11 + 8);
    });

    test('تجاري بأرضي مواقف: الأدوار العلوية مكاتب', () {
      final r = calculateUnits(
        const UnitsInput(
          use: LandUse.commercial, landArea: 600, boundaries: sides, buildRatio: 0.6, floors: 3,
          officeArea: 80, groundParking: true,
        ),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.floors.first.use, SpaceUse.parking);
      expect(r.groundSpaces, 12); // 360 ÷ 30
      expect(r.unitCounts[SpaceUse.offices], 6);
      expect(r.parkingRequired, 16); // 720 ÷ 45
      expect(r.parkingDeficit, 0); // 12 في الأرضي و8 في الارتداد
    });

    test('صناعي: بلا خيارات إضافية ولا حساب مواقف', () {
      final r = calculateUnits(
        const UnitsInput(
          use: LandUse.industrial, landArea: 600, boundaries: sides, buildRatio: 0.6, floors: 1,
          industrialUnitArea: 200, annex: true, basementFloors: 2,
        ),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.floors.length, 1);
      expect(r.unitCounts[SpaceUse.industrial], 1);
      expect(r.parkingLines.single.required, isNull);
      expect(r.parkingAvailable, 8);
    });

    test('المدخلات الناقصة والقيم الخاطئة', () {
      final r = calculateUnits(
        const UnitsInput(use: null, landArea: -1, buildRatio: 1.5, floors: 0, residentialUnitArea: 0),
        rules,
      );
      expect(r.ok, isFalse);
      expect(r.errors, contains('اختر نوع الاستخدام'));
      expect(r.errors, contains('نسبة البناء بين 1% و100%'));
      final noWidth = calculateUnits(
        UnitsInput(
          use: LandUse.residential, landArea: 600, buildRatio: 0.6, floors: 2, residentialUnitArea: 70,
          boundaries: [const Boundary(kind: street, length: 20), ...sides.skip(1)],
        ),
        rules,
      );
      expect(noWidth.errors, contains('أدخل عرض كل شارع'));
    });

    test('شكل غير منتظم ومساحة لا تطابق الأطوال', () {
      final r = calculateUnits(
        UnitsInput(
          use: LandUse.residential, landArea: 500, buildRatio: 0.6, floors: 1, residentialUnitArea: 70,
          boundaries: sides,
        ),
        rules,
      );
      expect(r.checks.any((c) => c.labelAr == 'مساحة الأرض لا تطابق أطوال الأضلاع'), isTrue);
      final t = calculateUnits(
        UnitsInput(
          use: LandUse.residential, landArea: 600, buildRatio: 0.6, floors: 1, residentialUnitArea: 70,
          boundaries: const [
            Boundary(kind: street, length: 20, streetWidth: 20),
            Boundary(kind: neighbor, length: 30),
            Boundary(kind: neighbor, length: 26),
            Boundary(kind: neighbor, length: 31),
          ],
        ),
        rules,
      );
      expect(t.shape, 'رباعي غير منتظم');
      expect(t.estimated, isTrue);
    });

    test('نسبة الملحق المدخلة والاتجاه يُحفظان', () {
      final i = UnitsInput(
        use: LandUse.residential, landArea: 600, buildRatio: 0.6, floors: 2, residentialUnitArea: 70,
        annex: true, annexRatio: 0.5,
        boundaries: [
          for (final b in sides) Boundary(kind: b.kind, length: b.length, streetWidth: b.streetWidth, direction: Direction.north),
        ],
      );
      final r = calculateUnits(i, rules);
      expect(r.floors.last.area, closeTo(180, 1e-6));
      final back = UnitsInput.fromJson(i.toJson());
      expect(back.annexRatio, 0.5);
      expect(back.boundaries.first.direction, Direction.north);
    });

    test('الأضلاع بأي ترتيب تُرتب بالاتجاه: أرض زاوية 20 × 24', () {
      const d = Direction.values;
      final r = calculateUnits(
        UnitsInput(
          use: LandUse.residential, landArea: 480, buildRatio: 0.6, floors: 2, residentialUnitArea: 85,
          boundaries: [
            Boundary(kind: street, length: 20, streetWidth: 20, direction: d[1]), // شرق
            Boundary(kind: neighbor, length: 24, direction: d[0]), // شمال
            Boundary(kind: street, length: 24, streetWidth: 20, direction: d[2]), // جنوب
            Boundary(kind: neighbor, length: 20, direction: d[3]), // غرب
          ],
        ),
        rules,
      );
      expect(r.shape, 'مستطيل');
      expect(r.buildableArea, closeTo(252, 1e-6)); // (24 − 4 − 2) × (20 − 2 − 4)
      expect(r.estimated, isFalse);
      expect([for (final s in r.setbacks) s.boundary.direction], [d[1], d[0], d[2], d[3]]); // العرض بترتيب الإدخال
    });

    test('قاعدة غير معتمدة تجعل النتيجة تقديرية', () {
      expect(calculateUnits(res(), rules).estimated, isFalse);
      final draft = RuleSet([for (final x in defaultRules) x.copyWith(status: RuleStatus.underReview)]);
      expect(calculateUnits(res(), draft).estimated, isTrue);
    });

    test('الإدخال يُحفظ ويُستعاد، والدراسات السابقة تُقرأ', () {
      final back = UnitsInput.fromJson(res(basement: 1).toJson());
      expect(back.city, 'الجبيل');
      expect(back.plotNumber, '125');
      expect(back.boundaries[0].streetWidth, 20);
      expect(calculateUnits(back, rules).parkingDeficit, 0);
      final old = UnitsInput.fromJson({
        'kind': 'mixed',
        'land_area': 600,
        'unit_area': 70,
        'floors': [
          {'name': 'أرضي', 'kind': 'ground', 'ratio': 0.6},
          {'name': 'متكرر 1', 'kind': 'typical', 'ratio': 0.7},
          {'name': 'ملحق', 'kind': 'annex', 'ratio': 0.6},
        ],
      });
      expect(old.use, LandUse.mixed);
      expect(old.floors, 2);
      expect(old.annex, isTrue);
      expect(old.buildRatio, 0.6);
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

  group('شكل الأرض غير المنتظم', () {
    const rect = [Pt(0, 0), Pt(20, 0), Pt(20, 30), Pt(0, 30)];
    test('مساحة المستطيل وارتداداته: (20−4) × (30−5) = 400', () {
      expect(polygonArea(rect), 600);
      expect(insetArea(rect, const [3, 2, 2, 2]), closeTo(400, 1e-6));
      // الترتيب مع عقارب الساعة يعطي النتيجة نفسها
      final cw = rect.reversed.toList();
      // بعد العكس: الضلع 0 هو العلوي، والأمامي (السفلي) صار الضلع 2
      expect(insetArea(cw, const [2, 2, 3, 2]), closeTo(400, 1e-6));
    });

    test('شبه منحرف', () {
      const trap = [Pt(0, 0), Pt(30, 0), Pt(20, 20), Pt(10, 20)];
      expect(polygonArea(trap), 400);
      final a = insetArea(trap, const [0, 0, 0, 0]);
      expect(a, closeTo(400, 1e-6));
      expect(insetArea(trap, const [3, 2, 2, 2])!, lessThan(400));
    });

    test('الشكل غير المحدّب لا يُحسب آليًا', () {
      const l = [Pt(0, 0), Pt(20, 0), Pt(20, 10), Pt(10, 10), Pt(10, 20), Pt(0, 20)];
      expect(isConvex(l), isFalse);
      expect(polygonArea(l), 300);
      expect(insetArea(l, const [2, 2, 2, 2, 2, 2]), isNull);
    });
  });

  test('تقرير PDF يُنشأ بخطوط عربية مضمّنة', () async {
    pw.Font font(String w) =>
        pw.Font.ttf(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync()));
    final fonts = PdfFonts(font('Regular'), font('Bold'),
        logo: pw.MemoryImage(File('assets/brand/zypro_wordmark.png').readAsBytesSync()));
    const dirs = Direction.values;
    final corner = UnitsInput(
      use: LandUse.mixed, city: 'الجبيل', district: 'الضباب', street: '16', plotNumber: '264', landArea: 480,
      buildRatio: 0.6, floors: 2, residentialUnitArea: 85, shopArea: 30, mezzanine: true, annex: true, annexRatio: 0.5,
      boundaries: [
        Boundary(kind: street, length: 20, streetWidth: 20, direction: dirs[1]),
        Boundary(kind: neighbor, length: 24, direction: dirs[0]),
        Boundary(kind: street, length: 24, streetWidth: 20, direction: dirs[2]),
        Boundary(kind: neighbor, length: 20, direction: dirs[3]),
      ],
    );
    final r = calculateUnits(corner, rules);
    expect(r.unitCounts[SpaceUse.shops], 9); // 288 ÷ 30
    expect(r.streetSpaces, 17); // 8 + 9
    final report = CalcReport(
      title: 'دراسة أرض حي الدانة',
      kindLabel: 'حاسبة الوحدات',
      headline: '${r.residentialUnits} وحدة سكنية',
      governing: 'المواقف: المطلوب ${r.parkingRequired} · المتاح ${r.parkingAvailable}',
      warnings: ['عجز في المواقف: ${r.parkingDeficit} موقفًا.'],
      location: 'الجبيل · الضباب · أرض رقم 264 · سكني تجاري',
      kpis: [
        ReportKpi('وحدات سكنية', '${r.residentialUnits}'),
        ReportKpi('محلات', '${r.unitCounts[SpaceUse.shops]}'),
        ReportKpi('المواقف المطلوبة / المتاحة', '${r.parkingRequired} / ${r.parkingAvailable}'),
        const ReportKpi('عجز المواقف', '3', alert: true),
        const ReportKpi('الفئة الأنسب', 'الفئة (ب) · مجمع سكني'),
        ReportKpi('إجمالي مسطح البناء', '${r.totalArea.round()} م²'),
      ],
      sketch: ReportSketch([
        for (final x in r.setbacks)
          SketchSide(
            direction: x.boundary.direction!.db,
            length: x.boundary.length,
            label: '${x.boundary.kind!.labelAr} · ارتداد ${x.setback} م',
            setback: x.setback,
            street: x.boundary.kind == BoundaryKind.street,
          ),
      ], 'منطقة البناء ${r.buildableArea!.round()} م²'),
      tables: [
        const ReportTable('المدخلات', ['البند', 'القيمة'], pairs: true, [
          ['نوع الاستخدام', 'سكني تجاري'], ['مساحة الأرض', '480 م²'], ['نسبة البناء', '60%'], ['عدد الأدوار', '2'],
          ['مساحة الوحدة السكنية', '85 م²'],
        ]),
        ReportTable('الارتدادات', ['الضلع', 'يحده', 'الطول', 'الارتداد'], [
          for (final s in r.setbacks) ['${s.index + 1}', s.boundary.kind!.labelAr, '${s.boundary.length}', '${s.setback}'],
        ]),
        const ReportTable('المباني', ['المبنى', 'الأفراد', 'الغرف', 'دورات المياه', 'المطابخ', 'الاستراحة'], [
          ['المبنى 1 · 10 أفراد للغرفة · دورات مياه مشتركة', '1200', '120 × 40 م² (12 بالدور)',
              '150 مرحاض · 150 مغسلة · 150 مكان استحمام', '20', '840 م²'],
          ['المبنى 2 · فردان للغرفة · غرفة بحمام', '200', '100 × 8 م² (25 بالدور)', '100 حمام', '8', '140 م²'],
        ]),
        ReportTable('مسطحات البناء والوحدات', ['الدور', 'الاستخدام', 'المسطح', 'الوحدات'], [
          for (final f in r.floors) [fillArgs(f.name, [f.number]), f.use.labelAr, f.area.toStringAsFixed(1), '${f.units}'],
        ]),
      ],
      checks: r.checks,
      studyNumber: 'RC-2026-0001',
      clientName: 'مؤسسة أفنار للعقارات والمقاولات',
      preparedBy: 'المالك',
    );
    final bytes = await buildCalcPdf(report, fonts, now: DateTime(2026, 12, 10));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
    expect(reportFileName(report), 'Zypro-RC-2026-0001.pdf');
    final dump = Platform.environment['CALC_PDF_DUMP'];
    if (dump != null && dump.isNotEmpty) File(dump).writeAsBytesSync(bytes);
  });


  group('السكن الجماعي بالمباني', () {
    test('متطلبات عدد محدد: مبنى 4 أفراد للغرفة بدورات مشتركة ومبنى فردين بغرفة بحمام', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(
          mode: CollectiveMode.target,
          category: HousingCategory.compound,
          targetTotal: 280,
          blocks: [
            HousingBlock(floors: 3, personsPerRoom: 4, bath: BathSystem.shared, persons: 240),
            HousingBlock(floors: 2, personsPerRoom: 2, bath: BathSystem.ensuite, persons: 40),
          ],
          landArea: 5000,
          buildRatio: 0.6,
        ),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.capacity, 280);
      final a = r.blocks[0], b = r.blocks[1];
      expect(a.rooms, 60);
      expect(a.roomArea, 16); // 4 × 4 م²
      expect(a.toiletsReq, 30); // 240 ÷ 8
      expect(a.kitchensReq, 6); // مطبخان لكل دور
      expect(a.restReq, closeTo(168, 1e-6)); // 0.7 × 240
      expect(b.rooms, 20);
      expect(b.toiletsReq, 20); // حمام لكل غرفة
      expect(b.kitchensReq, 4);
      expect(r.toilets, 50);
      expect(r.totalBuilt, greaterThan(0));
      expect(r.landFits, isNotNull);
    });

    test('أفراد الغرفة إلزامي عند أكثر من مبنى', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(
          mode: CollectiveMode.target,
          category: HousingCategory.compound,
          targetTotal: 100,
          blocks: [
            HousingBlock(floors: 2, bath: BathSystem.shared, persons: 50),
            HousingBlock(floors: 2, bath: BathSystem.shared, persons: 50),
          ],
        ),
        rules,
      );
      expect(r.errors, contains('أدخل عدد الأفراد في الغرفة لكل مبنى'));
    });

    test('عقار قائم: الطاقة أقل القيود وما يلزم لرفعها', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(
          mode: CollectiveMode.existing,
          category: HousingCategory.building,
          blocks: [
            HousingBlock(
              floors: 2, bath: BathSystem.shared, rooms: 20, roomArea: 24, toilets: 10, sinks: 12, showers: 12,
              kitchens: 4, restArea: 100,
            ),
          ],
        ),
        rules,
      );
      expect(r.ok, isTrue);
      final b = r.blocks.single;
      expect(b.sleepCapacity, 120); // 20 غرفة × 6
      expect(r.capacity, 80); // المراحيض 10 × 8
      expect(r.governing, 'المراحيض');
      expect(b.upgrades.firstWhere((u) => u.labelAr == 'مراحيض').add, 5); // 15 − 10
    });

    test('عقار قائم بغرفة بحمام: 8 أفراد للغرفة كحد أقصى', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(
          mode: CollectiveMode.existing,
          category: HousingCategory.building,
          catering: true,
          blocks: [HousingBlock(floors: 1, bath: BathSystem.ensuite, rooms: 5, roomArea: 40, restArea: 100)],
        ),
        rules,
      );
      expect(r.blocks.single.personsPerRoom, 8);
      expect(r.capacity, 40);
      expect(r.blocks.single.kitchensReq, 0);
    });

    test('عدد محدد: 300 عامل يكفيهم مبنى سكني بـ30 غرفة كحد أدنى، و800 يلزمهم مجمع', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(mode: CollectiveMode.target, category: null, targetTotal: 300),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.recommended, HousingCategory.building);
      expect(r.category, HousingCategory.building);
      expect(r.minRooms, 30); // 10 أفراد للغرفة
      expect(r.rooms, 30);
      expect(r.blocks.single.roomArea, 40);
      expect(r.toilets, 38); // 300 ÷ 8
      expect(r.roomOptions.map((o) => o.rooms), [30, 38, 50, 75, 150, 300]);
      final big = calculateCollectiveStudy(
        const CollectiveStudyInput(mode: CollectiveMode.target, category: null, targetTotal: 800),
        rules,
      );
      expect(big.recommended, HousingCategory.compound);
      final forced = calculateCollectiveStudy(
        const CollectiveStudyInput(mode: CollectiveMode.target, category: HousingCategory.building, targetTotal: 800),
        rules,
      );
      expect(forced.ok, isFalse);
    });

    test('الأرض في العدد المحدد: أقل عدد أدوار يتسع على الأرض، وكفاية الأرض', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(
            mode: CollectiveMode.target, category: null, targetTotal: 300, landArea: 1000, buildRatio: 0.6),
        rules,
      );
      expect(r.ok, isTrue);
      final f = r.suggestedFloors!;
      expect(f, greaterThan(1));
      expect(r.blocks.single.floors, f);
      expect(r.blocks.single.kitchensReq, f * 2);
      expect(r.footprint! <= 600 + 1e-6, isTrue); // يتسع على 60% من الأرض
      expect(r.landFits, isTrue);
      final small = calculateCollectiveStudy(
        const CollectiveStudyInput(
            mode: CollectiveMode.target, category: null, targetTotal: 450, landArea: 200, buildRatio: 0.6),
        rules,
      );
      expect(small.suggestedFloors, small.maxFloors); // مبنى سكني بحد 23 م
      expect(small.landFits, isFalse);
    });

    test('المبنى السكني مبنى واحد، والمجمع يقبل أكثر', () {
      const blk = HousingBlock(floors: 2, personsPerRoom: 4, bath: BathSystem.shared, persons: 40);
      final one = calculateCollectiveStudy(
        const CollectiveStudyInput(
            mode: CollectiveMode.target, category: HousingCategory.building, targetTotal: 80, blocks: [blk, blk]),
        rules,
      );
      expect(one.errors, contains('المبنى السكني مبنى واحد؛ اختر المجمع السكني لأكثر من مبنى'));
      final many = calculateCollectiveStudy(
        const CollectiveStudyInput(
            mode: CollectiveMode.target, category: HousingCategory.compound, targetTotal: 80, blocks: [blk, blk]),
        rules,
      );
      expect(many.ok, isTrue);
      expect(many.facilities, contains('مصلى'));
    });

    test('الكبائن: بلا أدوار ولا مطابخ أدوار، ومواقفها حسب مساحة السكن', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(
          mode: CollectiveMode.existing,
          category: HousingCategory.cabins,
          blocks: [HousingBlock(personsPerRoom: 4, bath: BathSystem.shared, rooms: 30, roomArea: 16, toilets: 15,
              sinks: 15, showers: 15, restArea: 100)],
        ),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.capacity, 120); // 30 كبينة × 4
      expect(r.blocks.single.kitchensReq, 0);
      expect(r.facilities, contains('مطبخ مركزي أو خدمة إعاشة'));
      expect(r.shared.any((q) => q.labelAr.startsWith('مواقف سيارات (حسب مساحة السكن)')), isTrue);
    });

    test('الأرض: الأشجار والمساحات المفتوحة، وإسعافات فوق 1000 فرد', () {
      final r = calculateCollectiveStudy(
        const CollectiveStudyInput(
          mode: CollectiveMode.target,
          category: HousingCategory.compound,
          targetTotal: 1200,
          blocks: [HousingBlock(floors: 4, personsPerRoom: 4, bath: BathSystem.shared)],
          landArea: 20000,
          buildRatio: 0.5,
        ),
        rules,
      );
      expect(r.unbuiltArea, isNotNull);
      expect(r.shared.any((q) => q.labelAr == 'أشجار'), isTrue);
      expect(r.shared.any((q) => q.labelAr == 'مساحات مفتوحة'), isTrue);
      expect(r.facilities, contains('غرفة إسعافات بها ممرض'));
    });

    test('الدراسة تُحفظ وتُستعاد، والنموذج السابق يُقرأ', () {
      const i = CollectiveStudyInput(
        mode: CollectiveMode.target, category: HousingCategory.compound, district: 'الفيحاء',
        blocks: [HousingBlock(floors: 3, personsPerRoom: 4, bath: BathSystem.ensuite, persons: 100)],
      );
      final back = CollectiveStudyInput.fromJson(i.toJson());
      expect(back.blocks.single.bath, BathSystem.ensuite);
      expect(back.district, 'الفيحاء');
      final old = CollectiveStudyInput.fromJson({
        'category': 'building', 'rooms': [{'count': 10, 'area': 20}], 'toilets': 5, 'floors': 2,
      });
      expect(old.mode, CollectiveMode.existing);
      expect(old.blocks.single.rooms, 10);
    });
  });

  test('رقم الدراسة التسلسلي والنسخة المحدثة', () {
    CalcStudy st(int? y, int? n, int rev) => CalcStudy.fromMap({
          'id': '3f9a12c0-0000-0000-0000-000000000000', 'kind': 'units', 'title': '', 'inputs': {}, 'results': {},
          'created_at': '2026-12-11T08:00:00Z', 'serial_year': y, 'serial_no': n, 'revision': rev,
        });
    expect(st(2026, 1, 0).number, 'RC-2026-0001');
    expect(st(2026, 12, 2).number, 'RC-2026-0012-R2');
    expect(st(null, null, 0).number, '3F9A12C0');
  });

  test('مقارنة نتائج الدراسة المحفوظة', () {
    expect(resultsDiffer({'a': 1, 'b': [1, 2]}, {'b': [1.0, 2], 'a': 1.0}), isFalse);
    expect(resultsDiffer({'a': 1}, {'a': 2}), isTrue);
    expect(resultsDiffer({'a': 1}, {'a': 1, 'c': 3}), isTrue);
  });

  test('مسافة رفيعة بعد الحروف ذات الذيل قبل المسافة في PDF', () {
    expect(pdfText('غير مستوفى'), 'غير\u2009 مستوفى');
    expect(pdfText('مساحة الأرض'), 'مساحة\u2009 الأرض');
    expect(pdfText('كل طرف'), 'كل\u2009 طرف');
    expect(pdfText('توقيع هذا'), 'توقيع\u2009 هذا');
    expect(pdfText('كتابيًا بأي'), 'كتابيًا\u2009 بأي');
    // الحروف بلا ذيل تبقى كما هي
    expect(pdfText('مكتب هندسي'), 'مكتب هندسي');
  });
}

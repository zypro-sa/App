// اختبارات القبول من وثيقة متطلبات الحاسبة العقارية (القسم 07).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:personal_assistant/features/calculator/calc_report.dart';
import 'package:personal_assistant/features/calculator/engine/collective_engine.dart';
import 'package:personal_assistant/features/calculator/engine/polygon.dart';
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
        UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: example01(), unitArea: 70),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.grossArea, closeTo(2055, 1e-6));
      expect([for (final f in r.floors) f.units], [4, 5, 5, 5, 3]);
      expect(r.unitsByArea, 22);
      expect(r.parkingRequired, 33);
      expect(r.limit, UnitsLimit.area);

      final p = calculateUnits(
        UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: example01(), unitArea: 70, availableParking: 20),
        rules,
      );
      expect(p.units, 13);
      expect(p.limit, UnitsLimit.parking);
      expect(p.parkingDeficit, 13); // 33 - 20
    });

    test('بواقي الأدوار لا تُجمع كوحدة إضافية', () {
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: example01(), unitArea: 70),
        rules,
      );
      // مجموع الصافي 1746.75 ÷ 70 = 24.9 لو جُمعت البواقي
      expect(r.netArea / 70, greaterThan(24));
      expect(r.unitsByArea, 22);
    });

    test('اختبار 02: المساحة داخل الارتدادات 300 والنسبة تسمح بـ390 ← 300', () {
      final r = calculateUnits(
        const UnitsInput(
          kind: BuildingKind.residential,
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
        UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: example01(), unitArea: 70),
        rules,
      );
      expect(r.estimated, isTrue);
    });

    test('اختبار 07: القيم السالبة والقسمة على صفر', () {
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.residential, landArea: -1, floors: example01(), unitArea: 0),
        rules,
      );
      expect(r.ok, isFalse);
      expect(r.units, 0);
    });

    test('سكني تجاري: الأرضي محلات، والميزانين ثلث، ومواقف المحلات لكل 45 م²', () {
      final floors = UnitsInput.quickFloors(BuildingKind.mixed, rules, typicalFloors: 3, annex: true);
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.mixed, landArea: 600, floors: floors, unitArea: 70, mezzanine: true, shops: 5),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.floors.first.commercial, isTrue);
      expect(r.floors.first.units, 0);
      expect(r.commercialArea, closeTo(360, 1e-6)); // 60%
      expect(r.mezzanineArea, closeTo(120, 1e-6));
      expect(r.commercialParking, 11); // 480 ÷ 45 = 10.7 ← 11
      expect(r.unitsByArea, 18); // 5 + 5 + 5 + 3 بلا الأرضي
      expect(r.parkingRequired, 11 + 27);
      final fire = calculateUnits(
        UnitsInput(kind: BuildingKind.mixed, landArea: 600, floors: floors, unitArea: 70, mezzanine: true,
            mezzanineFireSystem: true, shops: 20),
        rules,
      );
      expect(fire.mezzanineArea, closeTo(180, 1e-6));
      expect(fire.commercialParking, 20); // عدد المحلات أكبر
    });

    test('اللائحة السابقة: أرضي 60% ومتكرر 70% وملحق 50% + 10% للدرج والمصاعد', () {
      final floors = UnitsInput.quickFloors(BuildingKind.residential, rules, typicalFloors: 2, annex: true);
      expect(floors.first.ratio, closeTo(0.60, 1e-9));
      expect(floors[1].ratio, closeTo(0.70, 1e-9));
      expect(floors.last.ratio, closeTo(0.60, 1e-9));
      final r = calculateUnits(
        UnitsInput(kind: BuildingKind.residential, landArea: 1000, floors: floors, unitArea: 100),
        rules,
      );
      expect(r.floors.first.allowedArea, closeTo(600, 1e-6));
      expect(r.floors[1].allowedArea, closeTo(700, 1e-6));
      expect(r.floors.last.allowedArea, closeTo(420, 1e-6)); // (50% + 10%) × 700
    });

    test('القبو: تقدير المواقف بكامل مسطح الأرض أو العدد المدخل', () {
      final floors = UnitsInput.quickFloors(BuildingKind.mixed, rules, typicalFloors: 3, annex: true);
      final est = calculateUnits(
        UnitsInput(kind: BuildingKind.mixed, landArea: 600, floors: floors, unitArea: 70, basementFloors: 1),
        rules,
      );
      expect(est.basementSpaces, 20); // 600 ÷ 30
      expect(est.basementEstimated, isTrue);
      expect(est.estimated, isTrue);
      expect(est.commercialParking, 8); // 360 ÷ 45 = 8
      expect(est.unitsByParking, 8); // (20 − 8) ÷ 1.5
      expect(est.units, 8);
      final given = calculateUnits(
        UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: example01(), unitArea: 70,
            basementFloors: 2, basementSpaces: 30, availableParking: 3),
        rules,
      );
      expect(given.parkingAvailable, 33);
      expect(given.units, 22);
      expect(given.parkingDeficit, 0);
    });

    test('قاعدة غير معتمدة تجعل النتيجة تقديرية', () {
      final floors = [
        for (final f in example01())
          FloorInput(name: f.name, kind: f.kind, ratio: f.ratio, setbackArea: 10000),
      ];
      final input = UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: floors, unitArea: 70);
      expect(calculateUnits(input, rules).estimated, isFalse); // القواعد المضمّنة معتمدة
      final draft = RuleSet([for (final x in defaultRules) x.copyWith(status: RuleStatus.underReview)]);
      expect(calculateUnits(input, draft).estimated, isTrue);
    });

    test('الإدخال يُحفظ ويُستعاد', () {
      final i = UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: example01(), unitArea: 70, availableParking: 20);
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

    test('المضلع يقيّد مسطح الأدوار في المحرك', () {
      final r = calculateUnits(
        UnitsInput(
          kind: BuildingKind.residential,
          landArea: 0,
          landPolygon: rect,
          edgeSetbacks: const [3, 2, 2, 2],
          floors: example01(),
          unitArea: 70,
        ),
        rules,
      );
      expect(r.ok, isTrue);
      expect(r.floors.first.allowedArea, closeTo(390, 1e-6)); // 65% أصغر من 400
      expect(r.floors[1].allowedArea, closeTo(400, 1e-6)); // 75% = 450 > 400
      expect(r.floors[1].limitedBySetback, isTrue);
      expect(r.floors.last.allowedArea, closeTo(280, 1e-6)); // الملحق 70% من 400
      final back = UnitsInput.fromJson(UnitsInput(
        kind: BuildingKind.residential, landArea: 0, landPolygon: rect, edgeSetbacks: const [3, 2, 2, 2],
        floors: example01(), unitArea: 70).toJson());
      expect(back.effectiveLand, 600);
      expect(back.edgeSetbacks, [3, 2, 2, 2]);
    });
  });

  test('تقرير PDF يُنشأ بخطوط عربية مضمّنة', () async {
    pw.Font font(String w) =>
        pw.Font.ttf(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync()));
    final fonts = PdfFonts(font('Regular'), font('Bold'));
    final r = calculateUnits(
      UnitsInput(kind: BuildingKind.residential, landArea: 600, floors: example01(), unitArea: 70, availableParking: 20),
      rules,
    );
    final report = CalcReport(
      title: 'دراسة أرض حي الدانة',
      kindLabel: 'حاسبة الوحدات السكنية',
      headline: '${r.units} وحدة',
      governing: 'القيد الحاكم: المواقف · المساحة تسمح بـ ${r.unitsByArea}',
      warnings: const ['نتيجة تقديرية: المساحة داخل الارتدادات غير مُدخلة.'],
      tables: [
        const ReportTable('المدخلات', ['البند', 'القيمة'], [['مساحة الأرض', '600 م²'], ['المواقف المتاحة', '20']]),
        ReportTable('تفصيل الحساب', ['الدور', 'المسطح المسموح', 'الصافي', 'الوحدات', 'الباقي'], [
          for (final f in r.floors)
            [f.input.name, '${f.allowedArea}', f.netArea.toStringAsFixed(1), '${f.units}', f.remainder.toStringAsFixed(1)],
        ]),
      ],
      checks: [...r.checks, ...r.checks, ...r.checks, ...r.checks, ...r.checks, ...r.checks],
      studyNumber: '3F9A12C0',
      clientName: 'مؤسسة أفنار للعقارات والمقاولات',
      preparedBy: 'المالك',
    );
    final bytes = await buildCalcPdf(report, fonts, now: DateTime(2026, 12, 10));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
    expect(reportFileName(report), 'Zypro-3F9A12C0.pdf');
    final dump = Platform.environment['CALC_PDF_DUMP'];
    if (dump != null && dump.isNotEmpty) File(dump).writeAsBytesSync(bytes);
  });


  test('مسافة رفيعة بعد الراء قبل المسافة في PDF', () {
    expect(pdfText('غير مستوفى'), 'غير\u2009 مستوفى');
    expect(pdfText('مساحة الأرض'), 'مساحة الأرض');
  });
}

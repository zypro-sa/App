import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/repository.dart' show profileProvider;
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'calc_report.dart';
import 'calc_widgets.dart';
import 'calculator_repository.dart';
import 'engine/districts.dart';
import 'engine/rules.dart';
import 'engine/units_engine.dart';

/// حاسبة الوحدات: الارتدادات ومسطحات البناء وعدد الوحدات والمواقف.
class UnitsCalcScreen extends ConsumerStatefulWidget {
  const UnitsCalcScreen({super.key, this.study});
  final CalcStudy? study;

  @override
  ConsumerState<UnitsCalcScreen> createState() => _UnitsCalcScreenState();
}

class _UnitsCalcScreenState extends ConsumerState<UnitsCalcScreen> {
  LandUse? _use;
  String? _city;
  String? _districtChoice; // اسم من القائمة، أو [_otherDistrict]
  static const _otherDistrict = '__other__';
  final _district = TextEditingController();
  final _street = TextEditingController();
  final _plot = TextEditingController();
  final _land = TextEditingController();
  final List<_Side> _sides = [];
  final _ratio = TextEditingController();
  final _floors = TextEditingController();
  final _resUnit = TextEditingController();
  final _shopUnit = TextEditingController();
  final _officeUnit = TextEditingController();
  final _indUnit = TextEditingController();
  final _services = TextEditingController();
  bool _basement = false;
  final _basementFloors = TextEditingController();
  bool _groundParking = false;
  bool _mezzanine = false;
  bool _annex = false;
  final _annexRatio = TextEditingController();
  CalcStudy? _saved;
  String? _clientId;
  String? _clientName;

  /// يحفظ نسخة محدثة من الدراسة بالحساب الحالي (برقمها نفسه مع لاحقة النسخة)، ويحذف السابقة.
  Future<void> _updateStudy(UnitsInput input, UnitsResult r, RuleSet rules) async {
    final old = _saved;
    if (old == null) return;
    await runAction(
      context,
      () async {
        final repo = ref.read(calculatorRepoProvider);
        final saved = await repo.saveStudy(
          kind: 'units',
          title: old.title,
          clientId: _clientId,
          parentId: old.id,
          inputs: input.toJson(),
          results: r.toJson(),
          estimated: r.estimated,
          rules: rules,
          ruleCodes: r.ruleCodes,
        );
        await repo.deleteStudy(old.id);
        if (mounted) {
          setState(() {
            _saved = saved;
            _clientId = saved.clientId;
            _clientName = saved.clientName;
          });
        }
      },
      success: tr('حُدّثت الدراسة'),
    );
    ref.invalidate(calcStudiesProvider);
  }

  Future<void> _pickClient() async {
    final clients = await ref.read(calcClientsProvider.future).catchError((_) => <(String, String)>[]);
    if (!mounted) return;
    final pick = await askClient(context, clients, _clientId);
    if (pick == null || !mounted) return;
    final id = pick.$1.isEmpty ? null : pick.$1;
    final saved = _saved;
    if (saved != null) {
      await runAction(context, () => ref.read(calculatorRepoProvider).setStudyClient(saved.id, id),
          success: tr('تم تحديث العميل'));
      ref.invalidate(calcStudiesProvider);
    }
    if (mounted) {
      setState(() {
        _clientId = id;
        _clientName = id == null ? null : pick.$2;
      });
    }
  }

  static const _defaultServices = 15.0;

  @override
  void initState() {
    super.initState();
    final s = widget.study;
    if (s != null && s.kind == 'units') {
      final i = UnitsInput.fromJson(s.inputs);
      _use = i.use;
      _city = easternCities.contains(i.city) ? i.city : null;
      final list = easternDistricts[_city] ?? const <String>[];
      if (list.contains(i.district)) {
        _districtChoice = i.district;
      } else if (i.district.isNotEmpty) {
        _districtChoice = _otherDistrict;
        _district.text = i.district;
      }
      _street.text = i.street;
      _plot.text = i.plotNumber;
      _land.text = i.landArea > 0 ? fmtNum(i.landArea, digits: 2) : '';
      for (final b in i.boundaries) {
        _sides.add(_Side(b.direction, b.kind, b.length > 0 ? fmtNum(b.length, digits: 2) : '',
            b.streetWidth == null ? '' : fmtNum(b.streetWidth)));
      }
      _ratio.text = i.buildRatio > 0 ? fmtNum(i.buildRatio * 100) : '';
      _floors.text = i.floors > 0 ? '${i.floors}' : '';
      _resUnit.text = i.residentialUnitArea == null ? '' : fmtNum(i.residentialUnitArea);
      _shopUnit.text = i.shopArea == null ? '' : fmtNum(i.shopArea);
      _officeUnit.text = i.officeArea == null ? '' : fmtNum(i.officeArea);
      _indUnit.text = i.industrialUnitArea == null ? '' : fmtNum(i.industrialUnitArea);
      _services.text = fmtNum(i.servicesRatio * 100);
      _basement = i.basementFloors > 0;
      _basementFloors.text = i.basementFloors > 0 ? '${i.basementFloors}' : '';
      _groundParking = i.groundParking;
      _mezzanine = i.mezzanine;
      _annex = i.annex;
      _annexRatio.text = i.annexRatio == null ? '' : fmtNum(i.annexRatio! * 100);
      _saved = s;
      _clientId = s.clientId;
      _clientName = s.clientName;
    }
    while (_sides.length < 4) {
      _sides.add(_Side(null, null, '', ''));
    }
  }

  @override
  void dispose() {
    for (final c in [
      _district, _street, _plot, _land, _ratio, _floors, _resUnit, _shopUnit, _officeUnit, _indUnit, _services,
      _basementFloors, _annexRatio,
    ]) {
      c.dispose();
    }
    for (final s in _sides) {
      s.dispose();
    }
    super.dispose();
  }

  double? _pct(TextEditingController c) {
    final v = numOf(c);
    return v == null ? null : v / 100;
  }

  bool get _opts => _use?.hasOptions ?? false;
  String get _districtName => _districtChoice == null
      ? ''
      : (_districtChoice == _otherDistrict ? _district.text.trim() : _districtChoice!);
  bool get _shopsGround => (_use?.hasShops ?? false) && !(_opts && _groundParking);
  int get _upper => (intOf(_floors) ?? 0) - 1 + (_opts && _annex ? 1 : 0);

  UnitsInput _input() => UnitsInput(
        use: _use,
        city: _city ?? '',
        district: _districtName,
        street: _street.text.trim(),
        plotNumber: _plot.text.trim(),
        landArea: numOf(_land) ?? 0,
        boundaries: [
          for (final s in _sides)
            Boundary(
              kind: s.kind,
              length: numOf(s.length) ?? 0,
              streetWidth: s.kind == BoundaryKind.street ? numOf(s.width) : null,
              direction: s.direction,
            ),
        ],
        buildRatio: (numOf(_ratio) ?? 0) / 100,
        floors: (intOf(_floors) ?? 0).clamp(0, 60).toInt(),
        residentialUnitArea: (_use?.hasResidential ?? false) ? numOf(_resUnit) : null,
        shopArea: (_use?.hasShops ?? false) ? numOf(_shopUnit) : null,
        officeArea: (_use?.hasShops ?? false) ? numOf(_officeUnit) : null,
        industrialUnitArea: _use == LandUse.industrial ? numOf(_indUnit) : null,
        servicesRatio: (numOf(_services) ?? _defaultServices) / 100,
        basementFloors: _opts && _basement ? (intOf(_basementFloors) ?? 0).clamp(0, 10).toInt() : 0,
        groundParking: _opts && _groundParking,
        mezzanine: _shopsGround && _mezzanine,
        annex: _opts && _annex,
        annexRatio: _opts && _annex ? _pct(_annexRatio) : null,
      );

  /// الحقول المطلوبة الناقصة قبل إظهار النتيجة.
  List<String> _missing() {
    final u = _use;
    bool empty(TextEditingController c) => (numOf(c) ?? 0) <= 0;
    final sidesOk = _sides.length >= 3 &&
        _sides.every((s) => s.direction != null && s.kind != null && !empty(s.length) &&
            (s.kind != BoundaryKind.street || !empty(s.width)));
    final mixedOffices = u == LandUse.mixed && !empty(_officeUnit);
    return [
      if (u == null) tr('نوع الاستخدام'),
      if (_city == null) tr('المدينة'),
      if (_districtName.isEmpty) tr('الحي'),
      if (_street.text.trim().isEmpty) tr('الشارع'),
      if (empty(_land)) tr('مساحة الأرض'),
      if (!sidesOk) tr('حدود الأرض: اتجاه كل ضلع وما يحده وطوله وعرض الشارع'),
      if (empty(_ratio)) tr('نسبة البناء'),
      if (empty(_floors)) tr('عدد الأدوار'),
      if (u == LandUse.residential && empty(_resUnit)) tr('مساحة الوحدة السكنية'),
      if (u == LandUse.mixed && _upper - (mixedOffices ? 1 : 0) > 0 && empty(_resUnit)) tr('مساحة الوحدة السكنية'),
      if ((u?.hasShops ?? false) && _shopsGround && empty(_shopUnit)) tr('مساحة الوحدة التجارية'),
      if (u == LandUse.commercial && _upper > 0 && empty(_officeUnit)) tr('مساحة الوحدة الإدارية'),
      if (u == LandUse.industrial && empty(_indUnit)) tr('مساحة الوحدة الصناعية'),
      if (_opts && _basement && empty(_basementFloors)) tr('عدد أدوار القبو'),
      if (_opts && _annex && empty(_annexRatio)) tr('نسبة بناء الملحق'),
    ];
  }

  String _title(UnitsInput i) => [
        tr(i.use?.labelAr ?? ''),
        if (i.district.isNotEmpty) i.district,
        if (i.plotNumber.isNotEmpty) tr('أرض رقم {0}', [i.plotNumber]),
        tr('أرض {0} م²', [fmtNum(i.landArea)]),
      ].join(' · ');

  Future<void> _save(UnitsInput input, UnitsResult r, RuleSet rules) async {
    final clients = await ref.read(calcClientsProvider.future).catchError((_) => <(String, String)>[]);
    if (!mounted) return;
    final res = await askStudySave(context, _title(input), clients, initialClient: _clientId);
    if (res == null || !mounted) return;
    await runAction(
      context,
      () async {
        final saved = await ref.read(calculatorRepoProvider).saveStudy(
              kind: 'units',
              title: res.$1,
              clientId: res.$2,
              inputs: input.toJson(),
              results: r.toJson(),
              estimated: r.estimated,
              rules: rules,
              ruleCodes: r.ruleCodes,
            );
        if (mounted) {
          setState(() {
            _saved = saved;
            _clientId = saved.clientId;
            _clientName = saved.clientName;
          });
        }
      },
      success: tr('حُفظت الدراسة'),
    );
    ref.invalidate(calcStudiesProvider);
  }

  String _floorName(FloorResult f) => tr(f.name, [f.number]);
  String _basis(SetbackResult s) => tr(s.basis, s.basisArgs);
  String _sideName(SetbackResult s) => s.boundary.direction == null
      ? tr('الضلع {0}', [s.index + 1])
      : tr(s.boundary.direction!.labelAr);
  String _sideKind(SetbackResult s) => s.boundary.kind == BoundaryKind.street
      ? tr('شارع {0} م', [fmtNum(s.boundary.streetWidth)])
      : tr(s.boundary.kind?.labelAr ?? '');
  String _shape(UnitsResult r, UnitsInput i) => tr(r.shape, [i.boundaries.length]);

  String _floorUnits(FloorResult f) => f.use == SpaceUse.parking
      ? tr('{0} موقف (تقدير)', [f.units])
      : tr('{0} {1}', [f.units, tr(f.use.unitAr)]);

  String _headline(UnitsResult r) => r.residentialUnits > 0
      ? tr('{0} وحدة سكنية', [r.residentialUnits])
      : tr('{0} وحدة', [r.totalUnits]);

  String _subtitle(UnitsResult r) {
    final parts = [for (final l in r.parkingLines) '${tr(l.use.labelAr)} ${l.units}'];
    final p = tr('المواقف: المطلوب {0} · المتاح {1}', [r.parkingRequired, r.parkingAvailable]);
    return parts.length > 1 ? '${parts.join(' · ')}\n$p' : p;
  }

  void _report(UnitsInput i, UnitsResult r, LoadedRules lr) {
    final m2 = tr('م²');
    exportReportPdf(context, CalcReport(
      title: _saved?.title.isNotEmpty == true ? _saved!.title : _title(i),
      kindLabel: tr('حاسبة الوحدات'),
      headline: _headline(r),
      governing: _subtitle(r).replaceAll('\n', ' · '),
      studyNumber: _saved?.number,
      clientName: _clientName,
      preparedBy: ref.read(profileProvider).valueOrNull?.name,
      location: [
        tr(i.city),
        if (i.district.isNotEmpty) i.district,
        if (i.plotNumber.isNotEmpty) tr('أرض رقم {0}', [i.plotNumber]),
        tr(i.use!.labelAr),
      ].join(' · '),
      kpis: [
        for (final e in r.unitCounts.entries)
          ReportKpi(tr(e.key == SpaceUse.residential ? 'وحدات سكنية' : e.key == SpaceUse.shops ? 'محلات'
              : e.key == SpaceUse.offices ? 'وحدات إدارية' : 'وحدات صناعية'), fmtNum(e.value)),
        ReportKpi(tr('المواقف المطلوبة / المتاحة'), '${r.parkingRequired} / ${r.parkingAvailable}'),
        if (r.parkingDeficit > 0) ReportKpi(tr('عجز المواقف'), fmtNum(r.parkingDeficit), alert: true),
        ReportKpi(tr('إجمالي مسطح البناء'), '${fmtNum(r.totalArea)} $m2'),
      ],
      sketch: ReportSketch([
        for (final s in r.setbacks)
          if (s.boundary.direction != null)
            SketchSide(
              direction: s.boundary.direction!.db,
              length: s.boundary.length,
              label: '${_sideKind(s)} · ${tr('ارتداد {0} م', [fmtNum(s.setback)])}',
              setback: s.setback,
              street: s.boundary.kind == BoundaryKind.street,
            ),
      ], tr('البناء {0} م² · الفارغة {1} م²', [fmtNum(r.ratioArea), fmtNum(r.openArea)])),
      warnings: [
        if (r.estimated) tr('نتيجة تقديرية: شكل الأرض غير منتظم.'),
        if (!lr.fromServer) tr('استُخدمت القواعد المضمّنة في التطبيق.'),
      ],
      tables: [
        ReportTable(tr('المدخلات'), [tr('البند'), tr('القيمة')], pairs: true, [
          [tr('نوع الاستخدام'), tr(i.use!.labelAr)],
          [tr('الموقع'), '${tr(i.city)} · ${i.district} · ${i.street}'],
          if (i.plotNumber.isNotEmpty) [tr('رقم الأرض'), i.plotNumber],
          [tr('مساحة الأرض'), '${fmtNum(i.landArea)} $m2'],
          [tr('نسبة البناء'), '${fmtNum(i.buildRatio * 100)}%'],
          [tr('عدد الأدوار'), '${i.floors}'],
          if (i.residentialUnitArea != null) [tr('مساحة الوحدة السكنية'), '${fmtNum(i.residentialUnitArea)} $m2'],
          if (i.shopArea != null) [tr('مساحة الوحدة التجارية'), '${fmtNum(i.shopArea)} $m2'],
          if (i.officeArea != null) [tr('مساحة الوحدة الإدارية'), '${fmtNum(i.officeArea)} $m2'],
          if (i.industrialUnitArea != null) [tr('مساحة الوحدة الصناعية'), '${fmtNum(i.industrialUnitArea)} $m2'],
          [tr('الخدمات المشتركة'), '${fmtNum(i.servicesRatio * 100)}%'],
          if (i.hasBasement) [tr('قبو مواقف'), tr('{0} دور', [i.basementFloors])],
          if (i.hasGroundParking) [tr('أرضي مواقف'), tr('نعم')],
          if (i.hasMezzanine)
            [tr('ميزانين'), tr('ثلث مساحة المحلات')],
          if (i.hasAnnex) [tr('نسبة بناء الملحق'), '${fmtNum((i.annexRatio ?? 0) * 100)}%'],
        ]),
        ReportTable(tr('الارتدادات النظامية'),
            [tr('الاتجاه'), tr('يحده'), tr('الطول'), tr('الارتداد'), tr('الأساس'), tr('مواقف')], [
          for (final s in r.setbacks)
            [
              _sideName(s),
              _sideKind(s),
              '${fmtNum(s.boundary.length)} ${tr('م')}',
              '${fmtNum(s.setback)} ${tr('م')}',
              _basis(s),
              s.parking > 0 ? '${s.parking}' : '—',
            ],
          [tr('شكل الأرض'), _shape(r, i), '', '', '', ''],
          [tr('المساحة الفارغة'), '', '', '${fmtNum(r.openArea)} $m2', '', ''],
        ]),
        ReportTable(tr('مسطحات البناء والوحدات'), [tr('الدور'), tr('الاستخدام'), tr('المسطح'), tr('الوحدات')], [
          [tr('المسطح حسب نسبة البناء'), '', fmtNum(r.ratioArea), ''],
          for (final f in r.floors)
            [
              _floorName(f) + (f.limitedBySetback ? tr(' · مقيد بالارتدادات') : ''),
              tr(f.use.labelAr),
              fmtNum(f.area),
              _floorUnits(f),
            ],
          if (r.mezzanineArea > 0) [tr('الميزانين'), tr('تجاري'), fmtNum(r.mezzanineArea), ''],
          if (r.basementArea > 0) [tr('القبو'), tr('مواقف'), fmtNum(r.basementArea), tr('{0} موقف (تقدير)', [r.basementSpaces])],
          [tr('إجمالي مسطح البناء فوق الأرض'), '', fmtNum(r.totalArea), '${r.totalUnits}'],
        ]),
        ReportTable(tr('المواقف'), [tr('البند'), tr('الوحدات'), tr('طريقة الحساب'), tr('المطلوب')], [
          for (final l in r.parkingLines)
            [
              tr(l.use.labelAr),
              '${l.units}',
              tr(l.basis, l.basisArgs),
              l.required?.toString() ?? tr('حسب اشتراطات النشاط'),
            ],
          [tr('إجمالي المطلوب'), '', '', '${r.parkingRequired}'],
          [tr('المتاح (تقدير)'), '', '', '${r.parkingAvailable}'],
          if (r.streetSpaces > 0) [tr('منها مواقف الارتداد'), '', '', '${r.streetSpaces}'],
          if (r.internalSpaces > 0) [tr('منها مواقف داخلية'), '', '', '${r.internalSpaces}'],
          if (r.basementSpaces > 0) [tr('منها القبو'), '', '', '${r.basementSpaces}'],
          if (r.groundSpaces > 0) [tr('منها الأرضي'), '', '', '${r.groundSpaces}'],
          [tr('العجز'), '', '', '${r.parkingDeficit}'],
          if (r.basementFloorsToCover != null)
            [tr('لتغطية العجز'), '', '', tr('قبو {0} دور تقريبًا', [r.basementFloorsToCover])],
        ]),
      ],
      checks: r.checks,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(calcRulesProvider);
    final lr = loaded.valueOrNull;
    if (lr == null) {
      return Scaffold(
        appBar: sectionAppBar(tr('حاسبة الوحدات')),
        body: AsyncBody<LoadedRules>(
          value: loaded,
          onRetry: () => ref.invalidate(calcRulesProvider),
          builder: (_) => const SizedBox.shrink(),
        ),
      );
    }
    final rules = lr.rules;
    final input = _input();
    final r = calculateUnits(input, rules);
    final missing = _missing();
    final show = missing.isEmpty && r.ok;
    final u = _use;
    void up() => setState(() {});
    final m2 = tr('م²');
    return Scaffold(
      appBar: sectionAppBar(tr('حاسبة الوحدات'), actions: [
        IconButton(
          tooltip: _clientName == null ? tr('تحديد العميل') : tr('العميل: {0}', [_clientName]),
          icon: Icon(_clientName == null ? Icons.person_add_alt_outlined : Icons.person),
          onPressed: _pickClient,
        ),
        if (show)
          IconButton(
            tooltip: tr('تقرير PDF'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => _report(input, r, lr),
          ),
        if (show)
          IconButton(
            tooltip: tr('حفظ الدراسة'),
            icon: const Icon(Icons.save_outlined),
            onPressed: () => _save(input, r, rules),
          ),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
        children: [
          if (_clientName != null) ClientLine(_clientName!, onTap: _pickClient),
          if (show && _saved != null && resultsDiffer(_saved!.results, r.toJson()))
            StaleStudyBanner(onUpdate: () => _updateStudy(input, r, rules)),
          if (show)
            ResultHero(
              value: fmtNum(r.residentialUnits > 0 ? r.residentialUnits : r.totalUnits),
              unit: r.residentialUnits > 0 ? tr('وحدة سكنية') : tr('وحدة'),
              subtitle: _subtitle(r),
              badges: [
                if (r.parkingDeficit > 0)
                  Pill(tr('عجز {0} موقفًا', [r.parkingDeficit]), fg: AppColors.urgent, bg: AppColors.urgentSoft)
                else if (r.parkingRequired > 0)
                  Pill(tr('المواقف تكفي'), fg: AppColors.done, bg: AppColors.doneSoft),
                if (r.estimated) Pill(tr('نتيجة تقديرية'), fg: AppColors.waiting, bg: AppColors.waitingSoft),
              ],
            )
          else if (missing.isEmpty)
            ErrorsCard(r.errors),
          const SizedBox(height: 14),
          // مفتاح ثابت لنموذج المدخلات: ظهور النتيجة أعلاه لا يعيد بناءه ولا يُفقد المؤشر
          CardBox(
            key: const ValueKey('calc-form'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StepTitle('1', tr('نوع الاستخدام')),
                DropdownButtonFormField<LandUse>(
                  value: _use,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('نوع الاستخدام *')),
                  hint: Text(tr('اختر')),
                  items: [for (final x in LandUse.values) DropdownMenuItem(value: x, child: Text(tr(x.labelAr)))],
                  onChanged: (v) => setState(() => _use = v),
                ),
                StepTitle('2', tr('بيانات الأرض')),
                FieldGrid([
                  DropdownButtonFormField<String>(
                    value: _city,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('المدينة *')),
                    hint: Text(tr('اختر')),
                    items: [for (final c in easternCities) DropdownMenuItem(value: c, child: Text(tr(c)))],
                    onChanged: (v) => setState(() {
                      if (v != _city) _districtChoice = null;
                      _city = v;
                    }),
                  ),
                  DropdownButtonFormField<String>(
                    key: ValueKey('district-$_city'),
                    value: _districtChoice,
                    isExpanded: true,
                    menuMaxHeight: 420,
                    decoration: InputDecoration(labelText: tr('الحي *')),
                    hint: Text(_city == null ? tr('اختر المدينة أولًا') : tr('اختر')),
                    items: _city == null
                        ? const []
                        : [
                            for (final d in easternDistricts[_city] ?? const <String>[])
                              DropdownMenuItem(value: d, child: Text(d, overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: _otherDistrict, child: Text(tr('حي آخر'))),
                          ],
                    onChanged: _city == null ? null : (v) => setState(() => _districtChoice = v),
                  ),
                  if (_districtChoice == _otherDistrict)
                    TextField(
                      controller: _district,
                      decoration: InputDecoration(labelText: tr('اسم الحي *')),
                      onChanged: (_) => up(),
                    ),
                  TextField(
                    controller: _street,
                    decoration: InputDecoration(labelText: tr('الشارع *')),
                    onChanged: (_) => up(),
                  ),
                  TextField(
                    controller: _plot,
                    decoration: InputDecoration(labelText: tr('رقم الأرض')),
                    onChanged: (_) => up(),
                  ),
                  NumField(_land, tr('مساحة الأرض *'), suffix: m2, onChanged: up),
                ]),
                const SizedBox(height: 12),
                Text(tr('الحدود والأطوال *'), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                for (var k = 0; k < _sides.length; k++) _sideRow(k),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => _sides.add(_Side(null, null, '', ''))),
                      icon: const Icon(Icons.add),
                      label: Text(tr('إضافة ضلع')),
                    ),
                    const Spacer(),
                    if (show)
                      Flexible(
                        child: Text(
                          '${_shape(r, input)} · ${tr('المساحة الفارغة {0} م²', [fmtNum(r.openArea)])}',
                          style: TextStyle(fontSize: 13, color: AppColors.accentText),
                        ),
                      ),
                  ],
                ),
                StepTitle('3', tr('نظام البناء')),
                FieldGrid([
                  NumField(_ratio, tr('نسبة البناء (الحد الأقصى) *'), suffix: '%', onChanged: up),
                  NumField(_floors, tr('عدد الأدوار *'), decimal: false, onChanged: up),
                ]),
                StepTitle('4', tr('مكونات البناء')),
                if (u == null)
                  Text(tr('اختر نوع الاستخدام أولًا'), style: TextStyle(color: AppColors.muted))
                else
                  FieldGrid([
                    if (u.hasResidential)
                      NumField(_resUnit, tr('مساحة الوحدة السكنية (الأدنى) *'), suffix: m2, onChanged: up),
                    if (u.hasShops)
                      NumField(_shopUnit, _shopsGround ? tr('مساحة الوحدة التجارية *') : tr('مساحة الوحدة التجارية'),
                          suffix: m2, onChanged: up),
                    if (u.hasShops)
                      NumField(
                        _officeUnit,
                        u == LandUse.commercial ? tr('مساحة الوحدة الإدارية *') : tr('مساحة الوحدة الإدارية'),
                        suffix: m2,
                        onChanged: up,
                      ),
                    if (u == LandUse.industrial)
                      NumField(_indUnit, tr('مساحة الوحدة الصناعية *'), suffix: m2, onChanged: up),
                    NumField(_services, tr('الخدمات المشتركة'), suffix: '%',
                        onChanged: up),
                  ]),
                if (_opts) ...[
                  StepTitle('5', tr('خيارات إضافية')),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('قبو مواقف')),
                    value: _basement,
                    onChanged: (v) => setState(() => _basement = v),
                  ),
                  if (_basement)
                    FieldGrid([
                      NumField(_basementFloors, tr('عدد أدوار القبو *'), decimal: false, onChanged: up),
                    ]),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('أرضي مواقف')),
                    value: _groundParking,
                    onChanged: (v) => setState(() => _groundParking = v),
                  ),
                  if (_shopsGround) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('ميزانين')),
                      value: _mezzanine,
                      onChanged: (v) => setState(() => _mezzanine = v),
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('ملحق علوي')),
                    value: _annex,
                    onChanged: (v) => setState(() => _annex = v),
                  ),
                  if (_annex)
                    FieldGrid([
                      NumField(_annexRatio, tr('نسبة بناء الملحق *'), suffix: '%', onChanged: () => setState(() {})),
                    ]),
                ],
              ],
            ),
          ),
          if (show) ...[
            const SizedBox(height: 14),
            KeyValueCard(tr('الوحدات والمواقف'), [
              for (final l in r.parkingLines)
                (
                  tr('{0} {1}', [l.units, tr(l.use.unitAr)]),
                  l.required == null
                      ? tr('المواقف حسب اشتراطات النشاط')
                      : '${tr('{0} موقف مطلوب', [l.required])}\n${tr(l.basis, l.basisArgs)}',
                ),
              (tr('إجمالي المواقف المطلوبة'), fmtNum(r.parkingRequired)),
              (tr('المواقف المتاحة (تقدير)'), fmtNum(r.parkingAvailable)),
              if (r.streetSpaces > 0) (tr('منها مواقف الارتداد'), fmtNum(r.streetSpaces)),
              if (r.internalSpaces > 0) (tr('منها مواقف داخلية'), fmtNum(r.internalSpaces)),
              if (r.basementSpaces > 0) (tr('منها القبو'), fmtNum(r.basementSpaces)),
              if (r.groundSpaces > 0) (tr('منها الأرضي'), fmtNum(r.groundSpaces)),
              (tr('العجز'), r.parkingDeficit > 0 ? tr('{0} موقف', [r.parkingDeficit]) : tr('لا يوجد')),
              if (r.basementFloorsToCover != null)
                (tr('لتغطية العجز'), tr('قبو {0} دور تقريبًا', [r.basementFloorsToCover])),
            ]),
            const SizedBox(height: 14),
            KeyValueCard(tr('الارتدادات النظامية'), [
              for (final s in r.setbacks)
                (
                  '${_sideName(s)} · ${_sideKind(s)}',
                  [
                    '${fmtNum(s.setback)} ${tr('م')}',
                    if (_basis(s).isNotEmpty) _basis(s),
                    if (s.parking > 0) tr('{0} موقف', [s.parking]),
                  ].join(' · '),
                ),
              (tr('المساحة الفارغة'), '${fmtNum(r.openArea)} $m2'),
            ]),
            const SizedBox(height: 14),
            KeyValueCard(tr('مسطحات البناء'), [
              (tr('المسطح حسب نسبة البناء'), '${fmtNum(r.ratioArea)} $m2'),
              for (final f in r.floors)
                (
                  _floorName(f),
                  '${fmtNum(f.area)} $m2 · ${_floorUnits(f)}${f.limitedBySetback ? tr(' · مقيد بالارتدادات') : ''}',
                ),
              if (r.mezzanineArea > 0) (tr('الميزانين'), '${fmtNum(r.mezzanineArea)} $m2'),
              if (r.basementArea > 0)
                (tr('القبو'), '${fmtNum(r.basementArea)} $m2 · ${tr('{0} موقف (تقدير)', [r.basementSpaces])}'),
              (tr('إجمالي مسطح البناء فوق الأرض'), '${fmtNum(r.totalArea)} $m2'),
            ]),
            const SizedBox(height: 14),
            ChecksCard(r.checks),
            const SizedBox(height: 10),
            Text(tr('النتائج ليست ترخيصًا أو اعتمادًا هندسيًا.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _sideRow(int k) {
    final s = _sides[k];
    void up() => setState(() {});
    return Container(
      key: ObjectKey(s),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 10),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(tr('الضلع {0}', [k + 1]), style: const TextStyle(fontWeight: FontWeight.w600)),
              const Spacer(),
              IconButton(
                tooltip: tr('حذف'),
                icon: Icon(Icons.close, color: AppColors.danger),
                onPressed: _sides.length <= 3
                    ? null
                    : () {
                        final v = _sides.removeAt(k);
                        setState(() {});
                        WidgetsBinding.instance.addPostFrameCallback((_) => v.dispose());
                      },
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FieldGrid([
              DropdownButtonFormField<Direction>(
                value: s.direction,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('الاتجاه *')),
                hint: Text(tr('اختر')),
                items: [for (final x in Direction.values) DropdownMenuItem(value: x, child: Text(tr(x.labelAr)))],
                onChanged: (v) => setState(() => s.direction = v),
              ),
              DropdownButtonFormField<BoundaryKind>(
                value: s.kind,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('يحده *')),
                hint: Text(tr('اختر')),
                items: [for (final x in BoundaryKind.values) DropdownMenuItem(value: x, child: Text(tr(x.labelAr)))],
                onChanged: (v) => setState(() => s.kind = v),
              ),
              NumField(s.length, tr('الطول *'), suffix: tr('م'), onChanged: up),
              if (s.kind == BoundaryKind.street)
                NumField(s.width, tr('عرض الشارع *'), suffix: tr('م'), onChanged: up),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Side {
  _Side(this.direction, this.kind, String length, String width)
      : length = TextEditingController(text: length),
        width = TextEditingController(text: width);
  Direction? direction;
  BoundaryKind? kind;
  final TextEditingController length;
  final TextEditingController width;
  void dispose() {
    length.dispose();
    width.dispose();
  }
}

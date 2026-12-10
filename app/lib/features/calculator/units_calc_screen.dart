import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/repository.dart' show profileProvider;
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'calc_text.dart';
import 'calc_report.dart';
import 'calc_widgets.dart';
import 'calculator_repository.dart';
import 'engine/polygon.dart';
import 'engine/rules.dart';
import 'engine/units_engine.dart';

/// حاسبة الوحدات السكنية: عدد الوحدات حسب المساحة والمواقف.
class UnitsCalcScreen extends ConsumerStatefulWidget {
  const UnitsCalcScreen({super.key, this.study});
  final CalcStudy? study;

  @override
  ConsumerState<UnitsCalcScreen> createState() => _UnitsCalcScreenState();
}

class _UnitsCalcScreenState extends ConsumerState<UnitsCalcScreen> {
  BuildingKind _kind = BuildingKind.residential;
  bool _annex = false;
  bool _basement = false;
  bool _mezzanine = false;
  bool _fireSystem = false;
  bool _detailed = false;
  final _land = TextEditingController();
  final _typical = TextEditingController();
  final _unit = TextEditingController();
  final _services = TextEditingController();
  final _parking = TextEditingController();
  final _localCap = TextEditingController();
  final _basementFloors = TextEditingController();
  final _basementSpaces = TextEditingController();
  final _shops = TextEditingController();
  final List<TextEditingController> _setbacks = [];
  final List<TextEditingController> _direct = [];
  bool _irregular = false;
  final List<_Vertex> _vertices = [];
  CalcStudy? _saved;

  @override
  void initState() {
    super.initState();
    final s = widget.study;
    if (s != null && s.kind == 'units') {
      final i = UnitsInput.fromJson(s.inputs);
      _kind = i.kind;
      _land.text = fmtNum(i.landArea);
      _unit.text = fmtNum(i.unitArea);
      _services.text = fmtNum(i.servicesRatio * 100);
      _parking.text = i.availableParking?.toString() ?? '';
      _localCap.text = i.localUnitCap?.toString() ?? '';
      _basement = i.basementFloors > 0;
      _basementFloors.text = i.basementFloors > 0 ? '${i.basementFloors}' : '';
      _basementSpaces.text = i.basementSpaces?.toString() ?? '';
      _mezzanine = i.mezzanine;
      _fireSystem = i.mezzanineFireSystem;
      _shops.text = i.shops?.toString() ?? '';
      _annex = i.floors.any((f) => f.kind == FloorKind.annex);
      _typical.text = '${i.floors.where((f) => f.kind == FloorKind.typical).length}';
      for (final f in i.floors) {
        _setbacks.add(TextEditingController(text: f.setbackArea == null ? '' : fmtNum(f.setbackArea)));
        _direct.add(TextEditingController(text: f.directArea == null ? '' : fmtNum(f.directArea)));
      }
      _detailed = i.floors.any((f) => f.setbackArea != null || f.directArea != null) || i.hasPolygon;
      if (i.hasPolygon) {
        _irregular = true;
        for (var k = 0; k < i.landPolygon!.length; k++) {
          final p = i.landPolygon![k];
          final sb = (i.edgeSetbacks != null && k < i.edgeSetbacks!.length) ? i.edgeSetbacks![k] : null;
          _vertices.add(_Vertex(fmtNum(p.x, digits: 2), fmtNum(p.y, digits: 2), sb == null ? '' : fmtNum(sb)));
        }
      }
      _saved = s;
    }
  }

  @override
  void dispose() {
    for (final c in [_land, _typical, _unit, _services, _parking, _localCap, _basementFloors, _basementSpaces, _shops, ..._setbacks, ..._direct]) {
      c.dispose();
    }
    for (final v in _vertices) {
      v.dispose();
    }
    super.dispose();
  }

  void _sync(int n) {
    while (_setbacks.length < n) {
      _setbacks.add(TextEditingController());
      _direct.add(TextEditingController());
    }
  }

  UnitsInput _input(RuleSet rules) {
    final typical = (intOf(_typical) ?? 0).clamp(0, 60).toInt();
    final base = UnitsInput.quickFloors(_kind, rules, typicalFloors: typical, annex: _annex);
    _sync(base.length);
    final floors = [
      for (var k = 0; k < base.length; k++)
        FloorInput(
          name: base[k].name,
          kind: base[k].kind,
          ratio: base[k].ratio,
          setbackArea: _detailed ? numOf(_setbacks[k]) : null,
          directArea: _detailed ? numOf(_direct[k]) : null,
        ),
    ];
    return UnitsInput(
      kind: _kind,
      landArea: numOf(_land) ?? 0,
      floors: floors,
      unitArea: numOf(_unit) ?? 0,
      servicesRatio: (numOf(_services) ?? _defaultServices) / 100,
      availableParking: intOf(_parking),
      localUnitCap: intOf(_localCap),
      basementFloors: _basement ? (intOf(_basementFloors) ?? 0).clamp(0, 10).toInt() : 0,
      basementSpaces: _basement ? intOf(_basementSpaces) : null,
      mezzanine: _kind == BuildingKind.mixed && _mezzanine,
      mezzanineFireSystem: _kind == BuildingKind.mixed && _mezzanine && _fireSystem,
      shops: _kind == BuildingKind.mixed ? intOf(_shops) : null,
      landPolygon: _usePolygon ? [for (final v in _vertices) Pt(numOf(v.x) ?? 0, numOf(v.y) ?? 0)] : null,
      edgeSetbacks: _usePolygon ? [for (final v in _vertices) numOf(v.setback) ?? 0] : null,
    );
  }

  static const _defaultServices = 15.0;

  /// الحقول المطلوبة الناقصة قبل إظهار النتيجة.
  List<String> _missing() => [
        if (!_usePolygon && (numOf(_land) ?? 0) <= 0) tr('مساحة الأرض'),
        if (_detailed && _irregular && _vertices.length < 3) tr('ثلاثة رؤوس على الأقل لشكل الأرض'),
        if (_usePolygon && _vertices.any((v) => numOf(v.x) == null || numOf(v.y) == null)) tr('إحداثيات رؤوس الأرض'),
        if (intOf(_typical) == null) tr('عدد الأدوار المتكررة'),
        if ((numOf(_unit) ?? 0) <= 0) tr('مساحة نموذج الوحدة'),
        if (_basement && (intOf(_basementFloors) ?? 0) <= 0) tr('عدد أدوار القبو'),
      ];

  bool get _usePolygon => _detailed && _irregular && _vertices.length >= 3;

  Future<void> _save(UnitsInput input, UnitsResult r, RuleSet rules) async {
    final clients = await ref.read(calcClientsProvider.future).catchError((_) => <(String, String)>[]);
    if (!mounted) return;
    final res = await askStudySave(
        context, tr('{0} · أرض {1} م²', [tr(_kind.labelAr), fmtNum(input.effectiveLand)]), clients);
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
        if (mounted) setState(() => _saved = saved);
      },
      success: tr('حُفظت الدراسة'),
    );
    ref.invalidate(calcStudiesProvider);
  }

  void _report(UnitsInput input, UnitsResult r, LoadedRules lr) {
    exportReportPdf(context, CalcReport(
      title: _saved?.title.isNotEmpty == true ? _saved!.title : tr('دراسة الوحدات السكنية'),
      kindLabel: tr('حاسبة الوحدات السكنية'),
      headline: tr('{0} وحدة', [r.units]),
      governing: _limitText(r),
      studyNumber: _saved?.number,
      clientName: _saved?.clientName,
      preparedBy: ref.read(profileProvider).valueOrNull?.name,
      warnings: [
        if (r.estimated) tr('نتيجة تقديرية: المساحة داخل الارتدادات أو مواقف القبو غير مُدخلة.'),
        if (!lr.fromServer) tr('استُخدمت القواعد المضمّنة في التطبيق.'),
      ],
      tables: [
        ReportTable(tr('المدخلات'), [tr('البند'), tr('القيمة')], [
          [tr('نوع المبنى'), tr(input.kind.labelAr)],
          [tr('مساحة الأرض'), '${fmtNum(input.effectiveLand)} ${tr('م²')}'],
          if (input.hasPolygon) [tr('شكل الأرض'), tr('مضلع من {0} رؤوس', [input.landPolygon!.length])],
          [tr('الأدوار المتكررة فوق الأرضي'), '${input.floors.where((f) => f.kind == FloorKind.typical).length}'],
          [tr('ملحق علوي'), input.floors.any((f) => f.kind == FloorKind.annex) ? tr('نعم') : tr('لا')],
          [tr('قبو'), input.basementFloors > 0 ? tr('{0} دور', [input.basementFloors]) : tr('لا')],
          if (input.mixed) [tr('ميزانين'), input.mezzanine ? (input.mezzanineFireSystem ? tr('نصف مساحة المحلات') : tr('ثلث مساحة المحلات')) : tr('لا')],
          if (input.mixed && input.shops != null) [tr('عدد المحلات'), '${input.shops}'],
          [tr('المساحة الإجمالية لنموذج الوحدة'), '${fmtNum(input.unitArea)} ${tr('م²')}'],
          [tr('خصم الخدمات والجدران المشتركة'), '${fmtNum(input.servicesRatio * 100)}%'],
          [tr('المواقف السطحية'), input.availableParking?.toString() ?? tr('غير معروف')],
          if (input.localUnitCap != null) [tr('حد عددي محلي معتمد'), '${input.localUnitCap}'],
        ]),
        ReportTable(tr('تفصيل الحساب'), [tr('الدور'), tr('المسطح المسموح'), tr('الصافي'), tr('الوحدات'), tr('الباقي')], [
          for (final f in r.floors)
            [
              floorName(f.input.name) + (f.limitedBySetback ? tr(' · مقيد بالارتدادات') : ''),
              fmtNum(f.allowedArea),
              fmtNum(f.netArea),
              f.commercial ? tr('محلات') : '${f.units}',
              f.commercial ? '—' : fmtNum(f.remainder),
            ],
          if (input.mixed && r.mezzanineArea > 0) [tr('الميزانين'), fmtNum(r.mezzanineArea), '', tr('محلات'), ''],
          [tr('الإجمالي'), fmtNum(r.grossArea), fmtNum(r.netArea), '${r.unitsByArea}', ''],
        ]),
        ReportTable(tr('المطلوب والمتوفر والعجز'), [tr('البند'), tr('المطلوب'), tr('المتوفر'), tr('العجز')], [
          [
            tr('مواقف السيارات'),
            '${r.parkingRequired}',
            r.parkingAvailable?.toString() ?? tr('غير معروف'),
            r.parkingDeficit?.toString() ?? '—',
          ],
          if (input.mixed) [tr('منها للمحلات'), '${r.commercialParking}', '', ''],
          if (r.basementSpaces > 0)
            [r.basementEstimated ? tr('مواقف القبو (تقدير)') : tr('مواقف القبو'), '', '${r.basementSpaces}', ''],
          [tr('العدد حسب المساحة'), '${r.unitsByArea}', '', ''],
          [tr('العدد حسب المواقف'), r.unitsByParking?.toString() ?? tr('غير معروف'), '', ''],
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
        appBar: sectionAppBar(tr('حاسبة الوحدات السكنية')),
        body: AsyncBody<LoadedRules>(
          value: loaded,
          onRetry: () => ref.invalidate(calcRulesProvider),
          builder: (_) => const SizedBox.shrink(),
        ),
      );
    }
    {
        final rules = lr.rules;
        final input = _input(rules);
        final r = calculateUnits(input, rules);
        final mixed = _kind == BuildingKind.mixed;
        final missing = _missing();
        final show = missing.isEmpty && r.ok;
        return Scaffold(
          appBar: sectionAppBar(tr('حاسبة الوحدات السكنية'), subtitle: tr('حسب المساحة والمواقف'), actions: [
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
              if (show)
                ResultHero(
                  value: fmtNum(r.units),
                  unit: tr('وحدة سكنية'),
                  subtitle: _limitText(r),
                  badges: [
                    if (r.estimated) Pill(tr('نتيجة تقديرية'), fg: AppColors.waiting, bg: AppColors.waitingSoft),
                    if (r.parkingDeficit != null && r.parkingDeficit! > 0)
                      Pill(tr('عجز {0} موقفًا', [r.parkingDeficit]), fg: AppColors.urgent, bg: AppColors.urgentSoft),
                  ],
                )
              else if (missing.isNotEmpty)
                InputsGuide(missing)
              else
                ErrorsCard(r.errors),
              const SizedBox(height: 14),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StepTitle('1', tr('نوع المبنى')),
                    SegmentedButton<BuildingKind>(
                      showSelectedIcon: false,
                      segments: [
                        for (final k in BuildingKind.values) ButtonSegment(value: k, label: Text(tr(k.labelAr))),
                      ],
                      selected: {_kind},
                      onSelectionChanged: (s) => setState(() => _kind = s.first),
                    ),
                    StepTitle('2', tr('الأرض')),
                    FieldGrid([
                      if (_usePolygon)
                        InputDecorator(
                          decoration: InputDecoration(labelText: tr('مساحة الأرض (من الشكل)')),
                          child: Text('${fmtNum(input.effectiveLand)} ${tr('م²')}'),
                        )
                      else
                        NumField(_land, tr('مساحة الأرض *'), suffix: tr('م²'), hint: tr('من الصك أو الكروكي'),
                            onChanged: () => setState(() {})),
                    ]),
                    StepTitle('3', tr('المبنى')),
                    FieldGrid([
                      NumField(_typical, tr('الأدوار المتكررة فوق الأرضي *'), decimal: false,
                          hint: tr('حسب المخطط المعتمد'), onChanged: () => setState(() {})),
                    ]),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('ملحق علوي')),
                      subtitle: Text(tr('50% من الدور أسفله + حتى 10% للدرج والمصاعد')),
                      value: _annex,
                      onChanged: (v) => setState(() => _annex = v),
                    ),
                    StepTitle('4', tr('الخيارات')),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('قبو')),
                      subtitle: Text(tr('للمواقف، بكامل مسطح الأرض')),
                      value: _basement,
                      onChanged: (v) => setState(() => _basement = v),
                    ),
                    if (_basement)
                      FieldGrid([
                        NumField(_basementFloors, tr('عدد أدوار القبو *'), decimal: false, onChanged: () => setState(() {})),
                        NumField(_basementSpaces, tr('مواقف القبو'), decimal: false,
                            hint: tr('إن تُرك فارغًا: تقدير {0} م² للموقف', [fmtNum(basementM2PerSpace)]),
                            onChanged: () => setState(() {})),
                      ]),
                    if (mixed) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('ميزانين')),
                        subtitle: Text(tr('فوق المحلات: ثلث مساحة الدور')),
                        value: _mezzanine,
                        onChanged: (v) => setState(() => _mezzanine = v),
                      ),
                      if (_mezzanine)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(tr('نظام إطفاء آلي وإنذار صوتي معتمد')),
                          subtitle: Text(tr('يسمح بالميزانين حتى نصف مساحة الدور')),
                          value: _fireSystem,
                          onChanged: (v) => setState(() => _fireSystem = v ?? false),
                        ),
                      FieldGrid([
                        NumField(_shops, tr('عدد المحلات'), decimal: false, hint: tr('موقف لكل محل على الأقل'),
                            onChanged: () => setState(() {})),
                      ]),
                    ],
                    StepTitle('5', tr('الوحدة والمواقف')),
                    FieldGrid([
                      NumField(_unit, tr('المساحة الإجمالية لنموذج الوحدة *'), suffix: tr('م²'),
                          hint: tr('مثال: شقة غرفتين'), onChanged: () => setState(() {})),
                      NumField(_services, tr('خصم الخدمات والجدران المشتركة'), suffix: '%',
                          hint: tr('إن تُرك فارغًا: {0}%', [fmtNum(_defaultServices)]), onChanged: () => setState(() {})),
                      NumField(_parking, tr('المواقف السطحية'), decimal: false, hint: tr('خارج القبو، اختياري'),
                          onChanged: () => setState(() {})),
                      NumField(_localCap, tr('حد عددي محلي معتمد'), decimal: false, hint: tr('اختياري'),
                          onChanged: () => setState(() {})),
                    ]),
                    StepTitle('6', tr('خيارات متقدمة')),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('الحساب التفصيلي')),
                      subtitle: Text(tr('أدخل المساحة داخل الارتدادات لكل دور، أو مسطح مبنى قائم')),
                      value: _detailed,
                      onChanged: (v) => setState(() => _detailed = v),
                    ),
                    if (_detailed)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('أرض غير منتظمة (من رؤوس المضلع)')),
                        subtitle: Text(tr('إحداثيات الرؤوس بالمتر من كروكي المساحة، وارتداد كل ضلع')),
                        value: _irregular,
                        onChanged: (v) => setState(() {
                          _irregular = v;
                          while (v && _vertices.length < 3) {
                            _vertices.add(_Vertex('', '', ''));
                          }
                        }),
                      ),
                    if (_detailed && _irregular) ..._polygonEditor(input),
                    if (_detailed)
                      for (var k = 0; k < input.floors.length; k++) ...[
                        const SizedBox(height: 8),
                        Text(floorName(input.floors[k].name), style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        FieldGrid([
                          NumField(_setbacks[k], tr('المساحة داخل الارتدادات'), suffix: tr('م²'),
                              onChanged: () => setState(() {})),
                          NumField(_direct[k], tr('مسطح قائم (يتقدم على غيره)'), suffix: tr('م²'),
                              onChanged: () => setState(() {})),
                        ]),
                      ],
                  ],
                ),
              ),
              if (show) ...[
                const SizedBox(height: 14),
                KeyValueCard(tr('تفصيل الأدوار'), [
                  for (final f in r.floors)
                    (
                      floorName(f.input.name),
                      (f.commercial
                              ? tr('{0} م² · محلات', [fmtNum(f.allowedArea)])
                              : tr('{0} م² · {1} وحدة · باقٍ {2} م²',
                                  [fmtNum(f.allowedArea), f.units, fmtNum(f.remainder)])) +
                          (f.limitedBySetback ? tr(' · مقيد بالارتدادات') : ''),
                    ),
                  if (r.mezzanineArea > 0) (tr('الميزانين'), tr('{0} م² · محلات', [fmtNum(r.mezzanineArea)])),
                ]),
                const SizedBox(height: 14),
                KeyValueCard(tr('الملخص'), [
                  (tr('المسطح السكني'), '${fmtNum(r.grossArea)} ${tr('م²')}'),
                  if (mixed) (tr('المسطح التجاري'), '${fmtNum(r.commercialArea + r.mezzanineArea)} ${tr('م²')}'),
                  (tr('الصافي'), '${fmtNum(r.netArea)} ${tr('م²')}'),
                  (tr('العدد حسب المساحة'), fmtNum(r.unitsByArea)),
                  (tr('العدد حسب المواقف'), r.unitsByParking == null ? tr('غير معروف') : fmtNum(r.unitsByParking)),
                  (tr('المواقف المتاحة'), r.parkingAvailable == null ? tr('غير معروف') : fmtNum(r.parkingAvailable)),
                  if (r.basementSpaces > 0)
                    (r.basementEstimated ? tr('منها القبو (تقدير)') : tr('منها القبو'), fmtNum(r.basementSpaces)),
                  if (mixed) (tr('مواقف المحلات'), fmtNum(r.commercialParking)),
                  (tr('المواقف المطلوبة للعدد النهائي'), fmtNum(r.parkingRequired)),
                  if (r.parkingDeficit != null) (tr('العجز للوصول لعدد المساحة'), fmtNum(r.parkingDeficit)),
                ]),
                const SizedBox(height: 14),
                ChecksCard(r.checks),
                const SizedBox(height: 10),
                Text(tr('النتائج ليست ترخيصًا أو اعتمادًا هندسيًا.'),
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ],
          ),
        );
    }
  }

  List<Widget> _polygonEditor(UnitsInput input) {
    final poly = input.landPolygon;
    final inset = (poly != null && input.edgeSetbacks != null) ? insetArea(poly, input.edgeSetbacks!) : null;
    final lengths = poly == null ? const <double>[] : edgeLengths(poly);
    return [
      for (var k = 0; k < _vertices.length; k++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(width: 28, child: Text('${k + 1}', style: TextStyle(color: AppColors.muted))),
              Expanded(child: NumField(_vertices[k].x, 'x', suffix: tr('م'), onChanged: () => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: NumField(_vertices[k].y, 'y', suffix: tr('م'), onChanged: () => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(
                child: NumField(
                  _vertices[k].setback,
                  k < lengths.length
                      ? tr('ارتداد الضلع {0}→{1} ({2} م)', [k + 1, (k + 1) % _vertices.length + 1, fmtNum(lengths[k])])
                      : tr('ارتداد الضلع'),
                  suffix: tr('م'),
                  onChanged: () => setState(() {}),
                ),
              ),
              IconButton(
                tooltip: tr('حذف'),
                icon: Icon(Icons.close, color: AppColors.danger),
                onPressed: _vertices.length <= 3
                    ? null
                    : () {
                        final v = _vertices.removeAt(k);
                        setState(() {});
                        WidgetsBinding.instance.addPostFrameCallback((_) => v.dispose());
                      },
              ),
            ],
          ),
        ),
      Row(
        children: [
          TextButton.icon(
            onPressed: () => setState(() => _vertices.add(_Vertex('', '', ''))),
            icon: const Icon(Icons.add),
            label: Text(tr('إضافة رأس')),
          ),
          const Spacer(),
          if (poly != null)
            Flexible(
              child: Text(
                inset == null
                    ? tr('الشكل غير محدّب: أدخل المساحة داخل الارتدادات لكل دور')
                    : tr('المساحة داخل الارتدادات: {0} م²', [fmtNum(inset)]),
                style: TextStyle(fontSize: 13, color: inset == null ? AppColors.waiting : AppColors.accentText),
              ),
            ),
        ],
      ),
    ];
  }

  String _limitText(UnitsResult r) => switch (r.limit) {
        UnitsLimit.parking => tr('القيد الحاكم: المواقف · المساحة تسمح بـ {0}', [r.unitsByArea]),
        UnitsLimit.local => tr('القيد الحاكم: الحد العددي المحلي'),
        UnitsLimit.area => r.unitsByParking == null
            ? tr('القيد الحاكم: المساحة · المواقف المتاحة غير معروفة')
            : tr('القيد الحاكم: المساحة · المواقف تكفي'),
        UnitsLimit.none => '',
      };
}

class _Vertex {
  _Vertex(String x, String y, String setback)
      : x = TextEditingController(text: x),
        y = TextEditingController(text: y),
        setback = TextEditingController(text: setback);
  final TextEditingController x;
  final TextEditingController y;
  final TextEditingController setback;
  void dispose() {
    x.dispose();
    y.dispose();
    setback.dispose();
  }
}

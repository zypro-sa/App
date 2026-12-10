import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'calc_widgets.dart';
import 'calculator_repository.dart';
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
  BuildingKind _kind = BuildingKind.apartments;
  bool _annex = true;
  bool _attached = false;
  bool _detailed = false;
  final _land = TextEditingController(text: '600');
  final _typical = TextEditingController(text: '3');
  final _unit = TextEditingController(text: '90');
  final _services = TextEditingController(text: '15');
  final _parking = TextEditingController();
  final _frontage = TextEditingController();
  final _localCap = TextEditingController();
  final List<TextEditingController> _setbacks = [];
  final List<TextEditingController> _direct = [];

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
      _frontage.text = i.frontage == null ? '' : fmtNum(i.frontage);
      _localCap.text = i.localUnitCap?.toString() ?? '';
      _attached = i.villaAttached;
      _annex = i.floors.any((f) => f.kind == FloorKind.annex);
      _typical.text = '${i.floors.where((f) => f.kind == FloorKind.typical).length}';
      for (final f in i.floors) {
        _setbacks.add(TextEditingController(text: f.setbackArea == null ? '' : fmtNum(f.setbackArea)));
        _direct.add(TextEditingController(text: f.directArea == null ? '' : fmtNum(f.directArea)));
      }
      _detailed = i.floors.any((f) => f.setbackArea != null || f.directArea != null);
    }
  }

  @override
  void dispose() {
    for (final c in [_land, _typical, _unit, _services, _parking, _frontage, _localCap, ..._setbacks, ..._direct]) {
      c.dispose();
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
      unitArea: _kind == BuildingKind.villa ? 1 : (numOf(_unit) ?? 0),
      servicesRatio: (numOf(_services) ?? 0) / 100,
      availableParking: intOf(_parking),
      frontage: numOf(_frontage),
      villaAttached: _attached,
      localUnitCap: intOf(_localCap),
    );
  }

  Future<void> _save(UnitsInput input, UnitsResult r, RuleSet rules) async {
    final title = await askStudyTitle(context, tr('{0} · أرض {1} م²', [tr(_kind.labelAr), fmtNum(input.landArea)]));
    if (title == null || !mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(calculatorRepoProvider).saveStudy(
            kind: 'units',
            title: title,
            inputs: input.toJson(),
            results: r.toJson(),
            estimated: r.estimated,
            rules: rules,
            ruleCodes: r.ruleCodes,
          ),
      success: tr('حُفظت الدراسة'),
    );
    if (ok) ref.invalidate(calcStudiesProvider);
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
        final villa = _kind == BuildingKind.villa;
        return Scaffold(
          appBar: sectionAppBar(tr('حاسبة الوحدات السكنية'), subtitle: tr('حسب المساحة والمواقف'), actions: [
            if (r.ok)
              IconButton(
                tooltip: tr('حفظ الدراسة'),
                icon: const Icon(Icons.save_outlined),
                onPressed: () => _save(input, r, rules),
              ),
          ]),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
            children: [
              if (r.ok)
                ResultHero(
                  value: fmtNum(r.units),
                  unit: villa ? tr('وحدة (دور مستقل)') : tr('وحدة سكنية'),
                  subtitle: _limitText(r),
                  badges: [
                    if (r.estimated) Pill(tr('نتيجة تقديرية'), fg: AppColors.waiting, bg: AppColors.waitingSoft),
                    if (r.parkingDeficit != null && r.parkingDeficit! > 0)
                      Pill(tr('عجز {0} موقفًا', [r.parkingDeficit]), fg: AppColors.urgent, bg: AppColors.urgentSoft),
                  ],
                )
              else
                ErrorsCard(r.errors),
              const SizedBox(height: 14),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<BuildingKind>(
                      showSelectedIcon: false,
                      segments: [
                        for (final k in BuildingKind.values) ButtonSegment(value: k, label: Text(tr(k.labelAr))),
                      ],
                      selected: {_kind},
                      onSelectionChanged: (s) => setState(() => _kind = s.first),
                    ),
                    const SizedBox(height: 14),
                    FieldGrid([
                      NumField(_land, tr('مساحة الأرض'), suffix: tr('م²'), onChanged: () => setState(() {})),
                      if (!villa)
                        NumField(_typical, tr('الأدوار المتكررة فوق الأرضي'), decimal: false,
                            onChanged: () => setState(() {})),
                      if (!villa)
                        NumField(_unit, tr('المساحة الإجمالية لنموذج الوحدة'), suffix: tr('م²'),
                            onChanged: () => setState(() {})),
                      NumField(_services, tr('خصم الخدمات والجدران المشتركة'), suffix: '%',
                          hint: tr('افتراض من المستخدم'), onChanged: () => setState(() {})),
                      NumField(_parking, tr('المواقف المتاحة'), decimal: false, hint: tr('اتركه فارغًا إن لم يُعرف'),
                          onChanged: () => setState(() {})),
                      if (villa)
                        NumField(_frontage, tr('عرض واجهة القطعة'), suffix: tr('م'), onChanged: () => setState(() {})),
                      if (!villa)
                        NumField(_localCap, tr('حد عددي محلي معتمد'), decimal: false, hint: tr('اختياري'),
                            onChanged: () => setState(() {})),
                    ]),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('ملحق علوي')),
                      value: _annex,
                      onChanged: (v) => setState(() => _annex = v),
                    ),
                    if (villa)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('فيلا متصلة أو شبه متصلة')),
                        value: _attached,
                        onChanged: (v) => setState(() => _attached = v),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('الحساب التفصيلي')),
                      subtitle: Text(tr('أدخل المساحة داخل الارتدادات لكل دور، أو مسطح مبنى قائم')),
                      value: _detailed,
                      onChanged: (v) => setState(() => _detailed = v),
                    ),
                    if (_detailed)
                      for (var k = 0; k < input.floors.length; k++) ...[
                        const SizedBox(height: 8),
                        Text(tr(input.floors[k].name), style: const TextStyle(fontWeight: FontWeight.w600)),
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
              if (r.ok) ...[
                const SizedBox(height: 14),
                KeyValueCard(tr('تفصيل الأدوار'), [
                  for (final f in r.floors)
                    (
                      tr(f.input.name),
                      villa
                          ? tr('{0} م² · صافي {1}', [fmtNum(f.allowedArea), fmtNum(f.netArea)])
                          : tr('{0} م² · {1} وحدة · باقٍ {2} م²',
                              [fmtNum(f.allowedArea), f.units, fmtNum(f.remainder)]) +
                              (f.limitedBySetback ? tr(' · مقيد بالارتدادات') : ''),
                    ),
                ]),
                const SizedBox(height: 14),
                KeyValueCard(tr('الملخص'), [
                  (tr('إجمالي المسطحات'), '${fmtNum(r.grossArea)} ${tr('م²')}'),
                  (tr('الصافي'), '${fmtNum(r.netArea)} ${tr('م²')}'),
                  (tr('العدد حسب المساحة'), fmtNum(r.unitsByArea)),
                  (tr('العدد حسب المواقف'), r.unitsByParking == null ? tr('غير معروف') : fmtNum(r.unitsByParking)),
                  (tr('المواقف المطلوبة للعدد النهائي'), fmtNum(r.parkingRequired)),
                  if (r.parkingDeficit != null) (tr('العجز للوصول لعدد المساحة'), fmtNum(r.parkingDeficit)),
                ]),
                const SizedBox(height: 14),
                ChecksCard(r.checks),
                const SizedBox(height: 14),
                SourcesCard(rules, r.ruleCodes, fromServer: lr.fromServer),
              ],
            ],
          ),
        );
    }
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

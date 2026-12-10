import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'calc_widgets.dart';
import 'calculator_repository.dart';
import 'engine/collective_engine.dart';
import 'engine/rules.dart';

/// حاسبة الطاقة الاستيعابية للسكن الجماعي للأفراد.
class CollectiveCalcScreen extends ConsumerStatefulWidget {
  const CollectiveCalcScreen({super.key, this.study});
  final CalcStudy? study;

  @override
  ConsumerState<CollectiveCalcScreen> createState() => _CollectiveCalcScreenState();
}

class _RoomRow {
  _RoomRow(String count, String area)
      : count = TextEditingController(text: count),
        area = TextEditingController(text: area);
  final TextEditingController count;
  final TextEditingController area;
  void dispose() {
    count.dispose();
    area.dispose();
  }
}

class _CollectiveCalcScreenState extends ConsumerState<CollectiveCalcScreen> {
  HousingCategory _category = HousingCategory.building;
  UrbanScope _scope = UrbanScope.inside;
  bool _target = false;
  bool _catering = false;
  bool _independent = false;
  final _rooms = <_RoomRow>[_RoomRow('20', '16'), _RoomRow('10', '24')];
  final _persons = TextEditingController(text: '300');
  final _toilets = TextEditingController();
  final _sinks = TextEditingController();
  final _showers = TextEditingController();
  final _rest = TextEditingController();
  final _beds = TextEditingController();
  final _lockers = TextEditingController();
  final _cars = TextEditingController();
  final _busCount = TextEditingController();
  final _busCap = TextEditingController(text: '50');
  final _floors = TextEditingController(text: '3');
  final _buildings = TextEditingController(text: '1');
  final _kitchens = TextEditingController();
  final _housingArea = TextEditingController();
  final _site = TextEditingController();
  final _open = TextEditingController();
  final _unbuilt = TextEditingController();
  final _trees = TextEditingController();
  final _street = TextEditingController();

  List<TextEditingController> get _all => [
        _persons, _toilets, _sinks, _showers, _rest, _beds, _lockers, _cars, _busCount, _busCap, _floors,
        _buildings, _kitchens, _housingArea, _site, _open, _unbuilt, _trees, _street,
      ];

  @override
  void initState() {
    super.initState();
    final s = widget.study;
    if (s != null && s.kind == 'collective') {
      final i = CollectiveInput.fromJson(s.inputs);
      String t(num? v) => v == null ? '' : fmtNum(v);
      _category = i.category;
      _scope = i.scope;
      _target = i.targetMode;
      _catering = i.catering;
      _independent = i.independentSite;
      _persons.text = t(i.targetPersons);
      for (final r in _rooms) {
        r.dispose();
      }
      _rooms
        ..clear()
        ..addAll([for (final g in i.rooms) _RoomRow('${g.count}', fmtNum(g.area))]);
      _toilets.text = t(i.toilets);
      _sinks.text = t(i.sinks);
      _showers.text = t(i.showers);
      _rest.text = t(i.restArea);
      _beds.text = t(i.beds);
      _lockers.text = t(i.lockers);
      _cars.text = t(i.carSpaces);
      final buses = i.busCapacities;
      _busCount.text = buses == null ? '' : '${buses.length}';
      _busCap.text = buses == null || buses.isEmpty ? '${i.plannedBusCapacity}' : '${buses.first}';
      _floors.text = '${i.floors}';
      _buildings.text = '${i.buildings}';
      _kitchens.text = t(i.kitchens);
      _housingArea.text = t(i.housingArea);
      _site.text = t(i.siteArea);
      _open.text = t(i.openArea);
      _unbuilt.text = t(i.unbuiltArea);
      _trees.text = t(i.trees);
      _street.text = t(i.streetWidth);
    }
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    for (final r in _rooms) {
      r.dispose();
    }
    super.dispose();
  }

  CollectiveInput _input() {
    final busCount = intOf(_busCount);
    final busCap = intOf(_busCap) ?? 50;
    return CollectiveInput(
      category: _category,
      scope: _scope,
      targetPersons: _target ? (intOf(_persons) ?? 0) : null,
      rooms: _target
          ? const []
          : [
              for (final r in _rooms)
                if (intOf(r.count) != null && numOf(r.area) != null) RoomGroup(intOf(r.count)!, numOf(r.area)!),
            ],
      toilets: intOf(_toilets),
      sinks: intOf(_sinks),
      showers: intOf(_showers),
      restArea: numOf(_rest),
      beds: intOf(_beds),
      lockers: intOf(_lockers),
      carSpaces: intOf(_cars),
      busCapacities: busCount == null ? null : List.filled(busCount.clamp(0, 500).toInt(), busCap),
      plannedBusCapacity: busCap,
      floors: intOf(_floors) ?? 1,
      buildings: _category == HousingCategory.compound ? (intOf(_buildings) ?? 1) : 1,
      catering: _catering,
      kitchens: intOf(_kitchens),
      housingArea: numOf(_housingArea),
      siteArea: numOf(_site),
      openArea: numOf(_open),
      unbuiltArea: numOf(_unbuilt),
      trees: intOf(_trees),
      streetWidth: numOf(_street),
      independentSite: _independent,
    );
  }

  Future<void> _save(CollectiveInput input, CollectiveResult r, RuleSet rules) async {
    final title = await askStudyTitle(context, tr('{0} · {1} فرد', [tr(_category.labelAr), r.capacity]));
    if (title == null || !mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(calculatorRepoProvider).saveStudy(
            kind: 'collective',
            title: title,
            inputs: input.toJson(),
            results: r.toJson(),
            estimated: r.partial || !rules.allApproved(r.ruleCodes),
            rules: rules,
            ruleCodes: r.ruleCodes,
          ),
      success: tr('حُفظت الدراسة'),
    );
    if (ok) ref.invalidate(calcStudiesProvider);
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(calcRulesProvider);
    final lr = loaded.valueOrNull;
    if (lr == null) {
      return Scaffold(
        appBar: sectionAppBar(tr('السكن الجماعي')),
        body: AsyncBody<LoadedRules>(
          value: loaded,
          onRetry: () => ref.invalidate(calcRulesProvider),
          builder: (_) => const SizedBox.shrink(),
        ),
      );
    }
    {
        final rules = lr.rules;
        final input = _input();
        final r = calculateCollective(input, rules);
        final cabins = _category == HousingCategory.cabins;
        return Scaffold(
          appBar: sectionAppBar(tr('السكن الجماعي'), subtitle: tr('الطاقة الاستيعابية والمرافق المطلوبة'), actions: [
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
                  value: fmtNum(r.capacity),
                  unit: _target ? tr('فرد (العدد المستهدف)') : tr('فرد'),
                  subtitle: _target
                      ? tr('المتطلبات الدنيا لهذا العدد')
                      : r.governing == null
                          ? tr('أدخل بيانات المبنى')
                          : tr('القيد الحاكم: {0}', [tr(r.governing!.labelAr)]),
                  badges: [
                    if (r.partial)
                      Pill(tr('نتيجة جزئية: قيود غير معروفة'), fg: AppColors.waiting, bg: AppColors.waitingSoft),
                    if (r.checks.any((c) => c.status == CheckStatus.unmet))
                      Pill(tr('شروط غير مستوفاة'), fg: AppColors.urgent, bg: AppColors.urgentSoft),
                  ],
                )
              else
                ErrorsCard(r.errors),
              const SizedBox(height: 14),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<HousingCategory>(
                      value: _category,
                      decoration: InputDecoration(labelText: tr('التصنيف')),
                      items: [
                        for (final c in HousingCategory.values)
                          DropdownMenuItem(value: c, child: Text(tr(c.labelAr))),
                      ],
                      onChanged: (v) => setState(() => _category = v ?? _category),
                    ),
                    if (!cabins) ...[
                      const SizedBox(height: 12),
                      SegmentedButton<UrbanScope>(
                        showSelectedIcon: false,
                        segments: [
                          for (final s in UrbanScope.values) ButtonSegment(value: s, label: Text(tr(s.labelAr))),
                        ],
                        selected: {_scope},
                        onSelectionChanged: (s) => setState(() => _scope = s.first),
                      ),
                    ],
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: false, label: Text(tr('مبنى قائم'))),
                        ButtonSegment(value: true, label: Text(tr('عدد مستهدف'))),
                      ],
                      selected: {_target},
                      onSelectionChanged: (s) => setState(() => _target = s.first),
                    ),
                    const SizedBox(height: 14),
                    FieldGrid([
                      if (_target) NumField(_persons, tr('عدد الأفراد المستهدف'), decimal: false, onChanged: _refresh),
                      NumField(_floors, tr('عدد الأدوار'), decimal: false, onChanged: _refresh),
                      if (_category == HousingCategory.compound)
                        NumField(_buildings, tr('عدد المباني'), decimal: false, onChanged: _refresh),
                      NumField(_busCap, tr('سعة الحافلة دون السائق'), decimal: false, onChanged: _refresh),
                      if (!cabins && _scope == UrbanScope.inside)
                        NumField(_street, tr('عرض الطريق المؤدي للمدخل'), suffix: tr('م'), onChanged: _refresh),
                      if (cabins) NumField(_housingArea, tr('إجمالي مساحة السكن'), suffix: tr('م²'), onChanged: _refresh),
                    ]),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('خدمة إعاشة أو مطبخ مركزي')),
                      value: _catering,
                      onChanged: (v) => setState(() => _catering = v),
                    ),
                    if (_category == HousingCategory.compound && _scope == UrbanScope.outside)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('على موقع مستقل داخل منطقة حماية التنمية')),
                        value: _independent,
                        onChanged: (v) => setState(() => _independent = v),
                      ),
                  ],
                ),
              ),
              if (!_target) ...[
                const SizedBox(height: 14),
                CardBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('غرف النوم'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 8),
                      for (var k = 0; k < _rooms.length; k++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(child: NumField(_rooms[k].count, tr('عدد الغرف'), decimal: false, onChanged: _refresh)),
                              const SizedBox(width: 10),
                              Expanded(child: NumField(_rooms[k].area, tr('مساحة الغرفة'), suffix: tr('م²'), onChanged: _refresh)),
                              const SizedBox(width: 6),
                              Text(tr('{0} فرد', [sleepCapacityOfRoom(numOf(_rooms[k].area) ?? 0, rules)]),
                                  style: TextStyle(color: AppColors.muted, fontSize: 13)),
                              IconButton(
                                tooltip: tr('حذف'),
                                icon: Icon(Icons.close, color: AppColors.danger),
                                onPressed: () {
                                  final row = _rooms.removeAt(k);
                                  setState(() {});
                                  WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
                                },
                              ),
                            ],
                          ),
                        ),
                      TextButton.icon(
                        onPressed: () => setState(() => _rooms.add(_RoomRow('', ''))),
                        icon: const Icon(Icons.add),
                        label: Text(tr('إضافة نوع غرفة')),
                      ),
                      const SizedBox(height: 8),
                      Text(tr('المرافق والمواقف (اترك الحقل فارغًا إن لم يُعرف)'),
                          style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      const SizedBox(height: 8),
                      FieldGrid([
                        NumField(_toilets, tr('المراحيض'), decimal: false, onChanged: _refresh),
                        NumField(_sinks, tr('المغاسل'), decimal: false, onChanged: _refresh),
                        NumField(_showers, tr('أماكن الاستحمام'), decimal: false, onChanged: _refresh),
                        NumField(_rest, tr('مساحة الاستراحة والطعام'), suffix: tr('م²'), onChanged: _refresh),
                        NumField(_beds, tr('الأسرّة'), decimal: false, onChanged: _refresh),
                        NumField(_lockers, tr('الخزائن'), decimal: false, onChanged: _refresh),
                        NumField(_cars, tr('مواقف السيارات'), decimal: false, onChanged: _refresh),
                        NumField(_busCount, tr('عدد الحافلات'), decimal: false, onChanged: _refresh),
                        if (!_catering && !cabins) NumField(_kitchens, tr('المطابخ'), decimal: false, onChanged: _refresh),
                      ]),
                    ],
                  ),
                ),
              ],
              if (_category != HousingCategory.building) ...[
                const SizedBox(height: 14),
                CardBox(
                  child: FieldGrid([
                    NumField(_site, tr('مساحة الموقع'), suffix: tr('م²'), onChanged: _refresh),
                    NumField(_open, tr('المساحات المفتوحة المتوفرة'), suffix: tr('م²'), onChanged: _refresh),
                    NumField(_unbuilt, tr('الفراغات غير المبنية'), suffix: tr('م²'), onChanged: _refresh),
                    NumField(_trees, tr('الأشجار المتوفرة'), decimal: false, onChanged: _refresh),
                  ]),
                ),
              ],
              if (r.ok) ...[
                if (!_target) ...[
                  const SizedBox(height: 14),
                  KeyValueCard(tr('الطاقة حسب كل قيد'), [
                    for (final l in r.limits)
                      (tr(l.labelAr), l.capacity == null ? tr('غير معروف') : tr('{0} فرد', [l.capacity])),
                  ]),
                ],
                const SizedBox(height: 14),
                KeyValueCard(tr('المطلوب مقابل المتوفر'), [
                  for (final q in r.requirements)
                    (
                      tr(q.labelAr),
                      [
                        '${fmtNum(q.required)}${q.unit.isEmpty ? '' : ' ${tr(q.unit)}'}',
                        if (q.available != null) tr('متوفر {0}', [fmtNum(q.available)]),
                        if ((q.deficit ?? 0) > 0) tr('عجز {0}', [fmtNum(q.deficit)]),
                      ].join(' · '),
                    ),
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
}

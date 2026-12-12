import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/repository.dart' show profileProvider;
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'calc_report.dart';
import 'calc_text.dart';
import 'calc_widgets.dart';
import 'calculator_repository.dart';
import 'engine/collective_blocks.dart';
import 'engine/collective_engine.dart';
import 'engine/districts.dart';
import 'engine/rules.dart';
import 'engine/units_engine.dart' show easternCities;

/// حاسبة السكن الجماعي للأفراد: الطاقة الاستيعابية لعقار قائم، أو متطلبات عدد أفراد محدد.
class CollectiveCalcScreen extends ConsumerStatefulWidget {
  const CollectiveCalcScreen({super.key, this.study});
  final CalcStudy? study;

  @override
  ConsumerState<CollectiveCalcScreen> createState() => _CollectiveCalcScreenState();
}

/// حقول مبنى واحد.
class _Block {
  _Block([HousingBlock? b])
      : bath = b?.bath,
        floors = TextEditingController(text: _i(b?.floors)),
        perRoom = TextEditingController(text: _i(b?.personsPerRoom)),
        rooms = TextEditingController(text: _i(b?.rooms)),
        roomArea = TextEditingController(text: b?.roomArea == null ? '' : fmtNum(b!.roomArea)),
        toilets = TextEditingController(text: _i(b?.toilets)),
        sinks = TextEditingController(text: _i(b?.sinks)),
        showers = TextEditingController(text: _i(b?.showers)),
        kitchens = TextEditingController(text: _i(b?.kitchens)),
        rest = TextEditingController(text: b?.restArea == null ? '' : fmtNum(b!.restArea)),
        persons = TextEditingController(text: _i(b?.persons));
  static String _i(int? v) => v == null ? '' : '$v';
  BathSystem? bath;
  final TextEditingController floors, perRoom, rooms, roomArea, toilets, sinks, showers, kitchens, rest, persons;
  List<TextEditingController> get all => [floors, perRoom, rooms, roomArea, toilets, sinks, showers, kitchens, rest, persons];
  void dispose() {
    for (final c in all) {
      c.dispose();
    }
  }
}

class _CollectiveCalcScreenState extends ConsumerState<CollectiveCalcScreen> {
  CollectiveMode? _mode;
  HousingCategory? _category;
  UrbanScope? _scope;
  bool _catering = false;
  final List<_Block> _blocks = [];
  final _total = TextEditingController();
  final _cars = TextEditingController();
  final _buses = TextEditingController();
  final _busCap = TextEditingController();
  String? _city;
  String? _districtChoice;
  static const _otherDistrict = '__other__';
  final _district = TextEditingController();
  final _plot = TextEditingController();
  final _land = TextEditingController();
  final _ratio = TextEditingController();
  CalcStudy? _saved;
  String? _clientId;
  String? _clientName;

  @override
  void initState() {
    super.initState();
    final s = widget.study;
    if (s != null && s.kind == 'collective') {
      final i = CollectiveStudyInput.fromJson(s.inputs);
      _mode = i.mode;
      _category = i.category;
      _scope = i.scope;
      _catering = i.catering;
      for (final b in i.blocks) {
        _blocks.add(_Block(b));
      }
      _total.text = i.targetTotal == null ? '' : '${i.targetTotal}';
      _cars.text = i.carSpaces == null ? '' : '${i.carSpaces}';
      _buses.text = i.buses == null ? '' : '${i.buses}';
      _busCap.text = i.busCapacity == null ? '' : '${i.busCapacity}';
      _city = easternCities.contains(i.city) ? i.city : null;
      final list = easternDistricts[_city] ?? const <String>[];
      if (list.contains(i.district)) {
        _districtChoice = i.district;
      } else if (i.district.isNotEmpty) {
        _districtChoice = _otherDistrict;
        _district.text = i.district;
      }
      _plot.text = i.plotNumber;
      _land.text = i.landArea == null ? '' : fmtNum(i.landArea);
      _ratio.text = i.buildRatio == null ? '' : fmtNum(i.buildRatio! * 100);
      _saved = s;
      _clientId = s.clientId;
      _clientName = s.clientName;
    }
    if (_blocks.isEmpty) _blocks.add(_Block());
  }

  @override
  void dispose() {
    for (final c in [_total, _cars, _buses, _busCap, _district, _plot, _land, _ratio]) {
      c.dispose();
    }
    for (final b in _blocks) {
      b.dispose();
    }
    super.dispose();
  }

  bool get _existing => _mode == CollectiveMode.existing;
  bool get _target => _mode == CollectiveMode.target;

  /// الفئة الفعلية: المختارة، أو الأنسب للعدد المحدد.
  HousingCategory? get _effCategory {
    if (_category != null || !_target) return _category;
    final n = intOf(_total) ?? 0;
    return n > 500 ? HousingCategory.compound : HousingCategory.building;
  }

  bool get _cabins => _effCategory == HousingCategory.cabins;
  bool get _noKitchens => _catering || _cabins;
  String get _districtName => _districtChoice == null
      ? ''
      : (_districtChoice == _otherDistrict ? _district.text.trim() : _districtChoice!);

  CollectiveStudyInput _input() => CollectiveStudyInput(
        mode: _mode ?? CollectiveMode.existing,
        category: _category,
        targetTotal: _target ? intOf(_total) : null,
        scope: _scope ?? UrbanScope.inside,
        catering: !_cabins && _catering,
        blocks: [
          for (final b in _blocks)
            HousingBlock(
              floors: intOf(b.floors),
              personsPerRoom: intOf(b.perRoom),
              bath: b.bath,
              rooms: _existing ? intOf(b.rooms) : null,
              roomArea: numOf(b.roomArea),
              toilets: _existing && b.bath == BathSystem.shared ? intOf(b.toilets) : null,
              sinks: _existing && b.bath == BathSystem.shared ? intOf(b.sinks) : null,
              showers: _existing && b.bath == BathSystem.shared ? intOf(b.showers) : null,
              kitchens: _existing && !_noKitchens ? intOf(b.kitchens) : null,
              restArea: _existing ? numOf(b.rest) : null,
              persons: _existing || _blocks.length == 1 ? null : intOf(b.persons),
            ),
        ],
        carSpaces: _existing ? intOf(_cars) : null,
        buses: _existing ? intOf(_buses) : null,
        busCapacity: _existing ? intOf(_busCap) : null,
        city: _city ?? '',
        district: _districtName,
        plotNumber: _plot.text.trim(),
        landArea: numOf(_land),
        buildRatio: numOf(_ratio) == null ? null : numOf(_ratio)! / 100,
      );

  List<String> _missing() {
    bool empty(TextEditingController c) => (numOf(c) ?? 0) <= 0;
    bool blank(TextEditingController c) => numOf(c) == null;
    final multi = _blocks.length > 1;
    final m = <String>[
      if (_mode == null) tr('طريقة الحساب'),
      if (_target && empty(_total)) tr('عدد الأفراد'),
      if (_existing && _category == null) tr('الفئة'),
      if (!_cabins && _effCategory != null && _scope == null) tr('النطاق'),
    ];
    if (_effCategory == null) return m;
    // بيانات الأرض اختيارية، لكن المساحة والنسبة تُدخلان معًا لحساب كفاية الأرض
    if (!empty(_land) && empty(_ratio)) m.add(tr('نسبة البناء'));
    if (empty(_land) && !empty(_ratio)) m.add(tr('مساحة الأرض'));
    for (var k = 0; k < _blocks.length; k++) {
      final b = _blocks[k];
      final name = _blockName(k);
      final miss = [
        if (!_cabins && empty(b.floors) && (_existing || (multi && !empty(_land)))) tr('عدد الأدوار'),
        if (multi && empty(b.perRoom)) _cabins ? tr('أفراد الكبينة') : tr('أفراد الغرفة'),
        if (_existing && b.bath == null) tr('نظام دورات المياه'),
        if (_existing) ...[
          if (empty(b.rooms)) _cabins ? tr('عدد الكبائن') : tr('عدد الغرف'),
          if (empty(b.roomArea)) _cabins ? tr('مساحة الكبينة') : tr('مساحة الغرفة'),
          if (b.bath == BathSystem.shared) ...[
            if (blank(b.toilets)) tr('المراحيض'),
            if (blank(b.sinks)) tr('المغاسل'),
            if (blank(b.showers)) tr('أماكن الاستحمام'),
          ],
          if (!_noKitchens && blank(b.kitchens)) tr('المطابخ'),
          if (blank(b.rest)) tr('مساحة الاستراحة والطعام'),
        ] else if (_target && multi)
          if (empty(b.persons)) tr('عدد الأفراد'),
      ];
      if (miss.isNotEmpty) m.add('$name: ${miss.join('، ')}');
    }
    return m;
  }

  String _title(CollectiveStudyInput i, CollectiveStudyResult r) => [
        tr(r.category?.labelAr ?? ''),
        if (i.district.isNotEmpty) i.district,
        tr('{0} فرد', [r.capacity]),
      ].join(' · ');

  Future<void> _updateStudy(CollectiveStudyInput input, CollectiveStudyResult r, RuleSet rules) async {
    final old = _saved;
    if (old == null) return;
    await runAction(
      context,
      () async {
        final repo = ref.read(calculatorRepoProvider);
        final saved = await repo.saveStudy(
          kind: 'collective',
          title: old.title,
          clientId: _clientId,
          parentId: old.id,
          inputs: input.toJson(),
          results: r.toJson(),
          estimated: r.partial || !rules.allApproved(r.ruleCodes),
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

  Future<void> _save(CollectiveStudyInput input, CollectiveStudyResult r, RuleSet rules) async {
    final clients = await ref.read(calcClientsProvider.future).catchError((_) => <(String, String)>[]);
    if (!mounted) return;
    final res = await askStudySave(context, _title(input, r), clients, initialClient: _clientId);
    if (res == null || !mounted) return;
    await runAction(
      context,
      () async {
        final saved = await ref.read(calculatorRepoProvider).saveStudy(
              kind: 'collective',
              title: res.$1,
              clientId: res.$2,
              inputs: input.toJson(),
              results: r.toJson(),
              estimated: r.partial || !rules.allApproved(r.ruleCodes),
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

  String _blockName(int k) => switch (_effCategory) {
        HousingCategory.building => tr('المبنى'),
        HousingCategory.cabins => _blocks.length > 1 ? tr('الكبائن {0}', [k + 1]) : tr('الكبائن'),
        _ => tr('المبنى {0}', [k + 1]),
      };

  String _blockTitle(BlockResult b) => [
        _blockName(b.index),
        _cabins ? tr('{0} أفراد للكبينة', [b.personsPerRoom]) : tr('{0} أفراد للغرفة', [b.personsPerRoom]),
        tr(b.bath.labelAr),
      ].join(' · ');

  String _sanitary(BlockResult b) {
    if (b.bath == BathSystem.ensuite) {
      return _cabins
          ? tr('{0} حمام (حمام لكل كبينة)', [b.toiletsReq])
          : tr('{0} حمام (حمام لكل غرفة)', [b.toiletsReq]);
    }
    if (b.toiletsAvail != null) {
      return tr('مراحيض {0}/{1} · مغاسل {2}/{3} · استحمام {4}/{5}',
          [b.toiletsAvail, b.toiletsReq, b.sinksAvail, b.sinksReq, b.showersAvail, b.showersReq]);
    }
    return tr('{0} مرحاض · {1} مغسلة · {2} مكان استحمام', [b.toiletsReq, b.sinksReq, b.showersReq]);
  }

  void _setCategory(HousingCategory? v) {
    setState(() {
      _category = v;
      if (v == HousingCategory.building) {
        while (_blocks.length > 1) {
          final x = _blocks.removeLast();
          WidgetsBinding.instance.addPostFrameCallback((_) => x.dispose());
        }
      }
    });
  }

  String _req(Requirement q) => '${fmtNum(q.required)}${q.unit.isEmpty ? '' : ' ${tr(q.unit)}'}';

  void _report(CollectiveStudyInput i, CollectiveStudyResult r, LoadedRules lr) {
    final m2 = tr('م²');
    final target = r.mode == CollectiveMode.target;
    exportReportPdf(context, CalcReport(
      title: _saved?.title.isNotEmpty == true ? _saved!.title : _title(i, r),
      kindLabel: tr('السكن الجماعي للأفراد'),
      headline: tr('{0} فرد', [r.capacity]),
      governing: '',
      studyNumber: _saved?.number,
      clientName: _clientName,
      preparedBy: ref.read(profileProvider).valueOrNull?.name,
      location: [
        if (i.city.isNotEmpty) tr(i.city),
        if (i.district.isNotEmpty) i.district,
        if (i.plotNumber.isNotEmpty) tr('أرض رقم {0}', [i.plotNumber]),
        tr(r.category!.labelAr),
        tr(i.mode.labelAr),
      ].join(' · '),
      kpis: [
        ReportKpi(target ? tr('عدد الأفراد') : tr('الطاقة الاستيعابية'), tr('{0} فرد', [r.capacity])),
        if (target) ReportKpi(tr('الفئة الأنسب'), tr((r.recommended ?? r.category)!.labelAr)),
        ReportKpi(_cabins ? tr('الكبائن') : tr('غرف النوم'), fmtNum(r.rooms)),
        ReportKpi(tr('دورات المياه'), fmtNum(r.toilets)),
        if (r.kitchens > 0) ReportKpi(tr('المطابخ'), fmtNum(r.kitchens)),
        ReportKpi(tr('الاستراحة والطعام'), '${fmtNum(r.rest)} $m2'),
        if (r.totalBuilt != null) ReportKpi(tr('مسطح البناء التقديري'), '${fmtNum(r.totalBuilt)} $m2'),
        if (r.landFits == false) ReportKpi(tr('الأرض لا تكفي'), '${fmtNum(r.landNeeded)} $m2', alert: true),
      ],
      warnings: [
        if (!target && r.governing != null) tr('ما يحد الطاقة: {0}', [tr(r.governing!)]),
        if (target) tr(r.recommendReason, [500]),
        if (r.partial) tr('نتيجة جزئية: بعض القيود غير معروفة، ولا تُعامل كصفر.'),
        if (!lr.fromServer) tr('استُخدمت القواعد المضمّنة في التطبيق.'),
      ],
      tables: [
        ReportTable(tr('المدخلات'), [tr('البند'), tr('القيمة')], pairs: true, [
          [tr('طريقة الحساب'), tr(i.mode.labelAr)],
          [tr('الفئة'), tr(r.category!.labelAr)],
          if (target) [tr('عدد الأفراد'), '${i.targetTotal}'],
          if (!_cabins) [tr('النطاق'), tr(i.scope.labelAr)],
          [tr('عدد المباني'), '${i.blocks.length}'],
          if (!_cabins) [tr('إعاشة أو مطبخ مركزي'), i.catering ? tr('نعم') : tr('لا')],
          if (i.landArea != null) [tr('مساحة الأرض'), '${fmtNum(i.landArea)} $m2'],
          if (i.buildRatio != null) [tr('نسبة البناء'), '${fmtNum(i.buildRatio! * 100)}%'],
        ]),
        if (target)
          ReportTable(tr('خيارات الغرف'), [tr('أفراد الغرفة'), tr('الغرف'), tr('مساحة الغرفة'), tr('دورات المياه')], [
            for (final o in r.roomOptions)
              ['${o.personsPerRoom}', '${o.rooms}', '${fmtNum(o.roomArea)} $m2', '${o.bathrooms}'],
          ]),
        ReportTable(
          tr('المباني'),
          [tr('المبنى'), tr('الأفراد'), tr('الغرف'), tr('دورات المياه'), tr('المطابخ'), tr('الاستراحة')],
          [
            for (final b in r.blocks)
              [
                _blockTitle(b),
                '${b.persons}',
                _cabins
                    ? tr('{0} × {1} م²', [b.rooms, fmtNum(b.roomArea)])
                    : tr('{0} × {1} م² ({2} بالدور)', [b.rooms, fmtNum(b.roomArea), b.roomsPerFloor]),
                _sanitary(b),
                b.kitchensReq == 0 ? '—' : '${b.kitchensReq}',
                '${fmtNum(b.restReq)} $m2',
              ],
          ],
        ),
        if (!target)
          ReportTable(tr('ما يحد طاقة كل مبنى'), [tr('المبنى'), tr('القيد'), tr('الطاقة')], [
            for (final b in r.blocks)
              for (final l in b.limits)
                [
                  tr('المبنى {0}', [b.index + 1]),
                  tr(l.labelAr),
                  l.capacity == null ? tr('غير معروف') : '${l.capacity}',
                ],
          ]),
        if (!target && r.blocks.any((b) => b.upgrades.isNotEmpty))
          ReportTable(tr('لرفع الطاقة إلى سعة الغرف'), [tr('المبنى'), tr('البند'), tr('الإضافة')], [
            for (final b in r.blocks)
              for (final u in b.upgrades) [tr('المبنى {0}', [b.index + 1]), tr(u.labelAr), fmtNum(u.add)],
          ]),
        ReportTable(tr('مرافق وخدمات أساسية مطلوبة'), [tr('البند')], [
          for (final f in r.facilities) [tr(f)],
        ]),
        ReportTable(tr('متطلبات مشتركة'), [tr('البند'), tr('المطلوب'), tr('المتوفر')], [
          for (final q in r.shared)
            [trReq(q), _req(q), q.available == null ? '—' : fmtNum(q.available)],
        ]),
        if (target && (r.landNeeded != null || r.totalBuilt != null))
          ReportTable(tr('الأرض'), [tr('البند'), tr('القيمة')], [
            [tr('مسطح البناء التقديري'), '${fmtNum(r.totalBuilt)} $m2'],
            if (i.landArea != null && i.buildRatio != null)
              [tr('المسطح المتاح للأرضي'), '${fmtNum(i.landArea! * i.buildRatio!)} $m2'],
            if (r.suggestedFloors != null) [tr('أقل عدد أدوار على هذه الأرض'), '${r.suggestedFloors}'],
            if (r.footprint != null) [tr('مسطح الأرضي التقديري للمباني'), '${fmtNum(r.footprint)} $m2'],
            if (r.landNeeded != null) [tr('أقل مساحة أرض بنسبة البناء'), '${fmtNum(r.landNeeded)} $m2'],
            if (r.landFits != null) [tr('الأرض المدخلة'), r.landFits! ? tr('تكفي') : tr('لا تكفي')],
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
        appBar: sectionAppBar(tr('السكن الجماعي')),
        body: AsyncBody<LoadedRules>(
          value: loaded,
          onRetry: () => ref.invalidate(calcRulesProvider),
          builder: (_) => const SizedBox.shrink(),
        ),
      );
    }
    final rules = lr.rules;
    final input = _input();
    final r = calculateCollectiveStudy(input, rules);
    final missing = _missing();
    final show = missing.isEmpty && r.ok;
    final target = _mode == CollectiveMode.target;
    final m2 = tr('م²');
    void up() => setState(() {});
    return Scaffold(
      appBar: sectionAppBar(tr('السكن الجماعي'), actions: [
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
          if (show && target)
            ResultHero(
              value: fmtNum(r.rooms),
              unit: _cabins ? tr('كبينة') : tr('غرفة'),
              subtitle: tr('لـ{0} فرد · الأنسب: {1}', [r.capacity, tr((r.recommended ?? r.category)!.labelAr)]),
              badges: [
                if (_category != null && r.recommended != null && _category != r.recommended)
                  Pill(tr('اخترت: {0}', [tr(_category!.labelAr)]), fg: AppColors.waiting, bg: AppColors.waitingSoft),
                if (r.landFits == false) Pill(tr('الأرض لا تكفي'), fg: AppColors.urgent, bg: AppColors.urgentSoft),
              ],
            )
          else if (show)
            ResultHero(
              value: fmtNum(r.capacity),
              unit: tr('فرد'),
              subtitle: target
                  ? tr('{0} غرفة · {1} دورة مياه', [r.rooms, r.toilets])
                  : (r.governing == null ? tr('{0} غرفة', [r.rooms]) : tr('ما يحد الطاقة: {0}', [tr(r.governing!)])),
              badges: [
                if (r.partial) Pill(tr('نتيجة جزئية'), fg: AppColors.waiting, bg: AppColors.waitingSoft),
                if (r.landFits == false) Pill(tr('الأرض لا تكفي'), fg: AppColors.urgent, bg: AppColors.urgentSoft),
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
                StepTitle('1', tr('طريقة الحساب')),
                DropdownButtonFormField<CollectiveMode>(
                  value: _mode,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('طريقة الحساب *')),
                  hint: Text(tr('اختر')),
                  items: [
                    DropdownMenuItem(value: CollectiveMode.existing, child: Text(tr('الطاقة الاستيعابية لعقار قائم'))),
                    DropdownMenuItem(value: CollectiveMode.target, child: Text(tr('متطلبات عدد أفراد محدد'))),
                  ],
                  onChanged: (v) => setState(() => _mode = v),
                ),
                if (_target) ...[
                  StepTitle('2', tr('العدد المطلوب')),
                  FieldGrid([
                    NumField(_total, tr('عدد الأفراد *'), decimal: false, onChanged: up),
                    DropdownButtonFormField<HousingCategory?>(
                      value: _category,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: tr('الفئة')),
                      items: [
                        DropdownMenuItem<HousingCategory?>(value: null, child: Text(tr('الأنسب تلقائيًا'))),
                        for (final c in HousingCategory.values)
                          DropdownMenuItem<HousingCategory?>(value: c, child: Text(tr(c.labelAr))),
                      ],
                      onChanged: _setCategory,
                    ),
                    if (!_cabins)
                      DropdownButtonFormField<UrbanScope>(
                        value: _scope,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: tr('النطاق *')),
                        hint: Text(tr('اختر')),
                        items: [
                          for (final s in UrbanScope.values) DropdownMenuItem(value: s, child: Text(tr(s.labelAr))),
                        ],
                        onChanged: (v) => setState(() => _scope = v),
                      ),
                  ]),
                ],
                if (_existing) ...[
                StepTitle('2', tr('التصنيف')),
                FieldGrid([
                  DropdownButtonFormField<HousingCategory>(
                    value: _category,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('الفئة *')),
                    hint: Text(tr('اختر')),
                    items: [
                      for (final c in HousingCategory.values) DropdownMenuItem(value: c, child: Text(tr(c.labelAr))),
                    ],
                    onChanged: _setCategory,
                  ),
                  if (!_cabins)
                    DropdownButtonFormField<UrbanScope>(
                      value: _scope,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: tr('النطاق *')),
                      hint: Text(tr('اختر')),
                      items: [
                        for (final s in UrbanScope.values) DropdownMenuItem(value: s, child: Text(tr(s.labelAr))),
                      ],
                      onChanged: (v) => setState(() => _scope = v),
                    ),
                ]),
                ],
                if (_mode != null) ...[
                if (!_cabins)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('إعاشة أو مطبخ مركزي')),
                    value: _catering,
                    onChanged: (v) => setState(() => _catering = v),
                  ),
                if (_effCategory != null) ...[
                StepTitle('3', _target
                    ? tr('تفضيلات السكن')
                    : _effCategory == HousingCategory.building ? tr('المبنى') : _cabins ? tr('الكبائن') : tr('المباني')),
                for (var k = 0; k < _blocks.length; k++) _blockCard(k),
                if (_effCategory != HousingCategory.building)
                  TextButton.icon(
                    onPressed: () => setState(() => _blocks.add(_Block())),
                    icon: const Icon(Icons.add),
                    label: Text(_cabins ? tr('إضافة نوع كبائن') : tr('إضافة مبنى')),
                  ),
                // في العدد المحدد تُحسب الحافلات والمواقف في النتائج، فلا مدخلات لها
                if (_existing) ...[
                  StepTitle('4', tr('الحافلات والمواقف')),
                  FieldGrid([
                    NumField(_cars, tr('مواقف السيارات'), decimal: false, onChanged: up),
                    NumField(_buses, tr('عدد الحافلات'), decimal: false, onChanged: up),
                    NumField(_busCap, tr('سعة الحافلة دون السائق'), decimal: false, onChanged: up),
                  ]),
                ],
                StepTitle(_existing ? '5' : '4', tr('بيانات الأرض')),
                FieldGrid([
                  DropdownButtonFormField<String>(
                    value: _city,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('المدينة')),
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
                    decoration: InputDecoration(labelText: tr('الحي')),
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
                      decoration: InputDecoration(labelText: tr('اسم الحي')),
                      onChanged: (_) => up(),
                    ),
                  TextField(
                    controller: _plot,
                    decoration: InputDecoration(labelText: tr('رقم الأرض')),
                    onChanged: (_) => up(),
                  ),
                  NumField(_land, tr('مساحة الأرض'), suffix: m2, onChanged: up),
                  NumField(_ratio, tr('نسبة البناء'), suffix: '%', onChanged: up),
                ]),
                ],
                ],
              ],
            ),
          ),
          if (show && target) ...[
            const SizedBox(height: 14),
            KeyValueCard(tr('الفئة الأنسب'), [
              (tr((r.recommended ?? r.category)!.labelAr), tr(r.recommendReason, [500])),
            ]),
            const SizedBox(height: 14),
            KeyValueCard(tr('خيارات الغرف لـ{0} فرد', [r.capacity]), [
              for (final o in r.roomOptions)
                (
                  tr('{0} أفراد للغرفة', [o.personsPerRoom]),
                  o.ensuite
                      ? tr('{0} غرفة × {1} م² · {2} حمام', [o.rooms, fmtNum(o.roomArea), o.bathrooms])
                      : tr('{0} غرفة × {1} م² · {2} دورة مياه', [o.rooms, fmtNum(o.roomArea), o.bathrooms]),
                ),
            ]),
          ],
          if (show) ...[
            for (final b in r.blocks) ...[
              const SizedBox(height: 14),
              KeyValueCard(_blockTitle(b), [
                (target ? tr('عدد الأفراد') : tr('الطاقة'), tr('{0} فرد', [b.persons])),
                if (!target && b.sleepCapacity != null) (tr('سعة غرف النوم'), tr('{0} فرد', [b.sleepCapacity])),
                if (_cabins)
                  (tr('الكبائن'), tr('{0} × {1} م²', [b.rooms, fmtNum(b.roomArea)]))
                else
                  (tr('غرف النوم'), tr('{0} × {1} م² ({2} بالدور)', [b.rooms, fmtNum(b.roomArea), b.roomsPerFloor])),
                (tr('دورات المياه'), _sanitary(b)),
                if (b.kitchensReq > 0)
                  (
                    tr('المطابخ'),
                    b.kitchensAvail == null
                        ? fmtNum(b.kitchensReq)
                        : tr('المطلوب {0} · المتوفر {1}', [b.kitchensReq, b.kitchensAvail]),
                  ),
                (tr('الاستراحة والطعام'), '${fmtNum(b.restReq)} $m2'),
                if (b.builtArea != null) (tr('مسطح البناء التقديري'), '${fmtNum(b.builtArea)} $m2'),
                if (b.governing != null) (tr('ما يحد الطاقة'), tr(b.governing!.labelAr)),
                for (final u in b.upgrades) (tr('لرفع الطاقة: {0}', [tr(u.labelAr)]), '+${fmtNum(u.add)}'),
              ]),
            ],
            const SizedBox(height: 14),
            KeyValueCard(tr('متطلبات مشتركة'), [
              for (final q in r.shared)
                (trReq(q), q.available == null ? _req(q) : tr('المطلوب {0} · المتوفر {1}', [_req(q), fmtNum(q.available)])),
            ]),
            const SizedBox(height: 14),
            KeyValueCard(tr('مرافق وخدمات أساسية مطلوبة'), [
              for (final f in r.facilities) (tr(f), '✓'),
            ]),
            if (target && (r.landNeeded != null || r.totalBuilt != null)) ...[
              const SizedBox(height: 14),
              KeyValueCard(tr('الأرض'), [
                (tr('مسطح البناء التقديري'), '${fmtNum(r.totalBuilt)} $m2'),
                if (input.landArea != null && input.buildRatio != null)
                  (tr('المسطح المتاح للأرضي'), '${fmtNum(input.landArea! * input.buildRatio!)} $m2'),
                if (r.suggestedFloors != null) (tr('أقل عدد أدوار على هذه الأرض'), '${r.suggestedFloors}'),
                if (r.footprint != null) (tr('مسطح الأرضي التقديري للمباني'), '${fmtNum(r.footprint)} $m2'),
                if (r.landNeeded != null) (tr('أقل مساحة أرض بنسبة البناء'), '${fmtNum(r.landNeeded)} $m2'),
                if (r.landFits != null) (tr('الأرض المدخلة'), r.landFits! ? tr('تكفي') : tr('لا تكفي')),
                if (r.maxFloors != null) (tr('أقصى أدوار المبنى السكني (23 م)'), '${r.maxFloors}'),
              ]),
            ],
            const SizedBox(height: 14),
            ChecksCard(r.checks),
            const SizedBox(height: 10),
            Text(tr('النتائج ليست ترخيصًا أو اعتمادًا هندسيًا.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _blockCard(int k) {
    final b = _blocks[k];
    void up() => setState(() {});
    final multi = _blocks.length > 1;
    final m2 = tr('م²');
    return Container(
      key: ObjectKey(b),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 10),
      decoration: BoxDecoration(border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(_blockName(k), style: const TextStyle(fontWeight: FontWeight.w600)),
            const Spacer(),
            IconButton(
              tooltip: tr('حذف'),
              icon: Icon(Icons.close, color: AppColors.danger),
              onPressed: _blocks.length <= 1
                  ? null
                  : () {
                      final v = _blocks.removeAt(k);
                      setState(() {});
                      WidgetsBinding.instance.addPostFrameCallback((_) => v.dispose());
                    },
            ),
          ]),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FieldGrid([
              if (!_cabins)
                NumField(b.floors, _existing ? tr('عدد الأدوار *') : tr('عدد الأدوار'), decimal: false, onChanged: up),
              NumField(
                b.perRoom,
                _cabins
                    ? (multi ? tr('أفراد الكبينة *') : tr('أفراد الكبينة'))
                    : (multi ? tr('أفراد الغرفة *') : tr('أفراد الغرفة')),
                decimal: false,
                onChanged: up,
              ),
              DropdownButtonFormField<BathSystem>(
                value: b.bath,
                isExpanded: true,
                decoration: InputDecoration(labelText: _existing ? tr('نظام دورات المياه *') : tr('نظام دورات المياه')),
                hint: Text(tr('اختر')),
                items: [for (final x in BathSystem.values) DropdownMenuItem(value: x, child: Text(tr(x.labelAr)))],
                onChanged: (v) => setState(() => b.bath = v),
              ),
              if (_target) ...[
                if (multi) NumField(b.persons, tr('عدد الأفراد *'), decimal: false, onChanged: up),
                NumField(b.roomArea, _cabins ? tr('مساحة الكبينة') : tr('مساحة الغرفة'), suffix: m2, onChanged: up),
              ],
              if (_existing) ...[
                NumField(b.rooms, _cabins ? tr('عدد الكبائن *') : tr('عدد الغرف *'), decimal: false, onChanged: up),
                NumField(b.roomArea, _cabins ? tr('مساحة الكبينة *') : tr('مساحة الغرفة *'), suffix: m2, onChanged: up),
                if (b.bath == BathSystem.shared) ...[
                  NumField(b.toilets, tr('المراحيض *'), decimal: false, onChanged: up),
                  NumField(b.sinks, tr('المغاسل *'), decimal: false, onChanged: up),
                  NumField(b.showers, tr('أماكن الاستحمام *'), decimal: false, onChanged: up),
                ],
                if (!_noKitchens) NumField(b.kitchens, tr('المطابخ *'), decimal: false, onChanged: up),
                NumField(b.rest, tr('مساحة الاستراحة والطعام *'), suffix: m2, onChanged: up),
              ],
            ]),
          ),
        ],
      ),
    );
  }
}

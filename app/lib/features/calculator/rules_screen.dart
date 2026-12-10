import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/repository.dart' show profileProvider;
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'calc_widgets.dart';
import 'calculator_repository.dart';
import 'engine/rules.dart';

/// إدارة قواعد الحاسبة: اقتراح التعديل، والاعتماد من معتمد مستقل، وسجل التدقيق.
class CalcRulesScreen extends ConsumerStatefulWidget {
  const CalcRulesScreen({super.key});

  @override
  ConsumerState<CalcRulesScreen> createState() => _CalcRulesScreenState();
}

class _CalcRulesScreenState extends ConsumerState<CalcRulesScreen> {
  RuleStatus? _filter;

  void _refresh() {
    ref.invalidate(calcRuleRowsProvider);
    ref.invalidate(calcRulesProvider);
    ref.invalidate(calcAuditProvider);
  }

  Future<void> _edit(RuleRow r) async {
    final v = TextEditingController(text: fmtNum(r.value, digits: 4));
    final p = TextEditingController(text: r.pages);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(r.label)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NumField(v, tr('القيمة'), suffix: r.unit == 'ratio' ? tr('(0–1)') : null),
            const SizedBox(height: 12),
            TextField(controller: p, decoration: InputDecoration(labelText: tr('الصفحات في المرجع'))),
            const SizedBox(height: 10),
            Text(tr('تعديل القيمة يعيد القاعدة «قيد المراجعة» حتى يعتمدها شخص آخر.'),
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('اقتراح'))),
        ],
      ),
    );
    final value = numOf(v);
    final pages = p.text.trim();
    if (ok != true || value == null || !mounted) return;
    if (await runAction(context, () => ref.read(calculatorRepoProvider).proposeRule(r.code, value: value, pages: pages),
        success: tr('أُرسل التعديل للمراجعة'))) {
      _refresh();
    }
  }

  Future<void> _status(RuleRow r, RuleStatus s) async {
    if (await runAction(context, () => ref.read(calculatorRepoProvider).setRuleStatus(r.code, s),
        success: tr('تم تحديث حالة القاعدة'))) {
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(calcRuleRowsProvider);
    final audit = ref.watch(calcAuditProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    bool can(String k) => profile?.can(k) ?? false;
    final canPropose = can(Permissions.calculatorRules) || can(Permissions.calculatorApprove);
    final canApprove = can(Permissions.calculatorApprove);

    return Scaffold(
      appBar: sectionAppBar(tr('القواعد والمراجع'), subtitle: tr('معاملات الحاسبة ومصادرها')),
      body: RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(tr('الكل')),
                  selected: _filter == null,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _filter = null),
                ),
                for (final s in RuleStatus.values)
                  ChoiceChip(
                    label: Text(tr(s.labelAr)),
                    selected: _filter == s,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            AsyncBody<List<RuleRow>>(
              value: rows,
              onRetry: _refresh,
              builder: (all) {
                final list = all.where((r) => _filter == null || r.status == _filter).toList();
                if (list.isEmpty) return EmptyState(tr('لا توجد قواعد'), icon: Icons.rule_outlined);
                return Column(children: [
                  for (final r in list) ...[
                    CardBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(tr(r.label), style: const TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              RuleStatusPill(r.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              r.unit == 'ratio' ? '${fmtNum(r.value * 100)}%' : fmtNum(r.value, digits: 2),
                              r.pages.isEmpty ? tr('رقم الصفحة غير مثبت') : tr('ص {0}', [r.pages]),
                              tr('الإصدار {0}', [r.version]),
                              if (r.proposer != null) tr('اقترحه {0}', [r.proposer]),
                              if (r.approver != null) tr('اعتمده {0}', [r.approver]),
                            ].join(' · '),
                            style: TextStyle(fontSize: 13, color: AppColors.muted),
                          ),
                          Text(r.code, style: TextStyle(fontSize: 11, color: AppColors.faint)),
                          if (canPropose || canApprove)
                            Wrap(
                              spacing: 4,
                              children: [
                                if (canPropose)
                                  TextButton(onPressed: () => _edit(r), child: Text(tr('اقتراح تعديل'))),
                                if (canApprove && r.status != RuleStatus.approved)
                                  TextButton(
                                    onPressed: () => _status(r, RuleStatus.approved),
                                    child: Text(tr('اعتماد')),
                                  ),
                                if (canApprove && r.status != RuleStatus.suspended)
                                  TextButton(
                                    onPressed: () => _status(r, RuleStatus.suspended),
                                    child: Text(tr('إيقاف'), style: TextStyle(color: AppColors.danger)),
                                  ),
                                if (canPropose && r.status == RuleStatus.suspended)
                                  TextButton(
                                    onPressed: () => _status(r, RuleStatus.underReview),
                                    child: Text(tr('إعادة للمراجعة')),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ]);
              },
            ),
            const SizedBox(height: 16),
            SectionHeader(tr('سجل التدقيق')),
            const SizedBox(height: 8),
            AsyncBody<List<Map<String, dynamic>>>(
              value: audit,
              onRetry: () => ref.invalidate(calcAuditProvider),
              builder: (events) {
                if (events.isEmpty) return EmptyState(tr('لا توجد أحداث'), icon: Icons.history);
                return CardBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final e in events)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Text(_eventText(e), style: const TextStyle(fontSize: 13)),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _eventText(Map<String, dynamic> e) {
    final when = DateTime.tryParse('${e['created_at']}')?.toLocal();
    final date = when == null ? '' : '${when.year}/${when.month}/${when.day} ${when.hour}:${when.minute.toString().padLeft(2, '0')}';
    final actor = (e['actor'] as Map?)?['name'] ?? tr('النظام');
    final after = e['after'] as Map?;
    final action = switch ('${e['action']}') {
      'insert' => tr('إضافة'),
      'update' => tr('تعديل'),
      'delete' => tr('حذف'),
      'restore' => tr('استرجاع'),
      _ => '${e['action']}',
    };
    final what = e['entity'] == 'rule'
        ? '${e['entity_id']} = ${after?['value'] ?? ''} (${tr(RuleStatus.from(after?['status'] as String?).labelAr)})'
        : tr('دراسة {0}', ['${e['entity_id']}'.substring(0, 8)]);
    return '$date · $actor · $action · $what';
  }
}

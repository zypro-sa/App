import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../data/repository.dart' show profileProvider;
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'calc_widgets.dart';
import 'calculator_repository.dart';

/// الحاسبة العقارية: بطاقتا الحاسبة والدراسات المحفوظة.
class CalculatorScreen extends ConsumerStatefulWidget {
  const CalculatorScreen({super.key});

  @override
  ConsumerState<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends ConsumerState<CalculatorScreen> {
  String _query = '';

  void _open(CalcStudy s) =>
      context.go(s.kind == 'units' ? '/more/calculator/units' : '/more/calculator/collective', extra: s);

  @override
  Widget build(BuildContext context) {
    final studies = ref.watch(calcStudiesProvider);
    final rules = ref.watch(calcRulesProvider).valueOrNull;
    final profile = ref.watch(profileProvider).valueOrNull;
    bool can(String k) => profile?.can(k) ?? false;
    final manageRules = can(Permissions.calculatorRules) || can(Permissions.calculatorApprove);
    return Scaffold(
      appBar: sectionAppBar(tr('الحاسبة العقارية'), subtitle: tr('دراسات أولية وفق الاشتراطات البلدية')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(calcStudiesProvider);
          ref.invalidate(calcRulesProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          children: [
            _Entry(
              icon: Icons.apartment_outlined,
              title: tr('حاسبة الوحدات السكنية'),
              body: tr('عدد الوحدات من مساحة الأرض ونسب البناء والأدوار، مع قيد المواقف'),
              onTap: () => context.go('/more/calculator/units'),
            ),
            const SizedBox(height: 10),
            _Entry(
              icon: Icons.groups_outlined,
              title: tr('السكن الجماعي للأفراد'),
              body: tr('الطاقة الاستيعابية لمبنى قائم، أو المرافق المطلوبة لعدد مستهدف'),
              onTap: () => context.go('/more/calculator/collective'),
            ),
            if (manageRules) ...[
              const SizedBox(height: 10),
              _Entry(
                icon: Icons.rule_outlined,
                title: tr('القواعد والمراجع'),
                body: tr('اقتراح تعديل القواعد واعتمادها وسجل التدقيق'),
                onTap: () => context.go('/more/calculator/rules'),
              ),
            ],
            if (rules != null && !rules.fromServer) ...[
              const SizedBox(height: 10),
              Pill(tr('القواعد من نسخة التطبيق؛ تعذّر تحميلها من الخادم'), fg: AppColors.waiting, bg: AppColors.waitingSoft),
            ],
            const SizedBox(height: 20),
            SectionHeader(tr('الدراسات المحفوظة')),
            const SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('ابحث بالعنوان أو العميل')),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 10),
            AsyncBody<List<CalcStudy>>(
              value: studies,
              onRetry: () => ref.invalidate(calcStudiesProvider),
              builder: (all) {
                final list = all
                    .where((s) => _query.isEmpty || s.title.contains(_query) || (s.clientName ?? '').contains(_query))
                    .toList();
                if (list.isEmpty) return EmptyState(tr('لا توجد دراسات محفوظة'), icon: Icons.calculate_outlined);
                return Column(children: [
                  for (final s in list) ...[_StudyTile(s, onOpen: () => _open(s)), const SizedBox(height: 8)],
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({required this.icon, required this.title, required this.body, required this.onTap});
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: AppColors.accentText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(body, style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
            ),
          ),
          Icon(AppIcons.forward, color: AppColors.faint),
        ],
      ),
    );
  }
}

class _StudyTile extends ConsumerWidget {
  const _StudyTile(this.s, {required this.onOpen});
  final CalcStudy s;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = s.kind == 'units';
    final value = units ? s.results['units'] : s.results['capacity'];
    final d = s.createdAt;
    final date = '${d.year}/${d.month}/${d.day}';
    return CardBox(
      onTap: onOpen,
      child: Row(
        children: [
          Icon(units ? Icons.apartment_outlined : Icons.groups_outlined, color: AppColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.title.isEmpty ? tr('دراسة بلا عنوان') : s.title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  [
                    units ? tr('{0} وحدة', [fmtNum(value as num?)]) : tr('{0} فرد', [fmtNum(value as num?)]),
                    if (s.clientName != null && s.clientName!.isNotEmpty) s.clientName!,
                    date,
                    if (s.createdBy != null && s.createdBy!.isNotEmpty) s.createdBy!,
                    if (s.estimated) tr('تقديرية'),
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('حذف'),
            icon: Icon(Icons.delete_outline, color: AppColors.muted),
            onPressed: () async {
              final ok = await runAction(context, () => ref.read(calculatorRepoProvider).deleteStudy(s.id),
                  success: tr('نُقلت الدراسة للمحذوفات'));
              if (ok) ref.invalidate(calcStudiesProvider);
            },
          ),
        ],
      ),
    );
  }
}

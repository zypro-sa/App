import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/desktop_sidebar.dart' show isDesktopWidth;
import '../../widgets/desktop_table.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/common.dart';
import '../../core/i18n.dart';
import 'complete_followup_sheet.dart';
import '../../core/auto_translate.dart';

/// ٦ · المتابعات
class FollowupsScreen extends ConsumerStatefulWidget {
  const FollowupsScreen({super.key});

  @override
  ConsumerState<FollowupsScreen> createState() => _FollowupsScreenState();
}

class _FollowupsScreenState extends ConsumerState<FollowupsScreen> {
  FollowupDirection _direction = FollowupDirection.promised;

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(followupsProvider(_direction));
    final promised = ref.watch(followupsProvider(FollowupDirection.promised)).valueOrNull?.length;
    final waiting = ref.watch(followupsProvider(FollowupDirection.waiting)).valueOrNull?.length;

    if (isDesktopWidth(context)) {
      String due(FollowUp f) => '${f.dueAt.year}-${f.dueAt.month.toString().padLeft(2, '0')}-${f.dueAt.day.toString().padLeft(2, '0')}';
      return DesktopTablePage<FollowUp>(
        title: tr('المتابعات'),
        subtitle: tr('حتى لا تضيع أي فرصة أو وعد'),
        rows: items.valueOrNull ?? const [],
        loading: items.isLoading,
        error: items.error,
        onRetry: () => ref.invalidate(followupsProvider(_direction)),
        idOf: (f) => f.id,
        searchText: (f) => '${f.title} ${f.counterpart ?? ''}',
        searchHint: tr('بحث في المتابعات…'),
        exportName: 'zypro-followups',
        emptyText: tr('لا توجد متابعات مفتوحة'),
        initialSort: 0,
        chips: [
          DeskChip(tr('مطلوب منّا{0}', [promised != null ? ' $promised' : '']),
              selected: _direction == FollowupDirection.promised, onTap: () => setState(() => _direction = FollowupDirection.promised)),
          DeskChip(tr('ننتظره من غيرنا{0}', [waiting != null ? ' $waiting' : '']),
              selected: _direction == FollowupDirection.waiting, onTap: () => setState(() => _direction = FollowupDirection.waiting)),
        ],
        actions: [IconButton(tooltip: tr('تحديث'), onPressed: () => refreshAll(ref), icon: const Icon(Icons.refresh))],
        columns: [
          DeskCol(tr('الاستحقاق'), flex: 16, cell: (f) => _FollowupCard(f: f, expanded: false)._duePill(), sortKey: (f) => f.dueAt, csv: due),
          DeskCol(tr('المتابعة'), flex: 44, cell: (f) => AutoText(f.title, maxLines: 1, overflow: TextOverflow.ellipsis), sortKey: (f) => f.title, csv: (f) => f.title),
          DeskCol(tr('الطرف'), flex: 22, cell: (f) => deskText(f.counterpart), sortKey: (f) => f.counterpart ?? '', csv: (f) => f.counterpart),
          DeskCol(tr('النوع'), flex: 12, cell: (f) => f.isAuto ? Pill.info(tr('تلقائية')) : deskText(tr('يدوية'), color: AppColors.muted), sortKey: (f) => f.isAuto ? 1 : 0),
        ],
        detail: (f) => _FollowupCard(f: f, expanded: true),
        detailWidth: 360,
      );
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('المتابعات'), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            Text(tr('حتى لا تضيع أي فرصة أو وعد'),
                style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400)),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          children: [
            SegmentedButton<FollowupDirection>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: FollowupDirection.promised,
                  label: Text(tr('مطلوب منّا{0}', [promised != null ? ' $promised' : ''])),
                ),
                ButtonSegment(
                  value: FollowupDirection.waiting,
                  label: Text(tr('ننتظره من غيرنا{0}', [waiting != null ? ' $waiting' : ''])),
                ),
              ],
              selected: {_direction},
              onSelectionChanged: (s) => setState(() => _direction = s.first),
            ),
            const SizedBox(height: 14),
            AsyncBody<List<FollowUp>>(
              value: items,
              onRetry: () => ref.invalidate(followupsProvider(_direction)),
              builder: (list) => list.isEmpty
                  ? EmptyState(tr('لا توجد متابعات مفتوحة'), icon: Icons.task_alt)
                  : Column(
                      children: [
                        for (var i = 0; i < list.length; i++) ...[
                          _FollowupCard(f: list[i], expanded: i == 0),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowupCard extends ConsumerWidget {
  const _FollowupCard({required this.f, required this.expanded});

  final FollowUp f;
  final bool expanded;

  Pill _duePill() {
    final today = dateOnly(DateTime.now());
    final due = dateOnly(f.dueAt);
    if (!due.isAfter(today)) {
      return Pill.urgent(due == today ? tr('مستحقة اليوم') : tr('متأخرة · {0}', [relativeDay(f.dueAt)]));
    }
    if (due.difference(today).inDays == 1) return Pill.waiting(tr('غدًا'));
    return Pill.neutral(relativeDay(f.dueAt));
  }

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() action, String done) async {
    try {
      await action();
      refreshAll(ref);
      if (context.mounted) showSnack(context, done);
    } catch (e) {
      if (context.mounted) showSnack(context, tr('تعذّر التنفيذ: {0}', [e]));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(repositoryProvider);
    final pill = _duePill();
    final urgent = pill.bg == AppColors.urgentSoft;

    return CardBox(
      borderColor: urgent ? AppColors.urgentBorder : AppColors.line,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              pill,
              const Spacer(),
              if (f.counterpart != null)
                Text(f.counterpart!, style: TextStyle(fontSize: 12, color: AppColors.muted)),
              if (f.isAuto) ...[
                const SizedBox(width: 6),
                Pill.info(tr('تلقائية')),
              ],
            ],
          ),
          const SizedBox(height: 8),
          AutoText(f.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          if (f.relatedType == 'request' && f.relatedId != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)),
                onPressed: () => context.go('/requests/${f.relatedId}'),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(tr('فتح الطلب')),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () => showCompleteFollowupSheet(context, f),
                  child: Text(tr('تم')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _run(context, ref,
                      () => repo.snoozeFollowup(f.id, const Duration(days: 1)), tr('أُجّلت إلى الغد')),
                  child: Text(tr('تأجيل')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _run(context, ref, () => repo.followupToTask(f), tr('تحوّلت إلى مهمة')),
                  child: Text(tr('إلى مهمة')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

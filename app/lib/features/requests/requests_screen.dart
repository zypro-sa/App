import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/section_models.dart';
import '../../data/section_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart' show statusPill;
import '../../core/i18n.dart';
import '../../core/auto_translate.dart';
import '../../widgets/desktop_table.dart';
import '../../widgets/desktop_sidebar.dart' show isDesktopWidth;
import '../quick_add/quick_add_sheet.dart';

/// ٢ · الطلبات
class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  RequestStatus? _filter; // null = كل المفتوحة

  static const _filters = <RequestStatus?>[
    null,
    RequestStatus.newRequest,
    RequestStatus.inProgress,
    RequestStatus.waitingClient,
    RequestStatus.onHold,
    RequestStatus.closed,
  ];

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(requestsProvider(_filter));
    final counts = ref.watch(requestCountsProvider).valueOrNull ?? const {};
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    final overdue = requests.valueOrNull?.where((r) => r.isOverdue).length ?? 0;
    final labels = {
      for (final l in ref.watch(statusLabelsProvider(ConfigEntity.request)).valueOrNull ?? const <StatusLabel>[])
        l.status: l,
    };

    if (isDesktopWidth(context)) return _desktop(context, requests, counts, total, overdue, labels);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('الطلبات'), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            Text(
              tr('{0} طلبًا مفتوحًا{1}', [total, overdue > 0 ? tr(' · {0} متأخر', [overdue]) : '']),
              style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          children: [
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final f = _filters[i];
                  final n = f == null ? total : counts[f];
                  final label = f == null ? tr('الكل') : (labels[f.db]?.label ?? f.label);
                  return ChoiceChip(
                    label: Text(n == null ? label : '$label $n'),
                    selected: _filter == f,
                    showCheckmark: false,
                    selectedColor: AppColors.inkBlock,
                    labelStyle: TextStyle(
                      color: _filter == f ? AppColors.onInkBlock : AppColors.ink,
                      fontWeight: _filter == f ? FontWeight.w600 : FontWeight.w400,
                    ),
                    onSelected: (_) => setState(() => _filter = f),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            AsyncBody<List<RequestItem>>(
              value: requests,
              onRetry: () => ref.invalidate(requestsProvider(_filter)),
              builder: (list) => list.isEmpty
                  ? EmptyState(tr('لا توجد طلبات هنا'))
                  : Column(
                      children: [
                        for (final r in list) ...[
                          _RequestCard(r, label: labels[r.status.db]),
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

  Widget _desktop(BuildContext context, AsyncValue<List<RequestItem>> requests, Map<RequestStatus, int> counts, int total,
      int overdue, Map<String, StatusLabel> labels) {
    String st(RequestItem r) => labels[r.status.db]?.label ?? r.status.label;
    Widget pill(RequestItem r) {
      final l = labels[r.status.db];
      return (r.isOverdue || l == null) ? Pill.forRequest(r) : statusPill(l.label, l.color);
    }

    String d(DateTime? x) => x == null ? '' : '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    return DesktopTablePage<RequestItem>(
      title: tr('الطلبات'),
      subtitle: tr('{0} طلبًا مفتوحًا{1}', [total, overdue > 0 ? tr(' · {0} متأخر', [overdue]) : '']),
      rows: requests.valueOrNull ?? const [],
      loading: requests.isLoading,
      error: requests.error,
      onRetry: () => ref.invalidate(requestsProvider(_filter)),
      idOf: (r) => r.id,
      searchText: (r) => '${r.number} ${r.title} ${r.clientName ?? ''} ${r.assigneeName ?? ''}',
      searchHint: tr('بحث بالرقم أو العميل أو العنوان…'),
      exportName: 'zypro-requests',
      emptyText: tr('لا توجد طلبات هنا'),
      initialSort: 0,
      initialAsc: false,
      chips: [
        for (final f in _filters)
          DeskChip(
            () {
              final n = f == null ? total : counts[f];
              final label = f == null ? tr('الكل') : (labels[f.db]?.label ?? f.label);
              return n == null ? label : '$label $n';
            }(),
            selected: _filter == f,
            onTap: () => setState(() => _filter = f),
          ),
      ],
      actions: [
        IconButton(tooltip: tr('تحديث'), onPressed: () => refreshAll(ref), icon: const Icon(Icons.refresh)),
        FilledButton.icon(
          onPressed: () => showQuickAdd(context, initial: QuickAddType.request),
          icon: const Icon(Icons.add),
          label: Text(tr('طلب جديد')),
        ),
      ],
      columns: [
        DeskCol(tr('رقم'), flex: 8, cell: (r) => deskText('${r.number}', weight: FontWeight.w600), sortKey: (r) => r.number, csv: (r) => '${r.number}'),
        DeskCol(tr('العميل'), flex: 20, cell: (r) => deskText(r.clientName), sortKey: (r) => r.clientName ?? '', csv: (r) => r.clientName),
        DeskCol(tr('العنوان'), flex: 28, cell: (r) => AutoText(r.title, maxLines: 1, overflow: TextOverflow.ellipsis), sortKey: (r) => r.title, csv: (r) => r.title),
        DeskCol(tr('المسؤول'), flex: 14, cell: (r) => deskText(r.assigneeName), sortKey: (r) => r.assigneeName ?? '', csv: (r) => r.assigneeName),
        DeskCol(tr('الحالة'), flex: 15, cell: pill, sortKey: st, csv: st),
        DeskCol(tr('التسليم'), flex: 13,
            cell: (r) => deskText(r.dueDate == null ? null : formatShortDate(r.dueDate!), color: r.isOverdue ? AppColors.danger : AppColors.muted),
            sortKey: (r) => r.dueDate, csv: (r) => d(r.dueDate)),
        DeskCol(tr('الإنجاز'), flex: 9, cell: (r) => deskText('${r.progress}٪', color: AppColors.muted), sortKey: (r) => r.progress, csv: (r) => '${r.progress}%'),
      ],
      onOpen: (r) => context.go('/requests/${r.id}'),
      detail: (r) => _DesktopDetail(r, label: labels[r.status.db]),
    );
  }
}

/// لوحة التفاصيل بجانب الجدول (عرض الكمبيوتر)
class _DesktopDetail extends StatelessWidget {
  const _DesktopDetail(this.r, {this.label});
  final RequestItem r;
  final StatusLabel? label;

  @override
  Widget build(BuildContext context) {
    Widget row(String k, String v, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Text(k, style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const Spacer(),
            Flexible(child: Text(v, textAlign: TextAlign.end, style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600))),
          ]),
        );
    return CardBox(
      radius: 12,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(tr('طلب {0}', [r.number]), style: TextStyle(fontSize: 13, color: AppColors.muted)),
        const SizedBox(height: 4),
        AutoText(r.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: (r.isOverdue || label == null) ? Pill.forRequest(r) : statusPill(label!.label, label!.color),
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: AppColors.divider),
        const SizedBox(height: 6),
        row(tr('العميل'), r.clientName ?? '—'),
        row(tr('المسؤول'), r.assigneeName ?? '—'),
        row(tr('الأولوية'), r.priority.label),
        row(tr('التسليم'), r.dueDate == null ? '—' : formatShortDate(r.dueDate!), color: r.isOverdue ? AppColors.danger : null),
        if (r.progress > 0) ...[
          const SizedBox(height: 8),
          Text(tr('الإنجاز {0}٪', [r.progress]), style: TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 6),
          ProgressLine(r.progress, color: r.isOverdue ? AppColors.danger : AppColors.accent),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: () => context.go('/requests/${r.id}'), child: Text(tr('فتح الطلب'))),
        const SizedBox(height: 6),
        Text(tr('نقرتان على الصف تفتح الطلب مباشرة'), textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppColors.faint)),
      ]),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard(this.r, {this.label});
  final RequestItem r;
  final StatusLabel? label;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      borderColor: r.isOverdue ? AppColors.urgentBorder : AppColors.line,
      onTap: () => context.go('/requests/${r.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '#${r.number}${r.clientName != null ? ' · ${r.clientName}' : ''}',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              (r.isOverdue || label == null) ? Pill.forRequest(r) : statusPill(label!.label, label!.color),
            ],
          ),
          const SizedBox(height: 8),
          AutoText(r.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          if (r.progress > 0) ...[
            const SizedBox(height: 10),
            ProgressLine(r.progress, color: r.isOverdue ? AppColors.danger : AppColors.accent),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    if (r.progress > 0) tr('{0} · {1}٪', [label?.label ?? r.status.label, r.progress]),
                    if (r.progress == 0 && r.dueDate != null) tr('التسليم {0}', [formatShortDate(r.dueDate!)]),
                    if (r.priority == Priority.high || r.priority == Priority.urgent) tr('أولوية {0}', [r.priority.label]),
                  ].join(' · '),
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              if (r.assigneeName != null) ...[
                Text(tr('المسؤول'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(width: 6),
                Avatar(r.assigneeName!.characters.first),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

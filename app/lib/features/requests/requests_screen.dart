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
import '../../core/web/web_tools.dart' show downloadDataUrl;
import '../../widgets/desktop_sidebar.dart' show isDesktopWidth;
import '../quick_add/quick_add_sheet.dart';
import 'dart:convert';

/// ٢ · الطلبات
class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  RequestStatus? _filter; // null = كل المفتوحة
  // عرض الكمبيوتر
  String _q = '';
  String? _selectedId;
  int _sortCol = 0; // 0 رقم · 1 العميل · 2 العنوان · 3 المسؤول · 4 الحالة · 5 التسليم
  bool _sortAsc = false;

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

  List<RequestItem> _visible(List<RequestItem> list, Map<String, StatusLabel> labels) {
    final q = _q.trim().toLowerCase();
    final out = q.isEmpty
        ? [...list]
        : list
            .where((r) =>
                '${r.number}'.contains(q) ||
                r.title.toLowerCase().contains(q) ||
                (r.clientName ?? '').toLowerCase().contains(q) ||
                (r.assigneeName ?? '').toLowerCase().contains(q))
            .toList();
    int cmpS(String? a, String? b) => (a ?? '').compareTo(b ?? '');
    int cmp(RequestItem a, RequestItem b) => switch (_sortCol) {
          1 => cmpS(a.clientName, b.clientName),
          2 => cmpS(a.title, b.title),
          3 => cmpS(a.assigneeName, b.assigneeName),
          4 => cmpS(labels[a.status.db]?.label ?? a.status.label, labels[b.status.db]?.label ?? b.status.label),
          5 => (a.dueDate ?? DateTime(9999)).compareTo(b.dueDate ?? DateTime(9999)),
          _ => a.number.compareTo(b.number),
        };
    out.sort((a, b) => _sortAsc ? cmp(a, b) : cmp(b, a));
    return out;
  }

  void _exportCsv(List<RequestItem> rows, Map<String, StatusLabel> labels) {
    String c(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final b = StringBuffer('\uFEFF')
      ..writeln([tr('رقم'), tr('العميل'), tr('العنوان'), tr('المسؤول'), tr('الحالة'), tr('التسليم'), tr('الإنجاز')].map(c).join(','));
    for (final r in rows) {
      b.writeln([
        r.number,
        r.clientName,
        r.title,
        r.assigneeName,
        labels[r.status.db]?.label ?? r.status.label,
        r.dueDate == null ? '' : '${r.dueDate!.year}-${r.dueDate!.month.toString().padLeft(2, '0')}-${r.dueDate!.day.toString().padLeft(2, '0')}',
        '${r.progress}%',
      ].map(c).join(','));
    }
    final data = base64Encode(utf8.encode(b.toString()));
    downloadDataUrl('zypro-requests.csv', 'data:text/csv;charset=utf-8;base64,$data');
  }

  Widget _desktop(BuildContext context, AsyncValue<List<RequestItem>> requests, Map<RequestStatus, int> counts, int total,
      int overdue, Map<String, StatusLabel> labels) {
    final list = requests.valueOrNull ?? const <RequestItem>[];
    final rows = _visible(list, labels);
    final selected = rows.where((r) => r.id == _selectedId).firstOrNull ?? (rows.isNotEmpty ? rows.first : null);

    Widget head(String t, int col, int flex) => Expanded(
          flex: flex,
          child: InkWell(
            onTap: () => setState(() {
              if (_sortCol == col) {
                _sortAsc = !_sortAsc;
              } else {
                _sortCol = col;
                _sortAsc = col != 0;
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(children: [
                Flexible(child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted))),
                if (_sortCol == col) Icon(_sortAsc ? Icons.arrow_upward : Icons.arrow_downward, size: 14, color: AppColors.muted),
              ]),
            ),
          ),
        );
    Widget cell(Widget w, int flex) => Expanded(
          flex: flex,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), child: w),
        );
    Widget pill(RequestItem r) {
      final l = labels[r.status.db];
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: (r.isOverdue || l == null) ? Pill.forRequest(r) : statusPill(l.label, l.color),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(tr('الطلبات'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(20)),
                child: Text(
                  tr('{0} طلبًا مفتوحًا{1}', [total, overdue > 0 ? tr(' · {0} متأخر', [overdue]) : '']),
                  style: TextStyle(fontSize: 13, color: AppColors.accentText),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 280,
                height: 42,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: tr('بحث بالرقم أو العميل أو العنوان…'),
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: rows.isEmpty ? null : () => _exportCsv(rows, labels),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: Text(tr('تصدير Excel')),
              ),
              const SizedBox(width: 10),
              IconButton(tooltip: tr('تحديث'), onPressed: () => refreshAll(ref), icon: const Icon(Icons.refresh)),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: () => showQuickAdd(context, initial: QuickAddType.request),
                icon: const Icon(Icons.add),
                label: Text(tr('طلب جديد')),
              ),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in _filters)
                ChoiceChip(
                  label: Text(() {
                    final n = f == null ? total : counts[f];
                    final label = f == null ? tr('الكل') : (labels[f.db]?.label ?? f.label);
                    return n == null ? label : '$label $n';
                  }()),
                  selected: _filter == f,
                  showCheckmark: false,
                  selectedColor: AppColors.inkBlock,
                  labelStyle: TextStyle(
                    color: _filter == f ? AppColors.onInkBlock : AppColors.ink,
                    fontWeight: _filter == f ? FontWeight.w600 : FontWeight.w400,
                  ),
                  onSelected: (_) => setState(() {
                    _filter = f;
                    _selectedId = null;
                  }),
                ),
            ]),
            const SizedBox(height: 16),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      border: Border.all(color: AppColors.line),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [
                      Container(
                        color: AppColors.background,
                        child: Row(children: [
                          head(tr('رقم'), 0, 8),
                          head(tr('العميل'), 1, 20),
                          head(tr('العنوان'), 2, 28),
                          head(tr('المسؤول'), 3, 14),
                          head(tr('الحالة'), 4, 15),
                          head(tr('التسليم'), 5, 13),
                        ]),
                      ),
                      Divider(height: 1, color: AppColors.line),
                      Expanded(
                        child: requests.isLoading && list.isEmpty
                            ? const Center(child: CircularProgressIndicator())
                            : rows.isEmpty
                                ? EmptyState(_q.isEmpty ? tr('لا توجد طلبات هنا') : tr('لا نتائج'))
                                : ListView.separated(
                                    itemCount: rows.length,
                                    separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.divider),
                                    itemBuilder: (_, i) {
                                      final r = rows[i];
                                      final sel = r.id == selected?.id;
                                      return Material(
                                        color: sel ? AppColors.primarySoft : Colors.transparent,
                                        child: InkWell(
                                          onTap: () => setState(() => _selectedId = r.id),
                                          onDoubleTap: () => context.go('/requests/${r.id}'),
                                          child: Row(children: [
                                            cell(Text('${r.number}', style: const TextStyle(fontWeight: FontWeight.w600)), 8),
                                            cell(Text(r.clientName ?? '—', maxLines: 1, overflow: TextOverflow.ellipsis), 20),
                                            cell(AutoText(r.title, maxLines: 1, overflow: TextOverflow.ellipsis), 28),
                                            cell(Text(r.assigneeName ?? '—', maxLines: 1, overflow: TextOverflow.ellipsis), 14),
                                            cell(pill(r), 15),
                                            cell(
                                              Text(r.dueDate == null ? '—' : formatShortDate(r.dueDate!),
                                                  style: TextStyle(color: r.isOverdue ? AppColors.danger : AppColors.muted)),
                                              13,
                                            ),
                                          ]),
                                        ),
                                      );
                                    },
                                  ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(width: 320, child: selected == null ? const SizedBox.shrink() : _DesktopDetail(selected, label: labels[selected.status.db])),
              ]),
            ),
          ]),
        ),
      ),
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

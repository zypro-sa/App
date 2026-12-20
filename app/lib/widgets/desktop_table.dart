import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/web/web_tools.dart' show downloadDataUrl;
import 'common.dart';

/// عمود في جدول الكمبيوتر
class DeskCol<T> {
  const DeskCol(this.label, {required this.cell, this.flex = 10, this.sortKey, this.csv});
  final String label;
  final int flex;
  final Widget Function(T row) cell;
  /// قيمة الترتيب (null = العمود لا يُرتَّب)
  final Comparable<dynamic>? Function(T row)? sortKey;
  /// النص في ملف التصدير (null = بلا تصدير لهذا العمود)
  final String? Function(T row)? csv;
}

/// زر تصفية أعلى الجدول
class DeskChip {
  const DeskChip(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
}

/// صفحة قائمة بأسلوب أنظمة المكاتب (النموذج ١):
/// عنوان + بحث + أزرار، أزرار تصفية، جدول يُرتَّب بالضغط على العناوين، ولوحة تفاصيل جانبية اختيارية.
class DesktopTablePage<T> extends StatefulWidget {
  const DesktopTablePage({
    super.key,
    required this.title,
    required this.rows,
    required this.columns,
    required this.idOf,
    this.subtitle,
    this.loading = false,
    this.error,
    this.onRetry,
    this.chips = const [],
    this.searchText,
    this.searchHint,
    this.actions = const [],
    this.onOpen,
    this.detail,
    this.detailWidth = 320,
    this.exportName,
    this.emptyText,
    this.initialSort = 0,
    this.initialAsc = true,
    this.rowColor,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final List<T> rows;
  final List<DeskCol<T>> columns;
  final String Function(T row) idOf;
  final bool loading;
  final Object? error;
  final VoidCallback? onRetry;
  final List<DeskChip> chips;
  /// نص البحث في الصف (null = بلا بحث)
  final String Function(T row)? searchText;
  final String? searchHint;
  final List<Widget> actions;
  /// نقرتان على الصف
  final void Function(T row)? onOpen;
  /// لوحة التفاصيل للصف المحدد (null = بلا لوحة؛ النقرة الواحدة تفتح الصف)
  final Widget Function(T row)? detail;
  final double detailWidth;
  final String? exportName;
  final String? emptyText;
  final int initialSort;
  final bool initialAsc;
  final Color? Function(T row)? rowColor;
  /// محتوى فوق الجدول (مؤشرات مثلًا)
  final Widget? leading;

  @override
  State<DesktopTablePage<T>> createState() => _DesktopTablePageState<T>();
}

class _DesktopTablePageState<T> extends State<DesktopTablePage<T>> {
  String _q = '';
  String? _selected;
  String? _lastTapId;
  DateTime? _lastTapAt;
  late int _sort = widget.initialSort;
  late bool _asc = widget.initialAsc;

  List<T> get _visible {
    final q = _q.trim().toLowerCase();
    final st = widget.searchText;
    final out = (q.isEmpty || st == null) ? [...widget.rows] : widget.rows.where((r) => st(r).toLowerCase().contains(q)).toList();
    final key = _sort < widget.columns.length ? widget.columns[_sort].sortKey : null;
    if (key != null) {
      int cmp(T a, T b) {
        final x = key(a), y = key(b);
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return x.compareTo(y);
      }

      out.sort((a, b) => _asc ? cmp(a, b) : cmp(b, a));
    }
    return out;
  }

  void _export(List<T> rows) {
    final cols = widget.columns.where((c) => c.csv != null).toList();
    String c(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final b = StringBuffer('\uFEFF')..writeln(cols.map((x) => c(x.label)).join(','));
    for (final r in rows) {
      b.writeln(cols.map((x) => c(x.csv!(r))).join(','));
    }
    downloadDataUrl('${widget.exportName}.csv', 'data:text/csv;charset=utf-8;base64,${base64Encode(utf8.encode(b.toString()))}');
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visible;
    final sel = widget.detail == null
        ? null
        : (rows.where((r) => widget.idOf(r) == _selected).firstOrNull ?? (rows.isNotEmpty ? rows.first : null));

    Widget head(int i) {
      final c = widget.columns[i];
      final sortable = c.sortKey != null;
      return Expanded(
        flex: c.flex,
        child: InkWell(
          onTap: !sortable
              ? null
              : () => setState(() {
                    if (_sort == i) {
                      _asc = !_asc;
                    } else {
                      _sort = i;
                      _asc = true;
                    }
                  }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(children: [
              Flexible(
                child: Text(c.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted)),
              ),
              if (_sort == i && sortable)
                Icon(_asc ? Icons.arrow_upward : Icons.arrow_downward, size: 14, color: AppColors.muted),
            ]),
          ),
        ),
      );
    }

    Widget body;
    if (widget.error != null && widget.rows.isEmpty) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('تعذّر التحميل'), style: TextStyle(color: AppColors.muted)),
          if (widget.onRetry != null) TextButton(onPressed: widget.onRetry, child: Text(tr('إعادة المحاولة'))),
        ]),
      );
    } else if (widget.loading && widget.rows.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (rows.isEmpty) {
      body = EmptyState(_q.isEmpty ? (widget.emptyText ?? tr('لا توجد بيانات')) : tr('لا نتائج'));
    } else {
      body = ListView.separated(
        itemCount: rows.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.divider),
        itemBuilder: (_, i) {
          final r = rows[i];
          final isSel = sel != null && widget.idOf(r) == widget.idOf(sel);
          return Material(
            color: isSel ? AppColors.primarySoft : (widget.rowColor?.call(r) ?? Colors.transparent),
            child: InkWell(
              // نقرة تحدد الصف فورًا، ونقرتان متتاليتان تفتحانه (بلا انتظار onDoubleTap)
              onTap: widget.detail != null
                  ? () {
                      final id = widget.idOf(r);
                      final now = DateTime.now();
                      final dbl = _lastTapId == id && _lastTapAt != null && now.difference(_lastTapAt!) < const Duration(milliseconds: 400);
                      _lastTapId = id;
                      _lastTapAt = now;
                      if (dbl && widget.onOpen != null) {
                        widget.onOpen!(r);
                      } else {
                        setState(() => _selected = id);
                      }
                    }
                  : (widget.onOpen == null ? null : () => widget.onOpen!(r)),
              child: Row(children: [
                for (final c in widget.columns)
                  Expanded(
                    flex: c.flex,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      child: Align(alignment: AlignmentDirectional.centerStart, child: c.cell(r)),
                    ),
                  ),
              ]),
            ),
          );
        },
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                Text(widget.title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                if (widget.subtitle != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(20)),
                    child: Text(widget.subtitle!, style: TextStyle(fontSize: 13, color: AppColors.accentText)),
                  ),
                const SizedBox(width: 12),
                if (widget.searchText != null)
                  SizedBox(
                    width: 280,
                    height: 42,
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: widget.searchHint ?? tr('بحث…'),
                        prefixIcon: const Icon(Icons.search, size: 20),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _q = v),
                    ),
                  ),
                if (widget.exportName != null)
                  OutlinedButton.icon(
                    onPressed: rows.isEmpty ? null : () => _export(rows),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: Text(tr('تصدير Excel')),
                  ),
                ...widget.actions,
              ],
            ),
            if (widget.chips.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in widget.chips)
                  ChoiceChip(
                    label: Text(c.label),
                    selected: c.selected,
                    showCheckmark: false,
                    selectedColor: AppColors.inkBlock,
                    labelStyle: TextStyle(
                      color: c.selected ? AppColors.onInkBlock : AppColors.ink,
                      fontWeight: c.selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                    onSelected: (_) {
                      setState(() => _selected = null);
                      c.onTap();
                    },
                  ),
              ]),
            ],
            if (widget.leading != null) ...[const SizedBox(height: 16), widget.leading!],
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
                        child: Row(children: [for (var i = 0; i < widget.columns.length; i++) head(i)]),
                      ),
                      Divider(height: 1, color: AppColors.line),
                      Expanded(child: body),
                    ]),
                  ),
                ),
                if (widget.detail != null) ...[
                  const SizedBox(width: 16),
                  SizedBox(
                    width: widget.detailWidth,
                    child: sel == null ? const SizedBox.shrink() : SingleChildScrollView(child: widget.detail!(sel)),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// سطر «مفتاح: قيمة» في لوحات التفاصيل
Widget deskInfoRow(String k, String v, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(v, textAlign: TextAlign.end, style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600)),
        ),
      ]),
    );

/// نص خلية مختصر بسطر واحد
Widget deskText(String? s, {Color? color, FontWeight? weight}) => Text(
      (s == null || s.trim().isEmpty) ? '—' : s,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontWeight: weight),
    );

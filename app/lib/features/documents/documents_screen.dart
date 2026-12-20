import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/desktop_sidebar.dart' show isDesktopWidth;
import '../../widgets/desktop_table.dart';
import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/repository.dart' show profileProvider;
import '../../widgets/common.dart';
import 'document_editor.dart';
import 'document_models.dart';
import 'document_pdf.dart' show docDateText;
import 'document_repository.dart';

IconData docKindIcon(DocKind k) => switch (k) {
      DocKind.report => Icons.assessment_outlined,
      DocKind.study => Icons.science_outlined,
      DocKind.letter => Icons.mail_outline,
      DocKind.contract => Icons.handshake_outlined,
    };

Pill docStatusPill(DocStatus s) => switch (s) {
      DocStatus.draft => Pill.waiting(s.label),
      DocStatus.issued => Pill.info(s.label),
      DocStatus.signed => Pill.done(s.label),
      DocStatus.cancelled => Pill.neutral(s.label),
    };

/// يبدأ مستندًا جديدًا: اختيار النوع ثم اللغة، ثم يفتح المحرر.
Future<void> startNewDocument(BuildContext context, WidgetRef ref,
    {String? clientId, String? clientName, String? requestId}) async {
  final kind = await showModalBottomSheet<DocKind>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(tr('مستند جديد'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
        for (final k in DocKind.values)
          ListTile(
            leading: Icon(docKindIcon(k), color: AppColors.accentText),
            title: Text(k.label),
            subtitle: Text(
              switch (k) {
                DocKind.report => tr('تقرير للعميل بالقالب المعتمد'),
                DocKind.study => tr('دراسة بنفس قالب التقارير'),
                DocKind.letter => tr('خطاب رسمي على ورق الشركة'),
                DocKind.contract => tr('عقد أو اتفاقية بالعربي والإنجليزي'),
              },
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            onTap: () => Navigator.pop(ctx, k),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (kind == null || !context.mounted) return;
  var lang = 'bi';
  if (kind != DocKind.contract) {
    final l = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('لغة المستند'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ListTile(title: const Text('العربية'), onTap: () => Navigator.pop(ctx, 'ar')),
          ListTile(title: const Text('English'), onTap: () => Navigator.pop(ctx, 'en')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (l == null || !context.mounted) return;
    lang = l;
  }
  final en = lang == 'en';
  final doc = Doc(
    kind: kind,
    lang: lang,
    clientId: clientId,
    clientName: clientName,
    requestId: requestId,
    content: switch (kind) {
      DocKind.letter => LetterContent.starter(en).toJson(),
      DocKind.contract => ContractContent.starter().toJson(),
      _ => ReportContent.starter(en, kind).toJson(),
    },
  );
  final saved = await Navigator.of(context).push<Doc>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => DocumentEditor(doc: doc)),
  );
  if (saved == null || !context.mounted) return;
  refreshDocuments(ref, id: saved.id, clientId: saved.clientId);
  context.push('/more/documents/${saved.id}');
}

/// المستندات: التقارير والدراسات والخطابات والعقود
class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  DocKind? _kind;
  String _q = '';
  bool _issued = false; // القسمان: مسودة | صادر

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(documentsProvider);
    final can = ref.watch(profileProvider).valueOrNull?.can(Permissions.documentsAdd) ?? false;
    if (isDesktopWidth(context)) {
      final all = docs.valueOrNull ?? const <Doc>[];
      final nDraft = all.where((d) => d.isDraft).length;
      final rows = all.where((d) => d.isDraft != _issued && (_kind == null || d.kind == _kind)).toList();
      String dd(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
      return DesktopTablePage<Doc>(
        title: tr('المستندات'),
        rows: rows,
        loading: docs.isLoading,
        error: docs.error,
        onRetry: () => ref.invalidate(documentsProvider),
        idOf: (d) => d.id ?? '',
        searchText: (d) => '${d.ref ?? ''} ${d.title} ${d.clientName ?? ''} ${d.signerName ?? ''}',
        searchHint: tr('بحث بالعنوان أو الرقم أو العميل'),
        exportName: _issued ? 'zypro-issued-documents' : 'zypro-drafts',
        emptyText: _issued ? tr('لا توجد مستندات صادرة') : tr('لا توجد مسودات'),
        initialSort: 4,
        initialAsc: false,
        chips: [
          DeskChip(tr('مسودة ({0})', [nDraft]), selected: !_issued, onTap: () => setState(() => _issued = false)),
          DeskChip(tr('صادر ({0})', [all.length - nDraft]), selected: _issued, onTap: () => setState(() => _issued = true)),
          DeskChip(tr('كل الأنواع'), selected: _kind == null, onTap: () => setState(() => _kind = null)),
          for (final k in DocKind.values) DeskChip(k.label, selected: _kind == k, onTap: () => setState(() => _kind = k)),
        ],
        actions: [
          if (can)
            FilledButton.icon(onPressed: () => startNewDocument(context, ref), icon: const Icon(Icons.add), label: Text(tr('مستند جديد'))),
        ],
        columns: [
          DeskCol(tr('الرقم'), flex: 14, cell: (d) => deskText(d.ref, weight: FontWeight.w600), sortKey: (d) => d.ref ?? '', csv: (d) => d.ref),
          DeskCol(tr('العنوان'), flex: 30, cell: (d) => deskText(d.title), sortKey: (d) => d.title, csv: (d) => d.title),
          DeskCol(tr('النوع'), flex: 10, cell: (d) => deskText(d.kind.label, color: AppColors.muted), sortKey: (d) => d.kind.index, csv: (d) => d.kind.label),
          DeskCol(tr('العميل'), flex: 18, cell: (d) => deskText(d.clientName), sortKey: (d) => d.clientName ?? '', csv: (d) => d.clientName),
          DeskCol(tr('التاريخ'), flex: 12, cell: (d) => deskText(docDateText(d.docDate, en: L.isEn), color: AppColors.muted), sortKey: (d) => d.docDate, csv: (d) => dd(d.docDate)),
          DeskCol(_issued ? tr('بتوقيع') : tr('الحالة'), flex: 16,
              cell: (d) => _issued ? deskText(d.signerName) : docStatusPill(d.status),
              sortKey: (d) => _issued ? (d.signerName ?? '') : d.status.index, csv: (d) => _issued ? d.signerName : d.status.label),
        ],
        onOpen: (d) => context.go('/more/documents/${d.id}'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('المستندات'))),
      floatingActionButton: can
          ? FloatingActionButton.extended(
              onPressed: () => startNewDocument(context, ref),
              icon: const Icon(Icons.add),
              label: Text(tr('مستند جديد')),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(documentsProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            Builder(builder: (context) {
              final all = docs.valueOrNull ?? const <Doc>[];
              final nDraft = all.where((d) => d.isDraft).length;
              final nIssued = all.length - nDraft;
              return SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.edit_note, size: 20),
                    label: Text(docs.hasValue ? tr('مسودة ({0})', [nDraft]) : tr('مسودة')),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.verified_outlined, size: 20),
                    label: Text(docs.hasValue ? tr('صادر ({0})', [nIssued]) : tr('صادر')),
                  ),
                ],
                selected: {_issued},
                onSelectionChanged: (v) => setState(() => _issued = v.first),
              );
            }),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(
                hintText: tr('بحث بالعنوان أو الرقم أو العميل'),
                prefixIcon: const Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(label: Text(tr('الكل')), selected: _kind == null, onSelected: (_) => setState(() => _kind = null)),
                ),
                for (final k in DocKind.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = _kind == k ? null : k),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            AsyncBody<List<Doc>>(
              value: docs,
              onRetry: () => ref.invalidate(documentsProvider),
              builder: (list) {
                final shown = list.where((d) {
                  if (d.isDraft == _issued) return false;
                  if (_kind != null && d.kind != _kind) return false;
                  if (_q.isEmpty) return true;
                  return [d.displayTitle, d.subject, d.ref ?? '', d.clientName ?? '']
                      .any((s) => s.toLowerCase().contains(_q));
                }).toList();
                if (shown.isEmpty) {
                  return EmptyState(
                    list.isEmpty
                        ? tr('لا توجد مستندات بعد')
                        : (_q.isEmpty && _kind == null)
                            ? (_issued ? tr('لا توجد مستندات صادرة') : tr('لا توجد مسودات'))
                            : tr('لا نتائج'),
                    icon: Icons.description_outlined,
                  );
                }
                return Column(children: [
                  for (final d in shown)
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: DocumentTile(d)),
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة مستند في القوائم (المستندات وملف العميل)
class DocumentTile extends StatelessWidget {
  const DocumentTile(this.d, {super.key, this.showClient = true});
  final Doc d;
  final bool showClient;

  @override
  Widget build(BuildContext context) {
    final sub = [
      d.kind.label,
      docLangLabel(d.lang),
      if (showClient && d.clientName != null) d.clientName!,
      docDateText(d.docDate, en: L.isEn),
    ].join(' · ');
    return CardBox(
      radius: 16,
      onTap: () => context.push('/more/documents/${d.id}'),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
          child: Icon(docKindIcon(d.kind), color: AppColors.accentText, size: 21),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.muted)),
            if (d.ref != null) ...[
              const SizedBox(height: 2),
              Text(d.ref!, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: AppColors.accentText, fontWeight: FontWeight.w600)),
            ],
            if (!d.isDraft && d.signerName != null) ...[
              const SizedBox(height: 2),
              Text(tr('بتوقيع: {0}', [d.signerName!]),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        docStatusPill(d.status),
      ]),
    );
  }
}

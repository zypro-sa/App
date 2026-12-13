import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/web/web_tools.dart';
import '../../data/repository.dart' show profileProvider;
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../calculator/calc_widgets.dart' show PdfPreviewPage;
import 'document_editor.dart';
import 'document_models.dart';
import 'document_pdf.dart';
import 'document_repository.dart';
import 'documents_screen.dart';

/// صفحة المستند: معاينة الملف ومشاركته، والإصدار والنسخ والتوقيع
class DocumentScreen extends ConsumerWidget {
  const DocumentScreen({super.key, required this.docId});
  final String docId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(documentProvider(docId));
    return Scaffold(
      appBar: AppBar(title: Text(doc.valueOrNull?.kind.label ?? tr('المستند'))),
      body: AsyncBody<Doc>(
        value: doc,
        onRetry: () => ref.invalidate(documentProvider(docId)),
        builder: (d) => _Body(d),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body(this.d);
  final Doc d;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  bool _busy = false;
  Doc get d => widget.d;

  bool can(String k) => ref.read(profileProvider).valueOrNull?.can(k) ?? false;

  void _refresh([Doc? x]) => refreshDocuments(ref, id: d.id, clientId: (x ?? d).clientId);

  Future<void> _openPdf() async {
    setState(() => _busy = true);
    try {
      final bytes = await renderDocPdf(d);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PdfPreviewPage(bytes: bytes, name: docFileName(d), title: d.displayTitle, heading: d.refLabel),
      ));
    } catch (_) {
      if (mounted) showSnack(context, tr('تعذّر إنشاء ملف PDF'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<Doc>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => DocumentEditor(doc: d)),
    );
    if (saved != null) _refresh(saved);
  }

  Future<void> _issue() async {
    final ok = await confirmAction(
      context,
      title: tr('إصدار المستند'),
      message: tr('سيأخذ المستند رقمًا مرجعيًا ({0}-{1}-…) ولن يُعدّل بعد الإصدار؛ أي تعديل لاحق يكون بنسخة جديدة.',
          [d.kind.prefix, DateTime.now().year]),
      confirmLabel: tr('إصدار'),
    );
    if (!ok || !mounted) return;
    final repo = ref.read(documentRepositoryProvider);
    if (await runAction(context, () => repo.setStatus(d.id!, DocStatus.issued), success: tr('صدر المستند'))) _refresh();
  }

  Future<void> _newVersion() async {
    final ok = await confirmAction(
      context,
      title: tr('نسخة جديدة'),
      message: tr('تُنشأ مسودة بنفس محتوى {0} لتعدّلها، وتأخذ عند إصدارها نفس الرقم بلاحقة جديدة.', [d.refLabel]),
      confirmLabel: tr('إنشاء'),
    );
    if (!ok || !mounted) return;
    Doc? created;
    if (await runAction(context, () async => created = await ref.read(documentRepositoryProvider).newVersion(d))) {
      _refresh();
      if (mounted && created != null) context.push('/more/documents/${created!.id}');
    }
  }

  Future<void> _cancel() async {
    final ok = await confirmAction(
      context,
      title: tr('إلغاء المستند'),
      message: tr('يبقى المستند في السجل برقمه ويُعلَّم «ملغى». لا يمكن التراجع.'),
      confirmLabel: tr('إلغاء المستند'),
      destructive: true,
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => ref.read(documentRepositoryProvider).setStatus(d.id!, DocStatus.cancelled))) _refresh();
  }

  Future<void> _delete() async {
    final ok = await confirmAction(context,
        title: tr('حذف المسودة'), message: tr('تُحذف هذه المسودة نهائيًا.'), confirmLabel: tr('حذف'), destructive: true);
    if (!ok || !mounted) return;
    if (await runAction(context, () => ref.read(documentRepositoryProvider).deleteDraft(d.id!))) {
      _refresh();
      if (mounted) context.pop();
    }
  }

  Future<void> _markSigned() async {
    final ok = await confirmAction(context,
        title: tr('تسجيل التوقيع'), message: tr('سيُسجَّل العقد موقّعًا من الطرفين اليوم.'), confirmLabel: tr('تسجيل'));
    if (!ok || !mounted) return;
    if (await runAction(context, () => ref.read(documentRepositoryProvider).setStatus(d.id!, DocStatus.signed))) _refresh();
  }

  Future<void> _uploadSigned() async {
    Uint8List? bytes;
    String name = '';
    String mime = '';
    if (kIsWeb) {
      final f = await pickWebFile('application/pdf,image/*');
      if (f == null) return;
      bytes = f.bytes;
      name = f.name;
      mime = f.mime;
    } else {
      XFile? x;
      try {
        x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 2400);
      } catch (_) {}
      if (x == null) return;
      bytes = await x.readAsBytes();
      name = x.name;
      mime = x.mimeType ?? 'image/jpeg';
    }
    if (!mounted) return;
    final lower = name.toLowerCase();
    if (mime.isEmpty) mime = lower.endsWith('.pdf') ? 'application/pdf' : (lower.endsWith('.png') ? 'image/png' : 'image/jpeg');
    if (mime != 'application/pdf' && !mime.startsWith('image/')) {
      showSnack(context, tr('ارفع ملف PDF أو صورة'));
      return;
    }
    if (bytes.lengthInBytes > 15 * 1024 * 1024) {
      showSnack(context, tr('حجم الملف أكبر من 15 ميجابايت'));
      return;
    }
    final data = bytes;
    if (await runAction(context, () => ref.read(documentRepositoryProvider).addSignedFile(d, data, name, mime),
        success: tr('رُفعت النسخة الموقعة'))) {
      _refresh();
    }
  }

  Future<void> _openSigned(SignedFile f) async {
    try {
      final bytes = await ref.read(documentRepositoryProvider).downloadSigned(f);
      if (!mounted) return;
      final isPdf = f.mime.contains('pdf') || f.name.toLowerCase().endsWith('.pdf');
      if (isPdf) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => PdfPreviewPage(bytes: bytes, name: f.name, title: d.displayTitle, heading: tr('النسخة الموقعة')),
        ));
        return;
      }
      final url = 'data:${f.mime.isEmpty ? 'application/octet-stream' : f.mime};base64,${base64Encode(bytes)}';
      final res = await shareImage(f.name, url, d.refLabel);
      if (!mounted) return;
      if (res == 'downloaded') showSnack(context, tr('تم تنزيل الملف'));
      if (res == 'failed') showSnack(context, tr('تعذّر فتح نافذة المشاركة'));
    } catch (_) {
      if (mounted) showSnack(context, tr('تعذّر فتح الملف'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final mine = d.createdBy != null && d.createdBy == profile?.id;
    final canEdit = d.isDraft && (can(Permissions.documentsEdit) || (mine && can(Permissions.documentsAdd)));
    final canIssue = can(Permissions.documentsIssue);
    final canAdd = can(Permissions.documentsAdd);
    final versions = ref.watch(_versionsProvider((d.id!, d.parentId, d.ref)));

    Widget infoRow(String k, String v, {VoidCallback? onTap}) => FormRow(
          label: k,
          value: v,
          onTap: onTap,
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        CardBox(
          radius: 20,
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(docKindIcon(d.kind), color: AppColors.accentText),
              const SizedBox(width: 8),
              Text(d.kind.label, style: TextStyle(color: AppColors.accentText, fontWeight: FontWeight.w600)),
              const Spacer(),
              docStatusPill(d.status),
            ]),
            const SizedBox(height: 10),
            Text(d.displayTitle, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            if (d.subject.isNotEmpty && d.subject != d.title) ...[
              const SizedBox(height: 4),
              Text(d.subject, style: TextStyle(color: AppColors.muted)),
            ],
            const SizedBox(height: 10),
            Text(d.refLabel,
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: d.ref == null ? AppColors.muted : AppColors.ink)),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: _busy ? null : _openPdf,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.picture_as_pdf_outlined),
              label: Text(tr('عرض PDF ومشاركته')),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (canEdit) OutlinedButton.icon(onPressed: _edit, icon: const Icon(Icons.edit_outlined), label: Text(tr('تعديل'))),
          if (d.isDraft && canIssue)
            FilledButton.tonalIcon(onPressed: _issue, icon: const Icon(Icons.verified_outlined), label: Text(tr('إصدار'))),
          if (!d.isDraft && d.status != DocStatus.cancelled && canAdd)
            OutlinedButton.icon(onPressed: _newVersion, icon: const Icon(Icons.copy_all_outlined), label: Text(tr('نسخة جديدة'))),
          if (d.kind == DocKind.contract && d.status == DocStatus.issued && canIssue)
            FilledButton.tonalIcon(onPressed: _markSigned, icon: const Icon(Icons.draw_outlined), label: Text(tr('تسجيل التوقيع'))),
          if (d.kind == DocKind.contract && !d.isDraft && d.status != DocStatus.cancelled && (canIssue || mine))
            OutlinedButton.icon(onPressed: _uploadSigned, icon: const Icon(Icons.upload_file), label: Text(tr('رفع النسخة الموقعة'))),
          if (!d.isDraft && d.status != DocStatus.cancelled && canIssue)
            TextButton.icon(
              onPressed: _cancel,
              icon: Icon(Icons.block, color: AppColors.danger),
              label: Text(tr('إلغاء المستند'), style: TextStyle(color: AppColors.danger)),
            ),
          if (d.isDraft && (can(Permissions.documentsDelete) || mine))
            TextButton.icon(
              onPressed: _delete,
              icon: Icon(Icons.delete_outline, color: AppColors.danger),
              label: Text(tr('حذف المسودة'), style: TextStyle(color: AppColors.danger)),
            ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(tr('البيانات')),
        FormCard(children: [
          infoRow(tr('اللغة'), docLangLabel(d.lang)),
          infoRow(tr('التاريخ'), docDateText(d.docDate, en: L.isEn)),
          infoRow(tr('العميل'), d.clientName ?? '—', onTap: d.clientId == null ? null : () => context.push('/more/clients/${d.clientId}')),
          if (d.requestLabel != null)
            infoRow(tr('الطلب'), d.requestLabel!, onTap: () => context.go('/requests/${d.requestId}')),
          if (d.issuedAt != null) infoRow(tr('تاريخ الإصدار'), docDateText(d.issuedAt!, en: L.isEn)),
        ]),
        if (d.kind == DocKind.contract) ...[
          const SizedBox(height: 18),
          SectionHeader(tr('العقد')),
          FormCard(children: [
            infoRow(tr('يبدأ في'), d.contractStart == null ? '—' : docDateText(d.contractStart!, en: L.isEn)),
            infoRow(tr('ينتهي في'), d.contractEnd == null ? '—' : docDateText(d.contractEnd!, en: L.isEn)),
            infoRow(tr('قيمة العقد'), d.contractValue == null ? '—' : money(d.contractValue!)),
            infoRow(tr('تنبيه التجديد'), d.renewalNotice ? tr('قبل الانتهاء بـ {0} يومًا', [d.renewalNoticeDays]) : tr('لا')),
          ]),
          if (d.signedFiles.isNotEmpty) ...[
            const SizedBox(height: 18),
            SectionHeader(tr('النسخة الموقعة')),
            CardBox(
              radius: 16,
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (final f in d.signedFiles)
                  ListTile(
                    leading: Icon(f.mime.contains('pdf') ? Icons.picture_as_pdf_outlined : Icons.image_outlined),
                    title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Icon(f.mime.contains('pdf') ? Icons.visibility_outlined : Icons.ios_share),
                    onTap: () => _openSigned(f),
                  ),
              ]),
            ),
          ],
        ],
        versions.maybeWhen(
          data: (list) => list.length < 2
              ? const SizedBox.shrink()
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 18),
                  SectionHeader(tr('النسخ')),
                  for (final v in list)
                    if (v.id != d.id) Padding(padding: const EdgeInsets.only(bottom: 8), child: DocumentTile(v, showClient: false)),
                ]),
          orElse: () => const SizedBox.shrink(),
        ),
      ],
    );
  }
}

final _versionsProvider = FutureProvider.family<List<Doc>, (String, String?, String?)>(
  (ref, k) => ref.watch(documentRepositoryProvider).versions(k.$1, parentId: k.$2, ref: k.$3),
);

/// مستندات العميل في ملفه
class ClientDocuments extends ConsumerWidget {
  const ClientDocuments({super.key, required this.clientId, required this.clientName});
  final String clientId;
  final String clientName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final canView = (profile?.can(Permissions.documentsView) ?? false) || (profile?.can(Permissions.documentsAdd) ?? false);
    if (!canView) return const SizedBox.shrink();
    final docs = ref.watch(clientDocumentsProvider(clientId));
    final canAdd = profile?.can(Permissions.documentsAdd) ?? false;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: SectionHeader(tr('المستندات'))),
        if (canAdd)
          TextButton.icon(
            onPressed: () => startNewDocument(context, ref, clientId: clientId, clientName: clientName),
            icon: const Icon(Icons.add, size: 18),
            label: Text(tr('مستند جديد')),
          ),
      ]),
      AsyncBody<List<Doc>>(
        value: docs,
        onRetry: () => ref.invalidate(clientDocumentsProvider(clientId)),
        builder: (list) => list.isEmpty
            ? CardBox(child: Text(tr('لا توجد مستندات لهذا العميل'), style: TextStyle(color: AppColors.muted)))
            : Column(children: [
                for (final d in list) Padding(padding: const EdgeInsets.only(bottom: 8), child: DocumentTile(d, showClient: false)),
              ]),
      ),
    ]);
  }
}

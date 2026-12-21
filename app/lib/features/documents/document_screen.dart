import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/formatters.dart';
import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/web/web_tools.dart';
import '../../data/models.dart' show UserRole;
import '../../data/repository.dart' show profileProvider;
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../calculator/calc_widgets.dart' show PdfPreviewPage;
import 'document_editor.dart';
import 'document_models.dart';
import 'document_pdf.dart';
import 'document_repository.dart';
import 'documents_screen.dart';
import 'legal_translate.dart';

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

  /// الحفظ بالتوقيع: رقم صادر + اسم الموقّع وصفته أسفل المستند
  Future<void> _sign() async {
    final me = ref.read(profileProvider).valueOrNull;
    if (me == null) return;
    final title = (me.jobTitle ?? '').trim();
    final ok = await confirmAction(
      context,
      title: tr('حفظ بالتوقيع'),
      message: [
        tr('سيُعتمد المستند بتوقيعك ويأخذ رقمًا صادرًا ({0}-{1}-…).', [d.kind.prefix, DateTime.now().year]),
        if (d.kind != DocKind.contract)
          title.isEmpty
              ? tr('يظهر اسمك «{0}» أسفل المستند. لا توجد صفة وظيفية في ملفك، فيمكنك إضافتها من حسابك قبل التوقيع.', [me.name])
              : tr('يظهر أسفل المستند: {0} — {1}.', [me.name, title]),
        tr('لا يُعدّل المستند بعد ذلك؛ أي تعديل يكون بنسخة جديدة.'),
      ].join('\n\n'),
      confirmLabel: tr('حفظ بالتوقيع'),
    );
    if (!ok || !mounted) return;
    final repo = ref.read(documentRepositoryProvider);
    if (await runAction(context, () async {
      // اسم الموقّع وصفته بلغة المستند (يبقى ما في ملفه إن تعذّرت الترجمة)
      String? nameAr, titleAr, nameEn, titleEn;
      if (d.lang != 'en') {
        final r = await Future.wait([LegalTranslate.toArabic(me.name), LegalTranslate.toArabic(title)]);
        nameAr = r[0];
        titleAr = title.isEmpty ? null : r[1];
      }
      if (d.lang != 'ar') {
        final r = await Future.wait([LegalTranslate.toEnglish(me.name), LegalTranslate.toEnglish(title)]);
        nameEn = r[0];
        titleEn = title.isEmpty ? null : r[1];
      }
      await repo.signAndIssue(d, nameAr: nameAr, titleAr: titleAr, nameEn: nameEn, titleEn: titleEn);
    }, success: tr('حُفظ المستند بالتوقيع وصدر برقمه'))) {
      _refresh();
    }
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
        title: d.isDraft ? tr('حذف المسودة') : tr('حذف المستند الملغى'),
        message: d.isDraft
            ? tr('تُحذف هذه المسودة نهائيًا.')
            : tr('يُحذف المستند الملغى {0} من القائمة نهائيًا، ولا يُعاد استخدام رقمه.', [d.ref ?? '']),
        confirmLabel: tr('حذف'),
        destructive: true);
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
    final isOwner = profile?.role == UserRole.owner;
    // العقد يوقّعه ممثل الطرف الأول المحدد فيه (أو المالك)
    final designated = d.kind == DocKind.contract && d.signerId != null;
    final signBlocked = designated && d.signerId != profile?.id && !isOwner;
    final designatedName = designated
        ? (d.contract.first.repNameAr.trim().isNotEmpty ? d.contract.first.repNameAr.trim() : tr('الممثل المحدد'))
        : null;
    final canAnnotate = d.isDraft && (can(Permissions.documentsAnnotate) || (mine && canAdd));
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
            FilledButton.icon(
              onPressed: signBlocked ? null : _sign,
              icon: const Icon(Icons.draw_outlined),
              label: Text(tr('حفظ بالتوقيع')),
            ),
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
          if ((d.isDraft && (can(Permissions.documentsDelete) || mine)) ||
              (d.status == DocStatus.cancelled && (can(Permissions.documentsDelete) || isOwner)))
            TextButton.icon(
              onPressed: _delete,
              icon: Icon(Icons.delete_outline, color: AppColors.danger),
              label: Text(d.isDraft ? tr('حذف المسودة') : tr('حذف المستند الملغى'), style: TextStyle(color: AppColors.danger)),
            ),
        ]),
        if (d.isDraft && canIssue && signBlocked) ...[
          const SizedBox(height: 6),
          Text(tr('هذا العقد يحفظه بالتوقيع ممثل الطرف الأول: {0}', [designatedName!]),
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
        if (d.isDraft) ...[
          const SizedBox(height: 18),
          SectionHeader(tr('التأشيرات')),
          _Annotations(docId: d.id!, canAdd: canAnnotate),
        ] else
          _Annotations(docId: d.id!, canAdd: false, headerIfAny: true),
        const SizedBox(height: 18),
        SectionHeader(tr('البيانات')),
        FormCard(children: [
          infoRow(tr('اللغة'), docLangLabel(d.lang)),
          infoRow(tr('التاريخ'), docDateText(d.docDate, en: L.isEn)),
          infoRow(tr('العميل'), d.clientName ?? '—', onTap: d.clientId == null ? null : () => context.push('/more/clients/${d.clientId}')),
          if (d.requestLabel != null)
            infoRow(tr('الطلب'), d.requestLabel!, onTap: () => context.go('/requests/${d.requestId}')),
          if (d.issuedAt != null) infoRow(tr('تاريخ الإصدار'), docDateText(d.issuedAt!, en: L.isEn)),
          if (!d.isDraft && d.signerName != null)
            infoRow(tr('بتوقيع'), [d.signerName!, if ((d.signerTitle ?? '').trim().isNotEmpty) d.signerTitle!.trim()].join(' — ')),
          if (d.isDraft && designatedName != null) infoRow(tr('يوقّعه'), designatedName),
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

/// التأشيرات: ملاحظات داخلية متسلسلة على المسودة (لا تُطبع في المستند)
class _Annotations extends ConsumerStatefulWidget {
  const _Annotations({required this.docId, required this.canAdd, this.headerIfAny = false});
  final String docId;
  final bool canAdd;
  /// للمستند الصادر: يظهر القسم بعنوانه فقط إن كانت له تأشيرات سابقة
  final bool headerIfAny;

  @override
  ConsumerState<_Annotations> createState() => _AnnotationsState();
}

class _AnnotationsState extends ConsumerState<_Annotations> {
  final _c = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    final ok = await runAction(context, () => ref.read(documentRepositoryProvider).addAnnotation(widget.docId, text),
        success: tr('أُضيفت التأشيرة'));
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _c.clear();
      ref.invalidate(documentAnnotationsProvider(widget.docId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(documentAnnotationsProvider(widget.docId));
    final items = list.valueOrNull ?? const <DocAnnotation>[];
    if (widget.headerIfAny && items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.headerIfAny) ...[const SizedBox(height: 18), SectionHeader(tr('التأشيرات'))],
      if (list.isLoading && items.isEmpty)
        const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
      else if (items.isEmpty && !widget.canAdd)
        CardBox(child: Text(tr('لا توجد تأشيرات'), style: TextStyle(color: AppColors.muted)))
      else
        for (final a in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: CardBox(
              radius: 14,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.edit_note, size: 18, color: AppColors.accentText),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [a.authorName ?? '—', if ((a.authorTitle ?? '').trim().isNotEmpty) a.authorTitle!.trim()].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  Text('${formatShortDate(a.createdAt)} ${formatTime(a.createdAt)}',
                      style: TextStyle(fontSize: 11, color: AppColors.muted)),
                ]),
                const SizedBox(height: 6),
                Text(a.body, style: const TextStyle(height: 1.5)),
              ]),
            ),
          ),
      if (widget.canAdd) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _c,
              minLines: 1,
              maxLines: 5,
              maxLength: 2000,
              decoration: InputDecoration(
                hintText: tr('اكتب تأشيرتك (داخلية، لا تظهر في المستند)'),
                isDense: true,
                counterText: '',
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _sending ? null : _send,
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
            tooltip: tr('إضافة تأشيرة'),
          ),
        ]),
      ],
    ]);
  }
}

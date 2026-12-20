import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:image_picker/image_picker.dart';

import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/section_repository.dart' show clientRequestsProvider;
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../calculator/calc_widgets.dart' show PdfPreviewPage;
import 'document_models.dart';
import 'document_pdf.dart';
import 'document_repository.dart';
import 'legal_translate.dart';

/// محرر المستند (المسودة): الحقول العامة ثم محتوى كل نوع. يعيد المستند المحفوظ.
class DocumentEditor extends ConsumerStatefulWidget {
  const DocumentEditor({super.key, required this.doc});
  final Doc doc;

  @override
  ConsumerState<DocumentEditor> createState() => _DocumentEditorState();
}

class _DocumentEditorState extends ConsumerState<DocumentEditor> {
  late Doc d;
  late ReportContent report;
  late LetterContent letter;
  late ContractContent contract;
  bool _busy = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final w = widget.doc;
    d = Doc(
      id: w.id,
      kind: w.kind,
      lang: w.lang,
      title: w.title,
      subject: w.subject,
      clientId: w.clientId,
      clientName: w.clientName,
      requestId: w.requestId,
      requestLabel: w.requestLabel,
      docDate: w.docDate,
      content: Map<String, dynamic>.from(w.content),
      status: w.status,
      ref: w.ref,
      revision: w.revision,
      parentId: w.parentId,
      contractStart: w.contractStart,
      contractEnd: w.contractEnd,
      contractValue: w.contractValue,
      renewalNoticeDays: w.renewalNoticeDays,
      renewalNotice: w.renewalNotice,
      signerId: w.signerId,
    );
    report = ReportContent.fromJson(d.content);
    letter = LetterContent.fromJson(d.content);
    contract = ContractContent.fromJson(d.content);
    if (d.id == null && d.kind.isReport && d.clientId != null) _prefillFromClient(d.clientId!);
  }

  bool get en => d.en;

  void _touch(VoidCallback f) => setState(() {
        f();
        _dirty = true;
      });

  Doc _current() {
    d.content = switch (d.kind) {
      DocKind.letter => letter.toJson(),
      DocKind.contract => contract.toJson(),
      _ => report.toJson(),
    };
    if (d.kind == DocKind.contract && d.title.trim().isEmpty) d.title = contract.titleAr;
    if (d.kind == DocKind.letter && d.title.trim().isEmpty) d.title = d.subject;
    return d;
  }

  /// «مقدم إلى» وشعار العميل من آخر تقرير له
  Future<void> _prefillFromClient(String clientId) async {
    try {
      final last = await ref.read(documentRepositoryProvider).lastReportFor(clientId, d.lang);
      if (last == null || !mounted) return;
      setState(() {
        if (report.preparedFor.isEmpty) report.preparedFor = last.preparedFor;
        if (report.clientLogo.isEmpty) {
          report.clientLogo = last.clientLogo;
          report.logoOnDark = last.logoOnDark;
        }
      });
    } catch (_) {}
  }

  Future<void> _save() async {
    if (d.title.trim().isEmpty && d.subject.trim().isEmpty && d.kind != DocKind.contract) {
      showSnack(context, tr('اكتب عنوان المستند أو موضوعه'));
      return;
    }
    setState(() => _busy = true);
    try {
      final saved = await ref.read(documentRepositoryProvider).save(_current());
      if (!mounted) return;
      Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        await runAction(context, () => Future<void>.error(e));
      }
    }
  }

  Future<void> _preview() async {
    try {
      final bytes = await renderDocPdf(_current());
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PdfPreviewPage(bytes: bytes, name: docFileName(d), title: d.displayTitle, heading: tr('معاينة المستند')),
      ));
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر إنشاء ملف PDF'));
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    return confirmAction(context,
        title: tr('تجاهل التعديلات؟'), message: tr('لم تُحفظ التعديلات على هذا المستند.'), confirmLabel: tr('تجاهل'), destructive: true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(d.id == null ? tr('{0} جديد', [d.kind.label]) : tr('تعديل {0}', [d.kind.label])),
          actions: [
            IconButton(tooltip: tr('معاينة'), icon: const Icon(Icons.visibility_outlined), onPressed: _preview),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(tr('حفظ المسودة'), style: const TextStyle(fontSize: 16)),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            _general(),
            const SizedBox(height: 18),
            ...switch (d.kind) {
              DocKind.letter => _letterFields(),
              DocKind.contract => _contractFields(),
              _ => _reportFields(),
            },
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // الحقول العامة
  // ------------------------------------------------------------------

  Widget _general() {
    final clients = ref.watch(clientsProvider).valueOrNull ?? const <Client>[];
    final requests = d.clientId == null
        ? const <RequestItem>[]
        : (ref.watch(clientRequestsProvider(d.clientId!)).valueOrNull ?? const <RequestItem>[]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(tr('بيانات المستند')),
      FormCard(children: [
        FormRow(label: tr('النوع'), value: '${d.kind.label} · ${docLangLabel(d.lang)}'),
        FormDropdown<String>(
          label: tr('العميل'),
          value: d.clientId,
          items: {for (final c in clients) c.id: c.name},
          onChanged: (v) {
            _touch(() {
              d.clientId = v;
              d.clientName = clients.where((c) => c.id == v).firstOrNull?.name;
              d.requestId = null;
            });
            if (v != null && d.kind.isReport) _prefillFromClient(v);
          },
        ),
        if (d.clientId != null)
          FormDropdown<String>(
            label: tr('الطلب'),
            value: d.requestId,
            items: {for (final r in requests) r.id: '#${r.number} · ${r.title}'},
            onChanged: (v) => _touch(() => d.requestId = v),
          ),
        FormRow(
          label: tr('التاريخ'),
          value: docDateText(d.docDate, en: L.isEn),
          onTap: () async {
            final v = await pickDate(context, initial: d.docDate);
            if (v != null) _touch(() => d.docDate = v);
          },
        ),
      ]),
      const SizedBox(height: 12),
      if (d.kind != DocKind.contract)
        _Field(
          label: d.kind == DocKind.letter ? tr('عنوان داخلي (اختياري)') : tr('عنوان المستند'),
          value: d.title,
          onChanged: (v) => _touch(() => d.title = v),
        ),
      _Field(
        label: d.kind == DocKind.letter ? tr('الموضوع') : tr('الموضوع (يظهر أعلى الصفحات الداخلية)'),
        value: d.subject,
        onChanged: (v) => _touch(() => d.subject = v),
      ),
    ]);
  }

  // ------------------------------------------------------------------
  // التقرير والدراسة
  // ------------------------------------------------------------------

  List<Widget> _reportFields() {
    final r = report;
    return [
      SectionHeader(tr('الغلاف')),
      _Field(label: tr('السطر العلوي (مثل: تقرير استشاري)'), value: r.kicker, onChanged: (v) => _touch(() => r.kicker = v)),
      _Field(label: tr('الوصف تحت العنوان'), value: r.subtitle, multiline: true, onChanged: (v) => _touch(() => r.subtitle = v)),
      _Field(label: tr('مقدم إلى (بلغة المستند)'), value: r.preparedFor, onChanged: (v) => _touch(() => r.preparedFor = v)),
      CardBox(
        radius: 16,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(tr('شعار العميل'), style: const TextStyle(fontWeight: FontWeight.w600))),
            if (r.clientLogo.isNotEmpty)
              TextButton(onPressed: () => _touch(() => r.clientLogo = ''), child: Text(tr('إزالة'))),
            TextButton(onPressed: _pickLogo, child: Text(r.clientLogo.isEmpty ? tr('اختيار صورة') : tr('تغيير'))),
          ]),
          if (r.clientLogo.isNotEmpty) ...[
            Container(
              height: 64,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: r.logoOnDark ? const Color(0xFF2E3A59) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.line),
              ),
              child: Image.memory(base64Decode(r.clientLogo.split(',').last), fit: BoxFit.contain),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('الشعار مصمم للخلفيات الداكنة'), style: const TextStyle(fontSize: 14)),
              subtitle: Text(tr('يوضع في بطاقة كحلية'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
              value: r.logoOnDark,
              onChanged: (v) => _touch(() => r.logoOnDark = v),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      _Field(
        label: tr('بيانات الغلاف: سطر لكل بند بصيغة «البند: القيمة»'),
        value: [for (final kv in r.coverInfo) '${kv[0]}: ${kv[1]}'].join('\n'),
        multiline: true,
        onChanged: (v) => _touch(() => r.coverInfo = [
              for (final line in v.split('\n'))
                if (line.contains(':')) [line.substring(0, line.indexOf(':')).trim(), line.substring(line.indexOf(':') + 1).trim()],
            ]),
      ),
      _Field(
        label: tr('أرقام الغلاف: سطر لكل رقم بصيغة «الرقم | الوصف | good أو bad»'),
        value: [for (final k in r.kpis) [k.value, k.label, if (k.tone.isNotEmpty) k.tone].join(' | ')].join('\n'),
        multiline: true,
        onChanged: (v) => _touch(() => r.kpis = [
              for (final line in v.split('\n'))
                if (line.trim().isNotEmpty)
                  () {
                    final p = line.split('|').map((e) => e.trim()).toList();
                    return KpiTile(p[0], p.length > 1 ? p[1] : '', p.length > 2 ? p[2] : '');
                  }(),
            ]),
      ),
      const SizedBox(height: 8),
      SectionHeader(tr('المحتوى')),
      Text(tr('الأقسام تُرقّم تلقائيًا. اضغط على أي كتلة لتعديلها.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
      const SizedBox(height: 8),
      for (var i = 0; i < r.blocks.length; i++) _blockTile(i),
      const SizedBox(height: 6),
      OutlinedButton.icon(onPressed: () => _addBlock(r.blocks.length), icon: const Icon(Icons.add), label: Text(tr('إضافة كتلة'))),
    ];
  }

  Future<void> _pickLogo() async {
    XFile? x;
    try {
      x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 900, maxHeight: 400);
    } catch (_) {}
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (bytes.length > 400 * 1024) {
      if (mounted) showSnack(context, tr('الصورة كبيرة؛ اختر شعارًا أصغر من 400 كيلوبايت'));
      return;
    }
    _touch(() => report.clientLogo = base64Encode(bytes));
  }

  Widget _blockTile(int i) {
    final b = report.blocks[i];
    final indent = b.type == BlockType.item || b.type == BlockType.note;
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: 6, start: indent ? 18 : 0),
      child: CardBox(
        radius: 12,
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        onTap: () => _editBlock(i),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.type.label, style: TextStyle(fontSize: 11, color: AppColors.accentText, fontWeight: FontWeight.w600)),
              Text(
                b.preview.trim().isEmpty ? '—' : b.preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: b.type == BlockType.h2 || b.type == BlockType.card ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: tr('خيارات'),
            onSelected: (v) {
              switch (v) {
                case 'up':
                  if (i > 0) _touch(() => report.blocks.insert(i - 1, report.blocks.removeAt(i)));
                case 'down':
                  if (i < report.blocks.length - 1) _touch(() => report.blocks.insert(i + 1, report.blocks.removeAt(i)));
                case 'add':
                  _addBlock(i + 1);
                case 'delete':
                  _touch(() => report.blocks.removeAt(i));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'up', child: Text(tr('نقل للأعلى'))),
              PopupMenuItem(value: 'down', child: Text(tr('نقل للأسفل'))),
              PopupMenuItem(value: 'add', child: Text(tr('إضافة كتلة بعدها'))),
              PopupMenuItem(value: 'delete', child: Text(tr('حذف'), style: TextStyle(color: AppColors.danger))),
            ],
          ),
        ]),
      ),
    );
  }

  Future<void> _addBlock(int at) async {
    final t = await showModalBottomSheet<BlockType>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final t in BlockType.values) ListTile(title: Text(t.label), onTap: () => Navigator.pop(ctx, t)),
          ]),
        ),
      ),
    );
    if (t == null) return;
    final b = DocBlock(t);
    if (t == BlockType.basis) b.text = en ? 'Basis of this report:' : 'أساس التقرير:';
    _touch(() => report.blocks.insert(at, b));
    await _editBlock(at);
  }

  Future<void> _editBlock(int i) async {
    final b = report.blocks[i];
    final res = await showFormSheet<DocBlock>(context, _BlockSheet(block: b, en: en));
    if (res != null) _touch(() => report.blocks[i] = res);
  }

  // ------------------------------------------------------------------
  // الخطاب
  // ------------------------------------------------------------------

  List<Widget> _letterFields() {
    final c = letter;
    return [
      SectionHeader(tr('نص الخطاب')),
      _Field(label: en ? tr('المرسَل إليه (To)') : tr('المرسَل إليه (بعد «السادة/»)'), value: c.to, onChanged: (v) => _touch(() => c.to = v)),
      if (!en) _Field(label: tr('اللقب (مثل: المحترمين)'), value: c.honorific, onChanged: (v) => _touch(() => c.honorific = v)),
      _Field(label: tr('التحية'), value: c.greeting, onChanged: (v) => _touch(() => c.greeting = v)),
      _Field(label: tr('النص (افصل الفقرات بسطر)'), value: c.body, multiline: true, minLines: 6, onChanged: (v) => _touch(() => c.body = v)),
      _Field(label: tr('الخاتمة'), value: c.closing, onChanged: (v) => _touch(() => c.closing = v)),
      const SizedBox(height: 8),
      SectionHeader(tr('التوقيع')),
      CardBox(
        child: Text(
          tr('يظهر أسفل الخطاب اسم وصفة من يحفظه بالتوقيع تلقائيًا، ويأخذ الخطاب عندها رقمه الصادر.'),
          style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5),
        ),
      ),
      const SizedBox(height: 8),
      SectionHeader(tr('المرفقات')),
      _Field(
        label: tr('مرفق في كل سطر (عددها يظهر أعلى الخطاب)'),
        value: c.attachments.join('\n'),
        multiline: true,
        onChanged: (v) => _touch(() => c.attachments = v.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()),
      ),
    ];
  }

  // ------------------------------------------------------------------
  // العقد
  // ------------------------------------------------------------------

  List<Widget> _contractFields() {
    final c = contract;
    final clients = ref.watch(clientsProvider).valueOrNull ?? const <Client>[];
    final client = clients.where((x) => x.id == d.clientId).firstOrNull;
    return [
      SectionHeader(tr('عنوان العقد')),
      _BiField(
        labelAr: tr('العنوان بالعربي'),
        labelEn: tr('العنوان بالإنجليزي'),
        ar: c.titleAr,
        en: c.titleEn,
        onAr: (v) => _touch(() => c.titleAr = v),
        onEn: (v) => _touch(() => c.titleEn = v),
      ),
      const SizedBox(height: 8),
      SectionHeader(tr('مدة العقد وقيمته')),
      FormCard(children: [
        FormRow(
          label: tr('يبدأ في'),
          value: d.contractStart == null ? '—' : docDateText(d.contractStart!, en: L.isEn),
          muted: d.contractStart == null,
          onTap: () async {
            final v = await pickDate(context, initial: d.contractStart);
            if (v != null) _touch(() => d.contractStart = v);
          },
        ),
        FormRow(
          label: tr('ينتهي في'),
          value: d.contractEnd == null ? '—' : docDateText(d.contractEnd!, en: L.isEn),
          muted: d.contractEnd == null,
          onTap: () async {
            final v = await pickDate(context, initial: d.contractEnd ?? d.contractStart?.add(const Duration(days: 364)));
            if (v != null) _touch(() => d.contractEnd = v);
          },
        ),
        FormRow(
          label: tr('قيمة العقد'),
          value: d.contractValue == null ? '—' : money(d.contractValue!),
          muted: d.contractValue == null,
          onTap: () async {
            final v = await promptNumber(context, tr('قيمة العقد'), initial: d.contractValue);
            if (v != null) _touch(() => d.contractValue = v);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('تنبيه التجديد'), style: const TextStyle(fontSize: 14)),
          value: d.renewalNotice,
          onChanged: (v) => _touch(() => d.renewalNotice = v),
        ),
        if (d.renewalNotice)
          FormRow(
            label: tr('التنبيه قبل الانتهاء بـ'),
            value: tr('{0} يومًا', [d.renewalNoticeDays]),
            onTap: () async {
              final v = await promptNumber(context, tr('تنبيه التجديد قبل الانتهاء (بالأيام)'), initial: d.renewalNoticeDays);
              if (v != null) _touch(() => d.renewalNoticeDays = v.round().clamp(1, 365));
            },
          ),
      ]),
      const SizedBox(height: 18),
      SectionHeader(tr('من يمثّل الطرف الأول ويوقّع العقد')),
      FormCard(children: [
        FormRow(
          label: tr('ممثل الطرف الأول'),
          value: _signerLabel(),
          onTap: _pickSigner,
        ),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(tr('لا يحفظ العقد بالتوقيع إلا الممثل المختار أو المالك، وتُعبّأ بياناته في خانة الطرف الأول.'),
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
      ),
      const SizedBox(height: 18),
      _partyEditor(tr('الطرف الأول (مزود الخدمة)'), c.first, company: false),
      const SizedBox(height: 18),
      _partyEditor(tr('الطرف الثاني (العميل)'), c.second, company: true, client: client),
      const SizedBox(height: 18),
      SectionHeader(tr('البنود')),
      Text(tr('السطر الذي يبدأ بـ «- » يُرقّم تلقائيًا، وما بين [ ] يظهر مظللًا حتى يُعبّأ.'),
          style: TextStyle(fontSize: 12, color: AppColors.muted)),
      const SizedBox(height: 8),
      for (var i = 0; i < c.articles.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: CardBox(
            radius: 12,
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            onTap: () => _editArticle(i),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.articles[i].titleAr, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(c.articles[i].titleEn, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  switch (v) {
                    case 'up':
                      if (i > 0) _touch(() => c.articles.insert(i - 1, c.articles.removeAt(i)));
                    case 'down':
                      if (i < c.articles.length - 1) _touch(() => c.articles.insert(i + 1, c.articles.removeAt(i)));
                    case 'delete':
                      _touch(() => c.articles.removeAt(i));
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'up', child: Text(tr('نقل للأعلى'))),
                  PopupMenuItem(value: 'down', child: Text(tr('نقل للأسفل'))),
                  PopupMenuItem(value: 'delete', child: Text(tr('حذف'), style: TextStyle(color: AppColors.danger))),
                ],
              ),
            ]),
          ),
        ),
      OutlinedButton.icon(
        onPressed: () async {
          _touch(() => c.articles.add(ContractArticle()));
          await _editArticle(c.articles.length - 1);
        },
        icon: const Icon(Icons.add),
        label: Text(tr('إضافة بند')),
      ),
    ];
  }

  String _signerLabel() {
    if (d.signerId == null) return tr('اختر');
    final team = ref.watch(teamProvider).valueOrNull ?? const <Profile>[];
    final p = team.where((x) => x.id == d.signerId).firstOrNull;
    return p?.name ?? (contract.first.repNameAr.isNotEmpty ? contract.first.repNameAr : tr('محدد'));
  }

  static final _arabic = RegExp(r'[؀-ۿ]');

  Future<String?> _toArabic(String text) async {
    try {
      final res = await Supabase.instance.client.functions.invoke('translate', body: {'target': 'ar', 'texts': [text]});
      final out = (res.data is Map ? (res.data as Map)['translations'] as List? : null) ?? const [];
      final v = out.isNotEmpty ? out.first : null;
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    } catch (_) {
      return null;
    }
  }

  /// النص بالعربي والإنجليزي (يُترجم الناقص منهما)
  Future<(String, String)> _bi(String text) async {
    final t = text.trim();
    if (t.isEmpty) return ('', '');
    if (_arabic.hasMatch(t)) return (t, await LegalTranslate.toEnglish(t) ?? '');
    return (await _toArabic(t) ?? t, t);
  }

  /// اختيار ممثل الطرف الأول من أعضاء الفريق الذين يملكون «حفظ بالتوقيع»
  Future<void> _pickSigner() async {
    final team = await ref.read(teamProvider.future);
    if (!mounted) return;
    final signers = team.where((p) => p.can(Permissions.documentsIssue)).toList();
    final picked = await showModalBottomSheet<Profile>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(tr('ممثل الطرف الأول'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          if (signers.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(tr('لا يوجد عضو يملك صلاحية «حفظ بالتوقيع»'), style: TextStyle(color: AppColors.muted)),
            ),
          for (final p in signers)
            ListTile(
              leading: Icon(p.id == d.signerId ? Icons.radio_button_checked : Icons.radio_button_off, color: AppColors.accentText),
              title: Text(p.name),
              subtitle: (p.jobTitle ?? '').trim().isEmpty ? null : Text(p.jobTitle!),
              onTap: () => Navigator.pop(ctx, p),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (picked == null || !mounted) return;
    final first = contract.first;
    _touch(() {
      d.signerId = picked.id;
      first.repNameAr = picked.name;
      first.repTitleAr = picked.jobTitle ?? '';
    });
    setState(() => _busy = true);
    try {
      final (nameAr, nameEn) = await _bi(picked.name);
      final (titleAr, titleEn) = await _bi(picked.jobTitle ?? '');
      if (!mounted || d.signerId != picked.id) return;
      _touch(() {
        first.repNameAr = nameAr;
        first.repNameEn = nameEn;
        first.repTitleAr = titleAr;
        first.repTitleEn = titleEn;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _partyEditor(String title, ContractParty p, {required bool company, Client? client}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: SectionHeader(title)),
        if (company && client != null)
          TextButton(
            onPressed: () => _touch(() {
              p.nameAr = client.name;
              if ((client.crNumber ?? '').isNotEmpty) p.cr = client.crNumber!;
              if ((client.city ?? '').isNotEmpty) p.cityAr = client.city!;
            }),
            child: Text(tr('من ملف العميل')),
          ),
      ]),
      if (company) ...[
        _BiField(
          labelAr: tr('الاسم بالعربي'),
          labelEn: tr('الاسم بالإنجليزي'),
          ar: p.nameAr,
          en: p.nameEn,
          onAr: (v) => _touch(() => p.nameAr = v),
          onEn: (v) => _touch(() => p.nameEn = v),
        ),
        _Field(label: tr('رقم السجل التجاري'), value: p.cr, ltr: true, onChanged: (v) => _touch(() => p.cr = v)),
        _BiField(
          labelAr: tr('المدينة بالعربي'),
          labelEn: tr('المدينة بالإنجليزي'),
          ar: p.cityAr,
          en: p.cityEn,
          onAr: (v) => _touch(() => p.cityAr = v),
          onEn: (v) => _touch(() => p.cityEn = v),
        ),
      ],
      _BiField(
        labelAr: tr('اسم الممثل بالعربي'),
        labelEn: tr('اسم الممثل بالإنجليزي'),
        ar: p.repNameAr,
        en: p.repNameEn,
        onAr: (v) => _touch(() => p.repNameAr = v),
        onEn: (v) => _touch(() => p.repNameEn = v),
      ),
      _BiField(
        labelAr: tr('صفته بالعربي'),
        labelEn: tr('صفته بالإنجليزي'),
        ar: p.repTitleAr,
        en: p.repTitleEn,
        onAr: (v) => _touch(() => p.repTitleAr = v),
        onEn: (v) => _touch(() => p.repTitleEn = v),
      ),
      _Field(label: tr('رقم الهوية'), value: p.repId, ltr: true, onChanged: (v) => _touch(() => p.repId = v)),
      _Field(label: tr('الجوال'), value: p.repMobile, ltr: true, onChanged: (v) => _touch(() => p.repMobile = v)),
      _Field(label: tr('البريد الإلكتروني'), value: p.repEmail, ltr: true, onChanged: (v) => _touch(() => p.repEmail = v)),
    ]);
  }

  Future<void> _editArticle(int i) async {
    final a = contract.articles[i];
    final res = await showFormSheet<ContractArticle>(context, _ArticleSheet(article: a));
    if (res != null) _touch(() => contract.articles[i] = res);
  }
}

/// حقل نصي يحتفظ بقيمته أثناء إعادة البناء
class _Field extends StatefulWidget {
  const _Field({
    required this.label,
    required this.value,
    required this.onChanged,
    this.multiline = false,
    this.minLines = 3,
    this.ltr = false,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool multiline;
  final int minLines;
  final bool ltr;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  late final TextEditingController _c = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(covariant _Field old) {
    super.didUpdateWidget(old);
    if (widget.value != _c.text && widget.value != old.value) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _c,
        minLines: widget.multiline ? widget.minLines : 1,
        maxLines: widget.multiline ? 14 : 1,
        textDirection: widget.ltr ? TextDirection.ltr : null,
        decoration: InputDecoration(labelText: widget.label, alignLabelWithHint: widget.multiline),
        onChanged: widget.onChanged,
      ),
    );
  }
}

/// تعديل كتلة في التقرير
class _BlockSheet extends StatefulWidget {
  const _BlockSheet({required this.block, required this.en});
  final DocBlock block;
  final bool en;

  @override
  State<_BlockSheet> createState() => _BlockSheetState();
}

class _BlockSheetState extends State<_BlockSheet> {
  late final DocBlock b = DocBlock.fromJson(widget.block.toJson());
  late String _items = ListEntry.format(b.items);
  late String _meta = [for (final kv in b.meta) '${kv[0]}: ${kv[1]}'].join('\n');
  late String _cols = b.columns.join(' | ');
  late String _rows = [for (final r in b.rows) r.map((c) => c.replaceAll('\n', ' // ')).join(' | ')].join('\n');

  Widget _status() => Row(children: [
        Expanded(
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'ok', label: Text(tr('✓ يمكن'))),
              ButtonSegment(value: 'no', label: Text(tr('✗ لا'))),
              ButtonSegment(value: 'info', label: Text(tr('معلومة'))),
            ],
            selected: {b.status.isEmpty ? 'info' : b.status},
            onSelectionChanged: (s) => setState(() => b.status = s.first),
          ),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final t = b.type;
    return SheetBody(
      title: t.label,
      submitLabel: tr('تم'),
      onSubmit: () {
        if (t == BlockType.bullets || t == BlockType.checks) b.items = ListEntry.parse(_items);
        if (t == BlockType.card) {
          b.meta = [
            for (final line in _meta.split('\n'))
              if (line.contains(':')) [line.substring(0, line.indexOf(':')).trim(), line.substring(line.indexOf(':') + 1).trim()],
          ];
        }
        if (t == BlockType.table) {
          List<String> split(String line) => [for (final c in line.split('|')) c.trim().replaceAll(' // ', '\n').replaceAll('//', '\n')];
          b.columns = _cols.trim().isEmpty ? [] : split(_cols);
          b.rows = [for (final line in _rows.split('\n')) if (line.trim().isNotEmpty) split(line)];
          if (b.widths.length != b.columns.length) b.widths = [];
        }
        Navigator.pop(context, b);
      },
      children: [
        ...switch (t) {
          BlockType.h2 || BlockType.note => [
              _Field(label: tr('النص'), value: b.text, onChanged: (v) => b.text = v),
            ],
          BlockType.p => [
              _Field(label: tr('النص'), value: b.text, multiline: true, minLines: 5, onChanged: (v) => b.text = v),
            ],
          BlockType.subLabel => [
              _Field(label: tr('النص'), value: b.text, onChanged: (v) => b.text = v),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('بلون أحمر (لما لا يمكن)')),
                value: b.red,
                onChanged: (v) => setState(() => b.red = v),
              ),
            ],
          BlockType.bullets || BlockType.checks => [
              _Field(
                label: tr('نقطة في كل سطر، والسطر الذي يبدأ بـ «- » نقطة فرعية'),
                value: _items,
                multiline: true,
                minLines: 6,
                onChanged: (v) => _items = v,
              ),
            ],
          BlockType.statusRow => [
              _Field(label: tr('الاسم'), value: b.text, onChanged: (v) => b.text = v),
              _Field(label: tr('الرقم (مثل رقم السجل)'), value: b.text2, ltr: true, onChanged: (v) => b.text2 = v),
              _status(),
              const SizedBox(height: 10),
              _Field(label: tr('نص الحالة'), value: b.statusText, onChanged: (v) => b.statusText = v),
            ],
          BlockType.card => [
              _Field(label: tr('العنوان'), value: b.text, onChanged: (v) => b.text = v),
              _Field(
                label: tr('تفاصيل: سطر لكل بند بصيغة «البند: القيمة»'),
                value: _meta,
                multiline: true,
                onChanged: (v) => _meta = v,
              ),
              _status(),
              const SizedBox(height: 10),
              _Field(label: tr('نص الحالة (اتركه فارغًا لإخفائها)'), value: b.statusText, onChanged: (v) => b.statusText = v),
            ],
          BlockType.item => [
              _Field(label: tr('الرمز (مثل رمز النشاط)'), value: b.code, ltr: true, onChanged: (v) => b.code = v),
              _Field(label: tr('النص'), value: b.text, multiline: true, minLines: 2, onChanged: (v) => b.text = v),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('يبقى مع الكتلة التالية في الصفحة نفسها')),
                value: b.keep,
                onChanged: (v) => setState(() => b.keep = v),
              ),
            ],
          BlockType.table => [
              _Field(label: tr('عناوين الأعمدة، مفصولة بـ |'), value: _cols, onChanged: (v) => _cols = v),
              _Field(
                label: tr('صف في كل سطر، والخلايا مفصولة بـ | (واكتب // لسطر ثانٍ داخل الخلية)'),
                value: _rows,
                multiline: true,
                minLines: 8,
                onChanged: (v) => _rows = v,
              ),
            ],
          BlockType.basis => [
              _Field(label: tr('العنوان'), value: b.text, onChanged: (v) => b.text = v),
              _Field(label: tr('النص'), value: b.text2, multiline: true, onChanged: (v) => b.text2 = v),
            ],
        },
      ],
    );
  }
}

/// تعديل بند في العقد باللغتين
class _ArticleSheet extends StatefulWidget {
  const _ArticleSheet({required this.article});
  final ContractArticle article;

  @override
  State<_ArticleSheet> createState() => _ArticleSheetState();
}

class _ArticleSheetState extends State<_ArticleSheet> {
  late final ContractArticle a = ContractArticle.fromJson(widget.article.toJson());

  @override
  Widget build(BuildContext context) {
    return SheetBody(
      title: tr('البند'),
      submitLabel: tr('تم'),
      onSubmit: () => Navigator.pop(context, a),
      children: [
        _BiField(
          labelAr: tr('العنوان بالعربي'),
          labelEn: tr('العنوان بالإنجليزي'),
          ar: a.titleAr,
          en: a.titleEn,
          onAr: (v) => a.titleAr = v,
          onEn: (v) => a.titleEn = v,
        ),
        _BiField(
          labelAr: tr('النص بالعربي'),
          labelEn: tr('النص بالإنجليزي'),
          ar: a.bodyAr,
          en: a.bodyEn,
          multiline: true,
          minLines: 5,
          onAr: (v) => a.bodyAr = v,
          onEn: (v) => a.bodyEn = v,
        ),
      ],
    );
  }
}

/// حقلان عربي وإنجليزي: ما يُكتب بالعربي يُترجم تلقائيًا إلى الحقل الإنجليزي
/// بعد توقف الكتابة لحظة. إذا عدّل المستخدم الإنجليزي بنفسه تتوقف الترجمة التلقائية
/// لهذا الحقل حتى يضغط زر الترجمة.
class _BiField extends StatefulWidget {
  const _BiField({
    required this.labelAr,
    required this.labelEn,
    required this.ar,
    required this.en,
    required this.onAr,
    required this.onEn,
    this.multiline = false,
    this.minLines = 3,
  });
  final String labelAr;
  final String labelEn;
  final String ar;
  final String en;
  final ValueChanged<String> onAr;
  final ValueChanged<String> onEn;
  final bool multiline;
  final int minLines;

  @override
  State<_BiField> createState() => _BiFieldState();
}

class _BiFieldState extends State<_BiField> {
  late final TextEditingController _ar = TextEditingController(text: widget.ar);
  late final TextEditingController _en = TextEditingController(text: widget.en);
  Timer? _debounce;
  bool _auto = true; // يتوقف عند تعديل الإنجليزي يدويًا
  bool _busy = false;
  bool _failed = false;
  int _seq = 0;

  @override
  void didUpdateWidget(covariant _BiField old) {
    super.didUpdateWidget(old);
    if (widget.ar != _ar.text && widget.ar != old.ar) {
      _ar.text = widget.ar;
      _schedule(immediate: true);
    }
    if (widget.en != _en.text && widget.en != old.en) _en.text = widget.en;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ar.dispose();
    _en.dispose();
    super.dispose();
  }

  void _onArChanged(String v) {
    widget.onAr(v);
    if (_auto) _schedule();
  }

  void _onEnChanged(String v) {
    widget.onEn(v);
    _seq++; // تُهمل أي ترجمة جارية
    setState(() {
      _auto = v.trim().isEmpty; // الحقل الفارغ يعود للترجمة التلقائية
      _busy = false;
      _failed = false;
    });
  }

  void _schedule({bool immediate = false}) {
    _debounce?.cancel();
    if (!_auto) return;
    final text = _ar.text.trim();
    if (text.isEmpty) {
      _seq++;
      if (_en.text.isNotEmpty) {
        _en.text = '';
        widget.onEn('');
      }
      if (_busy || _failed) setState(() => _busy = _failed = false);
      return;
    }
    _debounce = Timer(Duration(milliseconds: immediate ? 50 : 1200), _translate);
  }

  Future<void> _translate() async {
    final text = _ar.text.trim();
    if (text.isEmpty) return;
    final seq = ++_seq;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final res = await LegalTranslate.toEnglish(text);
    if (!mounted || seq != _seq) return;
    setState(() {
      _busy = false;
      _failed = res == null;
    });
    if (res == null || _ar.text.trim() != text) return;
    _en.text = res;
    widget.onEn(res);
  }

  void _translateNow() {
    _debounce?.cancel();
    setState(() => _auto = true);
    _translate();
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.multiline ? widget.minLines : 1;
    final maxLines = widget.multiline ? 14 : 1;
    String? helper;
    if (_busy) {
      helper = tr('جارٍ الترجمة…');
    } else if (_failed) {
      helper = tr('تعذّرت الترجمة، اضغط زر الترجمة للمحاولة مجددًا');
    } else if (!_auto) {
      helper = tr('عُدّل يدويًا، اضغط زر الترجمة لتحديثه من العربي');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _ar,
          minLines: lines,
          maxLines: maxLines,
          decoration: InputDecoration(labelText: widget.labelAr, alignLabelWithHint: widget.multiline),
          onChanged: _onArChanged,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _en,
          minLines: lines,
          maxLines: maxLines,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: widget.labelEn,
            alignLabelWithHint: widget.multiline,
            helperText: helper,
            helperMaxLines: 2,
            suffixIcon: _busy
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(
                    tooltip: tr('ترجمة من العربي'),
                    icon: const Icon(Icons.translate),
                    onPressed: _ar.text.trim().isEmpty ? null : _translateNow,
                  ),
          ),
          onChanged: _onEnChanged,
        ),
      ),
    ]);
  }
}

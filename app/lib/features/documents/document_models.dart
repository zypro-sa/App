// المستندات: تقارير ودراسات وخطابات وعقود بقالب Zypro المعتمد.
import '../../core/i18n.dart';
import '../../core/company_info.dart';

enum DocKind {
  report('report', 'تقرير', 'RPT'),
  study('study', 'دراسة', 'STD'),
  letter('letter', 'خطاب', 'LTR'),
  contract('contract', 'عقد', 'CTR');

  const DocKind(this.db, this.labelAr, this.prefix);
  final String db;
  final String labelAr;
  final String prefix;
  String get label => tr(labelAr);
  bool get isReport => this == report || this == study;
  static DocKind from(String? v) => values.firstWhere((e) => e.db == v, orElse: () => report);
}

enum DocStatus {
  draft('draft', 'مسودة'),
  issued('issued', 'صادر'),
  signed('signed', 'موقّع'),
  cancelled('cancelled', 'ملغى');

  const DocStatus(this.db, this.labelAr);
  final String db;
  final String labelAr;
  String get label => tr(labelAr);
  static DocStatus from(String? v) => values.firstWhere((e) => e.db == v, orElse: () => draft);
}

/// لغة المستند: عربي أو إنجليزي، والعقود بلغتين.
String docLangLabel(String lang) => switch (lang) {
      'en' => tr('إنجليزي'),
      'bi' => tr('عربي وإنجليزي'),
      _ => tr('عربي'),
    };

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<dynamic> _list(Object? v) => v is List ? v : const [];
String _s(Object? v) => v == null ? '' : '$v';

// ---------------------------------------------------------------------
// التقرير والدراسة: غلاف ثم كتل محتوى
// ---------------------------------------------------------------------

/// أنواع كتل المحتوى في التقرير.
enum BlockType {
  h2('h2', 'عنوان قسم'),
  p('p', 'فقرة'),
  bullets('bullets', 'قائمة نقاط'),
  checks('checks', 'قائمة منجزة ✓'),
  subLabel('label', 'عنوان فرعي'),
  statusRow('status_row', 'سطر نتيجة'),
  card('card', 'بطاقة'),
  item('item', 'بند برمز'),
  note('note', 'سبب أو ملاحظة'),
  table('table', 'جدول'),
  basis('basis', 'أساس التقرير');

  const BlockType(this.db, this.labelAr);
  final String db;
  final String labelAr;
  String get label => tr(labelAr);
  static BlockType from(String? v) => values.firstWhere((e) => e.db == v, orElse: () => p);
}

/// عنصر قائمة، وقد تكون له نقاط فرعية.
class ListEntry {
  ListEntry(this.text, [List<String>? sub]) : sub = sub ?? [];
  String text;
  List<String> sub;

  /// من نص: كل سطر نقطة، والسطر الذي يبدأ بـ «-» نقطة فرعية للتي قبله.
  static List<ListEntry> parse(String s) {
    final out = <ListEntry>[];
    for (final raw in s.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) continue;
      final t = line.trimLeft();
      if ((t.startsWith('- ') || t.startsWith('– ')) && out.isNotEmpty) {
        out.last.sub.add(t.substring(2).trim());
      } else {
        out.add(ListEntry(t));
      }
    }
    return out;
  }

  static String format(List<ListEntry> items) =>
      [for (final e in items) ...[e.text, for (final s in e.sub) '- $s']].join('\n');

  factory ListEntry.fromJson(Object? v) {
    if (v is Map) return ListEntry(_s(v['text']), [for (final x in _list(v['sub'])) _s(x)]);
    return ListEntry(_s(v));
  }
  Object toJson() => sub.isEmpty ? text : {'text': text, 'sub': sub};
}

class DocBlock {
  DocBlock(this.type, {
    this.text = '',
    this.text2 = '',
    this.code = '',
    this.status = 'ok',
    this.statusText = '',
    this.red = false,
    this.keep = false,
    List<ListEntry>? items,
    List<List<String>>? meta,
    List<String>? columns,
    List<List<String>>? rows,
    List<double>? widths,
  })  : items = items ?? [],
        meta = meta ?? [],
        columns = columns ?? [],
        rows = rows ?? [],
        widths = widths ?? [];

  BlockType type;
  String text; // النص، أو الاسم في سطر النتيجة، أو العنوان في البطاقة، أو التسمية في «أساس التقرير»
  String text2; // المرجع في سطر النتيجة، أو نص «أساس التقرير»
  String code; // رمز البند
  String status; // ok | no | info
  String statusText;
  bool red; // عنوان فرعي أحمر
  bool keep; // يبقى مع الكتلة التالية في الصفحة نفسها
  List<ListEntry> items;
  List<List<String>> meta; // [[المفتاح، القيمة]]
  List<String> columns; // عناوين أعمدة الجدول
  List<List<String>> rows; // صفوف الجدول (سطر جديد داخل الخلية = سطر ثانٍ أصغر)
  List<double> widths; // نسب عرض الأعمدة (اختياري)

  factory DocBlock.fromJson(Map<String, dynamic> m) {
    final t = BlockType.from(m['type'] as String?);
    return switch (t) {
      BlockType.statusRow => DocBlock(t,
          text: _s(m['name']), text2: _s(m['ref']), status: _s(m['status']).isEmpty ? 'ok' : _s(m['status']),
          statusText: _s(m['status_text'])),
      BlockType.card => DocBlock(t,
          text: _s(m['title']),
          status: _s(m['status']),
          statusText: _s(m['status_text']),
          meta: [for (final kv in _list(m['meta'])) if (kv is List && kv.length >= 2) [_s(kv[0]), _s(kv[1])]]),
      BlockType.item => DocBlock(t, code: _s(m['code']), text: _s(m['text']), keep: m['keep'] == true),
      BlockType.subLabel => DocBlock(t, text: _s(m['text']), red: m['tone'] == 'red'),
      BlockType.bullets || BlockType.checks =>
        DocBlock(t, items: [for (final x in _list(m['items'])) ListEntry.fromJson(x)]),
      BlockType.basis => DocBlock(t, text: _s(m['label']), text2: _s(m['text'])),
      BlockType.table => DocBlock(t,
          columns: [for (final c in _list(m['columns'])) _s(c)],
          rows: [for (final r in _list(m['rows'])) if (r is List) [for (final c in r) _s(c)]],
          widths: [for (final w in _list(m['widths'])) if (w is num) w.toDouble()]),
      _ => DocBlock(t, text: _s(m['text'])),
    };
  }

  Map<String, dynamic> toJson() => {
        'type': type.db,
        ...switch (type) {
          BlockType.statusRow => {'name': text, 'ref': text2, 'status': status, 'status_text': statusText},
          BlockType.card => {
              'title': text,
              if (status.isNotEmpty) 'status': status,
              if (statusText.isNotEmpty) 'status_text': statusText,
              'meta': meta,
            },
          BlockType.item => {if (code.isNotEmpty) 'code': code, 'text': text, if (keep) 'keep': true},
          BlockType.subLabel => {'text': text, if (red) 'tone': 'red'},
          BlockType.bullets || BlockType.checks => {'items': [for (final e in items) e.toJson()]},
          BlockType.basis => {'label': text, 'text': text2},
          BlockType.table => {'columns': columns, 'rows': rows, if (widths.isNotEmpty) 'widths': widths},
          _ => {'text': text},
        },
      };

  /// ما يظهر في قائمة التحرير
  String get preview => switch (type) {
        BlockType.bullets || BlockType.checks => items.map((e) => e.text).join(' · '),
        BlockType.item => code.isEmpty ? text : '$code  $text',
        BlockType.statusRow => '$text · $text2 · $statusText',
        BlockType.basis => '$text $text2',
        BlockType.table => '${columns.join(' | ')} · ${rows.length}',
        _ => text,
      };
}

class KpiTile {
  KpiTile(this.value, this.label, [this.tone = '']);
  String value;
  String label;
  String tone; // good | bad | ''
}

class ReportContent {
  ReportContent({
    this.kicker = '',
    this.subtitle = '',
    this.preparedFor = '',
    this.clientLogo = '',
    this.logoOnDark = true,
    List<List<String>>? coverInfo,
    List<KpiTile>? kpis,
    List<DocBlock>? blocks,
  })  : coverInfo = coverInfo ?? [],
        kpis = kpis ?? [],
        blocks = blocks ?? [];

  String kicker;
  String subtitle;
  String preparedFor;
  String clientLogo; // صورة شعار العميل (base64)
  bool logoOnDark; // الشعار مصمم للخلفيات الداكنة فيوضع في بطاقة كحلية
  List<List<String>> coverInfo;
  List<KpiTile> kpis;
  List<DocBlock> blocks;

  factory ReportContent.fromJson(Map<String, dynamic> m) {
    final pf = _map(m['prepared_for']);
    return ReportContent(
      kicker: _s(m['kicker']),
      subtitle: _s(m['subtitle']),
      preparedFor: _s(pf['name']),
      clientLogo: _s(pf['logo']),
      logoOnDark: pf['logo_on_dark'] != false,
      coverInfo: [for (final kv in _list(m['cover_info'])) if (kv is List && kv.length >= 2) [_s(kv[0]), _s(kv[1])]],
      kpis: [
        for (final k in _list(m['kpis']))
          if (k is Map) KpiTile(_s(k['value']), _s(k['label']), _s(k['tone'])),
      ],
      blocks: [for (final b in _list(m['blocks'])) if (b is Map) DocBlock.fromJson(Map<String, dynamic>.from(b))],
    );
  }

  Map<String, dynamic> toJson() => {
        'kicker': kicker,
        'subtitle': subtitle,
        'prepared_for': {
          'name': preparedFor,
          if (clientLogo.isNotEmpty) 'logo': clientLogo,
          'logo_on_dark': logoOnDark,
        },
        'cover_info': coverInfo,
        'kpis': [
          for (final k in kpis) {'value': k.value, 'label': k.label, if (k.tone.isNotEmpty) 'tone': k.tone},
        ],
        'blocks': [for (final b in blocks) b.toJson()],
      };

  /// محتوى جديد بأقسام القالب المعتمد
  factory ReportContent.starter(bool en, DocKind kind) => ReportContent(
        kicker: kind == DocKind.study
            ? (en ? 'STUDY' : 'دراسة')
            : (en ? 'ADVISORY REPORT' : 'تقرير استشاري'),
        coverInfo: [
          [en ? 'Prepared by' : 'إعداد', en ? 'Zypro Business Services & Solutions Company' : 'شركة زدايبروا لخدمات وحلول الأعمال'],
        ],
        blocks: [
          DocBlock(BlockType.h2, text: en ? 'Introduction' : 'مقدمة'),
          DocBlock(BlockType.p),
          DocBlock(BlockType.basis,
              text: en ? 'Basis of this report:' : 'أساس التقرير:',
              text2: en
                  ? 'This report was prepared based on the information and official requirements available as of its date of preparation.'
                  : 'أُعدّ هذا التقرير بناءً على المعلومات والاشتراطات الرسمية المعتمدة بتاريخ إعداده.'),
        ],
      );
}

// ---------------------------------------------------------------------
// الخطاب
// ---------------------------------------------------------------------

class LetterContent {
  LetterContent({
    this.to = '',
    this.honorific = '',
    this.greeting = '',
    this.body = '',
    this.closing = '',
    this.signerTitle = '',
    this.signerName = '',
    List<String>? attachments,
  }) : attachments = attachments ?? [];

  String to; // المرسَل إليه
  String honorific; // «المحترمين»
  String greeting;
  String body; // فقرات يفصلها سطر فارغ
  String closing;
  String signerTitle;
  String signerName;
  List<String> attachments;

  factory LetterContent.fromJson(Map<String, dynamic> m) => LetterContent(
        to: _s(m['to']),
        honorific: _s(m['honorific']),
        greeting: _s(m['greeting']),
        body: _s(m['body']),
        closing: _s(m['closing']),
        signerTitle: _s(m['signer_title']),
        signerName: _s(m['signer_name']),
        attachments: [for (final a in _list(m['attachments'])) _s(a)],
      );

  Map<String, dynamic> toJson() => {
        'to': to,
        'honorific': honorific,
        'greeting': greeting,
        'body': body,
        'closing': closing,
        'signer_title': signerTitle,
        'signer_name': signerName,
        'attachments': attachments.where((a) => a.trim().isNotEmpty).toList(),
      };

  factory LetterContent.starter(bool en) => LetterContent(
        honorific: en ? '' : 'المحترمين',
        greeting: en ? 'Dear Sirs,' : 'السلام عليكم ورحمة الله وبركاته،',
        closing: en ? 'Yours sincerely,' : 'وتفضلوا بقبول فائق الاحترام والتقدير،',
      );
}

// ---------------------------------------------------------------------
// العقد (بلغتين)
// ---------------------------------------------------------------------

class ContractParty {
  ContractParty({
    this.nameAr = '',
    this.nameEn = '',
    this.cr = '',
    this.cityAr = '',
    this.cityEn = '',
    this.repNameAr = '',
    this.repNameEn = '',
    this.repTitleAr = '',
    this.repTitleEn = '',
    this.repId = '',
    this.repMobile = '',
    this.repEmail = '',
  });

  String nameAr, nameEn, cr, cityAr, cityEn, repNameAr, repNameEn, repTitleAr, repTitleEn, repId, repMobile, repEmail;

  factory ContractParty.fromJson(Map<String, dynamic> m) => ContractParty(
        nameAr: _s(m['name_ar']),
        nameEn: _s(m['name_en']),
        cr: _s(m['cr']),
        cityAr: _s(m['city_ar']),
        cityEn: _s(m['city_en']),
        repNameAr: _s(m['rep_name_ar']),
        repNameEn: _s(m['rep_name_en']),
        repTitleAr: _s(m['rep_title_ar']),
        repTitleEn: _s(m['rep_title_en']),
        repId: _s(m['rep_id']),
        repMobile: _s(m['rep_mobile']),
        repEmail: _s(m['rep_email']),
      );

  Map<String, dynamic> toJson() => {
        'name_ar': nameAr,
        'name_en': nameEn,
        'cr': cr,
        'city_ar': cityAr,
        'city_en': cityEn,
        'rep_name_ar': repNameAr,
        'rep_name_en': repNameEn,
        'rep_title_ar': repTitleAr,
        'rep_title_en': repTitleEn,
        'rep_id': repId,
        'rep_mobile': repMobile,
        'rep_email': repEmail,
      };

  static ContractParty zypro() => ContractParty(
        nameAr: CompanyInfo.nameAr,
        nameEn: CompanyInfo.nameEn,
        cr: CompanyInfo.cr,
        cityAr: CompanyInfo.cityShortAr,
        cityEn: CompanyInfo.cityShortEn,
      );
}

class ContractArticle {
  ContractArticle({this.titleAr = '', this.titleEn = '', this.bodyAr = '', this.bodyEn = ''});
  String titleAr, titleEn, bodyAr, bodyEn;

  factory ContractArticle.fromJson(Map<String, dynamic> m) => ContractArticle(
        titleAr: _s(m['title_ar']),
        titleEn: _s(m['title_en']),
        bodyAr: _s(m['body_ar']),
        bodyEn: _s(m['body_en']),
      );

  Map<String, dynamic> toJson() => {'title_ar': titleAr, 'title_en': titleEn, 'body_ar': bodyAr, 'body_en': bodyEn};
}

class ContractContent {
  ContractContent({
    this.titleAr = '',
    this.titleEn = '',
    ContractParty? first,
    ContractParty? second,
    List<ContractArticle>? articles,
  })  : first = first ?? ContractParty.zypro(),
        second = second ?? ContractParty(),
        articles = articles ?? [];

  String titleAr;
  String titleEn;
  ContractParty first;
  ContractParty second;
  List<ContractArticle> articles;

  factory ContractContent.fromJson(Map<String, dynamic> m) => ContractContent(
        titleAr: _s(m['title_ar']),
        titleEn: _s(m['title_en']),
        first: ContractParty.fromJson(_map(m['first'])),
        second: ContractParty.fromJson(_map(m['second'])),
        articles: [for (final a in _list(m['articles'])) if (a is Map) ContractArticle.fromJson(Map<String, dynamic>.from(a))],
      );

  Map<String, dynamic> toJson() => {
        'title_ar': titleAr,
        'title_en': titleEn,
        'first': first.toJson(),
        'second': second.toJson(),
        'articles': [for (final a in articles) a.toJson()],
      };

  /// بنود القالب المعتمد (عقد خدمات الأعمال)، والحقول المتغيرة بين أقواس مربعة
  factory ContractContent.starter() => ContractContent(
        titleAr: 'عقد اتفاقية خدمات أعمال',
        titleEn: 'Business Services Agreement',
        articles: [
          ContractArticle(
            titleAr: 'البند الأول: موضوع العقد',
            titleEn: 'Article 1: Scope of Services',
            bodyAr: 'يقدم مزود الخدمة للعميل الخدمات التالية طوال مدة العقد:\n- [الخدمة الأولى]\n- [الخدمة الثانية]',
            bodyEn: 'The Service Provider shall provide the Client with the following services throughout the term of this Agreement:\n- [Service 1]\n- [Service 2]',
          ),
          ContractArticle(
            titleAr: 'البند الثاني: نطاق التنفيذ',
            titleEn: 'Article 2: Scope of Implementation',
            bodyAr: 'تُقدَّم الخدمات في مقر العميل وفروعه داخل المملكة العربية السعودية، وعدد الفروع المشمولة [عدد] فروع، وعدد الموظفين المشمولين [عدد] موظفًا.',
            bodyEn: "Services shall be delivered at the Client's headquarters and branches within the Kingdom of Saudi Arabia, covering [number] branches and [number] employees.",
          ),
          ContractArticle(
            titleAr: 'البند الثالث: مدة العقد',
            titleEn: 'Article 3: Term',
            bodyAr: 'مدة العقد [سنة واحدة] تبدأ من [تاريخ البداية] وتنتهي في [تاريخ النهاية]، ويُجدد باتفاق كتابي بين الطرفين قبل (30) يومًا على الأقل من تاريخ انتهائه.',
            bodyEn: 'This Agreement is valid for [one year], from [start date] to [end date], and may be renewed by written agreement of both parties at least thirty (30) days before its expiry.',
          ),
          ContractArticle(
            titleAr: 'البند الرابع: المقابل المالي',
            titleEn: 'Article 4: Financial Terms',
            bodyAr: 'قيمة العقد [المبلغ] ريال سعودي شاملة ضريبة القيمة المضافة، تُسدد على دفعات [شهرية] بقيمة [المبلغ] ريال. ولا تشمل القيمة الرسوم الحكومية، ويتحمل العميل سدادها مباشرة للجهات المعنية.',
            bodyEn: 'The contract value is SAR [amount], inclusive of VAT, payable in [monthly] installments of SAR [amount]. The value excludes government fees, which the Client shall pay directly to the relevant authorities.',
          ),
          ContractArticle(
            titleAr: 'البند الخامس: التزامات مزود الخدمة',
            titleEn: 'Article 5: Obligations of the Service Provider',
            bodyAr: '- تنفيذ الخدمات المتفق عليها بكفاءة واحترافية.\n- الالتزام بمواعيد التقارير والفحوص الدورية.\n- الحفاظ على سرية بيانات العميل وموظفيه.\n- إبلاغ العميل بأي تحديثات نظامية تتعلق بأنشطته.',
            bodyEn: "- Deliver the agreed services efficiently and professionally.\n- Adhere to the schedule of reports and periodic audits.\n- Maintain the confidentiality of the Client's and its employees' data.\n- Inform the Client of any regulatory updates relevant to its activities.",
          ),
          ContractArticle(
            titleAr: 'البند السادس: التزامات العميل',
            titleEn: 'Article 6: Obligations of the Client',
            bodyAr: '- توفير المستندات والمعلومات اللازمة في الوقت المحدد.\n- سداد الدفعات في مواعيدها.\n- تمكين مزود الخدمة من الزيارات الميدانية.\n- سداد الرسوم الحكومية دون تأخير، ويتحمل العميل ما ينتج عن التأخير.',
            bodyEn: "- Provide the required documents and information on time.\n- Pay all installments on their due dates.\n- Facilitate the Service Provider's field visits.\n- Pay government fees without delay; the Client bears any consequences of delay.",
          ),
          ContractArticle(
            titleAr: 'البند السابع: السرية',
            titleEn: 'Article 7: Confidentiality',
            bodyAr: 'يتعهد الطرفان بالحفاظ على سرية المعلومات المتبادلة وعدم إفشائها لأي طرف ثالث، ويستمر هذا الالتزام بعد انتهاء العقد.',
            bodyEn: 'Both parties undertake to keep all exchanged information confidential and not to disclose it to any third party. This obligation survives the expiry of the Agreement.',
          ),
          ContractArticle(
            titleAr: 'البند الثامن: أحكام عامة',
            titleEn: 'Article 8: General Provisions',
            bodyAr: 'يخضع هذا العقد لأنظمة المملكة العربية السعودية، وحُرر من نسختين أصليتين بيد كل طرف نسخة للعمل بموجبها. وفي حال الاختلاف بين النصين العربي والإنجليزي يُعتمد النص العربي.',
            bodyEn: 'This Agreement is governed by the laws of the Kingdom of Saudi Arabia and is executed in two original copies, one for each party. In case of any discrepancy between the Arabic and English texts, the Arabic text shall prevail.',
          ),
        ],
      );
}

// ---------------------------------------------------------------------
// المستند
// ---------------------------------------------------------------------

class SignedFile {
  SignedFile(this.path, this.name, this.mime);
  final String path;
  final String name;
  final String mime;
  factory SignedFile.fromJson(Map<String, dynamic> m) => SignedFile(_s(m['path']), _s(m['name']), _s(m['mime']));
  Map<String, dynamic> toJson() => {'path': path, 'name': name, 'mime': mime};
}

class Doc {
  Doc({
    this.id,
    required this.kind,
    this.lang = 'ar',
    this.title = '',
    this.subject = '',
    this.clientId,
    this.clientName,
    this.requestId,
    this.requestLabel,
    DateTime? docDate,
    Map<String, dynamic>? content,
    this.status = DocStatus.draft,
    this.ref,
    this.revision = 0,
    this.parentId,
    this.contractStart,
    this.contractEnd,
    this.contractValue,
    this.renewalNoticeDays = 30,
    this.renewalNotice = true,
    List<SignedFile>? signedFiles,
    this.issuedAt,
    this.createdBy,
    this.updatedAt,
    this.signerId,
    this.signerName,
    this.signerTitle,
    this.signerNameEn,
    this.signerTitleEn,
    this.issuedBy,
    this.signerSignature,
    this.stampPath,
  })  : docDate = docDate ?? DateTime.now(),
        content = content ?? {},
        signedFiles = signedFiles ?? [];

  String? id;
  DocKind kind;
  String lang; // ar | en | bi
  String title;
  String subject;
  String? clientId;
  String? clientName;
  String? requestId;
  String? requestLabel;
  DateTime docDate;
  Map<String, dynamic> content;
  DocStatus status;
  String? ref;
  int revision;
  String? parentId;
  DateTime? contractStart;
  DateTime? contractEnd;
  num? contractValue;
  int renewalNoticeDays;
  bool renewalNotice; // تنبيه التجديد مفعّل؟
  List<SignedFile> signedFiles;
  DateTime? issuedAt;
  String? createdBy;
  DateTime? updatedAt;
  /// العقد: ممثل الطرف الأول المحدد وقت الإعداد (هو من يحفظه بالتوقيع)
  String? signerId;
  /// من حفظ بالتوقيع وصفته الوظيفية وقت التوقيع (ثابتة)
  String? signerName;
  String? signerTitle;
  String? signerNameEn;
  String? signerTitleEn;
  String? issuedBy;
  /// صورة توقيع الموقّع والختم المثبتان لحظة الحفظ بالتوقيع (bucket: signatures)
  String? signerSignature;
  String? stampPath;

  /// اسم وصفة الموقّع بلغة المستند
  String? signerNameFor(bool en) => en ? (_nz(signerNameEn) ?? _nz(signerName)) : _nz(signerName);
  String? signerTitleFor(bool en) => en ? (_nz(signerTitleEn) ?? _nz(signerTitle)) : _nz(signerTitle);
  static String? _nz(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

  bool get isDraft => status == DocStatus.draft;
  bool get en => lang == 'en';

  String get displayTitle {
    final t = title.trim().isNotEmpty ? title.trim() : subject.trim();
    return t.isNotEmpty ? t : tr('{0} بدون عنوان', [kind.label]);
  }

  /// الرقم المرجعي، أو «مسودة» قبل الإصدار
  String get refLabel => ref ?? tr('مسودة');

  ReportContent get report => ReportContent.fromJson(content);
  LetterContent get letter => LetterContent.fromJson(content);
  ContractContent get contract => ContractContent.fromJson(content);

  static DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

  factory Doc.fromMap(Map<String, dynamic> m) {
    final client = m['clients'];
    final req = m['requests'];
    return Doc(
      id: m['id'] as String,
      kind: DocKind.from(m['kind'] as String?),
      lang: (m['lang'] ?? 'ar') as String,
      title: _s(m['title']),
      subject: _s(m['subject']),
      clientId: m['client_id'] as String?,
      clientName: client is Map ? client['name'] as String? : null,
      requestId: m['request_id'] as String?,
      requestLabel: req is Map ? '#${req['number']} · ${req['title']}' : null,
      docDate: _date(m['doc_date']),
      content: _map(m['content']),
      status: DocStatus.from(m['status'] as String?),
      ref: m['ref'] as String?,
      revision: (m['revision'] ?? 0) as int,
      parentId: m['parent_id'] as String?,
      contractStart: _date(m['contract_start']),
      contractEnd: _date(m['contract_end']),
      contractValue: m['contract_value'] is num ? m['contract_value'] as num : num.tryParse('${m['contract_value']}'),
      renewalNoticeDays: (m['renewal_notice_days'] ?? 30) as int,
      renewalNotice: m['renewal_notice'] != false,
      signedFiles: [
        for (final f in _list(m['signed_files']))
          if (f is Map) SignedFile.fromJson(Map<String, dynamic>.from(f)),
      ],
      issuedAt: _date(m['issued_at'])?.toLocal(),
      createdBy: m['created_by'] as String?,
      updatedAt: _date(m['updated_at'])?.toLocal(),
      signerId: m['signer_id'] as String?,
      signerName: m['signer_name'] as String?,
      signerTitle: m['signer_title'] as String?,
      signerNameEn: m['signer_name_en'] as String?,
      signerTitleEn: m['signer_title_en'] as String?,
      issuedBy: m['issued_by'] as String?,
      signerSignature: m['signer_signature'] as String?,
      stampPath: m['stamp_path'] as String?,
    );
  }

  static String? _d(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// الحقول القابلة للتعديل في المسودة
  Map<String, dynamic> toRow() => {
        'kind': kind.db,
        'lang': lang,
        'title': title.trim(),
        'subject': subject.trim(),
        'client_id': clientId,
        'request_id': requestId,
        'doc_date': _d(docDate),
        'content': content,
        'contract_start': _d(contractStart),
        'contract_end': _d(contractEnd),
        'contract_value': contractValue,
        'renewal_notice_days': renewalNoticeDays,
        'renewal_notice': renewalNotice,
        'signer_id': signerId,
      };
}

/// تأشيرة داخلية على المسودة (لا تُطبع في المستند)
class DocAnnotation {
  DocAnnotation({required this.id, required this.body, required this.createdAt, this.authorName, this.authorTitle});
  final String id;
  final String body;
  final DateTime createdAt;
  final String? authorName;
  final String? authorTitle;

  factory DocAnnotation.fromMap(Map<String, dynamic> m) {
    final a = m['author'];
    return DocAnnotation(
      id: m['id'] as String,
      body: _s(m['body']),
      createdAt: (DateTime.tryParse('${m['created_at']}') ?? DateTime.now()).toLocal(),
      authorName: a is Map ? a['name'] as String? : null,
      authorTitle: a is Map ? a['job_title'] as String? : null,
    );
  }
}

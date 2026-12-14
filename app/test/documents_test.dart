// المستندات: قراءة المحتوى وحفظه، وإنشاء ملفات PDF للأنواع الأربعة دون أخطاء.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:personal_assistant/features/calculator/calc_report.dart' show PdfFonts;
import 'package:personal_assistant/features/documents/document_models.dart';
import 'package:personal_assistant/features/documents/document_pdf.dart';

PdfFonts _fonts() {
  pw.Font font(String w) =>
      pw.Font.ttf(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync()));
  return PdfFonts(font('Regular'), font('Bold'),
      logo: pw.MemoryImage(File('assets/brand/zypro_letterhead.png').readAsBytesSync()));
}

Doc _fixture(String lang, {String name = 'expertise_office_licensing', String? ref}) {
  final m = jsonDecode(File('test/fixtures/${name}_$lang.json').readAsStringSync()) as Map<String, dynamic>;
  return Doc(
    id: 'x',
    kind: DocKind.from(m['kind'] as String),
    lang: m['lang'] as String,
    title: m['title'] as String,
    subject: m['subject'] as String,
    docDate: DateTime.parse(m['doc_date'] as String),
    content: Map<String, dynamic>.from(m['content'] as Map),
    status: DocStatus.issued,
    ref: ref ?? (lang == 'ar' ? 'RPT-2026-0001' : 'RPT-2026-0002'),
  );
}

void _dump(String name, Uint8List bytes) {
  final dir = Platform.environment['DOC_PDF_DUMP'];
  if (dir == null || dir.isEmpty) return;
  Directory(dir).createSync(recursive: true);
  File('$dir/$name').writeAsBytesSync(bytes);
}

void main() {
  test('القوائم: النقاط الفرعية تُقرأ وتُكتب', () {
    final items = ListEntry.parse('أولًا\n- فرعية 1\n- فرعية 2\nثانيًا');
    expect(items.length, 2);
    expect(items.first.sub, ['فرعية 1', 'فرعية 2']);
    expect(ListEntry.format(items), 'أولًا\n- فرعية 1\n- فرعية 2\nثانيًا');
  });

  test('محتوى التقرير يحفظ كما قُرئ', () {
    final d = _fixture('ar');
    final c = d.report;
    expect(c.blocks.length, greaterThan(100));
    expect(c.preparedFor, 'شركة تمرس');
    final again = ReportContent.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
    expect(jsonEncode(again.toJson()), jsonEncode(c.toJson()));
    final card = c.blocks.firstWhere((b) => b.type == BlockType.card);
    expect(card.meta.first.first, 'رقم السجل');
  });

  test('ملفات PDF للأنواع الأربعة', () async {
    final f = _fonts();
    for (final lang in ['ar', 'en']) {
      final bytes = await buildDocPdf(_fixture(lang), f);
      expect(bytes.length, greaterThan(20000));
      _dump('report-$lang.pdf', bytes);
    }

    // مستند بجدول (الأنشطة المختارة ومتطلبات ترخيص المكاتب)
    for (final lang in ['ar', 'en']) {
      final d = _fixture(lang, name: 'expertise_office_requirements', ref: lang == 'ar' ? 'RPT-2026-0003' : 'RPT-2026-0004');
      final t = d.report.blocks.firstWhere((b) => b.type == BlockType.table);
      expect(t.columns.length, 5);
      expect(t.rows.length, 10);
      expect(DocBlock.fromJson(t.toJson()).rows.first.length, 5);
      final bytes = await buildDocPdf(d, f);
      expect(bytes.length, greaterThan(20000));
      _dump('requirements-$lang.pdf', bytes);
    }

    for (final en in [false, true]) {
      final l = LetterContent.starter(en)
        ..to = en ? 'Expertise Company' : 'شركة تمرس'
        ..body = en
            ? 'With reference to your request, we are pleased to enclose our report in Arabic and English.\n\nWe are ready to begin issuing the licenses upon your confirmation.'
            : 'إشارة إلى طلبكم، يسرنا أن نرفق لكم تقرير الدراسة بنسختيه العربية والإنجليزية.\n\nونحن على استعداد للبدء في استخراج الرخص فور تأكيدكم.'
        ..signerTitle = en ? 'General Manager' : 'المدير العام'
        ..signerName = en ? '[Name]' : '[الاسم]'
        ..attachments = ['RPT-2026-0001', 'RPT-2026-0002'];
      final d = Doc(
        kind: DocKind.letter,
        lang: en ? 'en' : 'ar',
        subject: en ? 'Submission of the Office Licensing Feasibility Report' : 'تسليم تقرير إمكانية ترخيص المكاتب للسجلات التجارية',
        docDate: DateTime(2026, 12, 12),
        content: l.toJson(),
        status: DocStatus.issued,
        ref: 'LTR-2026-0001',
      );
      final bytes = await buildDocPdf(d, f);
      expect(bytes.length, greaterThan(10000));
      _dump('letter-${en ? 'en' : 'ar'}.pdf', bytes);
    }

    final contract = Doc(
      kind: DocKind.contract,
      lang: 'bi',
      docDate: DateTime(2026, 12, 12),
      content: ContractContent.starter().toJson(),
    );
    final bytes = await buildDocPdf(contract, f);
    expect(bytes.length, greaterThan(10000));
    _dump('contract.pdf', bytes);

    // أرقام بصيغ مختلفة داخل النص العربي
    final cc = ContractContent.starter();
    cc.articles.insert(
        0,
        ContractArticle(
          titleAr: 'البند الأول: أرقام',
          titleEn: 'Article 1: Numbers',
          bodyAr: '- رقم العقد: 12345678901.\n- مساحة الموقع: 20,000 متر مربع.\n- الطاقة الاستيعابية: (1,600) فرد.\n'
              'قيمة العقد: (150,000) ريال غير شاملة الضريبة (15%)، والإجمالي (172,500) ريال.\n'
              'رقم الآيبان: SA0000000000000000000000\nمدة الإنجاز (25) يوم عمل.',
          bodyEn: '- Contract No.: 12345678901.\n- Area: 20,000 m2.\n- Capacity: (1,600) persons.',
        ));
    final b2 = await buildDocPdf(
        Doc(kind: DocKind.contract, lang: 'bi', docDate: DateTime(2026, 12, 14), content: cc.toJson()), f);
    _dump('contract-nums.pdf', b2);
  });
}

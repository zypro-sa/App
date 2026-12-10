// تقرير الدراسة: ملف PDF عربي يُنشأ داخل التطبيق ويُشارك أو يُحفظ أو يُطبع
// من نافذة المشاركة، دون مغادرة التطبيق (وثيقة المتطلبات، القسم 06).
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/i18n.dart';
import 'calc_text.dart';
import 'engine/rules.dart';

class ReportTable {
  const ReportTable(this.title, this.header, this.rows);
  final String title;
  final List<String> header;
  final List<List<String>> rows;
}

class CalcReport {
  const CalcReport({
    required this.title,
    required this.kindLabel,
    required this.headline,
    required this.governing,
    required this.tables,
    required this.checks,
    this.studyNumber,
    this.clientName,
    this.preparedBy,
    this.warnings = const [],
  });
  final String title;
  final String kindLabel;
  final String headline; // النتيجة الرئيسية
  final String governing; // القيد الحاكم
  final List<ReportTable> tables;
  final List<CalcCheck> checks;
  final String? studyNumber;
  final String? clientName;
  final String? preparedBy;
  final List<String> warnings;
}

class PdfFonts {
  const PdfFonts(this.regular, this.bold);
  final pw.Font regular;
  final pw.Font bold;
}

Future<PdfFonts>? _fonts;

/// خطوط التقرير (IBM Plex Sans Arabic) من أصول التطبيق، تُحمّل مرة واحدة.
Future<PdfFonts> loadPdfFonts() => _fonts ??= () async {
      final r = await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf');
      final b = await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf');
      return PdfFonts(pw.Font.ttf(r), pw.Font.ttf(b));
    }();

final _ink = PdfColor.fromHex('#34343F');
final _muted = PdfColor.fromHex('#5B5E6B');
final _line = PdfColor.fromHex('#E4E6EA');
final _soft = PdfColor.fromHex('#F5F6F7');
final _accent = PdfColor.fromHex('#18C894');
final _warnBg = PdfColor.fromHex('#FFF4D6');
final _warnFg = PdfColor.fromHex('#7A4F00');

String reportFileName(CalcReport r, {DateTime? now}) {
  final d = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp = '${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}';
  return 'Zypro-${r.studyNumber ?? stamp}.pdf';
}

/// خط Plex يمدّ ذيل الراء والزاي فوق المسافة التالية (يعتمد المتصفح على جدول GPOS
/// الذي لا تطبّقه حزمة pdf)، فتختفي المسافة. نضيف مسافة رفيعة بعد هذه الحروف.
final _tailBeforeSpace = RegExp('([\u0631\u0632\u0698\u0651\u0640]) ');
String pdfText(String s) => s.replaceAllMapped(_tailBeforeSpace, (m) => '${m[1]}\u2009 ');

/// ينشئ ملف PDF للتقرير.
Future<Uint8List> buildCalcPdf(CalcReport r, PdfFonts f, {DateTime? now}) async {
  final d = now ?? DateTime.now();
  final date = '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  final dir = L.isEn ? pw.TextDirection.ltr : pw.TextDirection.rtl;
  final small = pw.TextStyle(fontSize: 8.5, color: _muted);
  final body = pw.TextStyle(fontSize: 10, color: _ink);

  pw.Widget heading(String t) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 14, bottom: 6),
        padding: const pw.EdgeInsets.only(bottom: 3),
        decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _accent, width: 1.5))),
        child: pw.Text(pdfText(t), style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold, color: _ink)),
      );

  pw.Widget cell(String t, {bool header = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: pw.Text(pdfText(t),
            style: header
                ? pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _muted)
                : body),
      );

  pw.Widget table(List<String> header, List<List<String>> rows, {Map<int, pw.TableColumnWidth>? widths}) => pw.Table(
        border: pw.TableBorder.all(color: _line, width: 0.6),
        columnWidths: widths,
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
        children: [
          pw.TableRow(
            repeat: true,
            decoration: pw.BoxDecoration(color: _soft),
            children: [for (final h in header) cell(h, header: true)],
          ),
          for (final row in rows) pw.TableRow(children: [for (final c in row) cell(c)]),
        ],
      );

  final meta = [
    r.kindLabel,
    if (r.studyNumber != null) tr('رقم الدراسة {0}', [r.studyNumber]) else tr('دراسة غير محفوظة'),
    if (r.clientName != null && r.clientName!.isNotEmpty) tr('العميل: {0}', [r.clientName]),
    tr('التاريخ: {0}', [date]),
  ].join(' · ');

  final doc = pw.Document(title: r.title, author: r.preparedBy ?? 'Zypro', creator: 'Zypro');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 30),
    textDirection: dir,
    theme: pw.ThemeData.withFont(base: f.regular, bold: f.bold),
    footer: (ctx) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      child: pw.Row(children: [
        pw.Expanded(
          child: pw.Text(
            pdfText(            [
              if (r.preparedBy != null && r.preparedBy!.isNotEmpty) tr('أعدّ الدراسة: {0}', [r.preparedBy]),
              tr('النتائج ليست ترخيصًا أو اعتمادًا هندسيًا.'),
            ].join(' · ')),
            style: small,
          ),
        ),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: small),
      ]),
    ),
    build: (ctx) => [
      pw.Text(pdfText(r.title), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _ink)),
      pw.SizedBox(height: 3),
      pw.Text(pdfText(meta), style: small),
      pw.SizedBox(height: 10),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: pw.BoxDecoration(color: _ink, borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(pdfText(r.headline), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _accent)),
            if (r.governing.isNotEmpty)
              pw.Text(pdfText(r.governing), style: const pw.TextStyle(fontSize: 10.5, color: PdfColors.white)),
          ],
        ),
      ),
      for (final w in r.warnings)
        pw.Container(
          margin: const pw.EdgeInsets.only(top: 6),
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: pw.BoxDecoration(color: _warnBg, borderRadius: pw.BorderRadius.circular(5)),
          child: pw.Text(pdfText(w), style: pw.TextStyle(fontSize: 9.5, color: _warnFg)),
        ),
      // الجداول القصيرة لا تنقسم، فلا يبقى عنوانها وحده في آخر الصفحة
      for (final t in r.tables)
        if (t.rows.length <= 16)
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [heading(t.title), table(t.header, t.rows)])
        else ...[
          heading(t.title),
          table(t.header, t.rows),
        ],
      heading(tr('قائمة التحقق')),
      table(
        [tr('البند'), tr('الحالة'), tr('ملاحظة')],
        [for (final c in r.checks) [trCheck(c), tr(c.status.labelAr), trCheckDetail(c)]],
        widths: const {0: pw.FlexColumnWidth(3), 1: pw.FixedColumnWidth(62), 2: pw.FlexColumnWidth(3)},
      ),
    ],
  ));
  return doc.save();
}

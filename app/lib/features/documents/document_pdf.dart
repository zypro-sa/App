// ملفات PDF للمستندات بقالب Zypro المعتمد:
// ترويسة (اسم الشركة بلغة المستند والشعار في الجهة المقابلة، والعقد بلغتين)،
// تذييل (وسائل التواصل ثم شريط كحلي بالعنوان ورقم الصفحة)، بلا جداول.
import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../calculator/calc_report.dart' show PdfFonts, loadPdfFonts, pdfText;
import 'document_models.dart';
import 'sign_assets.dart';
import '../../core/company_info.dart';

export '../calculator/calc_report.dart' show PdfFonts, loadPdfFonts;

final _ink = PdfColor.fromHex('#1F2433');
final _muted = PdfColor.fromHex('#5A6275');
final _faint = PdfColor.fromHex('#6B7386');
final _line = PdfColor.fromHex('#E6E9EF');
final _border = PdfColor.fromHex('#DFE3EA');
final _soft = PdfColor.fromHex('#F4F6F9');
final _navy = PdfColor.fromHex('#2E3A59');
final _teal = PdfColor.fromHex('#42C0C0');
final _bandText = PdfColor.fromHex('#CFD6E4');
final _okFg = PdfColor.fromHex('#0D8A63');
final _okBg = PdfColor.fromHex('#E3F7F0');
final _noFg = PdfColor.fromHex('#B53A3A');
final _noBg = PdfColor.fromHex('#FDEAEA');
final _infoBg = PdfColor.fromHex('#EEF1F6');
final _codeBg = PdfColor.fromHex('#EEF1F6');
final _phBg = PdfColor.fromHex('#FFF4D6');
final _phFg = PdfColor.fromHex('#7A5A00');

const _side = 46.0; // هامش المحتوى الجانبي
const _band = 20.0; // ارتفاع الشريط الكحلي في التذييل

// بيانات الشركة من لوحة التحكم
(String, String, String) get _companyAr => (CompanyInfo.nameAr, 'سجل تجاري: ${CompanyInfo.cr}', CompanyInfo.cityAr);
(String, String, String) get _companyEn => (CompanyInfo.nameEn, 'C.R. ${CompanyInfo.cr}', CompanyInfo.cityEn);

const _monthsAr = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// التاريخ كما يُكتب في المستند: «12 ديسمبر 2026» أو «12 December 2026»
String docDateText(DateTime d, {required bool en}) => '${d.day} ${(en ? _monthsEn : _monthsAr)[d.month - 1]} ${d.year}';

String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// اسم ملف المستند: Zypro-RPT-2026-0001.pdf
String docFileName(Doc d) {
  final base = d.ref ?? '${d.kind.prefix}-DRAFT';
  return 'Zypro-$base.pdf';
}

/// صورتا التوقيع والختم المثبتتان على المستند الصادر
class SignMarks {
  const SignMarks({this.signature, this.stamp});
  final pw.ImageProvider? signature;
  final pw.ImageProvider? stamp;
  static const none = SignMarks();
}

/// ينشئ ملف PDF للمستند حسب نوعه.
Future<Uint8List> buildDocPdf(Doc d, PdfFonts f, [SignMarks m = SignMarks.none]) {
  switch (d.kind) {
    case DocKind.letter:
      return _letter(d, f, m);
    case DocKind.contract:
      return _contract(d, f, m);
    case DocKind.report:
    case DocKind.study:
      return _report(d, f, m);
  }
}

/// يحمّل الخطوط وصورتي التوقيع والختم (للمستند الصادر) ثم ينشئ الملف.
Future<Uint8List> renderDocPdf(Doc d) async {
  final fonts = loadPdfFonts();
  await CompanyInfo.load();
  SignMarks m = SignMarks.none;
  if (!d.isDraft) {
    final r = await Future.wait([SignAssets.load(d.signerSignature), SignAssets.load(d.stampPath)]);
    m = SignMarks(
      signature: r[0] == null ? null : pw.MemoryImage(r[0]!),
      stamp: r[1] == null ? null : pw.MemoryImage(r[1]!),
    );
  }
  final f = await fonts;
  try {
    return await buildDocPdf(d, f, m);
  } catch (_) {
    // صورة بصيغة لا يدعمها PDF (مثل webp): يُنشأ الملف بدونها
    if (identical(m, SignMarks.none)) rethrow;
    return buildDocPdf(d, f);
  }
}

/// التوقيع والختم متراكبان قليلًا (الختم بجانب التوقيع) كما في الخطابات الرسمية
pw.Widget _marksBlock(SignMarks m, {double width = 200, double sigH = 46, double stampSize = 78, bool rtl = true}) {
  if (m.signature == null && m.stamp == null) return pw.SizedBox(height: 22);
  return pw.SizedBox(
    width: width,
    height: m.stamp != null ? stampSize : sigH + 6,
    child: pw.Stack(alignment: pw.Alignment.center, children: [
      if (m.stamp != null)
        pw.Positioned(
          left: rtl ? 0 : null,
          right: rtl ? null : 0,
          top: 0,
          child: pw.Opacity(opacity: 0.92, child: pw.Image(m.stamp!, width: stampSize, height: stampSize, fit: pw.BoxFit.contain)),
        ),
      if (m.signature != null)
        pw.Center(child: pw.Image(m.signature!, height: sigH, width: width * 0.62, fit: pw.BoxFit.contain)),
    ]),
  );
}

// ---------------------------------------------------------------------
// الإطار المشترك
// ---------------------------------------------------------------------

pw.TextStyle _st(double size, {PdfColor? color, bool bold = false, double? lineSpacing}) => pw.TextStyle(
      fontSize: size,
      color: color ?? _ink,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      lineSpacing: lineSpacing,
    );

pw.Widget _t(String s, pw.TextStyle st, {pw.TextAlign? align, pw.TextDirection? dir, int? maxLines}) =>
    pw.Text(pdfText(s), style: st, textAlign: align, textDirection: dir, maxLines: maxLines);

/// المسافات بين الحروف العربية والأرقام اللاتينية تُعرض صحيحة في السطر نفسه
pw.Widget _ltr(String s, pw.TextStyle st) => pw.Text(s, style: st, textDirection: pw.TextDirection.ltr);

class _Frame {
  _Frame(this.f, {required this.lang, required this.bandTitle, this.meta, this.metaOnFirst = false});
  final bool metaOnFirst;
  final PdfFonts f;
  final String lang; // ar | en | bi
  final String bandTitle;
  final List<String>? meta; // سطر تحت الترويسة في الصفحات الداخلية [يمين، يسار]

  bool get en => lang == 'en';
  pw.TextDirection get dir => en ? pw.TextDirection.ltr : pw.TextDirection.rtl;

  pw.Widget companyBlock(bool english, {double nameSize = 11}) {
    final c = english ? _companyEn : _companyAr;
    return pw.Directionality(
      textDirection: english ? pw.TextDirection.ltr : pw.TextDirection.rtl,
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _t(english && lang == 'bi' ? c.$1.replaceAll('Company', 'Co.') : c.$1, _st(nameSize, color: _navy, bold: true)),
        pw.SizedBox(height: 2),
        _t(c.$2, _st(7.8, color: _muted)),
        _t(c.$3, _st(7.8, color: _muted)),
      ]),
    );
  }

  pw.Widget header(pw.Context ctx, {bool showMeta = true}) {
    final logo = f.logo == null ? pw.SizedBox() : pw.Image(f.logo!, height: 36);
    final row = lang == 'bi'
        // العقد: العربي يمينًا، والشعار في الوسط، والإنجليزي يسارًا
        ? pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Expanded(child: companyBlock(false, nameSize: 9.6)),
            logo,
            pw.Expanded(
              child: pw.Align(alignment: pw.Alignment.centerLeft, child: companyBlock(true, nameSize: 8.6)),
            ),
          ])
        : pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Expanded(child: companyBlock(en)),
            logo,
          ]);
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 26),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        row,
        pw.SizedBox(height: 13),
        pw.Stack(children: [
          pw.Container(height: 3, color: _navy),
          pw.Positioned(right: 0, top: 0, child: pw.Container(width: 96, height: 3, color: _teal)),
        ]),
        if (showMeta && meta != null && (metaOnFirst || ctx.pageNumber > 1))
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 5),
            child: pw.Row(children: [
              pw.Expanded(child: _t(meta![0], _st(7.8, color: _faint))),
              _t(meta![1], _st(7.8, color: _faint)),
            ]),
          ),
        pw.SizedBox(height: 14),
      ]),
    );
  }

  pw.Widget footer(pw.Context ctx) => pw.Directionality(
        textDirection: pw.TextDirection.ltr,
        child: pw.Column(children: [
          pw.Container(height: 1.4, color: _teal),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 7),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                for (final t in CompanyInfo.footer)
                  pw.Text(t, style: _st(8, color: _navy)),
              ],
            ),
          ),
        ]),
      );

  String pageLabel(pw.Context ctx) => switch (lang) {
        'en' => 'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
        'bi' => '${ctx.pageNumber} / ${ctx.pagesCount}',
        _ => 'صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
      };

  /// الشريط الكحلي أسفل الصفحة بعرضها الكامل
  pw.Widget background(pw.Context ctx) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Stack(children: [
          pw.Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: pw.Container(
              height: _band,
              color: _navy,
              padding: const pw.EdgeInsets.symmetric(horizontal: _side),
              child: pw.Row(children: [
                pw.Expanded(child: _t(bandTitle, _st(7.6, color: _bandText), maxLines: 1)),
                pw.Text(pdfText(pageLabel(ctx)),
                    textDirection: lang == 'bi' ? pw.TextDirection.ltr : null,
                    style: _st(7.6, color: PdfColors.white, bold: true)),
              ]),
            ),
          ),
        ]),
      );

  pw.PageTheme theme() => pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(_side, 0, _side, _band + 4),
        textDirection: dir,
        theme: pw.ThemeData.withFont(base: f.regular, bold: f.bold),
        buildBackground: background,
      );
}

/// يجمع العنوان مع ما بعده في الصفحة نفسها، ولا يجمع أكثر من بضع كتل حتى لا تتجاوز صفحة
List<pw.Widget> _keepTogether(List<(pw.Widget, bool)> items) {
  final out = <pw.Widget>[];
  var group = <pw.Widget>[];
  void flush() {
    if (group.isEmpty) return;
    out.add(group.length == 1
        ? group.first
        : pw.Inseparable(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: group)));
    group = [];
  }

  for (final (w, keep) in items) {
    group.add(w);
    if (!keep || group.length >= 8) flush();
  }
  flush();
  return out;
}

/// جدول؛ في العربية تُعكس الأعمدة لأن جداول pdf لا تتبع اتجاه النص
pw.Widget _table(DocBlock b, {required bool rtl}) {
  final n = b.columns.length;
  if (n == 0) return pw.SizedBox();
  final order = [for (var i = 0; i < n; i++) i];
  final cols = rtl ? order.reversed.toList() : order;
  pw.Widget cell(String s, {bool head = false}) {
    final lines = s.split('\n');
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4.5),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _t(lines.first, _st(head ? 8.2 : 8.6, color: head ? PdfColors.white : _ink, bold: head, lineSpacing: 2)),
        for (final l in lines.skip(1))
          pw.Padding(padding: const pw.EdgeInsets.only(top: 1.5), child: _t(l, _st(7.6, color: _muted, lineSpacing: 1.5))),
      ]),
    );
  }

  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 2, bottom: 8),
    child: pw.Table(
      border: pw.TableBorder.all(color: _line, width: .7),
      columnWidths: {
        for (var k = 0; k < n; k++)
          k: pw.FlexColumnWidth(cols[k] < b.widths.length && b.widths[cols[k]] > 0 ? b.widths[cols[k]] : 1),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: pw.BoxDecoration(color: _navy),
          children: [for (final k in cols) cell(b.columns[k], head: true)],
        ),
        for (var r = 0; r < b.rows.length; r++)
          pw.TableRow(
            decoration: pw.BoxDecoration(color: r.isOdd ? _codeBg : PdfColors.white),
            children: [for (final k in cols) cell(k < b.rows[r].length ? b.rows[r][k] : '')],
          ),
      ],
    ),
  );
}

pw.Widget _chip(String status, String text, {double? width}) {
  final (fg, bg, mark) = switch (status) {
    'ok' => (_okFg, _okBg, '✓ '),
    'no' => (_noFg, _noBg, '× '),
    _ => (_navy, _infoBg, ''),
  };
  return pw.Container(
    width: width,
    alignment: width == null ? null : pw.Alignment.center,
    padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 1.6),
    decoration: pw.BoxDecoration(color: bg, borderRadius: pw.BorderRadius.circular(10)),
    child: pw.Text(pdfText('$mark$text'), style: _st(8.4, color: fg, bold: true)),
  );
}

// ---------------------------------------------------------------------
// التقرير والدراسة
// ---------------------------------------------------------------------

Future<Uint8List> _report(Doc d, PdfFonts f, [SignMarks marks = SignMarks.none]) async {
  final en = d.en;
  final c = d.report;
  final date = docDateText(d.docDate, en: en);
  final fr = _Frame(f,
      lang: d.lang,
      bandTitle: [d.title, if (d.ref != null) d.ref!].join('  |  '),
      meta: [
        '${en ? 'Subject: ' : 'الموضوع: '}${d.subject.isNotEmpty ? d.subject : d.title}',
        [if (d.ref != null) d.ref!, '${en ? 'Date: ' : 'التاريخ: '}$date'].join('   ·   '),
      ]);

  // ---- الغلاف ----
  pw.Widget infoRow(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 9),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 108, child: _t(k, _st(10.6, color: _faint))),
          pw.Expanded(child: _t(v, _st(10.6, bold: true))),
        ]),
      );

  pw.ImageProvider? clientLogo;
  if (c.clientLogo.isNotEmpty) {
    try {
      final raw = c.clientLogo.contains(',') ? c.clientLogo.split(',').last : c.clientLogo;
      clientLogo = pw.MemoryImage(base64Decode(raw));
    } catch (_) {}
  }

  pw.Widget kpi(KpiTile k) {
    final col = switch (k.tone) { 'good' => _okFg, 'bad' => _noFg, _ => _navy };
    return pw.Expanded(
      child: pw.Container(
        height: 80,
        margin: const pw.EdgeInsets.symmetric(horizontal: 4),
        padding: const pw.EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _border, width: 1),
          borderRadius: pw.BorderRadius.circular(7),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(
            height: 28,
            child: pw.FittedBox(
              fit: pw.BoxFit.scaleDown,
              alignment: en ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
              child: pw.Text(pdfText(k.value), style: _st(21, color: col, bold: true)),
            ),
          ),
          pw.SizedBox(height: 3),
          _t(k.label, _st(8.6, color: _muted), maxLines: 2),
        ]),
      ),
    );
  }

  final ref = d.ref;
  final info = <List<String>>[
    ...c.coverInfo,
    if (!c.coverInfo.any((kv) => kv[0].contains(en ? 'Date' : 'التاريخ'))) [en ? 'Date' : 'التاريخ', date],
    if (ref != null) [en ? 'Reference No.' : 'الرقم المرجعي', ref],
  ];

  final cover = <pw.Widget>[
    pw.SizedBox(height: 40),
    if (c.kicker.isNotEmpty) _t(c.kicker, _st(11, color: _teal, bold: true)),
    pw.SizedBox(height: 6),
    _t(d.title, _st(25, color: _navy, bold: true, lineSpacing: 3)),
    if (c.subtitle.isNotEmpty) ...[pw.SizedBox(height: 6), _t(c.subtitle, _st(12.5, color: _muted, lineSpacing: 2))],
    pw.Container(width: 80, height: 4.5, color: _teal, margin: const pw.EdgeInsets.only(top: 22, bottom: 26)),
    if (c.preparedFor.isNotEmpty) ...[
      _t(en ? 'Prepared for' : 'مقدم إلى', _st(10.2, color: _faint)),
      pw.SizedBox(height: 7),
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        decoration: pw.BoxDecoration(
          color: clientLogo != null && c.logoOnDark ? _navy : PdfColors.white,
          border: clientLogo != null && c.logoOnDark ? null : pw.Border.all(color: _border, width: 1),
          borderRadius: pw.BorderRadius.circular(7),
        ),
        child: pw.Row(children: [
          if (clientLogo != null) ...[pw.Image(clientLogo, height: 34), pw.Spacer()],
          _t(c.preparedFor,
              _st(13, color: clientLogo != null && c.logoOnDark ? PdfColors.white : _navy, bold: true)),
        ]),
      ),
      pw.SizedBox(height: 24),
    ],
    for (final kv in info) infoRow(kv[0], kv[1]),
    if (c.kpis.isNotEmpty) ...[
      pw.SizedBox(height: 26),
      for (var i = 0; i < c.kpis.length; i += 3)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Row(children: [
            for (final k in c.kpis.skip(i).take(3)) kpi(k),
            for (var j = c.kpis.skip(i).take(3).length; j < 3; j++) pw.Expanded(child: pw.SizedBox()),
          ]),
        ),
    ],
  ];

  // ---- المحتوى ----
  var h2n = 0;
  var cardN = 0;
  final items = <(pw.Widget, bool)>[];
  for (final b in c.blocks) {
    switch (b.type) {
      case BlockType.h2:
        h2n++;
        items.add((
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 14, bottom: 8),
            child: pw.Row(children: [
              pw.Container(
                width: 20,
                height: 20,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(color: _teal, borderRadius: pw.BorderRadius.circular(4)),
                child: pw.Text('$h2n', style: _st(10, color: PdfColors.white, bold: true)),
              ),
              pw.SizedBox(width: 7),
              pw.Expanded(child: _t(b.text, _st(14.5, color: _navy, bold: true))),
            ]),
          ),
          true
        ));
      case BlockType.p:
        for (final para in b.text.split(RegExp(r'\n\s*\n|\n')).where((x) => x.trim().isNotEmpty)) {
          items.add((
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 7),
              child: _t(para.trim(), _st(10.4, lineSpacing: 5), align: pw.TextAlign.justify),
            ),
            false
          ));
        }
      case BlockType.bullets:
      case BlockType.checks:
        final check = b.type == BlockType.checks;
        for (final e in b.items) {
          items.add((
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.SizedBox(
                    width: 15,
                    child: pw.Align(
                      alignment: pw.AlignmentDirectional.topStart,
                      child: check
                          ? pw.Text('✓', style: _st(10.4, color: _okFg, bold: true))
                          : pw.Padding(
                              padding: const pw.EdgeInsets.only(top: 6.5),
                              child: pw.Container(
                                  width: 4, height: 4, decoration: pw.BoxDecoration(color: _ink, shape: pw.BoxShape.circle)),
                            ),
                    ),
                  ),
                  pw.Expanded(child: _t(e.text, _st(10.2, lineSpacing: 4.5))),
                ]),
                for (final s in e.sub)
                  pw.Padding(
                    padding: const pw.EdgeInsetsDirectional.only(start: 15, top: 3),
                    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.SizedBox(
                        width: 13,
                        child: pw.Align(
                          alignment: pw.AlignmentDirectional.topStart,
                          child: pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 6.5),
                            child: pw.Container(
                                width: 3.4, height: 3.4, decoration: pw.BoxDecoration(color: _muted, shape: pw.BoxShape.circle)),
                          ),
                        ),
                      ),
                      pw.Expanded(child: _t(s, _st(10, lineSpacing: 4.5))),
                    ]),
                  ),
              ]),
            ),
            false
          ));
        }
      case BlockType.subLabel:
        items.add((
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 7, bottom: 4),
            child: _t(b.text, _st(9.6, color: b.red ? _noFg : _teal, bold: true)),
          ),
          true
        ));
      case BlockType.statusRow:
        items.add((
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.7))),
            child: pw.Row(children: [
              pw.Expanded(child: _t(b.text, _st(10, bold: true))),
              pw.SizedBox(width: 8),
              pw.SizedBox(width: 72, child: _ltr(b.text2, _st(9, color: _faint))),
              pw.SizedBox(width: 8),
              _chip(b.status, b.statusText, width: 72),
            ]),
          ),
          false
        ));
      case BlockType.card:
        cardN++;
        items.add((
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 14),
            padding: const pw.EdgeInsets.only(top: 10),
            decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _navy, width: 1.7))),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                pw.Container(
                  width: 18,
                  height: 18,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: _navy, width: 1.1), shape: pw.BoxShape.circle),
                  child: pw.Text('$cardN', style: _st(8.4, color: _navy, bold: true)),
                ),
                pw.SizedBox(width: 7),
                pw.Expanded(child: _t(b.text, _st(12.5, color: _navy, bold: true))),
                if (b.statusText.isNotEmpty) ...[pw.SizedBox(width: 8), _chip(b.status, b.statusText)],
              ]),
              if (b.meta.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 5, bottom: 4),
                  child: pw.Wrap(spacing: 18, runSpacing: 3, children: [
                    for (final kv in b.meta)
                      pw.RichText(
                        text: pw.TextSpan(style: _st(9.3, color: _muted), children: [
                          pw.TextSpan(text: pdfText('${kv[0]}: ')),
                          pw.TextSpan(text: pdfText(kv[1]), style: _st(9.3, bold: true)),
                        ]),
                      ),
                  ]),
                ),
            ]),
          ),
          true
        ));
      case BlockType.item:
        items.add((
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2.4),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              if (b.code.isNotEmpty) ...[
                pw.Container(
                  width: 46,
                  alignment: pw.Alignment.center,
                  padding: const pw.EdgeInsets.symmetric(vertical: 1),
                  decoration: pw.BoxDecoration(color: _codeBg, borderRadius: pw.BorderRadius.circular(3)),
                  child: pw.Text(b.code, style: _st(8.4, color: _navy), textDirection: pw.TextDirection.ltr),
                ),
                pw.SizedBox(width: 8),
              ],
              pw.Expanded(child: _t(b.text, _st(9.7, lineSpacing: 3.5))),
            ]),
          ),
          b.keep
        ));
      case BlockType.table:
        items.add((_table(b, rtl: !en), false));
      case BlockType.note:
        items.add((
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 1, bottom: 5),
            child: _t(b.text, _st(9.3, color: _noFg)),
          ),
          false
        ));
      case BlockType.basis:
        items.add((
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 16),
            padding: const pw.EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: pw.BoxDecoration(
              color: _soft,
              border: pw.Border(
                right: en ? pw.BorderSide.none : pw.BorderSide(color: _teal, width: 3.4),
                left: en ? pw.BorderSide(color: _teal, width: 3.4) : pw.BorderSide.none,
              ),
            ),
            child: pw.RichText(
              text: pw.TextSpan(style: _st(9.2, color: PdfColor.fromHex('#4A5266'), lineSpacing: 4), children: [
                pw.TextSpan(text: pdfText('${b.text} '), style: _st(9.2, color: _navy, bold: true)),
                pw.TextSpan(text: pdfText(b.text2)),
              ]),
            ),
          ),
          false
        ));
    }
  }

  final doc = pw.Document(title: d.title, author: 'Zypro', creator: 'Zypro', subject: d.ref);
  doc.addPage(pw.MultiPage(
    pageTheme: fr.theme(),
    header: (ctx) => fr.header(ctx),
    footer: fr.footer,
    build: (ctx) => [
      ...cover,
      pw.NewPage(),
      ..._keepTogether(items),
      if (_approval(d, marks) case final a?) a,
    ],
  ));
  return doc.save();
}

/// خانة الاعتماد أسفل التقرير/الدراسة: اسم من حفظه بالتوقيع وصفته وتاريخ الإصدار
pw.Widget? _approval(Doc d, SignMarks marks) {
  final en = d.en;
  final name = d.signerNameFor(en);
  if (d.isDraft || name == null) return null;
  final title = d.signerTitleFor(en);
  return pw.Inseparable(
    child: pw.Padding(
      padding: const pw.EdgeInsets.only(top: 26),
      child: pw.Row(children: [
        if (!en) pw.Spacer(),
        pw.Container(
          width: 230,
          padding: const pw.EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: pw.BoxDecoration(
            color: _soft,
            border: pw.Border(top: pw.BorderSide(color: _navy, width: 1.6)),
          ),
          child: pw.Column(children: [
            _t(en ? 'Approved by' : 'اعتمده', _st(8.6, color: _faint), align: pw.TextAlign.center),
            if (marks.signature != null || marks.stamp != null) ...[
              pw.SizedBox(height: 4),
              _marksBlock(marks, width: 200, sigH: 40, stampSize: 66, rtl: !en),
            ],
            pw.SizedBox(height: 6),
            _t(name, _st(10.8, bold: true), align: pw.TextAlign.center),
            if (title != null) ...[pw.SizedBox(height: 2), _t(title, _st(9.6, color: _navy), align: pw.TextAlign.center)],
            if (d.issuedAt != null) ...[
              pw.SizedBox(height: 6),
              _t(docDateText(d.issuedAt!, en: en), _st(8.4, color: _faint), align: pw.TextAlign.center),
            ],
          ]),
        ),
        if (en) pw.Spacer(),
      ]),
    ),
  );
}

// ---------------------------------------------------------------------
// الخطاب
// ---------------------------------------------------------------------

Future<Uint8List> _letter(Doc d, PdfFonts f, [SignMarks marks = SignMarks.none]) async {
  final en = d.en;
  final c = d.letter;
  final fr = _Frame(f, lang: d.lang, bandTitle: d.ref ?? (en ? 'Draft' : 'مسودة'));
  // من حفظ الخطاب بالتوقيع (والمسودات القديمة تبقى بما كُتب فيها)
  final sTitle = d.signerTitleFor(en) ?? c.signerTitle;
  final sName = d.signerNameFor(en) ?? c.signerName;

  pw.Widget refCell(String label, String value) => pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          _t(label, _st(8.2, color: _faint)),
          pw.SizedBox(height: 2),
          pw.Text(pdfText(value), style: _st(11, bold: true)),
        ]),
      );

  final paras = c.body.split(RegExp(r'\n\s*\n|\n')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  final body = <pw.Widget>[
    pw.SizedBox(height: 6),
    pw.Row(children: [
      refCell(en ? 'Reference No.' : 'الرقم المرجعي', d.ref ?? (en ? 'Draft' : 'مسودة')),
      pw.SizedBox(width: 12),
      refCell(en ? 'Date' : 'التاريخ', docDateText(d.docDate, en: en)),
      pw.SizedBox(width: 12),
      refCell(en ? 'Attachments' : 'المرفقات', '${c.attachments.length}'),
    ]),
    pw.SizedBox(height: 18),
    // الموضوع قبل المرسَل إليه
    pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.only(bottom: 7),
      decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _border, width: 1))),
      child: pw.RichText(
        text: pw.TextSpan(style: _st(11.4, bold: true, lineSpacing: 3), children: [
          pw.TextSpan(text: pdfText(en ? 'Subject: ' : 'الموضوع: '), style: _st(11.4, color: _teal, bold: true)),
          pw.TextSpan(text: pdfText(d.subject), style: _st(11.4, color: _navy, bold: true)),
        ]),
      ),
    ),
    pw.SizedBox(height: 16),
    if (c.to.isNotEmpty)
      pw.Row(children: [
        pw.Expanded(
          child: pw.RichText(
            text: pw.TextSpan(style: _st(11), children: [
              pw.TextSpan(text: pdfText(en ? 'To: ' : 'السادة/ ')),
              pw.TextSpan(text: pdfText(c.to), style: _st(11, bold: true)),
            ]),
          ),
        ),
        if (c.honorific.isNotEmpty) _t(c.honorific, _st(11, bold: true)),
      ]),
    if (c.greeting.isNotEmpty) ...[pw.SizedBox(height: 12), _t(c.greeting, _st(11))],
    pw.SizedBox(height: 12),
    for (final p in paras)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: _t(p, _st(10.8, lineSpacing: 6), align: pw.TextAlign.justify),
      ),
    pw.Inseparable(
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        if (c.closing.isNotEmpty) ...[pw.SizedBox(height: 10), _t(c.closing, _st(10.8))],
        pw.SizedBox(height: 18),
        pw.Row(children: [
          if (!en) pw.Spacer(),
          pw.SizedBox(
            width: 230,
            child: pw.Column(children: [
              if (sTitle.isNotEmpty) _t(sTitle, _st(10.6, color: _navy, bold: true), align: pw.TextAlign.center),
              pw.SizedBox(height: 4),
              _marksBlock(marks, width: 230, rtl: !en),
              pw.SizedBox(height: 4),
              if (sName.isNotEmpty) _t(sName, _st(10.2, bold: true), align: pw.TextAlign.center),
            ]),
          ),
        ]),
      ]),
    ),
    if (c.attachments.isNotEmpty) ...[
      pw.SizedBox(height: 14),
      _t(en ? 'Attachments:' : 'المرفقات:', _st(9.4, color: _navy, bold: true)),
      for (var i = 0; i < c.attachments.length; i++)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 2),
          child: _t('${i + 1}. ${c.attachments[i]}', _st(9.2, color: _muted)),
        ),
    ],
  ];

  final doc = pw.Document(title: d.subject, author: 'Zypro', creator: 'Zypro', subject: d.ref);
  doc.addPage(pw.MultiPage(
    pageTheme: fr.theme(),
    header: (ctx) => fr.header(ctx, showMeta: false),
    footer: fr.footer,
    build: (ctx) => body,
  ));
  return doc.save();
}

// ---------------------------------------------------------------------
// العقد بلغتين: كل بند في صف بعمودين، العربي يمينًا والإنجليزي يسارًا
// ---------------------------------------------------------------------

/// نص فيه حقول متغيرة بين أقواس مربعة تُظلَّل بالأصفر
pw.Widget _rich(String s, pw.TextStyle st, pw.TextDirection dir) {
  final spans = <pw.InlineSpan>[];
  var i = 0;
  for (final m in RegExp(r'\[[^\]]+\]').allMatches(s)) {
    if (m.start > i) spans.add(pw.TextSpan(text: pdfText(s.substring(i, m.start))));
    spans.add(pw.TextSpan(
      text: pdfText(m.group(0)!),
      style: st.copyWith(color: _phFg, background: pw.BoxDecoration(color: _phBg)),
    ));
    i = m.end;
  }
  if (i < s.length) spans.add(pw.TextSpan(text: pdfText(s.substring(i))));
  return pw.RichText(textDirection: dir, text: pw.TextSpan(style: st, children: spans));
}

/// أسطر نص البند: السطر الذي يبدأ بـ «-» بند مرقّم
List<(String, int?)> _lines(String body) {
  final out = <(String, int?)>[];
  var n = 0;
  for (final raw in body.split('\n')) {
    final t = raw.trim();
    if (t.isEmpty) continue;
    if (t.startsWith('- ') || t.startsWith('– ')) {
      n++;
      out.add((t.substring(2).trim(), n));
    } else {
      n = 0;
      out.add((t, null));
    }
  }
  return out;
}

Future<Uint8List> _contract(Doc d, PdfFonts f, [SignMarks marks = SignMarks.none]) async {
  final c = d.contract;
  final ref = d.ref;
  final fr = _Frame(f,
      lang: 'bi',
      bandTitle: [c.titleEn, if (ref != null) ref].join('  |  '),
      meta: [
        'رقم العقد: ${ref ?? 'مسودة'}',
        'Contract No. ${ref ?? 'Draft'}',
      ],
      metaOnFirst: true);
  const rtl = pw.TextDirection.rtl;
  const ltr = pw.TextDirection.ltr;
  final arBody = _st(10, lineSpacing: 5);
  final enBody = _st(9.2, lineSpacing: 4.5);

  pw.Widget col(pw.TextDirection dir, List<pw.Widget> children) => pw.Expanded(
        child: pw.Directionality(
          textDirection: dir,
          child: pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
          ),
        ),
      );

  // صف عمودين بحد فاصل متصل
  pw.Widget pair(List<pw.Widget> ar, List<pw.Widget> en, {bool top = false}) => pw.Container(
        padding: pw.EdgeInsets.only(top: top ? 9 : 3, bottom: 3),
        decoration: top ? pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.8))) : null,
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          col(rtl, ar),
          col(ltr, en),
        ]),
      );

  pw.Widget lbl(String s, pw.TextDirection dir) =>
      pw.Text(pdfText(s), textDirection: dir, style: _st(9.6, color: _teal, bold: true));

  List<pw.Widget> party(ContractParty p, {required bool ar, required bool first}) {
    final st = ar ? arBody : enBody;
    final dir = ar ? rtl : ltr;
    pw.Widget line(String s) => _rich(s, st, dir);
    String or(String v, String ph) => v.trim().isEmpty ? ph : v.trim();
    return ar
        ? [
            lbl(first ? 'الطرف الأول (مزود الخدمة)' : 'الطرف الثاني (العميل)', rtl),
            pw.SizedBox(height: 2),
            line('${or(p.nameAr, '[اسم العميل]')}، سجل تجاري رقم ${or(p.cr, '[الرقم]')}، ومقرها ${or(p.cityAr, '[المدينة]')}.'),
            line('يمثلها: ${or(p.repNameAr, '[الاسم]')}، ${or(p.repTitleAr, '[المنصب]')}.'),
            line('رقم الهوية: ${or(p.repId, '[الرقم]')}'),
            line('الجوال: ${or(p.repMobile, '[05XXXXXXXX]')}'),
            line('البريد الإلكتروني: ${or(p.repEmail, '[البريد]')}'),
          ]
        : [
            lbl(first ? 'First Party (Service Provider)' : 'Second Party (Client)', ltr),
            pw.SizedBox(height: 2),
            line('${or(p.nameEn, '[Client name]')}, CR No. ${or(p.cr, '[number]')}, ${or(p.cityEn, '[city]')}.'),
            line('Represented by: ${or(p.repNameEn, '[name]')}, ${or(p.repTitleEn, '[title]')}.'),
            line('ID No.: ${or(p.repId, '[number]')}'),
            line('Mobile: ${or(p.repMobile, '[05XXXXXXXX]')}'),
            line('Email: ${or(p.repEmail, '[email]')}'),
          ];
  }

  final items = <(pw.Widget, bool)>[
    (
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 12),
        child: pw.Column(children: [
          pw.Text(pdfText(c.titleAr), textDirection: rtl, style: _st(19, color: _navy, bold: true)),
          pw.SizedBox(height: 3),
          pw.Text(c.titleEn, textDirection: ltr, style: _st(13.5, color: _navy, bold: true)),
        ]),
      ),
      true
    ),
    (
      pair(
        [_rich('التاريخ: ${_dmy(d.docDate)}', arBody, rtl)],
        [_rich('Date: ${_dmy(d.docDate)}', enBody, ltr)],
      ),
      true
    ),
    (pair(party(c.first, ar: true, first: true), party(c.first, ar: false, first: true), top: true), false),
    (pair(party(c.second, ar: true, first: false), party(c.second, ar: false, first: false), top: true), false),
    (
      pair([pw.Text(pdfText('اتفق الطرفان على ما يلي:'), textDirection: rtl, style: arBody)],
          [pw.Text('The parties hereby agree as follows:', textDirection: ltr, style: enBody)],
          top: true),
      true
    ),
  ];

  for (final a in c.articles) {
    final ar = _lines(a.bodyAr);
    final en = _lines(a.bodyEn);
    final n = ar.length > en.length ? ar.length : en.length;
    pw.Widget cell((String, int?)? l, bool isAr) {
      if (l == null) return pw.SizedBox();
      final st = isAr ? arBody : enBody;
      final dir = isAr ? rtl : ltr;
      if (l.$2 == null) return _rich(l.$1, st, dir);
      return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        // الرقم ثم النقطة بترتيب القراءة: في العربي الرقم يمينًا والنقطة على يساره
        pw.SizedBox(
          width: isAr ? 18 : 14,
          child: isAr
              // نص واحد بترتيب الرسم من اليسار: «-1» فيُقرأ من اليمين «1-»
              ? pw.Text('-${l.$2}', style: st, textDirection: ltr, textAlign: pw.TextAlign.right)
              : pw.Text('${l.$2}.', style: st, textDirection: ltr),
        ),
        pw.Expanded(child: _rich(l.$1, st, dir)),
      ]);
    }

    items.add((
      pair([
        pw.Text(pdfText(a.titleAr), textDirection: rtl, style: _st(10.6, color: _navy, bold: true)),
        if (n > 0) pw.SizedBox(height: 2),
        if (n > 0) cell(ar.isNotEmpty ? ar[0] : null, true),
      ], [
        pw.Text(a.titleEn, textDirection: ltr, style: _st(10, color: _navy, bold: true)),
        if (n > 0) pw.SizedBox(height: 2),
        if (n > 0) cell(en.isNotEmpty ? en[0] : null, false),
      ], top: true),
      n > 1
    ));
    for (var i = 1; i < n; i++) {
      items.add((pair([cell(i < ar.length ? ar[i] : null, true)], [cell(i < en.length ? en[i] : null, false)]), false));
    }
  }

  // التوقيع
  // خانة توقيع كل طرف: بطاقة بحد علوي كحلي، الصفة، الاسم، المنصب والهوية، ثم سطر التوقيع والتاريخ والختم
  pw.Widget signLine(String ar, String en, [String value = '', bool ltrValue = false]) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 3),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(pdfText('$ar: '), textDirection: rtl, style: _st(8.4, color: _muted)),
          pw.Expanded(
            child: ltrValue
                ? pw.Text(value, textDirection: ltr, textAlign: pw.TextAlign.right, style: _st(8.6, color: _ink))
                : pw.Text(pdfText(value), textDirection: rtl, style: _st(8.6, color: _ink)),
          ),
          pw.Text(en, textDirection: ltr, style: _st(7.8, color: _faint)),
        ]),
      );
  // توقيع الطرف الأول وختمه عند الحفظ بالتوقيع (التوقيع فقط إن كان الموقّع هو الممثل المحدد)
  final firstSig = !d.isDraft && (d.signerId == null || d.signerId == d.issuedBy) ? marks.signature : null;
  final firstStamp = !d.isDraft ? marks.stamp : null;
  pw.Widget signBox(ContractParty p, {required bool first}) {
    String or(String v) => v.trim().isEmpty ? '' : v.trim();
    final sig = first ? firstSig : null;
    final stamp = first ? firstStamp : null;
    return pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.symmetric(horizontal: 6),
        padding: const pw.EdgeInsets.fromLTRB(10, 9, 10, 9),
        decoration: pw.BoxDecoration(
          border: pw.Border(
            top: pw.BorderSide(color: _navy, width: 3.6),
            left: pw.BorderSide(color: _border, width: 1),
            right: pw.BorderSide(color: _border, width: 1),
            bottom: pw.BorderSide(color: _border, width: 1),
          ),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Row(children: [
            pw.Text(pdfText(first ? 'الطرف الأول (مزود الخدمة)' : 'الطرف الثاني (العميل)'),
                textDirection: rtl, style: _st(8.6, color: _teal, bold: true)),
            pw.Spacer(),
            pw.Text(first ? 'First Party' : 'Second Party', textDirection: ltr, style: _st(8, color: _teal, bold: true)),
          ]),
          pw.SizedBox(height: 3),
          // ارتفاع ثابت لاسم الشركة حتى تتساوى الخانتان
          pw.SizedBox(
            height: 34,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              pw.Text(pdfText(or(p.nameAr)), textDirection: rtl, maxLines: 1, style: _st(10, color: _navy, bold: true)),
              if (or(p.nameEn).isNotEmpty)
                pw.Text(or(p.nameEn),
                    textDirection: ltr, textAlign: pw.TextAlign.left, maxLines: 1, style: _st(8.2, color: _muted)),
            ]),
          ),
          pw.SizedBox(height: 4),
          signLine('الاسم', 'Name', or(p.repNameAr)),
          signLine('الصفة', 'Title', or(p.repTitleAr)),
          if (sig != null)
            pw.SizedBox(height: 32, child: pw.Center(child: pw.Image(sig, height: 30, fit: pw.BoxFit.contain)))
          else
            pw.SizedBox(height: 26),
          pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColor.fromHex('#8A93A6'), width: 0.8, style: pw.BorderStyle.dashed)),
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Center(child: pw.Text(pdfText('التوقيع / Signature'), style: _st(8.2, color: _muted))),
          pw.SizedBox(height: 8),
          signLine('التاريخ', 'Date', '      /      /  ${d.docDate.year}', true),
          pw.SizedBox(height: 8),
          pw.Center(
            child: stamp != null
                ? pw.Image(stamp, width: 56, height: 56, fit: pw.BoxFit.contain)
                : pw.Container(
                    width: 56,
                    height: 56,
                    alignment: pw.Alignment.center,
                    decoration: pw.BoxDecoration(
                      shape: pw.BoxShape.circle,
                      border: pw.Border.all(color: PdfColor.fromHex('#C9CED8'), width: 0.8, style: pw.BorderStyle.dashed),
                    ),
                    child: pw.Text(pdfText('الختم / Stamp'), style: _st(7, color: PdfColor.fromHex('#A8AFBD'))),
                  ),
          ),
        ]),
      ),
    );
  }

  items.add((
    pair([pw.Text(pdfText('وعليه جرى التوقيع من الطرفين.'), textDirection: rtl, style: arBody)],
        [pw.Text('This Agreement has been signed by both parties.', textDirection: ltr, style: enBody)],
        top: true),
    true
  ));
  items.add((
    pw.Padding(
      padding: const pw.EdgeInsets.only(top: 8),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        signBox(c.first, first: true),
        signBox(c.second, first: false),
      ]),
    ),
    false
  ));

  final doc = pw.Document(title: c.titleEn, author: 'Zypro', creator: 'Zypro', subject: ref);
  doc.addPage(pw.MultiPage(
    pageTheme: fr.theme(),
    header: (ctx) => fr.header(ctx),
    footer: fr.footer,
    build: (ctx) => _keepTogether(items),
  ));
  return doc.save();
}

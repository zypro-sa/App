// تقرير الدراسة: ملف PDF عربي يُنشأ داخل التطبيق ويُشارك أو يُحفظ أو يُطبع
// من نافذة المشاركة، دون مغادرة التطبيق (وثيقة المتطلبات، القسم 06).
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/i18n.dart';
import 'engine/rules.dart';

class ReportTable {
  const ReportTable(this.title, this.header, this.rows, {this.pairs = false});
  final String title;
  final List<String> header;
  final List<List<String>> rows;
  final bool pairs; // بنود وقيم في عمودين متجاورين بلا ترويسة
}

/// رقم رئيسي في بطاقة أعلى التقرير.
class ReportKpi {
  const ReportKpi(this.label, this.value, {this.alert = false});
  final String label;
  final String value;
  final bool alert;
}

/// ضلع في كروكي الأرض.
class SketchSide {
  const SketchSide(
      {required this.direction, required this.length, required this.label, required this.setback, this.street = false});
  final String direction; // north | east | south | west
  final double length;
  final String label; // مثل «شارع 20 م · ارتداد 4 م»
  final double setback;
  final bool street;
}

/// كروكي الأرض: أربعة أضلاع باتجاهاتها، ومنطقة البناء داخل الارتدادات.
class ReportSketch {
  const ReportSketch(this.sides, this.buildableLabel);
  final List<SketchSide> sides;
  final String buildableLabel;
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
    this.kpis = const [],
    this.sketch,
    this.location,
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
  final List<ReportKpi> kpis;
  final ReportSketch? sketch;
  final String? location; // سطر تحت العنوان
}

class PdfFonts {
  const PdfFonts(this.regular, this.bold, {this.logo});
  final pw.Font regular;
  final pw.Font bold;
  final pw.ImageProvider? logo; // شعار Zypro
}

Future<PdfFonts>? _fonts;

/// خطوط التقرير (IBM Plex Sans Arabic) من أصول التطبيق، تُحمّل مرة واحدة.
Future<PdfFonts> loadPdfFonts() => _fonts ??= () async {
      final r = await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf');
      final b = await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf');
      pw.ImageProvider? logo;
      try {
        final l = await rootBundle.load('assets/brand/zypro_letterhead.png');
        logo = pw.MemoryImage(l.buffer.asUint8List());
      } catch (_) {}
      return PdfFonts(pw.Font.ttf(r), pw.Font.ttf(b), logo: logo);
    }();

final _ink = PdfColor.fromHex('#1F2433');
final _muted = PdfColor.fromHex('#5A6275');
final _line = PdfColor.fromHex('#E6E9EF');
final _soft = PdfColor.fromHex('#F4F6F9');
final _navy = PdfColor.fromHex('#2E3A59');
final _teal = PdfColor.fromHex('#42C0C0');
final _warnBg = PdfColor.fromHex('#FFF4D6');
final _warnFg = PdfColor.fromHex('#7A4F00');
final _dangerFg = PdfColor.fromHex('#A32D2D');
final _okFg = PdfColor.fromHex('#0F6E56');
final _buildFill = PdfColor.fromHex('#E1F5EE');
final _streetFill = PdfColor.fromHex('#EFEFEF');

String reportFileName(CalcReport r, {DateTime? now}) {
  final d = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp = '${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}';
  return 'Zypro-${r.studyNumber ?? stamp}.pdf';
}

/// خط Plex يمدّ ذيل بعض الحروف الأخيرة فوق المسافة التالية (يعتمد المتصفح على جدول GPOS
/// الذي لا تطبّقه حزمة pdf)، فتختفي المسافة: الراء والزاي واللام والعين والغين والتاء المربوطة
/// والياء والنون والقاف، والتنوين والحركات، وألف تنوين الفتح (ـًا). نضيف مسافة رفيعة بعد هذه الحروف.
final _tailBeforeSpace = RegExp(
    '([\u0631\u0632\u0698\u0640\u0644\u0639\u063A\u0629\u0649\u064A\u0646\u0642\u064B-\u0652]|\u064B\u0627) ');
String pdfText(String s) => s.replaceAllMapped(_tailBeforeSpace, (m) => '${m[1]}\u2009 ');

/// ينشئ ملف PDF للتقرير.
Future<Uint8List> buildCalcPdf(CalcReport r, PdfFonts f, {DateTime? now}) async {
  final d = now ?? DateTime.now();
  final date = '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  final dir = L.isEn ? pw.TextDirection.ltr : pw.TextDirection.rtl;
  final small = pw.TextStyle(fontSize: 8.5, color: _muted);
  final body = pw.TextStyle(fontSize: 10, color: _ink);

  var section = 0;
  pw.Widget heading(String t) {
    section++;
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 16, bottom: 7),
      child: pw.Row(children: [
        pw.Container(
          width: 19,
          height: 19,
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(color: _teal, borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Text('$section', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
        ),
        pw.SizedBox(width: 7),
        pw.Text(pdfText(t), style: pw.TextStyle(fontSize: 13.5, fontWeight: pw.FontWeight.bold, color: _navy)),
      ]),
    );
  }

  // الجداول تُعرض قوائم وبطاقات (قالب Zypro بلا جداول)
  List<pw.Widget> rowsList(List<String> header, List<List<String>> rows) => [
        for (final row in rows)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 5),
            decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.7))),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(
                flex: 5,
                child: pw.Text(pdfText(row.first), style: body.copyWith(fontWeight: pw.FontWeight.bold)),
              ),
              for (var c = 1; c < row.length; c++)
                pw.Expanded(
                  flex: c == row.length - 1 ? 4 : 3,
                  child: pw.Text(
                    pdfText(row[c]),
                    textAlign: c == row.length - 1 ? (L.isEn ? pw.TextAlign.right : pw.TextAlign.left) : pw.TextAlign.center,
                    style: c == row.length - 1
                        ? body.copyWith(fontWeight: pw.FontWeight.bold, color: _navy)
                        : body.copyWith(color: _muted),
                  ),
                ),
            ]),
          ),
      ];

  pw.Widget listHeader(List<String> header) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 3),
        decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _navy, width: 0.8))),
        child: pw.Row(children: [
          pw.Expanded(flex: 5, child: pw.Text(pdfText(header.first), style: small.copyWith(fontSize: 8))),
          for (var c = 1; c < header.length; c++)
            pw.Expanded(
              flex: c == header.length - 1 ? 4 : 3,
              child: pw.Text(
                pdfText(header[c]),
                textAlign: c == header.length - 1 ? (L.isEn ? pw.TextAlign.right : pw.TextAlign.left) : pw.TextAlign.center,
                style: small.copyWith(fontSize: 8),
              ),
            ),
        ]),
      );

  pw.Widget recordCard(List<String> header, List<String> row) => pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.only(top: 6),
        padding: const pw.EdgeInsets.fromLTRB(12, 9, 12, 10),
        decoration: pw.BoxDecoration(
          color: _soft,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(pdfText(row.first), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _navy)),
          pw.SizedBox(height: 6),
          pw.Wrap(spacing: 18, runSpacing: 6, children: [
            for (var c = 1; c < row.length && c < header.length; c++)
              pw.SizedBox(
                width: 160,
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(pdfText(header[c]), style: small.copyWith(fontSize: 8)),
                  pw.Text(pdfText(row[c]), style: body.copyWith(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                ]),
              ),
          ]),
        ]),
      );

  final kpis = r.kpis.isNotEmpty ? r.kpis : [ReportKpi(r.governing, r.headline)];

  pw.Widget kpiTile(ReportKpi k) => pw.Expanded(
        child: pw.Container(
          height: 64,
          margin: const pw.EdgeInsets.symmetric(horizontal: 4),
          padding: const pw.EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border.all(color: k.alert ? _dangerFg : _line, width: 1),
            borderRadius: pw.BorderRadius.circular(7),
          ),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(
              height: 24,
              child: pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                alignment: L.isEn ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
                child: pw.Text(pdfText(k.value),
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: k.alert ? _dangerFg : _navy)),
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(pdfText(k.label), maxLines: 2, style: pw.TextStyle(fontSize: 8.5, color: k.alert ? _dangerFg : _muted)),
          ]),
        ),
      );

  pw.Widget pairsTable(List<List<String>> rows) {
    final half = (rows.length + 1) ~/ 2;
    pw.Widget col(List<List<String>> part) => pw.Expanded(
          child: pw.Column(children: [
            for (final row in part)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6))),
                child: pw.Row(children: [
                  pw.Expanded(child: pw.Text(pdfText(row[0]), style: small.copyWith(fontSize: 9))),
                  pw.Text(pdfText(row.length > 1 ? row[1] : ''), style: body.copyWith(fontWeight: pw.FontWeight.bold)),
                ]),
              ),
          ]),
        );
    return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      col(rows.sublist(0, half)),
      pw.SizedBox(width: 14),
      col(rows.sublist(half)),
    ]);
  }

  pw.Widget? sketch() {
    final k = r.sketch;
    if (k == null) return null;
    SketchSide? sideOf(String d) => k.sides.where((x) => x.direction == d).firstOrNull;
    final n = sideOf('north'), e = sideOf('east'), so = sideOf('south'), w = sideOf('west');
    if (n == null || e == null || so == null || w == null) return null;
    final widthM = (n.length + so.length) / 2, depthM = (e.length + w.length) / 2;
    if (widthM <= 0 || depthM <= 0) return null;
    const boxW = 300.0, boxH = 170.0;
    final scale = [boxW / widthM, boxH / depthM].reduce((a, b) => a < b ? a : b);
    final lw = widthM * scale, lh = depthM * scale;
    const pad = 34.0, side = 92.0;
    final cw = lw + side * 2, ch = lh + pad * 2;
    final label = pw.TextStyle(fontSize: 8, color: _ink);
    // الشمال أعلى الكروكي والشرق يمينه، كالمخططات
    final inner = pw.Positioned(
      left: side + w.setback * scale,
      top: pad + n.setback * scale,
      child: pw.Container(
        width: (lw - (e.setback + w.setback) * scale).clamp(0, lw).toDouble(),
        height: (lh - (n.setback + so.setback) * scale).clamp(0, lh).toDouble(),
        decoration: pw.BoxDecoration(color: _buildFill, border: pw.Border.all(color: _okFg, width: 0.8)),
        alignment: pw.Alignment.center,
        child: pw.Text(pdfText(k.buildableLabel),
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _okFg)),
      ),
    );
    pw.Widget sideLabel(String dir, SketchSide x, double h) => pw.SizedBox(
          width: side - 22,
          height: h,
          child: pw.Center(
            child: pw.Text(pdfText('$dir\n${x.label.replaceAll(' · ', '\n')}\n${_m(x.length)}'),
                textAlign: pw.TextAlign.center, style: label),
          ),
        );
    return pw.Center(
      child: pw.SizedBox(
        width: cw,
        height: ch,
        child: pw.Stack(children: [
          if (n.street) pw.Positioned(left: side, top: pad - 14, child: pw.Container(width: lw, height: 12, color: _streetFill)),
          if (so.street) pw.Positioned(left: side, top: pad + lh + 2, child: pw.Container(width: lw, height: 12, color: _streetFill)),
          if (e.street) pw.Positioned(left: side + lw + 2, top: pad, child: pw.Container(width: 12, height: lh, color: _streetFill)),
          if (w.street) pw.Positioned(left: side - 14, top: pad, child: pw.Container(width: 12, height: lh, color: _streetFill)),
          pw.Positioned(
            left: side,
            top: pad,
            child: pw.Container(
              width: lw,
              height: lh,
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _ink, width: 1.2)),
            ),
          ),
          inner,
          pw.Positioned(left: side, top: 2, child: pw.SizedBox(width: lw, child: pw.Center(child: pw.Text(pdfText('${tr('شمال')} · ${n.label} · ${_m(n.length)}'), style: label)))),
          pw.Positioned(left: side, top: pad + lh + 16, child: pw.SizedBox(width: lw, child: pw.Center(child: pw.Text(pdfText('${tr('جنوب')} · ${so.label} · ${_m(so.length)}'), style: label)))),
          pw.Positioned(left: side + lw + 18, top: pad, child: sideLabel(tr('شرق'), e, lh)),
          pw.Positioned(left: 0, top: pad, child: sideLabel(tr('غرب'), w, lh)),
        ]),
      ),
    );
  }

  // حاوية لا تنقسم بين صفحتين: العنوان يبقى مع محتواه
  pw.Widget keep(List<pw.Widget> children) =>
      pw.Inseparable(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children));

  final sk = sketch();
  final doc = pw.Document(title: r.title, author: r.preparedBy ?? 'Zypro', creator: 'Zypro');
  const side = 46.0; // هامش المحتوى الجانبي
  pw.Widget pad(pw.Widget w) => pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: side), child: w);
  final en = L.isEn;
  final company = en
      ? ('Zypro Business Services & Solutions Company', 'C.R. 7050191373', 'Jubail – Kingdom of Saudi Arabia')
      : ('شركة زدايبروا لخدمات وحلول الأعمال', 'سجل تجاري: 7050191373', 'الجبيل – المملكة العربية السعودية');

  // ترويسة Zypro: بيانات الشركة بلغة التقرير والشعار في الجهة المقابلة، ثم شريط كحلي بطرف فيروزي
  pw.Widget letterhead(int page) => pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(side, 26, side, 0),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(pdfText(company.$1), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _navy)),
                pw.SizedBox(height: 2),
                pw.Text(pdfText(company.$2), style: small),
                pw.Text(pdfText(company.$3), style: small),
              ]),
            ),
            if (f.logo != null) pw.Image(f.logo!, height: 36),
          ]),
          pw.SizedBox(height: 12),
          pw.Stack(children: [
            pw.Container(height: 3, color: _navy),
            pw.Positioned(
              right: en ? null : 0,
              left: en ? 0 : null,
              top: 0,
              child: pw.Container(width: 96, height: 3, color: _teal),
            ),
          ]),
          if (page > 1)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 5),
              child: pw.Row(children: [
                pw.Expanded(child: pw.Text(pdfText(r.title), style: small.copyWith(fontSize: 8))),
                pw.Text(pdfText(date), style: small.copyWith(fontSize: 8)),
              ]),
            ),
          pw.SizedBox(height: 10),
        ]),
      );

  // تذييل Zypro: وسائل التواصل، ثم شريط كحلي بعنوان التقرير ورقم الصفحة
  pw.Widget footer(pw.Context ctx) => pw.Column(children: [
        pw.Container(height: 1.4, color: _teal, margin: const pw.EdgeInsets.symmetric(horizontal: side)),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(side, 7, side, 7),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              for (final t in ['920002001', 'www.zypro.sa', 'info@zypro.sa', 'Jubail, KSA'])
                pw.Text(t, textDirection: pw.TextDirection.ltr, style: pw.TextStyle(fontSize: 8, color: _navy)),
            ],
          ),
        ),
        pw.Container(
          height: 20,
          color: _navy,
          padding: const pw.EdgeInsets.symmetric(horizontal: side),
          child: pw.Row(children: [
            pw.Expanded(
              child: pw.Text(pdfText(r.title),
                  maxLines: 1, style: pw.TextStyle(fontSize: 7.6, color: PdfColor.fromHex('#CFD6E4'))),
            ),
            pw.Text(pdfText(tr('صفحة {0} من {1}', [ctx.pageNumber, ctx.pagesCount])),
                style: pw.TextStyle(fontSize: 7.6, color: PdfColors.white, fontWeight: pw.FontWeight.bold)),
          ]),
        ),
      ]);

  pw.Widget infoRow(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 7),
        child: pw.Row(children: [
          pw.SizedBox(width: 105, child: pw.Text(pdfText(k), style: pw.TextStyle(fontSize: 10.5, color: _muted))),
          pw.Expanded(
            child: pw.Text(pdfText(v), style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: _ink)),
          ),
        ]),
      );

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.zero,
    textDirection: dir,
    theme: pw.ThemeData.withFont(base: f.regular, bold: f.bold),
    header: (ctx) => letterhead(ctx.pageNumber),
    footer: footer,
    build: (ctx) => [
      // الغلاف
      pad(pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(height: 34),
        pw.Text(pdfText(r.kindLabel), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _teal)),
        pw.SizedBox(height: 6),
        pw.Text(pdfText(r.title), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _navy)),
        if (r.location != null && r.location!.isNotEmpty) ...[
          pw.SizedBox(height: 4),
          pw.Text(pdfText(r.location!), style: pw.TextStyle(fontSize: 11.5, color: _muted)),
        ],
        pw.Container(width: 80, height: 4.5, color: _teal, margin: const pw.EdgeInsets.only(top: 20, bottom: 24)),
        pw.Text(pdfText(tr('مقدم إلى')), style: pw.TextStyle(fontSize: 10, color: _muted)),
        pw.SizedBox(height: 6),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColor.fromHex('#DFE3EA'), width: 1),
            borderRadius: pw.BorderRadius.circular(7),
          ),
          child: pw.Text(
              pdfText(r.clientName != null && r.clientName!.isNotEmpty ? r.clientName! : tr('بدون عميل')),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _navy)),
        ),
        pw.SizedBox(height: 22),
        infoRow(tr('إعداد'), company.$1),
        if (r.preparedBy != null && r.preparedBy!.isNotEmpty) infoRow(tr('أعدّ الدراسة'), r.preparedBy!),
        infoRow(tr('التاريخ'), date),
        infoRow(tr('رقم الدراسة'), r.studyNumber ?? tr('دراسة غير محفوظة')),
        pw.SizedBox(height: 20),
        for (var i = 0; i < kpis.length; i += 3)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Row(children: [
              for (final k in kpis.skip(i).take(3)) kpiTile(k),
              for (var j = kpis.skip(i).take(3).length; j < 3; j++)
                pw.Expanded(child: pw.Container(margin: const pw.EdgeInsets.symmetric(horizontal: 4))),
            ]),
          ),
        for (final w in r.warnings)
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 6),
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(color: _warnBg, borderRadius: pw.BorderRadius.circular(5)),
            child: pw.Text(pdfText(w), style: pw.TextStyle(fontSize: 9.5, color: _warnFg)),
          ),
      ])),
      pw.NewPage(),
      if (sk != null) pad(keep([heading(tr('كروكي الأرض والارتدادات')), sk])),
      for (final t in r.tables) ...[
        if (t.pairs)
          pad(keep([heading(t.title), pairsTable(t.rows)]))
        else if (t.header.length <= 4) ...[
          pad(keep([heading(t.title), if (t.header.isNotEmpty) listHeader(t.header), ...rowsList(t.header, t.rows.take(1).toList())])),
          for (final w in rowsList(t.header, t.rows.skip(1).toList())) pad(w),
        ] else ...[
          pad(keep([heading(t.title), if (t.rows.isNotEmpty) recordCard(t.header, t.rows.first)])),
          for (final row in t.rows.skip(1)) pad(pw.Inseparable(child: recordCard(t.header, row))),
        ],
      ],
      // أساس التقرير
      pad(pw.Inseparable(
        child: pw.Container(
          margin: const pw.EdgeInsets.only(top: 18),
          padding: const pw.EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: pw.BoxDecoration(
            color: _soft,
            border: pw.Border(
              right: en ? pw.BorderSide.none : pw.BorderSide(color: _teal, width: 3.5),
              left: en ? pw.BorderSide(color: _teal, width: 3.5) : pw.BorderSide.none,
            ),
          ),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(pdfText(tr('أساس التقرير')), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _navy)),
            pw.SizedBox(height: 3),
            pw.Text(
              pdfText(tr('أُعدّ هذا التقرير وفق اشتراطات وزارة البلديات والإسكان وأدلتها المعتمدة وقت إعداده، ويخضع الإصدار النهائي للتراخيص لاعتماد الجهات المختصة.')),
              style: pw.TextStyle(fontSize: 9.2, color: _muted, lineSpacing: 2),
            ),
          ]),
        ),
      )),
    ],
  ));
  return doc.save();
}

String _m(double v) => '${v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1)} ${tr('م')}';

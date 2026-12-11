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
        final l = await rootBundle.load('assets/brand/zypro_wordmark.png');
        logo = pw.MemoryImage(l.buffer.asUint8List());
      } catch (_) {}
      return PdfFonts(pw.Font.ttf(r), pw.Font.ttf(b), logo: logo);
    }();

final _ink = PdfColor.fromHex('#34343F');
final _muted = PdfColor.fromHex('#5B5E6B');
final _line = PdfColor.fromHex('#E4E6EA');
final _soft = PdfColor.fromHex('#F5F6F7');
final _accent = PdfColor.fromHex('#18C894');
final _warnBg = PdfColor.fromHex('#FFF4D6');
final _warnFg = PdfColor.fromHex('#7A4F00');
final _dangerBg = PdfColor.fromHex('#FCEBEB');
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

  final kpis = r.kpis.isNotEmpty ? r.kpis : [ReportKpi(r.governing, r.headline)];

  pw.Widget kpiTile(ReportKpi k) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: pw.BoxDecoration(color: k.alert ? _dangerBg : _soft, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(pdfText(k.label), style: pw.TextStyle(fontSize: 8.5, color: k.alert ? _dangerFg : _muted)),
            pw.SizedBox(height: 2),
            pw.Text(pdfText(k.value),
                style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: k.alert ? _dangerFg : _ink)),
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

  pw.Widget checkRow(CalcCheck c) {
    final color = switch (c.status) {
      CheckStatus.met => _okFg,
      CheckStatus.unmet => _dangerFg,
      _ => _warnFg,
    };
    final detail = trCheckDetail(c);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6))),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(
          width: 8,
          height: 8,
          margin: const pw.EdgeInsets.only(left: 6, right: 6, top: 4),
          decoration: pw.BoxDecoration(color: color, shape: pw.BoxShape.circle),
        ),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(pdfText(trCheck(c)), style: body),
            if (detail.isNotEmpty) pw.Text(pdfText(detail), style: small),
          ]),
        ),
        pw.Text(pdfText(tr(c.status.labelAr)), style: pw.TextStyle(fontSize: 8.5, color: color)),
      ]),
    );
  }

  // حاوية لا تنقسم بين صفحتين: العنوان يبقى مع محتواه
  pw.Widget keep(List<pw.Widget> children) =>
      pw.Inseparable(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children));

  final sk = sketch();
  final doc = pw.Document(title: r.title, author: r.preparedBy ?? 'Zypro', creator: 'Zypro');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 30, 36, 30),
    textDirection: dir,
    theme: pw.ThemeData.withFont(base: f.regular, bold: f.bold),
    header: (ctx) => ctx.pageNumber == 1
        ? pw.SizedBox()
        : pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Row(children: [
              pw.Expanded(child: pw.Text(pdfText(r.title), style: small)),
              if (f.logo != null) pw.Image(f.logo!, height: 12),
            ]),
          ),
    footer: (ctx) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 5),
      decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6))),
      child: pw.Row(children: [
        pw.Expanded(
          child: pw.Text(pdfText(tr('النتائج ليست ترخيصًا أو اعتمادًا هندسيًا.')), style: small),
        ),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: small),
      ]),
    ),
    build: (ctx) => [
      // الترويسة
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _accent, width: 2))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(pdfText(r.title), style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _ink)),
              pw.SizedBox(height: 2),
              pw.Text(pdfText([r.kindLabel, if (r.location != null && r.location!.isNotEmpty) r.location!].join(' · ')),
                  style: small.copyWith(fontSize: 9.5)),
            ]),
          ),
          pw.SizedBox(width: 12),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            if (f.logo != null) pw.Image(f.logo!, height: 22),
            pw.SizedBox(height: 4),
            pw.Text(
                pdfText(r.studyNumber != null ? tr('رقم الدراسة {0}', [r.studyNumber]) : tr('دراسة غير محفوظة')),
                style: small),
            pw.Text(pdfText(tr('التاريخ: {0}', [date])), style: small),
          ]),
        ]),
      ),
      pw.SizedBox(height: 6),
      pw.Row(children: [
        pw.Expanded(
          child: pw.Text(
              pdfText(r.clientName != null && r.clientName!.isNotEmpty
                  ? tr('العميل: {0}', [r.clientName])
                  : tr('العميل: —')),
              style: body),
        ),
        if (r.preparedBy != null && r.preparedBy!.isNotEmpty)
          pw.Text(pdfText(tr('أعدّ الدراسة: {0}', [r.preparedBy])), style: body),
      ]),
      pw.SizedBox(height: 10),
      // الأرقام الرئيسية
      for (var i = 0; i < kpis.length; i += 4)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Row(children: [
            for (final k in kpis.skip(i).take(4)) kpiTile(k),
            for (var j = kpis.skip(i).take(4).length; j < 4; j++) pw.Expanded(child: pw.SizedBox()),
          ]),
        ),
      for (final w in r.warnings)
        pw.Container(
          margin: const pw.EdgeInsets.only(top: 4),
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: pw.BoxDecoration(color: _warnBg, borderRadius: pw.BorderRadius.circular(5)),
          child: pw.Text(pdfText(w), style: pw.TextStyle(fontSize: 9.5, color: _warnFg)),
        ),
      if (sk != null) keep([heading(tr('كروكي الأرض والارتدادات')), sk]),
      // الجداول القصيرة لا تنقسم، فلا يبقى عنوانها وحده في آخر الصفحة
      for (final t in r.tables)
        if (t.pairs)
          keep([heading(t.title), pairsTable(t.rows)])
        else if (t.rows.length <= 16)
          keep([heading(t.title), table(t.header, t.rows)])
        else ...[
          heading(t.title),
          table(t.header, t.rows),
        ],
      heading(tr('قائمة التحقق')),
      for (final c in r.checks) checkRow(c),
    ],
  ));
  return doc.save();
}

String _m(double v) => '${v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1)} ${tr('م')}';

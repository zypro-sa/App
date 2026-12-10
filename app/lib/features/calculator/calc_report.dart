// تقرير الدراسة: صفحة HTML عربية تُفتح للطباعة والحفظ PDF (وثيقة المتطلبات، القسم 06).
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
    required this.rules,
    required this.ruleCodes,
    this.studyNumber,
    this.clientName,
    this.preparedBy,
    this.ruleSetVersion = '',
    this.warnings = const [],
  });
  final String title;
  final String kindLabel;
  final String headline; // النتيجة الرئيسية
  final String governing; // القيد الحاكم
  final List<ReportTable> tables;
  final List<CalcCheck> checks;
  final RuleSet rules;
  final Iterable<String> ruleCodes;
  final String? studyNumber;
  final String? clientName;
  final String? preparedBy;
  final String ruleSetVersion;
  final List<String> warnings;
}

String _esc(Object? v) => '${v ?? ''}'
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _table(List<String> header, List<List<String>> rows) {
  final b = StringBuffer('<table><thead><tr>');
  for (final h in header) {
    b.write('<th>${_esc(h)}</th>');
  }
  b.write('</tr></thead><tbody>');
  for (final r in rows) {
    b.write('<tr>');
    for (final c in r) {
      b.write('<td>${_esc(c)}</td>');
    }
    b.write('</tr>');
  }
  b.write('</tbody></table>');
  return b.toString();
}

String calcReportHtml(CalcReport r, {DateTime? now}) {
  final d = now ?? DateTime.now();
  final date = '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  final dir = L.isEn ? 'ltr' : 'rtl';
  final b = StringBuffer()
    ..write('<!DOCTYPE html><html lang="${L.code}" dir="$dir"><head><meta charset="utf-8">')
    ..write('<title>${_esc(r.title)}</title>')
    ..write('<link href="https://fonts.googleapis.com/css2?family=IBM+Plex+Sans+Arabic:wght@400;600;700&display=swap" rel="stylesheet">')
    ..write('<style>'
        "body{font-family:'IBM Plex Sans Arabic',Tahoma,Arial,sans-serif;color:#34343F;margin:28px;font-size:13px;line-height:1.6}"
        'h1{font-size:22px;margin:0 0 4px}h2{font-size:15px;margin:22px 0 8px;border-bottom:2px solid #18C894;padding-bottom:4px;break-after:avoid}'
        '.meta{color:#5B5E6B;font-size:12px}.hero{display:flex;gap:16px;align-items:baseline;margin:16px 0;padding:14px 16px;background:#34343F;color:#fff;border-radius:12px}'
        '.hero b{font-size:30px;color:#18C894}.warn{background:#FFF4D6;color:#7A4F00;border-radius:8px;padding:8px 10px;margin:6px 0}'
        'table{width:100%;border-collapse:collapse;margin-top:6px;page-break-inside:auto}tr{page-break-inside:avoid}'
        'th,td{border:1px solid #E4E6EA;padding:6px 8px;text-align:start;vertical-align:top;word-break:break-word}'
        'th{background:#F5F6F7;font-size:11px;color:#5B5E6B}'
        '.foot{margin-top:24px;color:#5B5E6B;font-size:11px}@page{margin:14mm}'
        '</style></head><body>')
    ..write('<h1>${_esc(r.title)}</h1>')
    ..write('<div class="meta">${_esc([
          r.kindLabel,
          if (r.studyNumber != null) tr('رقم الدراسة {0}', [r.studyNumber]) else tr('دراسة غير محفوظة'),
          if (r.clientName != null && r.clientName!.isNotEmpty) tr('العميل: {0}', [r.clientName]),
          tr('التاريخ: {0}', [date]),
          if (r.ruleSetVersion.isNotEmpty) tr('إصدار القواعد: {0}', [r.ruleSetVersion]),
        ].join(' · '))}</div>')
    ..write('<div class="hero"><b>${_esc(r.headline)}</b><span>${_esc(r.governing)}</span></div>');
  for (final w in r.warnings) {
    b.write('<div class="warn">${_esc(w)}</div>');
  }
  for (final t in r.tables) {
    b
      ..write('<h2>${_esc(t.title)}</h2>')
      ..write(_table(t.header, t.rows));
  }
  b
    ..write('<h2>${_esc(tr('قائمة التحقق'))}</h2>')
    ..write(_table([tr('البند'), tr('الحالة'), tr('ملاحظة')], [
      for (final c in r.checks) [trCheck(c), tr(c.status.labelAr), trCheckDetail(c)],
    ]));
  final used = [for (final c in r.ruleCodes) r.rules.rule(c)];
  b
    ..write('<h2>${_esc(tr('المراجع والقواعد المستخدمة'))}</h2>')
    ..write(_table([tr('القاعدة'), tr('القيمة'), tr('الحالة'), tr('المصدر والصفحة')], [
      for (final u in used)
        [
          tr(u.labelAr),
          _ruleValue(u),
          tr(u.status.labelAr),
          '${tr(ruleSources[u.sourceCode]?.titleAr ?? u.sourceCode)}${u.pages.isEmpty ? '' : ' · ${tr('ص {0}', [u.pages])}'}',
        ],
    ]));
  for (final s in {for (final u in used) u.sourceCode}) {
    final src = ruleSources[s];
    if (src != null) b.write('<div class="meta">${_esc(tr(src.titleAr))}: ${_esc(src.url)}</div>');
  }
  b
    ..write('<div class="foot">')
    ..write(_esc([
      if (r.preparedBy != null && r.preparedBy!.isNotEmpty) tr('أعدّ الدراسة: {0}', [r.preparedBy]),
      tr('النتائج ليست ترخيصًا أو اعتمادًا هندسيًا.'),
    ].join(' · ')))
    ..write('</div></body></html>');
  return b.toString();
}

String _ruleValue(Rule r) {
  String n(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);
  return switch (r.unit) {
    'ratio' => '${n(r.value * 100)}%',
    _ => n(r.value),
  };
}

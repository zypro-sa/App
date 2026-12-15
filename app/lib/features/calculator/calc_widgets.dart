import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/web/web_tools.dart';
import '../../widgets/common.dart';
import 'calc_report.dart';
import 'calc_text.dart';
import 'engine/rules.dart';

/// رقم مقروء: بلا كسور إن كان صحيحًا، وإلا خانة عشرية واحدة.
String fmtNum(num? v, {int digits = 1}) {
  if (v == null) return '—';
  if (v == v.roundToDouble()) return v.round().toString();
  return v.toStringAsFixed(digits);
}

double? numOf(TextEditingController c) {
  final t = c.text.trim().replaceAll('٫', '.').replaceAll(',', '');
  if (t.isEmpty) return null;
  return double.tryParse(_latinDigits(t));
}

int? intOf(TextEditingController c) => numOf(c)?.floor();

String _latinDigits(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = ar.indexOf(ch);
    b.write(i >= 0 ? '$i' : ch);
  }
  return b.toString();
}

/// حقل رقمي. الفارغ يعني «غير معروف».
class NumField extends StatelessWidget {
  const NumField(this.controller, this.label, {super.key, this.suffix, this.hint, this.onChanged, this.decimal = true});
  final TextEditingController controller;
  final String label;
  final String? suffix;
  final String? hint;
  final VoidCallback? onChanged;
  final bool decimal;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩.,٫]'))],
      decoration: InputDecoration(labelText: label, suffixText: suffix, helperText: hint, helperMaxLines: 2),
      onChanged: (_) => onChanged?.call(),
    );
  }
}

Key? _keyOf(Widget w) {
  if (w.key != null) return w.key;
  if (w is NumField) return ObjectKey(w.controller);
  if (w is TextField && w.controller != null) return ObjectKey(w.controller);
  return null;
}

/// صفّان من الحقول على الشاشات العريضة، وعمود واحد على الضيقة.
class FieldGrid extends StatelessWidget {
  const FieldGrid(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final two = c.maxWidth >= 360;
      final w = two ? (c.maxWidth - 12) / 2 : c.maxWidth;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        // مفتاح ثابت لكل حقل: إن ظهر حقل أو اختفى قبله لا ينتقل المؤشر ولا يُعاد بناء الحقل
        children: [for (final ch in children) SizedBox(key: _keyOf(ch), width: w, child: ch)],
      );
    });
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final CheckStatus status;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (status) {
      CheckStatus.met => (AppColors.done, AppColors.doneSoft),
      CheckStatus.unmet => (AppColors.urgent, AppColors.urgentSoft),
      CheckStatus.unverified => (AppColors.waiting, AppColors.waitingSoft),
      CheckStatus.notApplicable => (AppColors.muted, AppColors.neutralSoft),
    };
    return Pill(tr(status.labelAr), fg: fg, bg: bg);
  }
}

class RuleStatusPill extends StatelessWidget {
  const RuleStatusPill(this.status, {super.key});
  final RuleStatus status;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (status) {
      RuleStatus.approved => (AppColors.done, AppColors.doneSoft),
      RuleStatus.underReview => (AppColors.waiting, AppColors.waitingSoft),
      RuleStatus.draft => (AppColors.muted, AppColors.neutralSoft),
      RuleStatus.suspended => (AppColors.urgent, AppColors.urgentSoft),
    };
    return Pill(tr(status.labelAr), fg: fg, bg: bg);
  }
}

/// النتيجة الكبيرة أعلى الشاشة.
class ResultHero extends StatelessWidget {
  const ResultHero({super.key, required this.value, required this.unit, required this.subtitle, this.badges = const []});
  final String value;
  final String unit;
  final String subtitle;
  final List<Widget> badges;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      color: AppColors.hero,
      borderColor: AppColors.hero,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w700, color: AppColors.accent, height: 1)),
              const SizedBox(width: 10),
              Flexible(
                child: Text(unit,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(subtitle, style: const TextStyle(fontSize: 14, color: Color(0xFFD5D7DE))),
          if (badges.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: badges),
          ],
        ],
      ),
    );
  }
}

/// جدول بسيط من صفوف (عنوان، قيمة).
class KeyValueCard extends StatelessWidget {
  const KeyValueCard(this.title, this.rows, {super.key});
  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 6),
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(flex: 2, child: Text(k, style: TextStyle(color: AppColors.muted))),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 3,
                    child: Text(v, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ChecksCard extends StatelessWidget {
  const ChecksCard(this.checks, {super.key, this.title = 'قائمة التحقق'});
  final List<CalcCheck> checks;
  final String title;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(title), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 6),
          for (final c in checks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(trCheck(c)),
                        if (c.detailAr.isNotEmpty)
                          Text(trCheckDetail(c), style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(c.status),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// يطلب عنوان الدراسة والعميل (اختياري) قبل حفظها.
Future<(String, String?)?> askStudySave(BuildContext context, String suggested, List<(String, String)> clients,
    {String? initialClient}) {
  final c = TextEditingController(text: suggested);
  String? client = clients.any((x) => x.$1 == initialClient) ? initialClient : null;
  return showDialog<(String, String?)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text(tr('حفظ الدراسة')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: tr('عنوان الدراسة'))),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: client,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('العميل (اختياري)')),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(tr('بدون عميل'))),
                for (final (id, name) in clients) DropdownMenuItem<String?>(value: id, child: Text(name)),
              ],
              onChanged: (v) => setD(() => client = v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, (c.text.trim(), client)), child: Text(tr('حفظ'))),
        ],
      ),
    ),
  );
}

/// اختيار عميل الدراسة. يعيد null عند الإلغاء، و('', '') لـ«بدون عميل».
Future<(String, String)?> askClient(BuildContext context, List<(String, String)> clients, String? current) {
  return showModalBottomSheet<(String, String)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(tr('عميل الدراسة'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ),
            ListTile(
              leading: Icon(current == null ? Icons.radio_button_checked : Icons.radio_button_off),
              title: Text(tr('بدون عميل')),
              onTap: () => Navigator.pop(ctx, ('', '')),
            ),
            for (final (id, name) in clients)
              ListTile(
                leading: Icon(id == current ? Icons.radio_button_checked : Icons.radio_button_off),
                title: Text(name),
                onTap: () => Navigator.pop(ctx, (id, name)),
              ),
          ],
        ),
      ),
    ),
  );
}

/// هل تختلف نتائج الدراسة المحفوظة عن نتائج الحساب الحالي؟ (الأرقام بتقريب بسيط)
bool resultsDiffer(Object? a, Object? b) {
  if (a is num && b is num) return (a - b).abs() > 0.01;
  if (a is Map && b is Map) {
    final keys = {...a.keys, ...b.keys};
    return keys.any((k) => resultsDiffer(a[k], b[k]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (resultsDiffer(a[i], b[i])) return true;
    }
    return false;
  }
  return a != b;
}

/// تنبيه أن الدراسة المحفوظة حُسبت بقواعد سابقة، مع زر تحديثها.
class StaleStudyBanner extends StatelessWidget {
  const StaleStudyBanner({super.key, required this.onUpdate});
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(color: AppColors.waitingSoft, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(Icons.update, color: AppColors.waiting),
        const SizedBox(width: 10),
        Expanded(
          child: Text(tr('حُفظت هذه الدراسة بطريقة حساب سابقة، والنتائج المعروضة محدّثة.'),
              style: TextStyle(color: AppColors.waiting, fontWeight: FontWeight.w600)),
        ),
        TextButton(onPressed: onUpdate, child: Text(tr('تحديث الدراسة'))),
      ]),
    );
  }
}

/// سطر العميل أعلى الحاسبة؛ الضغط عليه يغيّر العميل.
class ClientLine extends StatelessWidget {
  const ClientLine(this.name, {super.key, required this.onTap});
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(Icons.person_outline, size: 18, color: AppColors.muted),
          const SizedBox(width: 6),
          Expanded(child: Text(tr('العميل: {0}', [name]), style: const TextStyle(fontWeight: FontWeight.w600))),
          Icon(Icons.edit_outlined, size: 16, color: AppColors.muted),
        ]),
      ),
    );
  }
}

/// عنوان خطوة داخل نموذج المدخلات.
class StepTitle extends StatelessWidget {
  const StepTitle(this.number, this.title, {super.key});
  final String number;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 10),
      child: Row(children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
          child: Text(number, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.accentText)),
        ),
        const SizedBox(width: 8),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      ]),
    );
  }
}

/// يظهر مكان النتيجة إلى أن تكتمل الحقول المطلوبة.
class InputsGuide extends StatelessWidget {
  const InputsGuide(this.missing, {super.key});
  final List<String> missing;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      color: AppColors.neutralSoft,
      borderColor: AppColors.line,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.edit_note, color: AppColors.muted, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('أدخل البيانات لتظهر النتيجة'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Text(tr('المطلوب: {0}', [missing.join('، ')]), style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ErrorsCard extends StatelessWidget {
  const ErrorsCard(this.errors, {super.key});
  final List<String> errors;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      color: AppColors.urgentSoft,
      borderColor: AppColors.urgentBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final e in errors) Text('• ${tr(e)}', style: TextStyle(color: AppColors.urgent))],
      ),
    );
  }
}

/// ينشئ ملف PDF للتقرير ويعرض معاينة صفحاته داخل التطبيق،
/// وفيها زر «تنزيل» للملف مباشرة، وزر «مشاركة» يفتح نافذة المشاركة.
Future<void> exportReportPdf(BuildContext context, CalcReport report) async {
  final Uint8List bytes;
  try {
    final fonts = await loadPdfFonts();
    bytes = await buildCalcPdf(report, fonts);
  } catch (e) {
    if (context.mounted) showSnack(context, tr('تعذّر إنشاء ملف PDF'));
    return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => PdfPreviewPage(bytes: bytes, name: reportFileName(report), title: report.title),
  ));
}

class PdfPreviewPage extends StatefulWidget {
  const PdfPreviewPage({super.key, required this.bytes, required this.name, required this.title, this.heading});
  final Uint8List bytes;
  final String name;
  final String title;
  final String? heading; // عنوان الشاشة

  @override
  State<PdfPreviewPage> createState() => _PdfPreviewPageState();
}

class _PdfPreviewPageState extends State<PdfPreviewPage> {
  // الكمبيوتر: عجلة الفأرة تمرّر الصفحات (لا تكبّر)، والتكبير بزرّي + و −
  static final bool _desktop = defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;
  double _zoom = 1;
  final List<Uint8List> _pages = [];
  bool _done = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _render();
  }

  Future<void> _render() async {
    try {
      await for (final page in Printing.raster(widget.bytes, dpi: 110)) {
        final png = await page.toPng();
        if (!mounted) return;
        setState(() => _pages.add(png));
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _done = true);
  }

  void _download() {
    downloadDataUrl(widget.name, 'data:application/pdf;base64,${base64Encode(widget.bytes)}');
  }

  Future<void> _share() async {
    final dataUrl = 'data:application/pdf;base64,${base64Encode(widget.bytes)}';
    final res = await shareImage(widget.name, dataUrl, widget.title);
    if (!mounted) return;
    if (res == 'downloaded') showSnack(context, tr('تم تنزيل الملف'));
    if (res == 'failed') showSnack(context, tr('تعذّر فتح نافذة المشاركة'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        actions: _desktop
            ? [
                IconButton(
                  tooltip: tr('تصغير'),
                  icon: const Icon(Icons.zoom_out),
                  onPressed: _zoom <= 0.6 ? null : () => setState(() => _zoom = (_zoom - 0.2).clamp(0.6, 2.0)),
                ),
                IconButton(
                  tooltip: tr('تكبير'),
                  icon: const Icon(Icons.zoom_in),
                  onPressed: _zoom >= 2.0 ? null : () => setState(() => _zoom = (_zoom + 0.2).clamp(0.6, 2.0)),
                ),
              ]
            : null,
        title: Text(widget.heading ?? tr('معاينة التقرير')),
        leading: IconButton(
          tooltip: tr('إغلاق'),
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _pages.isEmpty
          ? Center(
              child: _failed
                  ? Text(tr('تعذّر عرض المعاينة'), style: TextStyle(color: AppColors.muted))
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(tr('جارٍ تجهيز المعاينة…'), style: TextStyle(color: AppColors.muted)),
                    ]),
            )
          : InteractiveViewer(
              maxScale: 4,
              scaleEnabled: !_desktop,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                children: [
                  for (final p in _pages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 820 * _zoom),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8)],
                            ),
                            child: Image.memory(p, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                    ),
                  if (!_done) const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
                ],
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(children: [
            // تنزيل مباشر للملف (في الكمبيوتر يُحفظ في التنزيلات؛ في الآيفون تظهر «حفظ في الملفات»)
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.download_rounded),
                label: Text(tr('تنزيل')),
                onPressed: _download,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.ios_share),
                label: Text(tr('مشاركة')),
                onPressed: _share,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

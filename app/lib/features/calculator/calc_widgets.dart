import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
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
      decoration: InputDecoration(labelText: label, suffixText: suffix, hintText: hint),
      onChanged: (_) => onChanged?.call(),
    );
  }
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
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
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
                  Expanded(child: Text(k, style: TextStyle(color: AppColors.muted))),
                  const SizedBox(width: 8),
                  Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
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

/// القواعد المستخدمة ومصادرها وحالتها.
class SourcesCard extends StatelessWidget {
  const SourcesCard(this.rules, this.codes, {super.key, this.fromServer = true});
  final RuleSet rules;
  final Iterable<String> codes;
  final bool fromServer;

  @override
  Widget build(BuildContext context) {
    final used = [for (final c in codes) rules.rule(c)];
    final sources = {for (final r in used) r.sourceCode};
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('القواعد المستخدمة ومصادرها'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (!fromServer)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('تعذّر تحميل القواعد من الخادم؛ استُخدمت القواعد المضمّنة في التطبيق'),
                  style: TextStyle(fontSize: 13, color: AppColors.waiting)),
            ),
          const SizedBox(height: 6),
          for (final r in used)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${tr(r.labelAr)}: ${_value(r)}'),
                        Text(r.pages.isEmpty ? tr('رقم الصفحة غير مثبت') : tr('ص {0}', [r.pages]),
                            style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  RuleStatusPill(r.status),
                ],
              ),
            ),
          const Divider(height: 20),
          for (final s in sources)
            if (ruleSources[s] != null)
              InkWell(
                onTap: () => launchUrl(Uri.parse(ruleSources[s]!.url), mode: LaunchMode.externalApplication),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(Icons.open_in_new, size: 16, color: AppColors.accentText),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(tr(ruleSources[s]!.titleAr),
                          style: TextStyle(fontSize: 13, color: AppColors.accentText)),
                    ),
                  ]),
                ),
              ),
          const SizedBox(height: 4),
          Text(tr('النتائج ليست ترخيصًا أو اعتمادًا هندسيًا.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );
  }

  static String _value(Rule r) => switch (r.unit) {
        'ratio' => '${fmtNum(r.value * 100)}%',
        'm2' => '${fmtNum(r.value)} ${tr('م²')}',
        'm' => '${fmtNum(r.value)} ${tr('م')}',
        'm2/person' => '${fmtNum(r.value)} ${tr('م² للفرد')}',
        'm2/space' => '${fmtNum(r.value)} ${tr('م² لكل موقف')}',
        'm2/tree' => '${fmtNum(r.value)} ${tr('م² لكل شجرة')}',
        'persons/space' => tr('موقف لكل {0} فردًا', [fmtNum(r.value)]),
        'spaces/unit' => tr('{0} موقف لكل وحدة', [fmtNum(r.value)]),
        _ => fmtNum(r.value),
      };
}

/// يطلب عنوان الدراسة والعميل (اختياري) قبل حفظها.
Future<(String, String?)?> askStudySave(BuildContext context, String suggested, List<(String, String)> clients) {
  final c = TextEditingController(text: suggested);
  String? client;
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

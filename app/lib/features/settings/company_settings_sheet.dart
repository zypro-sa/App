import 'package:flutter/material.dart';

import '../../core/company_info.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// لوحة التحكم ← بيانات الشركة: تظهر في ترويسة المستندات والتقارير وتذييلها وخانة Zypro في العقود ومنشورات التسويق.
class CompanySettingsSheet extends StatefulWidget {
  const CompanySettingsSheet({super.key});

  @override
  State<CompanySettingsSheet> createState() => _CompanySettingsSheetState();
}

class _CompanySettingsSheetState extends State<CompanySettingsSheet> {
  final _c = <String, TextEditingController>{};
  bool _busy = false;
  bool _loading = true;

  static List<(String, String, TextDirection?)> get _fields => [
        ('company_name_ar', tr('اسم الشركة بالعربي'), null),
        ('company_name_en', tr('اسم الشركة بالإنجليزي'), TextDirection.ltr),
        ('cr_number', tr('السجل التجاري'), TextDirection.ltr),
        ('vat_number', tr('الرقم الضريبي'), TextDirection.ltr),
        ('city_ar', tr('العنوان بالعربي'), null),
        ('city_en', tr('العنوان بالإنجليزي'), TextDirection.ltr),
        ('phone', tr('الهاتف'), TextDirection.ltr),
        ('website', tr('الموقع'), TextDirection.ltr),
        ('email', tr('البريد'), TextDirection.ltr),
      ];

  String _current(String k) => switch (k) {
        'company_name_ar' => CompanyInfo.nameAr,
        'company_name_en' => CompanyInfo.nameEn,
        'cr_number' => CompanyInfo.cr,
        'vat_number' => CompanyInfo.vat,
        'city_ar' => CompanyInfo.cityAr,
        'city_en' => CompanyInfo.cityEn,
        'phone' => CompanyInfo.phone,
        'website' => CompanyInfo.website,
        'email' => CompanyInfo.email,
        _ => '',
      };

  @override
  void initState() {
    super.initState();
    CompanyInfo.load(force: true).whenComplete(() {
      if (!mounted) return;
      setState(() {
        for (final f in _fields) {
          _c[f.$1] = TextEditingController(text: _current(f.$1));
        }
        _loading = false;
      });
    });
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final values = {for (final e in _c.entries) e.key: e.value.text.trim()};
    if ((values['company_name_ar'] ?? '').isEmpty || (values['company_name_en'] ?? '').isEmpty) {
      showSnack(context, tr('اسم الشركة مطلوب بالعربي والإنجليزي'));
      return;
    }
    setState(() => _busy = true);
    try {
      await CompanyInfo.save(values);
      if (!mounted) return;
      final m = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      m.showSnackBar(SnackBar(content: Text(tr('حُفظت بيانات الشركة'))));
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر الحفظ: {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: _loading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('بيانات الشركة'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(tr('تظهر في ترويسة المستندات والتقارير وتذييلها، وخانة Zypro في العقود، ومنشورات التسويق.'),
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 14),
                for (final f in _fields) ...[
                  TextField(
                    controller: _c[f.$1],
                    textDirection: f.$3,
                    decoration: InputDecoration(labelText: f.$2),
                  ),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 6),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(tr('حفظ')),
                ),
              ]),
            ),
    );
  }
}

/// مدة تذكير الاجتماعات قبل الموعد
Future<void> pickMeetingReminder(BuildContext context) async {
  await CompanyInfo.load(force: true);
  if (!context.mounted) return;
  final opts = [30, 60, 120, 180, 1440];
  String label(int m) => switch (m) {
        30 => tr('قبل ٣٠ دقيقة'),
        60 => tr('قبل ساعة'),
        120 => tr('قبل ساعتين'),
        180 => tr('قبل ٣ ساعات'),
        1440 => tr('قبل يوم'),
        _ => tr('قبل {0} دقيقة', [m]),
      };
  final picked = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('تذكير الاجتماعات'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final m in opts)
          ListTile(
            leading: Icon(m == CompanyInfo.meetingReminderMinutes ? Icons.radio_button_checked : Icons.radio_button_off,
                color: AppColors.accentText),
            title: Text(label(m)),
            onTap: () => Navigator.pop(ctx, m),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (picked == null || !context.mounted) return;
  try {
    await CompanyInfo.save({'meeting_reminder_minutes': picked});
    if (context.mounted) showSnack(context, tr('يصل تنبيه الاجتماع {0}', [label(picked)]));
  } catch (e) {
    if (context.mounted) showSnack(context, tr('تعذّر الحفظ: {0}', [e]));
  }
}

String meetingReminderLabel() => switch (CompanyInfo.meetingReminderMinutes) {
      30 => tr('قبل ٣٠ دقيقة'),
      60 => tr('قبل ساعة'),
      120 => tr('قبل ساعتين'),
      180 => tr('قبل ٣ ساعات'),
      1440 => tr('قبل يوم'),
      final m => tr('قبل {0} دقيقة', [m]),
    };

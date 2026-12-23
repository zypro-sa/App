import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/company_info.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../marketing/voice_picker.dart';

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

/// لوحة التحكم ← هوية الفيديو: ثابتة في كل فيديو موشن (اللون، زر الدعوة، سطر الختام وعبارته، التواصل في التذييل)
class VideoBrandSheet extends StatefulWidget {
  const VideoBrandSheet({super.key});

  @override
  State<VideoBrandSheet> createState() => _VideoBrandSheetState();
}

class _VideoBrandSheetState extends State<VideoBrandSheet> {
  static const _palette = ['#18C894', '#0EA5E9', '#2563EB', '#7C3AED', '#E11D48', '#F59E0B'];
  final _c = <String, TextEditingController>{};
  String _accent = '#18C894';
  bool _contact = true, _busy = false, _loading = true;
  String _dialect = 'msa', _voiceId = '';

  static List<(String, String, TextDirection?, String?)> get _fields => [
        ('video_cta_ar', tr('زر الدعوة بالعربي'), null, null),
        ('video_cta_en', tr('زر الدعوة بالإنجليزي'), TextDirection.ltr, null),
        ('video_tagline_ar', tr('سطر الختام تحت الشعار بالعربي'), null, null),
        ('video_tagline_en', tr('سطر الختام تحت الشعار بالإنجليزي'), TextDirection.ltr, null),
        ('video_outro_vo_ar', tr('عبارة الختام بصوت المعلّق بالعربي'), null, tr('اتركها فارغة ليكتبها الذكاء الاصطناعي لكل فيديو')),
        ('video_outro_vo_en', tr('عبارة الختام بصوت المعلّق بالإنجليزي'), TextDirection.ltr, tr('اتركها فارغة ليكتبها الذكاء الاصطناعي لكل فيديو')),
      ];

  String _current(String k) => switch (k) {
        'video_cta_ar' => CompanyInfo.videoCtaAr,
        'video_cta_en' => CompanyInfo.videoCtaEn,
        'video_tagline_ar' => CompanyInfo.videoTaglineAr,
        'video_tagline_en' => CompanyInfo.videoTaglineEn,
        'video_outro_vo_ar' => CompanyInfo.videoOutroVoAr,
        'video_outro_vo_en' => CompanyInfo.videoOutroVoEn,
        _ => '',
      };

  static Color _color(String hex) => Color(int.parse('FF${hex.substring(1)}', radix: 16));

  @override
  void initState() {
    super.initState();
    CompanyInfo.load(force: true).whenComplete(() {
      if (!mounted) return;
      setState(() {
        for (final f in _fields) {
          _c[f.$1] = TextEditingController(text: _current(f.$1));
        }
        _accent = CompanyInfo.videoAccent.toUpperCase();
        _contact = CompanyInfo.videoShowContact;
        _dialect = CompanyInfo.videoDialect;
        _voiceId = CompanyInfo.videoVoiceId;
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
    final values = <String, dynamic>{for (final e in _c.entries) e.key: e.value.text.trim()};
    for (final k in ['video_cta_ar', 'video_cta_en', 'video_tagline_ar', 'video_tagline_en']) {
      if ((values[k] as String).isEmpty) {
        showSnack(context, tr('زر الدعوة وسطر الختام مطلوبان باللغتين'));
        return;
      }
    }
    values['video_accent'] = _accent;
    values['video_show_contact'] = _contact;
    values['video_dialect'] = _dialect;
    values['video_voice_id'] = _voiceId;
    setState(() => _busy = true);
    try {
      await CompanyInfo.save(values);
      if (!mounted) return;
      final m = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      m.showSnackBar(SnackBar(content: Text(tr('حُفظت هوية الفيديو'))));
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
                Text(tr('هوية الفيديو'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(tr('تُطبَّق تلقائيًا على كل فيديو موشن، فلا تحتاج إعدادها كل مرة.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 14),
                Text(tr('اللون الأساسي'), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final hex in _palette)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _accent = hex),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _color(hex),
                          shape: BoxShape.circle,
                          border: Border.all(color: _accent == hex ? AppColors.ink : Colors.transparent, width: 3),
                        ),
                        child: _accent == hex ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
                      ),
                    ),
                ]),
                const SizedBox(height: 4),
                Text(tr('الأخضر هو لون هوية Zypro.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 14),
                for (final f in _fields) ...[
                  TextField(
                    controller: _c[f.$1],
                    textDirection: f.$3,
                    maxLines: f.$1.contains('outro_vo') ? 2 : 1,
                    decoration: InputDecoration(labelText: f.$2, helperText: f.$4),
                  ),
                  const SizedBox(height: 10),
                ],
                Text(tr('اللهجة الافتراضية للتعليق العربي'), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 'saudi', label: Text(tr('سعودية'))),
                    ButtonSegment(value: 'msa', label: Text(tr('فصحى'))),
                  ],
                  selected: {_dialect},
                  onSelectionChanged: (v) => setState(() => _dialect = v.first),
                ),
                const SizedBox(height: 4),
                Text(tr('السعودية تحتاج اشتراك ElevenLabs ومفتاحه في Supabase. ويمكن تغييرها لكل فيديو.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                if (_dialect == 'saudi') ...[
                  const SizedBox(height: 10),
                  VoicePicker(value: _voiceId, onChanged: (v) => setState(() => _voiceId = v)),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _contact,
                  onChanged: (v) => setState(() => _contact = v),
                  title: Text(tr('إظهار الموقع والهاتف أسفل الفيديو')),
                  subtitle: Text('${CompanyInfo.website}  ·  ${CompanyInfo.phone}', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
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

/// لوحة التحكم ← رسائل الجوال للاجتماعات: ترسل تلقائيًا عبر «تقنيات» عند تحديد الموعد وتغييره
/// وتأجيله وتعذّر انعقاده، وتذكير قبل الموعد، وشكر للعميل بعد انعقاده. المحاضر بالإيميل فقط.
class SmsSettingsSheet extends StatefulWidget {
  const SmsSettingsSheet({super.key});

  @override
  State<SmsSettingsSheet> createState() => _SmsSettingsSheetState();
}

class _SmsSettingsSheetState extends State<SmsSettingsSheet> {
  bool _enabled = true, _team = true, _thanks = true, _busy = false, _loading = true;
  int _lead = 1440;
  bool? _configured;
  String _sender = 'Zypro';
  Map<String, String> _defaults = const {};
  final Map<String, String> _tpl = {};
  String _tplLang = 'ar';

  @override
  void initState() {
    super.initState();
    Future.wait([
      CompanyInfo.load(force: true),
      Supabase.instance.client.functions.invoke('send-sms', body: {'action': 'templates'}).then((r) {
        final d = r.data is Map ? r.data as Map : const {};
        final defs = d['defaults'];
        if (defs is Map) _defaults = {for (final e in defs.entries) '${e.key}': '${e.value}'};
      }).catchError((_) {}),
      Supabase.instance.client.functions.invoke('send-sms', body: {'action': 'status'}).then((r) {
        final d = r.data is Map ? r.data as Map : const {};
        _configured = d['configured'] == true;
        _sender = '${d['sender'] ?? 'Zypro'}';
      }).catchError((_) {}),
    ]).whenComplete(() {
      if (!mounted) return;
      setState(() {
        _enabled = CompanyInfo.smsEnabled;
        _team = CompanyInfo.smsTeam;
        _thanks = CompanyInfo.smsThanks;
        _lead = CompanyInfo.smsReminderMinutes;
        _tpl.addAll(CompanyInfo.smsTemplates);
        _loading = false;
      });
    });
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await CompanyInfo.save({
        'sms_enabled': _enabled, 'sms_team': _team, 'sms_thanks': _thanks, 'sms_reminder_minutes': _lead,
        // نحفظ فقط ما اختلف عن الافتراضي
        'sms_templates': {for (final e in _tpl.entries) if (e.value.trim().isNotEmpty && e.value.trim() != _defaults[e.key]?.trim()) e.key: e.value.trim()},
      });
      if (!mounted) return;
      final m = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      m.showSnackBar(SnackBar(content: Text(tr('حُفظت إعدادات رسائل الجوال'))));
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر الحفظ: {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final leads = <(int, String)>[
      (0, tr('بدون تذكير')),
      (60, tr('قبل ساعة')),
      (120, tr('قبل ساعتين')),
      (180, tr('قبل 3 ساعات')),
      (1440, tr('قبل يوم')),
    ];
    Widget line(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text('• $t', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: _loading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('رسائل الجوال للاجتماعات'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(tr('المرسل: {0} · عبر «تقنيات»', [_sender]), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                if (_configured == false) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.danger.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
                    child: Text(tr('لم يُضف مفتاح «تقنيات» بعد (TAQNYAT_API_KEY في أسرار Supabase)، فلن تُرسل الرسائل حتى يُضاف.'),
                        style: const TextStyle(fontSize: 12, height: 1.5)),
                  ),
                ],
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                  title: Text(tr('إرسال رسائل الجوال تلقائيًا')),
                ),
                const SizedBox(height: 4),
                line(tr('عند تحديد موعد الاجتماع: للعميل والمشاركين')),
                line(tr('عند تغيير الموعد أو تأجيله: للعميل والمشاركين')),
                line(tr('عند تسجيل «لم يُعقد»: رسالة بتعذّر الانعقاد')),
                line(tr('بعد انعقاد الاجتماع وانتهاء مدته: شكر للعميل وتذكيره بمراجعة إيميل المحضر')),
                line(tr('المحاضر وملخصاتها تُرسل بالإيميل فقط')),
                const SizedBox(height: 8),
                Text(tr('تذكير قبل الموعد'), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (v, label) in leads)
                    ChoiceChip(label: Text(label), selected: _lead == v, onSelected: _enabled ? (_) => setState(() => _lead = v) : null),
                ]),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _team,
                  onChanged: _enabled ? (v) => setState(() => _team = v) : null,
                  title: Text(tr('إرسالها أيضًا لأعضاء الفريق المشاركين')),
                  subtitle: Text(tr('من رقم الجوال في ملف كل عضو'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _thanks,
                  onChanged: _enabled ? (v) => setState(() => _thanks = v) : null,
                  title: Text(tr('رسالة شكر للعميل بعد الاجتماع')),
                ),
                const SizedBox(height: 12),
                Text(tr('نصوص الرسائل'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(tr('اضغط أي رسالة لتعديل نصها. تصل العميل بلغته المحددة في ملفه، وتصل العضو بلغة حسابه.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [ButtonSegment(value: 'ar', label: Text('العربية')), ButtonSegment(value: 'en', label: Text('English'))],
                  selected: {_tplLang},
                  onSelectionChanged: (v) => setState(() => _tplLang = v.first),
                ),
                if (_defaults.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(tr('تعذّر تحميل النصوص الافتراضية · حدّث التطبيق وأعد المحاولة'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ),
                for (final k in [for (final b in _smsKeys.keys) _tplLang == 'en' ? '${b}_en' : b])
                  if (_defaults.containsKey(k))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(_smsKeys[k.replaceFirst(RegExp(r'_en$'), '')]!(), style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        smsPreview(_tpl[k]?.trim().isNotEmpty == true ? _tpl[k]! : _defaults[k]!),
                        textDirection: k.endsWith('_en') ? TextDirection.ltr : null,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (_tpl[k]?.trim().isNotEmpty == true && _tpl[k]!.trim() != _defaults[k]!.trim())
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 4),
                            child: Text(tr('معدّل'), style: TextStyle(fontSize: 11, color: AppColors.accentText)),
                          ),
                        const Icon(Icons.edit_outlined, size: 18),
                      ]),
                      onTap: () async {
                        final v = await _editTemplate(context, _smsKeys[k.replaceFirst(RegExp(r'_en$'), '')]!() + (k.endsWith('_en') ? ' · English' : ''),
                            _tpl[k]?.trim().isNotEmpty == true ? _tpl[k]! : _defaults[k]!, _defaults[k]!, en: k.endsWith('_en'));
                        if (v != null && mounted) setState(() => _tpl[k] = v);
                      },
                    ),
                const SizedBox(height: 4),
                Text(
                  tr('تصل رسائل العميل إلى جهة الاتصال الرئيسية في ملفه (أو أول جهة لها جوال).'),
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(tr('حفظ')),
                ),
              ]),
            ),
    );
  }
}

Map<String, String Function()> get _smsKeys => {
      'created_client': () => tr('تحديد الموعد · للعميل'),
      'created_team': () => tr('تحديد الموعد · للفريق'),
      'rescheduled_client': () => tr('تغيير الموعد · للعميل'),
      'rescheduled_team': () => tr('تغيير الموعد · للفريق'),
      'reminder_client': () => tr('التذكير · للعميل'),
      'reminder_team': () => tr('التذكير · للفريق'),
      'postponed_client': () => tr('التأجيل · للعميل'),
      'postponed_team': () => tr('التأجيل · للفريق'),
      'cancelled_client': () => tr('لم يُعقد · للعميل'),
      'cancelled_team': () => tr('لم يُعقد · للفريق'),
      'thanks_client': () => tr('الشكر بعد الاجتماع · للعميل'),
    };

const _smsPlaceholders = ['{العنوان}', '{اليوم}', '{التاريخ}', '{الوقت}', '{المكان}', '{العميل}', '{المرجع}', '{هاتف_الشركة}'];
const _smsPlaceholdersEn = ['{TITLE}', '{DAY}', '{DATE}', '{TIME}', '{PLACE}', '{CLIENT}', '{REF}', '{PHONE}'];

/// معاينة النص بقيم مثال (نفس قاعدة الخادم: السطر الذي يبقى عنوانًا بلا قيمة يُحذف)
String smsPreview(String tpl) {
  final sample = {
    '{العنوان}': 'مراجعة عقد التأسيس',
    '{اليوم}': 'الخميس، 24 ديسمبر',
    '{الوقت}': '2:30 م',
    '{المكان}': 'المكان: مكتب Zypro',
    '{العميل}': 'شركة المثال',
    '{المرجع}': 'MTG-26-12-01',
    '{هاتف_الشركة}': CompanyInfo.phone,
    '{TITLE}': 'Founding contract review',
    '{DAY}': 'Thu 24 Dec',
    '{DATE}': '24-12-2026',
    '{التاريخ}': '24-12-2026',
    '{TIME}': '2:30 PM',
    '{PLACE}': 'Location: Zypro office',
    '{CLIENT}': 'Example Co.',
    '{REF}': 'MTG-26-12-01',
    '{PHONE}': CompanyInfo.phone,
  };
  var out = tpl;
  sample.forEach((k, v) => out = out.replaceAll(k, v));
  return out.trim();
}

Future<String?> _editTemplate(BuildContext context, String title, String current, String fallback, {bool en = false}) {
  final c = TextEditingController(text: current);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        void insert(String p) {
          final sel = c.selection;
          final at = sel.isValid ? sel.start : c.text.length;
          final end = sel.isValid ? sel.end : c.text.length;
          c.text = c.text.replaceRange(at, end, p);
          c.selection = TextSelection.collapsed(offset: at + p.length);
          setS(() {});
        }

        final preview = smsPreview(c.text);
        // عربي: 70 حرفًا للرسالة الواحدة و67 لكل جزء · إنجليزي فقط: 160 و153
        final latin = !RegExp(r'[^\x00-\x7F]').hasMatch(preview);
        final parts = latin ? (preview.length <= 160 ? 1 : (preview.length / 153).ceil()) : (preview.length <= 70 ? 1 : (preview.length / 67).ceil());
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 24),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              TextField(
                controller: c,
                minLines: 4,
                maxLines: 10,
                textDirection: en ? TextDirection.ltr : null,
                onChanged: (_) => setS(() {}),
                decoration: InputDecoration(labelText: tr('نص الرسالة')),
              ),
              const SizedBox(height: 8),
              Text(tr('اضغط لإدراج بيانات الاجتماع في النص:'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final p in en ? _smsPlaceholdersEn : _smsPlaceholders) ActionChip(label: Text(p), onPressed: () => insert(p)),
              ]),
              const SizedBox(height: 14),
              Text(tr('معاينة بمثال'), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                child: Text(preview, style: const TextStyle(height: 1.5), textDirection: en ? TextDirection.ltr : null),
              ),
              const SizedBox(height: 4),
              Text(tr('{0} حرف تقريبًا · {1} رسالة', [preview.length, parts]), style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 12),
              Row(children: [
                TextButton(
                  onPressed: () => setS(() => c.text = fallback),
                  child: Text(tr('استعادة النص الافتراضي')),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: c.text.trim().isEmpty ? null : () => Navigator.pop(ctx, c.text.trim()),
                  child: Text(tr('تم')),
                ),
              ]),
              const SizedBox(height: 4),
              Text(tr('اضغط «حفظ» في الإعدادات بعد الانتهاء من التعديل.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        );
      },
    ),
  ).whenComplete(() => Future.delayed(const Duration(seconds: 1), c.dispose)); // بعد انتهاء حركة الإغلاق
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/company_info.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart' show confirmAction;

/// إرسال تفاصيل موعد الاجتماع للعميل برسالة SMS (المرسل: Zypro عبر «تقنيات»)،
/// مع تذكير يُجدول لدى تقنيات قبل الموعد.
Future<bool?> openSendMeetingSms(BuildContext context, Meeting m) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (_) => SendMeetingSmsSheet(meeting: m),
  );
}

class SendMeetingSmsSheet extends ConsumerStatefulWidget {
  const SendMeetingSmsSheet({super.key, required this.meeting});
  final Meeting meeting;

  @override
  ConsumerState<SendMeetingSmsSheet> createState() => _SendMeetingSmsSheetState();
}

class _SendMeetingSmsSheetState extends ConsumerState<SendMeetingSmsSheet> {
  final _body = TextEditingController();
  final _reminderBody = TextEditingController();
  final _extra = TextEditingController();

  List<Contact> _contacts = const [];
  final Set<String> _selected = {};
  final List<String> _added = [];
  List<Map<String, dynamic>> _log = const [];
  String _lang = 'ar';
  int _lead = 0; // دقائق قبل الموعد، 0 = بلا تذكير
  bool _loading = true, _sending = false;
  bool? _configured;
  String _sender = 'Zypro';

  Meeting get m => widget.meeting;

  @override
  void initState() {
    super.initState();
    final mins = m.startAt.difference(DateTime.now()).inMinutes;
    _lead = mins > 26 * 60 ? 1440 : mins > 3 * 60 ? 120 : 0;
    _init();
  }

  @override
  void dispose() {
    _body.dispose();
    _reminderBody.dispose();
    _extra.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final repo = ref.read(repositoryProvider);
    try {
      await CompanyInfo.load();
      final st = await repo.meetingSms({'action': 'status'});
      _configured = st['configured'] == true;
      _sender = '${st['sender'] ?? 'Zypro'}';
      if (m.clientId != null) {
        _contacts = await repo.clientPhoneContacts(m.clientId!);
        final primary = _contacts.where((c) => c.isPrimary).toList();
        final first = primary.isNotEmpty ? primary.first : (_contacts.isNotEmpty ? _contacts.first : null);
        if (first != null) _selected.add(first.phone!.trim());
      }
      _log = await repo.meetingSmsLog(m.id);
    } catch (_) {}
    _compose();
    if (mounted) setState(() => _loading = false);
  }

  String _place(bool en) => switch (m.type) {
        MeetingType.online => (m.location ?? '').trim().isNotEmpty ? m.location!.trim() : (en ? 'Online meeting' : 'اجتماع عن بُعد'),
        MeetingType.call => en ? 'Phone call' : 'مكالمة هاتفية',
        MeetingType.inPerson => (m.location ?? '').trim().isNotEmpty ? m.location!.trim() : (en ? 'Zypro office' : 'مكتب Zypro'),
      };

  /// نص الرسالة والتذكير بلغة مختارة؛ يمكن تعديلهما قبل الإرسال
  void _compose() {
    final en = _lang == 'en';
    final day = DateFormat('EEEE d MMMM', en ? 'en' : 'ar').format(m.startAt);
    final time = DateFormat('h:mm a', en ? 'en' : 'ar').format(m.startAt);
    final placeLabel = switch (m.type) {
      MeetingType.online => en ? 'Link' : 'الرابط',
      MeetingType.call => en ? 'Type' : 'النوع',
      MeetingType.inPerson => en ? 'Location' : 'المكان',
    };
    final ref0 = m.ref != null ? (en ? '\nRef: ${m.ref}' : '\nالمرجع: ${m.ref}') : '';
    final phone = CompanyInfo.phone;
    _body.text = en
        ? 'Dear client, we confirm your meeting with Zypro:\n${m.title}\n$day at $time\n$placeLabel: ${_place(true)}$ref0\nInquiries: $phone'
        : 'عميلنا العزيز، نؤكد موعد اجتماعكم مع Zypro:\n${m.title}\n$day الساعة $time\n$placeLabel: ${_place(false)}$ref0\nللاستفسار: $phone';
    _reminderBody.text = en
        ? 'Reminder: your meeting with Zypro is on $day at $time.\n$placeLabel: ${_place(true)}'
        : 'تذكير: موعد اجتماعكم مع Zypro $day الساعة $time.\n$placeLabel: ${_place(false)}';
  }

  void _addPhone() {
    final p = _extra.text.trim();
    if (p.replaceAll(RegExp(r'\D'), '').length < 9) {
      showSnack(context, tr('اكتب رقم جوال صحيحًا'));
      return;
    }
    setState(() {
      if (!_added.contains(p) && !_contacts.any((c) => c.phone?.trim() == p)) _added.add(p);
      _selected.add(p);
      _extra.clear();
    });
  }

  String _errorText(Object? code) => switch (code) {
        'sms_not_configured' => tr('لم يُضف مفتاح «تقنيات» بعد في إعدادات الخادم (TAQNYAT_API_KEY)'),
        'sms_auth' => tr('رفضت «تقنيات» المفتاح · راجع Bearer Token'),
        'sms_balance' => tr('رصيد الرسائل في «تقنيات» غير كافٍ'),
        'sms_sender' => tr('اسم المرسل غير معتمد في «تقنيات»'),
        'no_recipients' => tr('اختر رقمًا واحدًا على الأقل'),
        'empty_body' => tr('نص الرسالة فارغ'),
        'meeting_not_found' => tr('لم يُعثر على الاجتماع'),
        'reminder_too_soon' => tr('الموعد قريب جدًا لجدولة تذكير'),
        _ => tr('تعذّر الإرسال ({0})', [code ?? '-']),
      };

  Future<void> _send() async {
    final to = _selected.toList();
    if (to.isEmpty) return showSnack(context, tr('اختر رقمًا واحدًا على الأقل'));
    if (_body.text.trim().isEmpty) return showSnack(context, tr('نص الرسالة فارغ'));
    final at = _lead > 0 ? m.startAt.subtract(Duration(minutes: _lead)) : null;
    final ok = await confirmAction(
      context,
      title: tr('إرسال الرسالة؟'),
      message: [
        tr('من {0} إلى:\n{1}', [_sender, to.join('\n')]),
        if (at != null) tr('ويُجدول تذكير يصلهم {0} الساعة {1}.', [DateFormat('EEEE d MMMM', L.code).format(at), DateFormat('h:mm a', L.code).format(at)]),
      ].join('\n\n'),
      confirmLabel: tr('إرسال'),
    );
    if (!ok || !mounted) return;
    setState(() => _sending = true);
    final res = await ref.read(repositoryProvider).meetingSms({
      'action': 'send',
      'meeting_id': m.id,
      'phones': to,
      'body': _body.text.trim(),
      if (at != null && _reminderBody.text.trim().isNotEmpty)
        'reminder': {'body': _reminderBody.text.trim(), 'at': at.toUtc().toIso8601String()},
    });
    if (!mounted) return;
    setState(() => _sending = false);
    if (res['ok'] == true) {
      final r = res['reminder'];
      final msg = r is Map && r['error'] != null
          ? tr('أُرسلت الرسالة، لكن تعذّرت جدولة التذكير: {0}', [_errorText(r['error'])])
          : r is Map && r['scheduled_at'] != null
              ? tr('أُرسلت الرسالة للعميل، وجُدول التذكير')
              : tr('أُرسلت الرسالة للعميل');
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } else {
      showSnack(context, _errorText(res['error']));
    }
  }

  String _logLine(Map<String, dynamic> r) {
    final at = DateTime.tryParse('${r['created_at']}')?.toLocal();
    final sch = DateTime.tryParse('${r['scheduled_at'] ?? ''}')?.toLocal();
    final f = DateFormat('d/M h:mm a', L.code);
    final kind = r['kind'] == 'reminder' ? tr('تذكير') : tr('تفاصيل الموعد');
    final status = switch (r['status']) {
      'sent' => tr('أُرسلت'),
      'scheduled' => tr('مجدول {0}', [sch != null ? f.format(sch) : '']),
      'cancelled' => tr('أُلغي'),
      _ => tr('تعذّر'),
    };
    return '$kind · $status${at != null ? ' · ${f.format(at)}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final phones = <(String, String)>[
      for (final c in _contacts) (c.phone!.trim(), c.name),
      for (final p in _added) (p, ''),
    ];
    final leads = <(int, String)>[
      (0, tr('بدون تذكير')),
      (120, tr('قبل ساعتين')),
      (1440, tr('قبل يوم')),
    ];
    final rtl = _lang == 'ar' ? TextDirection.rtl : TextDirection.ltr;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: _loading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('إرسال الموعد للعميل (SMS)'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(tr('المرسل: {0}', [_sender]), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  if (_configured == false) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.danger.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        tr('لم يُضف مفتاح «تقنيات» بعد (TAQNYAT_API_KEY في أسرار Supabase). جهّز الرسالة الآن وأرسلها بعد الإضافة.'),
                        style: const TextStyle(fontSize: 12, height: 1.5),
                      ),
                    ),
                  ],
                  if (_log.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    for (final r in _log.take(4))
                      Text('• ${_logLine(r)}', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                  const SizedBox(height: 14),
                  Text(tr('المستلمون'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (phones.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        m.clientId == null
                            ? tr('الاجتماع غير مرتبط بعميل · أضف الرقم يدويًا')
                            : tr('لا توجد جهة اتصال لها جوال لهذا العميل · أضف الرقم يدويًا'),
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                  for (final (phone, name) in phones)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selected.contains(phone),
                      onChanged: (v) => setState(() => v == true ? _selected.add(phone) : _selected.remove(phone)),
                      title: Text(name.isEmpty ? phone : name, textDirection: name.isEmpty ? TextDirection.ltr : null),
                      subtitle: name.isEmpty ? null : Text(phone, textDirection: TextDirection.ltr),
                    ),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _extra,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(hintText: tr('إضافة رقم آخر · 05xxxxxxxx'), isDense: true),
                        onSubmitted: (_) => _addPhone(),
                      ),
                    ),
                    IconButton(onPressed: _addPhone, icon: const Icon(Icons.add_circle_outline), tooltip: tr('إضافة')),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Text(tr('لغة الرسالة'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    SegmentedButton<String>(
                      segments: const [ButtonSegment(value: 'ar', label: Text('العربية')), ButtonSegment(value: 'en', label: Text('English'))],
                      selected: {_lang},
                      onSelectionChanged: (s) => setState(() {
                        _lang = s.first;
                        _compose();
                      }),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _body,
                    minLines: 5,
                    maxLines: 10,
                    textDirection: rtl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: tr('نص الرسالة · راجعه وعدّله قبل الإرسال'),
                      helperText: tr('{0} حرف · الرسالة العربية الواحدة 70 حرفًا', [_body.text.length]),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(tr('تذكير قبل الموعد'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, children: [
                    for (final (v, label) in leads)
                      ChoiceChip(
                        label: Text(label),
                        selected: _lead == v,
                        onSelected: (v == 0 || m.startAt.subtract(Duration(minutes: v)).isAfter(DateTime.now().add(const Duration(minutes: 10))))
                            ? (_) => setState(() => _lead = v)
                            : null,
                      ),
                  ]),
                  if (_lead > 0) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _reminderBody,
                      minLines: 2,
                      maxLines: 5,
                      textDirection: rtl,
                      decoration: InputDecoration(labelText: tr('نص التذكير')),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('يُجدول التذكير لدى «تقنيات»، ويُلغى تلقائيًا إن أُجّل الاجتماع أو أُلغي أو تغيّر موعده.'),
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _sending || _configured == false ? null : _send,
                    icon: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sms_outlined),
                    label: Text(tr('إرسال للعميل')),
                  ),
                ],
              ),
            ),
    );
  }
}

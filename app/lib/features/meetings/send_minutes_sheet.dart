import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart' show confirmAction;

/// إرسال ملخص المحضر للعميل بالإيميل (من meetings@zypro.sa عبر دالة send-minutes).
/// يصيغ الذكاء الاصطناعي الملخص، فيراجعه العضو ويعدّله ثم يرسله.
Future<bool?> openSendMinutes(BuildContext context, Meeting m) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (_) => SendMinutesSheet(meeting: m),
  );
}

class SendMinutesSheet extends ConsumerStatefulWidget {
  const SendMinutesSheet({super.key, required this.meeting});
  final Meeting meeting;

  @override
  ConsumerState<SendMinutesSheet> createState() => _SendMinutesSheetState();
}

class _SendMinutesSheetState extends ConsumerState<SendMinutesSheet> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  final _extra = TextEditingController();
  final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  List<Contact> _contacts = const [];
  final Set<String> _selected = {};
  final List<String> _added = [];
  String _lang = L.code;
  bool _copyMe = true;
  bool _loading = true;
  bool _drafting = false;
  bool _sending = false;
  bool? _configured;
  String? _from;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    _extra.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final repo = ref.read(repositoryProvider);
    final cid = widget.meeting.clientId;
    try {
      final results = await Future.wait([
        repo.minutesEmail({'action': 'status'}),
        if (cid != null) repo.clientEmailContacts(cid),
      ]);
      final st = results.first as Map<String, dynamic>;
      _configured = st['configured'] == true;
      _from = st['from'] as String?;
      if (cid != null) {
        _contacts = results[1] as List<Contact>;
        // جهة الاتصال الرئيسية مختارة تلقائيًا
        final primary = _contacts.where((c) => c.isPrimary).toList();
        final first = primary.isNotEmpty ? primary.first : (_contacts.isNotEmpty ? _contacts.first : null);
        if (first != null) _selected.add(first.email!.trim().toLowerCase());
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loading = false);
    _draft();
  }

  Future<void> _draft() async {
    setState(() => _drafting = true);
    final res = await ref.read(repositoryProvider).minutesEmail({
      'action': 'draft',
      'meeting_id': widget.meeting.id,
      'lang': _lang,
    });
    if (!mounted) return;
    setState(() => _drafting = false);
    if (res['subject'] is String && res['body'] is String) {
      _subject.text = res['subject'] as String;
      _body.text = res['body'] as String;
    } else {
      showSnack(context, _errorText(res['error']));
    }
  }

  void _addEmail() {
    final e = _extra.text.trim().toLowerCase();
    if (!_emailRe.hasMatch(e)) {
      showSnack(context, tr('اكتب إيميلًا صحيحًا'));
      return;
    }
    setState(() {
      if (!_added.contains(e) && !_contacts.any((c) => c.email?.trim().toLowerCase() == e)) _added.add(e);
      _selected.add(e);
      _extra.clear();
    });
  }

  String _errorText(Object? code) => switch (code) {
        'smtp_not_configured' => tr('لم يُضبط إيميل الإرسال بعد في إعدادات الخادم'),
        'smtp_auth' => tr('رفضت Google بيانات الدخول لإيميل الإرسال · راجع كلمة مرور التطبيق'),
        'smtp_failed' => tr('تعذّر إرسال الإيميل · حاول مرة أخرى'),
        'empty_minutes' => tr('المحضر فارغ'),
        'no_recipients' => tr('اختر مستلمًا واحدًا على الأقل'),
        'draft_failed' || 'ai_not_configured' => tr('تعذّرت صياغة الملخص · اكتبه بنفسك أو أعد المحاولة'),
        'meeting_not_found' => tr('لم يُعثر على الاجتماع'),
        _ => tr('حدث خطأ غير متوقع ({0})', [code ?? '-']),
      };

  Future<void> _send() async {
    final to = _selected.toList();
    if (to.isEmpty) return showSnack(context, tr('اختر مستلمًا واحدًا على الأقل'));
    if (_subject.text.trim().isEmpty || _body.text.trim().isEmpty) {
      return showSnack(context, tr('العنوان والنص مطلوبان'));
    }
    final ok = await confirmAction(
      context,
      title: tr('إرسال الملخص؟'),
      message: tr('سيُرسل من {0} إلى:\n{1}', [_from ?? 'meetings@zypro.sa', to.join('\n')]),
      confirmLabel: tr('إرسال'),
    );
    if (!ok || !mounted) return;
    setState(() => _sending = true);
    final res = await ref.read(repositoryProvider).minutesEmail({
      'action': 'send',
      'meeting_id': widget.meeting.id,
      'lang': _lang,
      'to': to,
      'subject': _subject.text.trim(),
      'body': _body.text.trim(),
      'copy_me': _copyMe,
    });
    if (!mounted) return;
    setState(() => _sending = false);
    if (res['ok'] == true) {
      refreshAll(ref);
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(SnackBar(content: Text(tr('أُرسل ملخص المحضر للعميل'))));
    } else {
      showSnack(context, _errorText(res['error']));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sentAt = widget.meeting.minutesSentAt;
    final emails = <(String, String)>[
      for (final c in _contacts) (c.email!.trim().toLowerCase(), c.name),
      for (final e in _added) (e, ''),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: _loading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('إرسال ملخص المحضر للعميل'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  if (widget.meeting.ref != null)
                    Text(widget.meeting.ref!, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Text(
                    tr('من: {0}', [_from ?? 'meetings@zypro.sa']),
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  if (sentAt != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      tr('أُرسل سابقًا في {0}', [DateFormat('d/M/yyyy – h:mm a', L.code).format(sentAt.toLocal())]),
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                  if (_configured == false) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tr('لم يُضبط إيميل الإرسال بعد (SMTP_USER و SMTP_PASS في أسرار Supabase). يمكنك تجهيز الملخص الآن والإرسال بعد الضبط.'),
                        style: const TextStyle(fontSize: 12, height: 1.5),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(tr('المستلمون'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (emails.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        widget.meeting.clientId == null
                            ? tr('الاجتماع غير مرتبط بعميل · أضف الإيميل يدويًا')
                            : tr('لا توجد جهة اتصال لها إيميل لهذا العميل · أضف الإيميل يدويًا'),
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                  for (final (email, name) in emails)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selected.contains(email),
                      onChanged: (v) => setState(() => v == true ? _selected.add(email) : _selected.remove(email)),
                      title: Text(name.isEmpty ? email : name),
                      subtitle: name.isEmpty ? null : Text(email, textDirection: TextDirection.ltr),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _extra,
                          keyboardType: TextInputType.emailAddress,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(hintText: tr('إضافة إيميل آخر'), isDense: true),
                          onSubmitted: (_) => _addEmail(),
                        ),
                      ),
                      IconButton(onPressed: _addEmail, icon: const Icon(Icons.add_circle_outline), tooltip: tr('إضافة')),
                    ],
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _copyMe,
                    onChanged: (v) => setState(() => _copyMe = v),
                    title: Text(tr('أرسل نسخة إلى إيميلي')),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(tr('لغة الإيميل'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'ar', label: Text('العربية')),
                          ButtonSegment(value: 'en', label: Text('English')),
                        ],
                        selected: {_lang},
                        onSelectionChanged: _drafting
                            ? null
                            : (s) {
                                setState(() => _lang = s.first);
                                _draft();
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_drafting)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 10),
                          Text(tr('جارٍ صياغة الملخص من المحضر…'), style: TextStyle(color: AppColors.muted)),
                        ],
                      ),
                    )
                  else ...[
                    TextField(
                      controller: _subject,
                      textDirection: _lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
                      decoration: InputDecoration(labelText: tr('عنوان الإيميل')),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _body,
                      minLines: 8,
                      maxLines: 18,
                      textDirection: _lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
                      decoration: InputDecoration(labelText: tr('نص الإيميل · راجعه وعدّله قبل الإرسال')),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: _draft,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: Text(tr('إعادة الصياغة')),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _sending || _drafting || _configured == false ? null : _send,
                    icon: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                    label: Text(tr('إرسال للعميل')),
                  ),
                ],
              ),
            ),
    );
  }
}

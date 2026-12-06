import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/common.dart';
import '../../core/auto_translate.dart';

/// إنهاء متابعة: نتيجة مختصرة، واختياريًا المتابعة التالية
Future<void> showCompleteFollowupSheet(BuildContext context, FollowUp f) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CompleteFollowupSheet(f: f),
  );
}

class _CompleteFollowupSheet extends ConsumerStatefulWidget {
  const _CompleteFollowupSheet({required this.f});
  final FollowUp f;

  @override
  ConsumerState<_CompleteFollowupSheet> createState() => _CompleteFollowupSheetState();
}

class _CompleteFollowupSheetState extends ConsumerState<_CompleteFollowupSheet> {
  final _outcome = TextEditingController();
  late final TextEditingController _nextTitle;
  bool _next = false;
  late FollowupDirection _direction;
  late DateTime _when;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nextTitle = TextEditingController(text: widget.f.title);
    _direction = widget.f.direction;
    final t = DateTime.now().add(const Duration(days: 2));
    _when = DateTime(t.year, t.month, t.day, 10);
  }

  @override
  void dispose() {
    _outcome.dispose();
    _nextTitle.dispose();
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (!mounted) return;
    setState(() => _when = DateTime(date.year, date.month, date.day, time?.hour ?? _when.hour, time?.minute ?? _when.minute));
  }

  Future<void> _save() async {
    if (_next && _nextTitle.text.trim().isEmpty) {
      showSnack(context, tr('اكتب عنوان المتابعة التالية'));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).finishFollowup(
            widget.f.id,
            outcome: _outcome.text.trim(),
            nextTitle: _next ? _nextTitle.text.trim() : null,
            nextDue: _next ? _when : null,
            nextDirection: _next ? _direction : null,
          );
      refreshAll(ref);
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(SnackBar(content: Text(_next ? tr('تمت المتابعة وأُنشئت التالية') : tr('تمت المتابعة'))));
      }
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر التنفيذ: {0}', [e]));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('إنهاء المتابعة'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            AutoText(widget.f.title, style: TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 16),
            TextField(
              controller: _outcome,
              autofocus: true,
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(labelText: tr('ما النتيجة؟ (اختياري)'), hintText: tr('مثال: استلمنا المستند من العميل')),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _next,
              onChanged: (v) => setState(() => _next = v),
              title: Text(tr('إنشاء المتابعة التالية')),
              subtitle: Text(tr('لنفس الشخص ونفس الطلب'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            if (_next) ...[
              TextField(
                controller: _nextTitle,
                minLines: 1,
                maxLines: 2,
                decoration: InputDecoration(labelText: tr('المتابعة التالية')),
              ),
              const SizedBox(height: 12),
              SegmentedButton<FollowupDirection>(
                segments: [for (final d in FollowupDirection.values) ButtonSegment(value: d, label: Text(d.label))],
                selected: {_direction},
                onSelectionChanged: (s) => setState(() => _direction = s.first),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickWhen,
                icon: const Icon(Icons.event_outlined),
                label: Text(tr('الموعد: {0}', ['${relativeDay(_when)} · ${formatTime(_when)}'])),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? tr('جارٍ الحفظ…') : tr('تم')),
            ),
          ],
        ),
      ),
    );
  }
}

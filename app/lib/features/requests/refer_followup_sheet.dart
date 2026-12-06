import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/section_models.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../core/auto_translate.dart';

/// إحالة الطلب إلى متابعة في شاشة «المتابعات» لدى المسؤول عنه
Future<void> showReferFollowupSheet(BuildContext context, RequestDetail d) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReferFollowupSheet(d: d),
  );
}

class _ReferFollowupSheet extends ConsumerStatefulWidget {
  const _ReferFollowupSheet({required this.d});
  final RequestDetail d;

  @override
  ConsumerState<_ReferFollowupSheet> createState() => _ReferFollowupSheetState();
}

class _ReferFollowupSheetState extends ConsumerState<_ReferFollowupSheet> {
  late final TextEditingController _title;
  final _counterpart = TextEditingController();
  FollowupDirection _direction = FollowupDirection.promised;
  late DateTime _when;
  String? _ownerId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.d.item;
    _title = TextEditingController(text: tr('متابعة الطلب #{0}: {1}', [r.number, r.title]));
    final t = DateTime.now().add(const Duration(days: 1));
    _when = DateTime(t.year, t.month, t.day, 10);
    _ownerId = widget.d.assigneeId;
  }

  @override
  void dispose() {
    _title.dispose();
    _counterpart.dispose();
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
    if (_ownerId == null) {
      showSnack(context, tr('حدّد المسؤول أولًا'));
      return;
    }
    if (_title.text.trim().isEmpty) {
      showSnack(context, tr('اكتب العنوان أولًا'));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).referRequestFollowup(
            requestId: widget.d.item.id,
            title: _title.text.trim(),
            dueAt: _when,
            direction: _direction,
            counterpart: _counterpart.text.trim(),
            ownerId: _ownerId,
          );
      refreshAll(ref);
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(SnackBar(content: Text(tr('أُحيل الطلب إلى المتابعات'))));
      }
    } catch (e) {
      final msg = e.toString();
      if (mounted) {
        showSnack(
            context,
            msg.contains('no_assignee')
                ? tr('الطلب بلا مسؤول. حدّد المسؤول أولًا')
                : msg.contains('not_allowed')
                    ? tr('لا تملك صلاحية إحالة هذا الطلب')
                    : tr('تعذّر التنفيذ: {0}', [e]));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final team = ref.watch(teamProvider).valueOrNull ?? const <Profile>[];
    final ids = team.map((p) => p.id).toSet();
    final owner = ids.contains(_ownerId) ? _ownerId : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('إحالة إلى متابعة'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(tr('تظهر في شاشة المتابعات لدى المسؤول ويصله إشعار'),
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 16),
            FormDropdown<String>(
              label: tr('المسؤول عن المتابعة'),
              value: owner,
              allowEmpty: false,
              items: {for (final p in team) p.id: p.name},
              onChanged: (v) => setState(() => _ownerId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              maxLines: 2,
              minLines: 1,
              decoration: InputDecoration(labelText: tr('ماذا يُتابع؟')),
            ),
            const SizedBox(height: 12),
            SegmentedButton<FollowupDirection>(
              segments: [
                for (final d in FollowupDirection.values) ButtonSegment(value: d, label: Text(d.label)),
              ],
              selected: {_direction},
              onSelectionChanged: (s) => setState(() => _direction = s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _counterpart,
              decoration: InputDecoration(labelText: tr('مع من؟ (اختياري)'), hintText: tr('العميل أو الجهة')),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickWhen,
              icon: const Icon(Icons.event_outlined),
              label: Text(tr('الموعد: {0}', ['${relativeDay(_when)} · ${formatTime(_when)}'])),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? tr('جارٍ الحفظ…') : tr('إحالة')),
            ),
          ],
        ),
      ),
    );
  }
}

/// متابعات الطلب: المفتوحة ثم المنجزة بنتائجها (داخل شاشة الطلب)
class RequestFollowupsCard extends ConsumerWidget {
  const RequestFollowupsCard({super.key, required this.requestId});
  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(requestFollowupsProvider(requestId)).valueOrNull ?? const <RequestFollowup>[];
    if (list.isEmpty) return const SizedBox.shrink();
    final open = list.where((f) => !f.isDone).toList();
    final done = list.where((f) => f.isDone).toList();
    final today = dateOnly(DateTime.now());
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: CardBox(
        radius: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('المتابعات'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.subtle)),
            const SizedBox(height: 6),
            for (final f in open)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AutoText(f.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          Text(f.ownerName, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (!dateOnly(f.dueAt).isAfter(today)) Pill.urgent(relativeDay(f.dueAt)) else Pill.neutral(relativeDay(f.dueAt)),
                  ],
                ),
              ),
            if (done.isNotEmpty) ...[
              if (open.isNotEmpty) const Divider(height: 20),
              for (final f in done)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle, size: 18, color: AppColors.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AutoText(f.title, style: TextStyle(fontSize: 13, color: AppColors.subtle)),
                            if (f.outcome != null && f.outcome!.isNotEmpty)
                              Text(tr(f.outcome!), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                            Text(
                              '${f.ownerName}${f.completedAt != null ? ' · ${relativeDay(f.completedAt!)}' : ''}',
                              style: TextStyle(fontSize: 11, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

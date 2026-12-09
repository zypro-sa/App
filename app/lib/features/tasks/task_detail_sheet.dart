import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auto_translate.dart';
import '../../core/formatters.dart';
import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

/// تفاصيل المهمة: من أنشأها، لمن هي، العميل، الطلب، الموعد، الوصف — مع التعديل والحذف حسب الصلاحية.
class TaskDetailSheet extends ConsumerStatefulWidget {
  const TaskDetailSheet({super.key, required this.task});
  final TaskItem task;

  @override
  ConsumerState<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends ConsumerState<TaskDetailSheet> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _editing = false;
  bool _busy = false;

  late final _title = TextEditingController(text: widget.task.title);
  final _desc = TextEditingController();
  String? _clientId;
  DateTime? _due;
  late Priority _priority = widget.task.priority;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(repositoryProvider).taskDetail(widget.task.id);
      if (!mounted) return;
      setState(() {
        _d = d;
        _title.text = d['title'] as String? ?? widget.task.title;
        _desc.text = d['description'] as String? ?? '';
        _clientId = d['client_id'] as String?;
        _due = d['due_at'] == null ? null : DateTime.parse(d['due_at'] as String).toLocal();
        _priority = Priority.from(d['priority'] as String?);
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      showSnack(context, tr('أدخل عنوان المهمة'));
      return;
    }
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => ref.read(repositoryProvider).updateTask(
            widget.task.id,
            title: _title.text.trim(),
            description: _desc.text,
            clientId: _clientId,
            dueAt: _due,
            priority: _priority,
          ),
      success: tr('حُفظت المهمة'),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      refreshAll(ref);
      Navigator.pop(context);
    }
  }

  Future<void> _delete() async {
    final yes = await confirmAction(
      context,
      title: tr('حذف المهمة؟'),
      message: tr('تنتقل المهمة إلى سلة المحذوفات ويمكن استعادتها.'),
      confirmLabel: tr('حذف'),
      destructive: true,
    );
    if (!yes || !mounted) return;
    if (await runAction(context, () => ref.read(repositoryProvider).deleteTask(widget.task.id), success: tr('حُذفت المهمة'))) {
      refreshAll(ref);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final me = ref.watch(profileProvider).valueOrNull;
    final isOwner = me?.role == UserRole.owner;
    final mine = t.assigneeId == me?.id || t.people.any((p) => p.$1 == me?.id);
    final canEdit = isOwner || (me?.can(Permissions.tasksEdit) ?? false) || mine;
    final canDelete = isOwner || (me?.can(Permissions.tasksDelete) ?? false);

    if (_editing) {
      final clients = ref.watch(clientsProvider).valueOrNull ?? const <Client>[];
      return SheetBody(
        title: tr('تعديل المهمة'),
        busy: _busy,
        onSubmit: _save,
        children: [
          TextField(controller: _title, decoration: InputDecoration(labelText: tr('عنوان المهمة'))),
          const SizedBox(height: 10),
          TextField(
            controller: _desc,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(labelText: tr('التفاصيل'), hintText: tr('ما المطلوب في هذه المهمة؟')),
          ),
          const SizedBox(height: 12),
          FormCard(children: [
            FormDropdown<String>(
              label: tr('العميل'),
              value: clients.any((c) => c.id == _clientId) ? _clientId : null,
              emptyLabel: tr('بدون عميل'),
              items: {for (final c in clients) c.id: c.name},
              onChanged: (v) => setState(() => _clientId = v),
            ),
            FormRow(
              label: tr('الموعد'),
              value: _due == null ? tr('بدون موعد') : formatDay(_due!),
              muted: _due == null,
              onTap: () async {
                final v = await pickDate(context, initial: _due);
                if (v != null) setState(() => _due = v);
              },
            ),
            FormDropdown<Priority>(
              label: tr('الأولوية'),
              value: _priority,
              items: {for (final p in Priority.values) p: p.label},
              allowEmpty: false,
              onChanged: (v) => setState(() => _priority = v ?? _priority),
            ),
          ]),
          if (_due != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: () => setState(() => _due = null), child: Text(tr('إزالة الموعد'))),
            ),
        ],
      );
    }

    final d = _d;
    final clientName = d?['client'] is Map ? (d!['client'] as Map)['name'] as String? : t.clientName;
    final req = d?['request'] is Map ? d!['request'] as Map : null;
    final creator = d?['creator'] is Map ? (d!['creator'] as Map)['name'] as String? : null;
    final createdAt = d?['created_at'] == null ? null : DateTime.parse(d!['created_at'] as String).toLocal();
    final desc = (d?['description'] as String? ?? '').trim();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AutoText(t.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  if (canEdit)
                    IconButton(
                      tooltip: tr('تعديل'),
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: d == null ? null : () => setState(() => _editing = true),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [
                Pill.info(t.isDone ? tr('منجزة') : tr('مفتوحة')),
                if (t.priority == Priority.urgent || t.priority == Priority.high) Pill.urgent(t.priority.label),
                if (t.fromMeeting) Pill.info(tr('من اجتماع')),
              ]),
              const SizedBox(height: 12),
              if (_error != null)
                Text(tr('تعذّر تحميل التفاصيل'), style: TextStyle(color: AppColors.urgent))
              else if (d == null)
                const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
              else ...[
                FormCard(children: [
                  FormRow(label: tr('العميل'), value: clientName ?? tr('بدون عميل'), muted: clientName == null),
                  if (req != null) FormRow(label: tr('الطلب'), value: '#${req['number']} · ${req['title'] ?? ''}'),
                  FormRow(label: tr('المسؤول'), value: t.peopleLabel.isEmpty ? '—' : t.peopleLabel),
                  FormRow(label: tr('أنشأها'), value: creator ?? '—', muted: creator == null),
                  FormRow(
                    label: tr('الموعد'),
                    value: t.dueAt == null ? tr('بدون موعد') : formatDay(t.dueAt!),
                    muted: t.dueAt == null,
                  ),
                  FormRow(label: tr('الأولوية'), value: t.priority.label),
                  if (createdAt != null) FormRow(label: tr('تاريخ الإنشاء'), value: formatDay(createdAt)),
                ]),
                const SizedBox(height: 12),
                Text(tr('التفاصيل'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.muted)),
                const SizedBox(height: 6),
                if (desc.isEmpty)
                  Text(
                    canEdit ? tr('لا توجد تفاصيل · اضغط تعديل لإضافتها') : tr('لا توجد تفاصيل'),
                    style: TextStyle(color: AppColors.muted),
                  )
                else
                  AutoText(desc, showSource: true, style: const TextStyle(fontSize: 14, height: 1.6)),
                if (canDelete) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: _delete,
                      icon: Icon(Icons.delete_outline, color: AppColors.urgent),
                      label: Text(tr('حذف المهمة'), style: TextStyle(color: AppColors.urgent)),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

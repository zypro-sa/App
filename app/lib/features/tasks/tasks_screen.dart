import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart' show runAction, showFormSheet;
import '../../widgets/people_picker.dart';
import '../../core/i18n.dart';
import '../../core/auto_translate.dart';
import 'task_detail_sheet.dart';
import '../../widgets/desktop_sidebar.dart' show isDesktopWidth;
import '../../widgets/desktop_table.dart';
import '../quick_add/quick_add_sheet.dart';

/// ٣ · المهام
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _doneByMe = false; // في «المنجزة»: مهامي أم ما أسندته
  int _deskView = 0; // الكمبيوتر: 0 مهامي · 1 أسندتها · 2 منجزة لي · 3 منجزة أسندتها

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mineAsync = ref.watch(tasksProvider(false));
    final teamAsync = ref.watch(tasksProvider(true));
    final mine = mineAsync.valueOrNull;
    final team = teamAsync.valueOrNull;

    final today = dateOnly(DateTime.now());
    final todayTasks = (mine ?? const <TaskItem>[]).where((t) => t.dueAt != null && dateOnly(t.dueAt!) == today).toList();
    final doneToday = todayTasks.where((t) => t.isDone).length;
    final percent = todayTasks.isEmpty ? 0 : (doneToday * 100 / todayTasks.length).round();

    Widget page(List<Widget> children, Future<void> Function() onRefresh) => RefreshIndicator(
          onRefresh: onRefresh,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 100), children: children),
        );

    Widget openList(AsyncValue<List<TaskItem>> v, {required bool team}) => AsyncBody<List<TaskItem>>(
          value: v,
          onRetry: () => ref.invalidate(tasksProvider(team)),
          builder: (list) {
            // المفتوحة فقط — المنجزة لها تبويبها
            final open = list.where((t) => !t.isDone).toList();
            return open.isEmpty
                ? EmptyState(team ? tr('لا توجد مهام مفتوحة لدى الفريق') : tr('لا توجد مهام مفتوحة — أحسنت!'),
                    icon: Icons.check_circle_outline)
                : _GroupedTasks(tasks: open, showAssignee: team);
          },
        );

    final doneAsync = ref.watch(doneTasksProvider(_doneByMe));

    if (isDesktopWidth(context)) {
      final AsyncValue<List<TaskItem>> src = switch (_deskView) {
        0 => mineAsync,
        1 => teamAsync,
        _ => doneAsync,
      };
      final rows = _deskView < 2 ? (src.valueOrNull ?? const <TaskItem>[]).where((t) => !t.isDone).toList() : (src.valueOrNull ?? const <TaskItem>[]);
      String due(TaskItem t) => t.dueAt == null ? '' : '${t.dueAt!.year}-${t.dueAt!.month.toString().padLeft(2, '0')}-${t.dueAt!.day.toString().padLeft(2, '0')}';
      return DesktopTablePage<TaskItem>(
        title: tr('المهام'),
        subtitle: tr('أنجزت {0} من {1} اليوم', [doneToday, todayTasks.length]),
        rows: rows,
        loading: src.isLoading,
        error: src.error,
        onRetry: () => refreshAll(ref),
        idOf: (t) => t.id,
        searchText: (t) => '${t.title} ${t.clientName ?? ''} ${t.peopleLabel} ${t.requestNumber ?? ''}',
        searchHint: tr('بحث في المهام…'),
        exportName: 'zypro-tasks',
        emptyText: _deskView < 2 ? tr('لا توجد مهام مفتوحة') : tr('لم تُنجز أي مهمة بعد'),
        initialSort: 4,
        chips: [
          DeskChip(tr('مهامي {0}', [_openCount(mine)]), selected: _deskView == 0, onTap: () => setState(() => _deskView = 0)),
          DeskChip(tr('أسندتها للفريق {0}', [_openCount(team)]), selected: _deskView == 1, onTap: () => setState(() => _deskView = 1)),
          DeskChip(tr('المنجزة · مهامي'), selected: _deskView == 2, onTap: () => setState(() {
                _deskView = 2;
                _doneByMe = false;
              })),
          DeskChip(tr('المنجزة · أسندتها'), selected: _deskView == 3, onTap: () => setState(() {
                _deskView = 3;
                _doneByMe = true;
              })),
        ],
        actions: [
          IconButton(tooltip: tr('تحديث'), onPressed: () => refreshAll(ref), icon: const Icon(Icons.refresh)),
          FilledButton.icon(
            onPressed: () => showQuickAdd(context, initial: QuickAddType.task),
            icon: const Icon(Icons.add),
            label: Text(tr('مهمة جديدة')),
          ),
        ],
        rowColor: (t) => t.isOverdue ? AppColors.urgentSoft.withValues(alpha: 0.5) : null,
        columns: [
          DeskCol(tr('تم'), flex: 5, cell: (t) => _DeskTaskCheck(t)),
          DeskCol(tr('المهمة'), flex: 34, cell: (t) => AutoText(t.title, maxLines: 1, overflow: TextOverflow.ellipsis), sortKey: (t) => t.title, csv: (t) => t.title),
          DeskCol(tr('العميل'), flex: 16, cell: (t) => deskText(t.clientName), sortKey: (t) => t.clientName ?? '', csv: (t) => t.clientName),
          DeskCol(tr('الطلب'), flex: 8, cell: (t) => deskText(t.requestNumber == null ? null : '#${t.requestNumber}'), sortKey: (t) => t.requestNumber ?? 0, csv: (t) => t.requestNumber?.toString()),
          DeskCol(tr('الموعد'), flex: 12,
              cell: (t) => deskText(t.dueAt == null ? null : (t.isOverdue ? relativeDay(t.dueAt!) : formatShortDate(t.dueAt!)),
                  color: t.isOverdue ? AppColors.urgent : AppColors.muted),
              sortKey: (t) => t.dueAt, csv: due),
          DeskCol(tr('الأولوية'), flex: 10, cell: (t) => t.priority == Priority.urgent ? Pill.urgent(tr('عاجل')) : deskText(t.priority.label, color: AppColors.muted), sortKey: (t) => t.priority.index, csv: (t) => t.priority.label),
          DeskCol(tr('الأشخاص'), flex: 15, cell: (t) => deskText(t.peopleLabel), sortKey: (t) => t.peopleLabel, csv: (t) => t.peopleLabel),
        ],
        onOpen: (t) => showFormSheet(context, TaskDetailSheet(task: t)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('المهام'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            Text(
              tr('أنجزت {0} من {1} اليوم', [doneToday, todayTasks.length]),
              style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: tr('مهامي {0}', [_openCount(mine)])),
            Tab(text: tr('أسندتها للفريق {0}', [_openCount(team)])),
            Tab(text: tr('المنجزة')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          page([
            Row(
              children: [
                Expanded(child: ProgressLine(percent, height: 8)),
                const SizedBox(width: 10),
                Text(tr('{0}٪', [percent]), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.done)),
              ],
            ),
            const SizedBox(height: 14),
            openList(mineAsync, team: false),
          ], () async => refreshAll(ref)),
          page([openList(teamAsync, team: true)], () async => refreshAll(ref)),
          page([
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(tr('مهامي')),
                  selected: !_doneByMe,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _doneByMe = false),
                ),
                ChoiceChip(
                  label: Text(tr('أسندتها للفريق')),
                  selected: _doneByMe,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _doneByMe = true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AsyncBody<List<TaskItem>>(
              value: doneAsync,
              onRetry: () => ref.invalidate(doneTasksProvider(_doneByMe)),
              builder: (list) => list.isEmpty
                  ? EmptyState(tr('لم تُنجز أي مهمة بعد'), icon: Icons.task_alt)
                  : _DoneTasks(tasks: list, showAssignee: _doneByMe),
            ),
          ], () async => refreshAll(ref)),
        ],
      ),
    );
  }

  String _openCount(List<TaskItem>? l) => l == null ? '' : '${l.where((t) => !t.isDone).length}';
}

class _GroupedTasks extends StatelessWidget {
  const _GroupedTasks({required this.tasks, required this.showAssignee});

  final List<TaskItem> tasks;
  final bool showAssignee;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final weekEnd = today.add(const Duration(days: 7));

    final overdue = <TaskItem>[];
    final todayList = <TaskItem>[];
    final week = <TaskItem>[];
    final later = <TaskItem>[];
    final done = <TaskItem>[];

    for (final t in tasks) {
      if (t.isDone && (t.dueAt == null || dateOnly(t.dueAt!) != today)) {
        done.add(t);
      } else if (t.isOverdue) {
        overdue.add(t);
      } else if (t.dueAt != null && dateOnly(t.dueAt!) == today) {
        todayList.add(t);
      } else if (t.dueAt != null && t.dueAt!.isBefore(weekEnd)) {
        week.add(t);
      } else {
        later.add(t);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group(tr('متأخرة'), overdue, color: AppColors.urgent, showAssignee: showAssignee),
        _Group(tr('اليوم'), todayList, showAssignee: showAssignee),
        _Group(tr('هذا الأسبوع'), week, showAssignee: showAssignee),
        _Group(tr('لاحقًا'), later, showAssignee: showAssignee),
        _Group(tr('منجزة مؤخرًا'), done, showAssignee: showAssignee),
      ],
    );
  }
}

/// مهامي المنجزة مجمّعة حسب تاريخ الإنجاز
class _DoneTasks extends StatelessWidget {
  const _DoneTasks({required this.tasks, this.showAssignee = false});
  final List<TaskItem> tasks;
  final bool showAssignee;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final groups = <String, List<TaskItem>>{};
    for (final t in tasks) {
      final d = t.completedAt == null ? null : dateOnly(t.completedAt!);
      final key = d == null
          ? tr('سابقًا')
          : d == today
              ? tr('اليوم')
              : d == today.subtract(const Duration(days: 1))
                  ? tr('أمس')
                  : today.difference(d).inDays < 7
                      ? tr('هذا الأسبوع')
                      : formatPattern('MMMM y', d);
      (groups[key] ??= []).add(t);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in groups.entries) _Group(e.key, e.value, color: AppColors.done, showAssignee: showAssignee),
        if (tasks.length >= 300)
          Text(tr('تظهر آخر ٣٠٠ مهمة منجزة'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.faint)),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.tasks, {Color? color, required this.showAssignee}) : _color = color;

  final String title;
  final List<TaskItem> tasks;
  final Color? _color;
  Color get color => _color ?? AppColors.subtle;
  final bool showAssignee;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('$title · ${tasks.length}',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
          ),
          CardBox(
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                for (var i = 0; i < tasks.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: AppColors.divider),
                  TaskRow(task: tasks[i], showAssignee: showAssignee),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// صف مهمة مع مربع الإنجاز والوسوم.
class TaskRow extends ConsumerWidget {
  const TaskRow({super.key, required this.task, this.showAssignee = false});

  final TaskItem task;
  final bool showAssignee;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    final me = ref.watch(profileProvider).valueOrNull;
    final canReassign = !t.isDone &&
        (me?.can(Permissions.tasksAssign) ?? false) &&
        (t.assignedById == me?.id || (me?.can(Permissions.tasksEdit) ?? false));
    final tags = <Widget>[
      if (!t.isDone && t.priority == Priority.urgent) Pill.urgent(tr('عاجل')),
      if (t.requestNumber != null) _Tag('#${t.requestNumber}'),
      if (t.clientName != null) _Tag(t.clientName!),
      if (t.fromMeeting) Pill.info(tr('من اجتماع')),
      if (showAssignee && t.peopleLabel.isNotEmpty) _Tag(t.peopleLabel)
      else if (t.isShared) Pill.info(tr('مشتركة · {0}', [t.people.length])),
      if (t.dueAt != null)
        Text(
          t.isOverdue ? relativeDay(t.dueAt!) : _dueLabel(t.dueAt!),
          style: TextStyle(
            fontSize: 11,
            color: t.isOverdue ? AppColors.urgent : AppColors.muted,
            fontWeight: t.isOverdue ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TaskCheck(
            done: t.isDone,
            overdue: t.isOverdue,
            onChanged: (v) async {
              final repo = ref.read(repositoryProvider);
              final messenger = ScaffoldMessenger.of(context);
              final container = ProviderScope.containerOf(context, listen: false);
              await repo.setTaskDone(t.id, v);
              refreshAll(ref);
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: Text(v ? tr('نُقلت إلى «المنجزة»') : tr('أُعيدت إلى «مهامي»')),
                  action: SnackBarAction(
                    label: tr('تراجع'),
                    onPressed: () async {
                      await repo.setTaskDone(t.id, !v);
                      refreshAllIn(container);
                    },
                  ),
                ));
            },
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showFormSheet(context, TaskDetailSheet(task: t)),
              child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AutoText(
                    t.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: t.isDone ? AppColors.muted : AppColors.ink,
                      decoration: t.isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: tags),
                  ],
                ],
              ),
            ),
            ),
          ),
          if (canReassign)
            IconButton(
              tooltip: tr('المسؤولون'),
              visualDensity: VisualDensity.compact,
              icon: Icon(t.isShared ? Icons.group_outlined : Icons.person_add_alt, size: 20, color: AppColors.muted),
              onPressed: () async {
                final team = ref.read(teamProvider).valueOrNull ?? const <Profile>[];
                final current = [t.assigneeId, for (final p in t.people) if (p.$1 != t.assigneeId) p.$1];
                final v = await pickPeople(
                  context,
                  team: team,
                  selected: current,
                  title: tr('إسناد المهمة'),
                  hint: tr('يمكنك اختيار أكثر من شخص للمهمة نفسها'),
                );
                if (v == null || v.isEmpty || !context.mounted) return;
                if (await runAction(context, () => ref.read(repositoryProvider).setTaskAssignees(t, v), success: tr('حُدّث المسؤولون'))) {
                  refreshAll(ref);
                }
              },
            )
          else
            const SizedBox(width: 10),
        ],
      ),
    );
  }

  String _dueLabel(DateTime d) {
    final day = relativeDay(d);
    final hasTime = d.hour != 0 || d.minute != 0;
    if (day == tr('اليوم')) return hasTime ? formatTime(d) : tr('اليوم');
    return day;
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: AppColors.neutralSoft, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(fontSize: 11, color: AppColors.subtle)),
    );
  }
}

/// مربع الإنجاز في جدول الكمبيوتر
class _DeskTaskCheck extends ConsumerWidget {
  const _DeskTaskCheck(this.t);
  final TaskItem t;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TaskCheck(
        done: t.isDone,
        overdue: t.isOverdue,
        onChanged: (v) async {
          final repo = ref.read(repositoryProvider);
          final messenger = ScaffoldMessenger.of(context);
          final container = ProviderScope.containerOf(context, listen: false);
          await repo.setTaskDone(t.id, v);
          refreshAll(ref);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(v ? tr('نُقلت إلى «المنجزة»') : tr('أُعيدت إلى «مهامي»')),
              action: SnackBarAction(
                label: tr('تراجع'),
                onPressed: () async {
                  await repo.setTaskDone(t.id, !v);
                  refreshAllIn(container);
                },
              ),
            ));
        },
      );
}

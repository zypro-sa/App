import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/desktop_sidebar.dart' show isDesktopWidth;
import '../../widgets/desktop_table.dart';
import '../../core/formatters.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/section_models.dart';
import '../../data/section_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../core/i18n.dart';

/// ٩ · المشاريع
class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  ProjectStatus _status = ProjectStatus.active;

  @override
  Widget build(BuildContext context) {
    final projects = ref.watch(projectsProvider(_status));
    final counts = ref.watch(projectCountsProvider).valueOrNull ?? const {};
    final labels = {
      for (final l in ref.watch(statusLabelsProvider(ConfigEntity.project)).valueOrNull ?? const <StatusLabel>[])
        l.status: l,
    };
    final active = counts[ProjectStatus.active] ?? 0;
    final soon = projects.valueOrNull?.where((p) => (p.daysLeft ?? 99) <= 7 && (p.daysLeft ?? -1) >= 0).length ?? 0;
    final canCreate = ref.watch(profileProvider).valueOrNull?.can(Permissions.projectsManage) ?? false;

    if (isDesktopWidth(context)) {
      String end(Project p) => p.endDate == null ? '' : '${p.endDate!.year}-${p.endDate!.month.toString().padLeft(2, '0')}-${p.endDate!.day.toString().padLeft(2, '0')}';
      return DesktopTablePage<Project>(
        title: tr('المشاريع'),
        subtitle: tr('{0} مشاريع جارية{1}', [active, soon > 0 ? tr(' · {0} يقترب موعده', [soon]) : '']),
        rows: projects.valueOrNull ?? const [],
        loading: projects.isLoading,
        error: projects.error,
        onRetry: () => ref.invalidate(projectsProvider(_status)),
        idOf: (p) => p.id,
        searchText: (p) => '${p.name} ${p.clientName ?? ''} ${p.managerName ?? ''}',
        searchHint: tr('بحث في المشاريع…'),
        exportName: 'zypro-projects',
        emptyText: tr('لا توجد مشاريع هنا'),
        initialSort: 4,
        chips: [
          for (final st in ProjectStatus.values)
            DeskChip('${labels[st.db]?.label ?? st.label} ${counts[st] ?? 0}', selected: st == _status, onTap: () => setState(() => _status = st)),
        ],
        actions: [
          if (canCreate)
            FilledButton.icon(
              onPressed: () => showFormSheet(context, const NewProjectSheet()),
              icon: const Icon(Icons.add),
              label: Text(tr('مشروع جديد')),
            ),
        ],
        columns: [
          DeskCol(tr('المشروع'), flex: 30, cell: (p) => deskText(p.name, weight: FontWeight.w600), sortKey: (p) => p.name, csv: (p) => p.name),
          DeskCol(tr('العميل'), flex: 20, cell: (p) => deskText(p.clientName), sortKey: (p) => p.clientName ?? '', csv: (p) => p.clientName),
          DeskCol(tr('المدير'), flex: 15, cell: (p) => deskText(p.managerName), sortKey: (p) => p.managerName ?? '', csv: (p) => p.managerName),
          DeskCol(tr('الإنجاز'), flex: 15,
              cell: (p) => Row(children: [
                    Expanded(child: ProgressLine(p.progress)),
                    const SizedBox(width: 8),
                    Text('${p.progress}٪', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
              sortKey: (p) => p.progress, csv: (p) => '${p.progress}%'),
          DeskCol(tr('الموعد النهائي'), flex: 14,
              cell: (p) {
                final d = p.daysLeft;
                final warn = d != null && d <= 7 && p.status == ProjectStatus.active;
                return deskText(p.endDate == null ? null : formatShortDate(p.endDate!), color: warn ? AppColors.urgent : AppColors.muted);
              },
              sortKey: (p) => p.endDate, csv: end),
        ],
        onOpen: (p) => context.go('/more/projects/${p.id}'),
      );
    }

    return Scaffold(
      appBar: sectionAppBar(
        tr('المشاريع'),
        subtitle: tr('{0} مشاريع جارية{1}', [active, soon > 0 ? tr(' · {0} يقترب موعده', [soon]) : '']),
        actions: [
          if (canCreate)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: FilledButton.icon(
                onPressed: () => showFormSheet(context, const NewProjectSheet()),
                icon: const Icon(Icons.add, size: 18),
                label: Text(tr('مشروع جديد')),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => refreshSections(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          children: [
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: ProjectStatus.values.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = ProjectStatus.values[i];
                  final sel = s == _status;
                  return ChoiceChip(
                    label: Text('${labels[s.db]?.label ?? s.label} ${counts[s] ?? 0}'),
                    selected: sel,
                    showCheckmark: false,
                    selectedColor: AppColors.inkBlock,
                    labelStyle: TextStyle(color: sel ? AppColors.onInkBlock : AppColors.ink, fontWeight: sel ? FontWeight.w600 : FontWeight.w400),
                    onSelected: (_) => setState(() => _status = s),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            AsyncBody<List<Project>>(
              value: projects,
              onRetry: () => ref.invalidate(projectsProvider(_status)),
              builder: (list) => list.isEmpty
                  ? EmptyState(tr('لا توجد مشاريع هنا'), icon: Icons.folder_open)
                  : Column(
                      children: [
                        for (final p in list) ...[
                          _ProjectCard(p),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard(this.p);
  final Project p;

  @override
  Widget build(BuildContext context) {
    final days = p.daysLeft;
    final urgent = days != null && days >= 0 && days <= 7 && p.status == ProjectStatus.active;
    final late = days != null && days < 0 && p.status == ProjectStatus.active;
    return CardBox(
      borderColor: (urgent || late) ? AppColors.urgentBorder : AppColors.line,
      onTap: () => context.go('/more/projects/${p.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(p.clientName ?? '', style: TextStyle(fontSize: 12, color: AppColors.muted))),
              if (late)
                Pill.urgent(tr('متأخر {0} يومًا', [-days]))
              else if (urgent)
                Pill.urgent(days == 0 ? tr('التسليم اليوم') : tr('التسليم بعد {0} أيام', [days]))
              else if (p.endDate != null)
                Pill.neutral(tr('ينتهي {0}', [formatShortDate(p.endDate!)])),
            ],
          ),
          const SizedBox(height: 8),
          Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: ProgressLine(p.progress, height: 8)),
              const SizedBox(width: 10),
              Text(tr('{0}٪', [p.progress]), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  p.nextMilestone != null
                      ? tr('المرحلة التالية: {0}', [p.nextMilestone])
                      : (p.milestonesTotal > 0 ? tr('{0} من {1} مراحل', [p.milestonesDone, p.milestonesTotal]) : tr('لم تُضف مراحل بعد')),
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              if (p.managerName != null && p.managerName!.isNotEmpty) Avatar(p.managerName!.substring(0, 1)),
            ],
          ),
        ],
      ),
    );
  }
}

/// نافذة مشروع جديد.
class NewProjectSheet extends ConsumerStatefulWidget {
  const NewProjectSheet({super.key, this.clientId});
  final String? clientId;

  @override
  ConsumerState<NewProjectSheet> createState() => _NewProjectSheetState();
}

class _NewProjectSheetState extends ConsumerState<NewProjectSheet> {
  final _name = TextEditingController();
  late String? _clientId = widget.clientId;
  String? _managerId;
  DateTime? _end;
  num? _value;
  final Map<String, dynamic> _custom = {};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(FieldConfig cfg) async {
    final missing = _name.text.trim().isEmpty
        ? tr('اكتب اسم المشروع')
        : _clientId == null
            ? tr('اختر العميل')
            : (cfg.isRequired('end_date') && _end == null)
                ? tr('حدّد تاريخ التسليم')
                : (cfg.isRequired('contract_value') && _value == null)
                    ? tr('أدخل قيمة العقد')
                    : missingRequired(cfg.customVisible, _custom);
    if (missing != null) {
      showSnack(context, missing);
      return;
    }
    setState(() => _busy = true);
    final repo = ref.read(sectionRepoProvider);
    String? id;
    final ok = await runAction(context, () async {
      id = await repo.createProject(
        name: _name.text.trim(),
        clientId: _clientId!,
        managerId: _managerId,
        endDate: _end,
        contractValue: _value,
        custom: _custom,
      );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      refreshSections(ref);
      Navigator.pop(context);
      if (id != null) context.go('/more/projects/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final clients = ref.watch(clientsProvider).valueOrNull ?? const <Client>[];
    final team = ref.watch(teamProvider).valueOrNull ?? const <Profile>[];
    final cfg = ref.watch(fieldConfigProvider(ConfigEntity.project)).valueOrNull ?? FieldConfig(const []);

    return SheetBody(
      title: tr('مشروع جديد'),
      busy: _busy,
      onSubmit: () => _save(cfg),
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          decoration: InputDecoration(labelText: cfg.labelOf('name', tr('اسم المشروع'))),
        ),
        const SizedBox(height: 14),
        FormCard(children: [
          FormDropdown<String>(
            label: '${cfg.labelOf('client_id', tr('العميل'))} *',
            value: _clientId,
            items: {for (final c in clients) c.id: c.name},
            onChanged: (v) => setState(() => _clientId = v),
          ),
          FormDropdown<String>(
            label: tr('مدير المشروع'),
            value: _managerId,
            emptyLabel: tr('أنا'),
            items: {for (final p in team) p.id: p.name},
            onChanged: (v) => setState(() => _managerId = v),
          ),
          if (cfg.isVisible('end_date'))
            FormRow(
              label: cfg.labelOf('end_date', tr('تاريخ التسليم')),
              value: _end == null ? tr('اختر') : formatShortDate(_end!),
              onTap: () async {
                final d = await pickDate(context, initial: _end);
                if (d != null) setState(() => _end = d);
              },
            ),
          if (cfg.isVisible('contract_value'))
            FormRow(
              label: cfg.labelOf('contract_value', tr('قيمة العقد')),
              value: _value == null ? tr('أدخل') : money(_value!),
              onTap: () async {
                final v = await promptNumber(context, tr('قيمة العقد'), label: tr('بالريال'));
                if (v != null) setState(() => _value = v);
              },
            ),
          ...customFieldRows(
            context: context,
            fields: cfg.customVisible,
            values: _custom,
            onChanged: (k, v) => setState(() => _custom[k] = v),
          ),
        ]),
      ],
    );
  }
}

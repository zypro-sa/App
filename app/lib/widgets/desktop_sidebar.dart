import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/i18n.dart';
import '../core/permissions.dart';
import '../core/theme.dart';
import '../data/repository.dart' show profileProvider;

/// عرض الكمبيوتر: قائمة جانبية ثابتة بدل الأزرار السفلية (النموذج ١)
const double kDesktopBreakpoint = 1000;
bool isDesktopWidth(BuildContext context) => MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;

class _NavItem {
  const _NavItem(this.label, this.icon, this.path, {this.branch});
  final String label;
  final IconData icon;
  final String path;
  /// فرع من فروع الشريط السفلي (يحفظ حالته عند التنقل)
  final int? branch;
}

class DesktopSidebar extends ConsumerWidget {
  const DesktopSidebar({super.key, required this.shell, required this.path});
  final StatefulNavigationShell shell;
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider).valueOrNull;
    bool can(String k) => p?.can(k) ?? false;
    final items = <_NavItem>[
      _NavItem(tr('اليوم'), Icons.home_outlined, '/home', branch: 0),
      _NavItem(tr('الطلبات'), Icons.inbox_outlined, '/requests', branch: 1),
      _NavItem(tr('المهام'), Icons.check_box_outlined, '/tasks', branch: 2),
      _NavItem(tr('الاجتماعات'), Icons.calendar_today_outlined, '/meetings', branch: 3),
      _NavItem(tr('العملاء'), Icons.people_outline, '/more/clients'),
      _NavItem(tr('المشاريع'), Icons.folder_outlined, '/more/projects'),
      _NavItem(tr('المتابعات'), Icons.schedule, '/more/followups'),
      if (can(Permissions.documentsView) || can(Permissions.documentsAdd))
        _NavItem(tr('المستندات'), Icons.description_outlined, '/more/documents'),
      if (can(Permissions.financeManage)) _NavItem(tr('المالية'), Icons.receipt_long_outlined, '/more/finance'),
      if (can(Permissions.marketingView) || can(Permissions.marketingAdd))
        _NavItem(tr('التسويق'), Icons.campaign_outlined, '/more/marketing'),
      if (can(Permissions.calculatorView)) _NavItem(tr('الحاسبة العقارية'), Icons.calculate_outlined, '/more/calculator'),
      _NavItem(can(Permissions.reportsView) ? tr('التقارير') : tr('تقريري'), Icons.bar_chart, '/more/reports'),
      _NavItem(tr('الملاحظات'), Icons.sticky_note_2_outlined, '/more/notes'),
    ];
    // الأطول تطابقًا هو المحدد (/more/clients قبل /more)
    String? selected;
    for (final it in items) {
      if ((path == it.path || path.startsWith('${it.path}/')) && (selected == null || it.path.length > selected.length)) {
        selected = it.path;
      }
    }
    final moreSelected = selected == null && path.startsWith('/more');

    void go(_NavItem it) {
      if (it.branch != null) {
        shell.goBranch(it.branch!, initialLocation: it.branch == shell.currentIndex);
      } else {
        context.go(it.path);
      }
    }

    const bg = Color(0xFF34343F);
    return Container(
      width: 232,
      color: bg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              // القائمة الجانبية داكنة دائمًا: نستخدم الشعار الفاتح
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Image.asset('assets/brand/zypro_wordmark_light.png', height: 34, semanticLabel: 'Zypro'),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final it in items)
                    _SideTile(label: it.label, icon: it.icon, selected: selected == it.path, onTap: () => go(it)),
                  const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(color: Color(0xFF4A4A57), height: 1)),
                  _SideTile(
                    label: tr('المزيد والإعدادات'),
                    icon: Icons.grid_view_outlined,
                    selected: moreSelected,
                    onTap: () => shell.goBranch(4, initialLocation: true),
                  ),
                ],
              ),
            ),
            if (p != null)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => context.go('/more/account'),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF4A4A57)))),
                    child: Row(children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: AppColors.accent,
                        child: Text(p.initial, style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                          if ((p.jobTitle ?? '').isNotEmpty)
                            Text(p.jobTitle!, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFFC9CBD3), fontSize: 12)),
                        ]),
                      ),
                      IconButton(
                        tooltip: tr('تسجيل الخروج'),
                        icon: const Icon(Icons.logout, color: Color(0xFFC9CBD3), size: 20),
                        onPressed: () => _confirmSignOut(context),
                      ),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _confirmSignOut(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('تسجيل الخروج')),
      content: Text(tr('هل تريد تسجيل الخروج من التطبيق؟')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('تسجيل الخروج'))),
      ],
    ),
  );
  if (ok == true) await Supabase.instance.client.auth.signOut();
}

class _SideTile extends StatelessWidget {
  const _SideTile({required this.label, required this.icon, required this.selected, required this.onTap});
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onAccent : const Color(0xFFD5D7DE);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? AppColors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          hoverColor: Colors.white.withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: TextStyle(color: fg, fontSize: 14, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

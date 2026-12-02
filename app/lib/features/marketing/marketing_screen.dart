import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'marketing_data.dart';
import 'post_art.dart';

/// التسويق: المنشورات وتقويم المحتوى (للمالك)
class MarketingScreen extends ConsumerStatefulWidget {
  const MarketingScreen({super.key});

  @override
  ConsumerState<MarketingScreen> createState() => _MarketingScreenState();
}

class _MarketingScreenState extends ConsumerState<MarketingScreen> {
  PostStatus? _status;

  @override
  Widget build(BuildContext context) {
    final posts = ref.watch(marketingPostsProvider);
    return Scaffold(
      appBar: sectionAppBar(tr('التسويق'), subtitle: tr('المنشورات وتقويم المحتوى')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-post',
        onPressed: () => context.push('/more/marketing/new'),
        icon: const Icon(Icons.auto_awesome),
        label: Text(tr('منشور جديد')),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(marketingPostsProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final s in [null, ...PostStatus.values])
                  ChoiceChip(
                    label: Text(s?.label ?? tr('الكل')),
                    selected: _status == s,
                    showCheckmark: false,
                    selectedColor: AppColors.inkBlock,
                    labelStyle: TextStyle(color: _status == s ? AppColors.onInkBlock : AppColors.ink),
                    onSelected: (_) => setState(() => _status = s),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            AsyncBody<List<MarketingPost>>(
              value: posts,
              onRetry: () => ref.invalidate(marketingPostsProvider),
              builder: (all) {
                final list = all.where((p) => _status == null || p.status == _status).toList();
                if (list.isEmpty) {
                  return EmptyState(
                    all.isEmpty ? tr('لا توجد منشورات بعد. اضغط «منشور جديد» واكتب الفكرة، والذكاء الاصطناعي يكتب المحتوى ويصمم الصورة.') : tr('لا توجد منشورات بهذه الحالة'),
                    icon: Icons.campaign_outlined,
                  );
                }
                final today = DateUtils.dateOnly(DateTime.now());
                final upcoming = list.where((p) => p.status != PostStatus.published && p.scheduledFor != null && !p.scheduledFor!.isBefore(today)).toList();
                final late = list.where((p) => p.status != PostStatus.published && p.scheduledFor != null && p.scheduledFor!.isBefore(today)).toList();
                final noDate = list.where((p) => p.status != PostStatus.published && p.scheduledFor == null).toList();
                final done = list.where((p) => p.status == PostStatus.published).toList()
                  ..sort((a, b) => (b.publishedAt ?? b.updatedAt ?? today).compareTo(a.publishedAt ?? a.updatedAt ?? today));
                Widget group(String title, List<MarketingPost> g) => g.isEmpty
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8, top: 4),
                            child: Text('$title · ${g.length}', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted)),
                          ),
                          for (final p in g) ...[_PostCard(p), const SizedBox(height: 10)],
                          const SizedBox(height: 8),
                        ],
                      );
                return Column(children: [
                  group(tr('فات موعدها'), late),
                  group(tr('القادمة'), upcoming),
                  group(tr('بدون موعد'), noDate),
                  group(tr('المنشورة'), done),
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard(this.p);
  final MarketingPost p;

  @override
  Widget build(BuildContext context) {
    final pill = switch (p.status) {
      PostStatus.draft => Pill(p.status.label, fg: AppColors.muted, bg: AppColors.neutralSoft),
      PostStatus.approved => Pill.info(p.status.label),
      PostStatus.published => Pill.done(p.status.label),
    };
    final when = p.status == PostStatus.published && p.publishedAt != null
        ? p.publishedAt!
        : p.scheduledFor;
    return CardBox(
      onTap: () => context.push('/more/marketing/${p.id}'),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 64,
              height: 64,
              child: FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: PostArt(post: p)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.4)),
                const SizedBox(height: 4),
                Text(
                  [p.kind.label, p.format.label, if (when != null) '${when.year}/${when.month}/${when.day}'].join(' · '),
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          pill,
        ],
      ),
    );
  }
}

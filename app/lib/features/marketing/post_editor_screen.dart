import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/company_info.dart';
import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/web/web_tools.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../data/repository.dart' show profileProvider;
import 'marketing_data.dart';
import 'voice_picker.dart';
import 'post_art.dart';
import 'post_icons.dart';
import 'service_picker.dart';

/// تصميم منشور: الموضوع ← كتابة بالذكاء الاصطناعي ← معاينة وتعديل ← تنزيل/مشاركة ← اعتماد وجدولة
class PostEditorScreen extends ConsumerStatefulWidget {
  const PostEditorScreen({super.key, required this.postId});
  final String postId; // 'new' أو المعرّف

  @override
  ConsumerState<PostEditorScreen> createState() => _PostEditorScreenState();
}

class _PostEditorScreenState extends ConsumerState<PostEditorScreen> {
  MarketingPost? _p;
  final _artKey = GlobalKey();
  final _topic = TextEditingController();
  final _title = TextEditingController();
  final _tag = TextEditingController();
  final _headline = TextEditingController();
  final _subline = TextEditingController();
  final _cta = TextEditingController();
  final _source = TextEditingController();
  final _caption = TextEditingController();
  final _hashtags = TextEditingController();
  final _bullets = List.generate(4, (_) => TextEditingController());
  bool _writing = false;
  bool _saving = false;
  bool _dirty = false;
  List<int> _services = [];
  String _icon = '';
  List<String> _icons = [];

  @override
  void dispose() {
    for (final c in [_topic, _title, _tag, _headline, _subline, _cta, _source, _caption, _hashtags, ..._bullets]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(MarketingPost p) {
    _p = p;
    _title.text = p.title;
    _fillContent(p.content);
    _caption.text = p.caption;
    _hashtags.text = p.hashtags.join(' ');
  }

  void _fillContent(PostContent c) {
    if (c.services.isNotEmpty) _services = [...c.services];
    _icon = c.icon;
    _icons = [...c.icons];
    _tag.text = c.tag;
    _headline.text = c.headline;
    _subline.text = c.subline;
    _cta.text = c.cta;
    _source.text = c.source;
    for (var i = 0; i < 4; i++) {
      _bullets[i].text = i < c.bullets.length ? c.bullets[i] : '';
    }
  }

  /// يقرأ الحقول إلى الكائن (تُستدعى قبل المعاينة والحفظ)
  void _sync() {
    final p = _p!;
    p.title = _title.text;
    p.content = PostContent(
      tag: _tag.text,
      headline: _headline.text,
      subline: _subline.text,
      cta: _cta.text,
      source: _source.text,
      bullets: _bullets.map((c) => c.text).where((t) => t.trim().isNotEmpty).toList(),
      services: p.kind == PostKind.offer ? [..._services] : const [],
      icon: _icon,
      icons: [..._icons],
    );
    p.caption = _caption.text;
    p.hashtags = _hashtags.text
        .split(RegExp(r'[\s,،]+'))
        .map((h) => h.trim())
        .where((h) => h.isNotEmpty)
        .map((h) => h.startsWith('#') ? h : '#$h')
        .toList();
  }

  void _changed() => setState(() {
        _sync();
        _dirty = true;
      });

  Future<void> _write() async {
    final names = _serviceNames();
    final topic = _topic.text.trim().isNotEmpty
        ? _topic.text.trim()
        : (_p!.kind == PostKind.offer && names.isNotEmpty ? names.join('، ') : _headline.text.trim());
    if (topic.length < 3) {
      showSnack(context, tr('اكتب موضوع المنشور أولًا'));
      return;
    }
    _sync();
    setState(() => _writing = true);
    try {
      final r = await ref.read(marketingRepoProvider).write(
            topic: topic,
            kind: _p!.kind,
            lang: _p!.lang,
            format: _p!.format,
            services: _p!.kind == PostKind.offer ? _services : const [],
            current: _topic.text.trim().isEmpty && _services.isEmpty ? _p!.content : null,
          );
      if (!mounted) return;
      setState(() {
        final keep = [..._services];
        _fillContent(r.content);
        _services = keep;
        _caption.text = r.caption;
        _hashtags.text = r.hashtags.join(' ');
        if (_title.text.trim().isEmpty) _title.text = topic.length > 60 ? '${topic.substring(0, 60)}…' : topic;
        _sync();
        _dirty = true;
      });
    } catch (e) {
      if (mounted) showSnack(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  List<String> _serviceNames() {
    final tree = ref.read(servicesTreeProvider).valueOrNull ?? const <ServiceNode>[];
    return [for (final id in _services) ...tree.where((n) => n.id == id).map((n) => n.name)];
  }

  Future<void> _pickServices() async {
    final r = await pickServices(context, _services);
    if (r == null || !mounted) return;
    setState(() {
      _services = r;
      _sync();
      _dirty = true;
    });
  }

  /// اختيار الأيقونة الرئيسية (main) أو الأيقونات الصغيرة (حتى ٣)
  Future<void> _pickIcons({required bool main}) async {
    var picked = main ? <String>[if (_icon.isNotEmpty) _icon] : [..._icons];
    final ok = await showFormSheet<bool>(
      context,
      StatefulBuilder(
        builder: (ctx, setSheet) => SheetBody(
          title: main ? tr('الأيقونة الرئيسية') : tr('أيقونات صغيرة (حتى ٣)'),
          submitLabel: tr('تم'),
          onSubmit: () => Navigator.pop(ctx, true),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in postIcons.entries)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setSheet(() {
                      if (main) {
                        picked = [e.key];
                      } else if (picked.contains(e.key)) {
                        picked.remove(e.key);
                      } else if (picked.length < 3) {
                        picked.add(e.key);
                      }
                    }),
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: picked.contains(e.key) ? AppColors.accent : AppColors.neutralSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(e.value, color: picked.contains(e.key) ? AppColors.onAccent : AppColors.ink),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      if (main) {
        _icon = picked.isEmpty ? '' : picked.first;
      } else {
        _icons = picked;
      }
      _sync();
      _dirty = true;
    });
  }

  /// فيديو موشن من محتوى المنشور: سيناريو بالذكاء الاصطناعي ← تعليق صوتي (Azure) ← إنتاج في المتصفح (web/motion.js)
  Future<void> _makeVideo() async {
    _sync();
    final p = _p!;
    if (p.content.headline.trim().isEmpty) {
      showSnack(context, tr('اكتب محتوى المنشور أولًا'));
      return;
    }
    if (!kIsWeb) {
      showSnack(context, tr('إنشاء الفيديو متاح من التطبيق على المتصفح'));
      return;
    }
    var voice = 'male', music = true, sfx = true, subs = true, template = 'service';
    final sizes = <String>{p.format.db};
    await CompanyInfo.load();
    if (!mounted) return;
    final isEn = p.lang == 'en';
    var dialect = CompanyInfo.videoDialect;
    var voiceId = CompanyInfo.videoVoiceId;
    final go = await showFormSheet<bool>(
      context,
      StatefulBuilder(
        builder: (ctx, setSheet) => SheetBody(
          title: tr('إنشاء فيديو'),
          submitLabel: tr('إنشاء الفيديو'),
          onSubmit: () {
            primeAudio(); // يجب أن تكون مباشرة عند الضغط
            Navigator.pop(ctx, true);
          },
          children: [
            Text(p.lang == 'en' ? tr('التعليق: إنجليزي') : tr('التعليق: عربي (لهجة سعودية)'), style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 10),
            Text(tr('قالب الفيديو'), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in const ['service', 'problem', 'before_after', 'mistakes'])
                ChoiceChip(
                  label: Text(_templateLabel(t)),
                  selected: template == t,
                  onSelected: (_) => setSheet(() => template = t),
                ),
            ]),
            const SizedBox(height: 4),
            Text(_templateHint(template), style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 10),
            if (!isEn) ...[
              Text(tr('لهجة التعليق الصوتي'), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'saudi', label: Text(tr('سعودية'))),
                  ButtonSegment(value: 'msa', label: Text(tr('فصحى'))),
                ],
                selected: {dialect},
                onSelectionChanged: (v) => setSheet(() => dialect = v.first),
              ),
              const SizedBox(height: 10),
              if (dialect == 'saudi') ...[
                VoicePicker(value: voiceId, onChanged: (v) => voiceId = v),
                const SizedBox(height: 10),
              ],
            ],
            // صوت فهد رجالي؛ اختيار رجل/امرأة للفصحى والإنجليزي
            if (isEn || dialect == 'msa')
              SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [ButtonSegment(value: 'male', label: Text(tr('صوت رجل'))), ButtonSegment(value: 'female', label: Text(tr('صوت امرأة')))],
              selected: {voice},
              onSelectionChanged: (v) => setSheet(() => voice = v.first),
            ),
            const SizedBox(height: 10),
            Text(tr('المقاسات'), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            // يمكن اختيار أكثر من مقاس: تُنتج كلها في نفس الوقت بلا انتظار إضافي
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in const ['story', 'square', 'wide'])
                FilterChip(
                  label: Text(_sizeLabel(f)),
                  selected: sizes.contains(f),
                  onSelected: (on) => setSheet(() {
                    if (on) {
                      sizes.add(f);
                    } else if (sizes.length > 1) {
                      sizes.remove(f);
                    }
                  }),
                ),
            ]),
            const SizedBox(height: 4),
            Text(tr('اختر أكثر من مقاس لإنتاجها كلها مرة واحدة.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: music, onChanged: (v) => setSheet(() => music = v), title: Text(tr('موسيقى خلفية هادئة'))),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: sfx, onChanged: (v) => setSheet(() => sfx = v), title: Text(tr('مؤثرات صوتية'))),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: subs, onChanged: (v) => setSheet(() => subs = v), title: Text(tr('ترجمة متحركة كلمة بكلمة')), subtitle: Text(tr('أغلب المشاهدين يتصفحون والصوت مغلق'), style: TextStyle(fontSize: 12, color: AppColors.muted))),
            Text(tr('يستغرق الإنتاج قدر مدة المقطع تقريبًا (١٥–٢٥ ثانية). أبقِ الشاشة مفتوحة حتى يكتمل.'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    final status = ValueNotifier<String>(tr('يكتب سيناريو الفيديو…'));
    var dialogOpen = false;
    void openDialog() {
      if (dialogOpen || !mounted) return;
      dialogOpen = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          content: Row(children: [
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
            const SizedBox(width: 16),
            Expanded(child: ValueListenableBuilder<String>(valueListenable: status, builder: (_, v, __) => Text(v))),
          ]),
        ),
      );
    }
    void closeDialog() {
      if (dialogOpen && mounted) Navigator.of(context, rootNavigator: true).pop();
      dialogOpen = false;
    }
    openDialog();
    try {
      final repo = ref.read(marketingRepoProvider);
      await CompanyInfo.load();
      final sc = await repo.videoScript(p, template: template, dialect: isEn ? 'msa' : dialect);
      // ثلاث بدايات بديلة: يختار المستخدم ما يوقف المشاهد في أول ثانية ونصف
      final hooks = [
        for (final k in ['hook_a', 'hook_b', 'hook_c'])
          if ((sc[k] ?? '').trim().isNotEmpty) (text: sc[k]!.trim(), vo: (sc['${k}_vo'] ?? '').trim(), style: sc['${k}_style'] ?? ''),
      ];
      if (hooks.isNotEmpty) {
        sc['hook'] = hooks.first.text;
        sc['hook_vo'] = hooks.first.vo;
      }
      final c = p.content;
      final en = p.lang == 'en';
      List<String> lines(String k) => (sc[k] ?? '').split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).take(3).toList();
      final mainIcon = (c.icons.isNotEmpty ? postIcon(c.icons.first) : Icons.workspace_premium_rounded).codePoint;
      final hook = {'k': 'hook', 'tag': c.tag, 'text': sc['hook'] ?? c.headline, 'vo': sc['hook_vo'] ?? '', 'icon': postIcon(c.icon.isEmpty ? null : c.icon).codePoint, 'min': 2.4};
      Map<String, dynamic> title(String vo) => {'k': 'title', 'text': c.headline, 'sub': c.subline, 'vo': vo, 'icon': mainIcon, 'min': 3.2};
      final bullets = <Map<String, dynamic>>[
        if (c.bullets.isNotEmpty)
          {'k': 'list', 'text': sc['list_title'] ?? '', 'items': c.bullets.take(4).toList(), 'vo': sc['list_vo'] ?? '', 'min': 1.0 + c.bullets.take(4).length * 1.1},
      ];
      final cta = {
        // زر الدعوة وسطر الختام من هوية الفيديو الثابتة (لوحة التحكم)
        'k': 'cta', 'text': en ? CompanyInfo.videoCtaEn : CompanyInfo.videoCtaAr,
        'url': CompanyInfo.website, 'vo': sc['cta_vo'] ?? '', 'icon': Icons.verified_rounded.codePoint, 'min': 3.0,
      };
      final fixedOutro = en ? CompanyInfo.videoOutroVoEn : CompanyInfo.videoOutroVoAr;
      final logo = {
        'k': 'logo', 'sub': en ? CompanyInfo.videoTaglineEn : CompanyInfo.videoTaglineAr,
        'vo': fixedOutro.isNotEmpty ? fixedOutro : (sc['outro_vo'] ?? ''), 'min': 2.6,
      };
      final before = lines('before_items'), after = lines('after_items'), mistakes = lines('mistakes');
      final scenes = <Map<String, dynamic>>[
        hook,
        ...switch (template) {
          'problem' when (sc['problem_text'] ?? '').trim().isNotEmpty => [
              {
                'k': 'title', 'tone': 'warn', 'text': sc['problem_text']!.trim(), 'sub': sc['problem_sub'] ?? '', 'vo': sc['problem_vo'] ?? '',
                'icon': Icons.priority_high_rounded.codePoint, 'min': 3.0,
              },
              title(sc['solution_vo'] ?? sc['title_vo'] ?? ''),
              ...bullets,
            ],
          'before_after' when before.isNotEmpty && after.isNotEmpty => [
              title(sc['title_vo'] ?? ''),
              {
                'k': 'ba', 'before': before, 'after': after, 'vo': sc['ba_vo'] ?? '', 'min': 4.5,
                'labels': {'before': en ? 'Before' : 'قبل', 'after': en ? 'After Zypro' : 'بعد Zypro'},
              },
            ],
          'mistakes' when mistakes.isNotEmpty => [
              {'k': 'list', 'mark': 'x', 'text': sc['mistakes_title'] ?? '', 'items': mistakes, 'vo': sc['mistakes_vo'] ?? '', 'min': 1.0 + mistakes.length * 1.2},
              title(sc['fix_vo'] ?? sc['title_vo'] ?? ''),
            ],
          _ => [title(sc['title_vo'] ?? ''), ...bullets],
        },
        cta,
        logo,
      ];
      // مراجعة السيناريو: اختيار البداية وتعديل كل جملة يقولها المعلّق قبل إنتاج الصوت
      closeDialog();
      if (!mounted) return;
      final ok = await _reviewScript(scenes, hooks);
      if (ok != true || !mounted) return;
      openDialog();
      status.value = tr('يجهّز التعليق الصوتي…');
      final audio = await repo.voiceover(lang: p.lang, voice: voice, dialect: isEn ? 'msa' : dialect, voiceId: !isEn && dialect == 'saudi' ? voiceId : '', texts: [for (final x in scenes) '${x['vo']}']);
      closeDialog();
      if (!mounted) return;
      if (audio == null) showSnack(context, tr('التعليق الصوتي غير مفعّل بعد؛ سيُنتج الفيديو بنص على الشاشة'));
      final cfg = {
        'lang': p.lang,
        'format': ['story', 'square', 'wide'].firstWhere(sizes.contains),
        'formats': [for (final f in const ['story', 'square', 'wide']) if (sizes.contains(f)) f],
        'music': music,
        'sfx': sfx,
        'captions': subs,
        'brand': {'accent': CompanyInfo.videoAccent, 'url': CompanyInfo.website, 'phone': CompanyInfo.phone, 'contact': CompanyInfo.videoShowContact},
        'audio': audio ?? const [],
        'scenes': scenes,
        'wordmark': 'assets/assets/brand/zypro_wordmark_light.png',
        'fileName': _fileName.replaceAll('.png', '').replaceFirst('zypro-${p.format.db}', 'zypro-video'),
        'shareText': [_caption.text.trim(), p.hashtags.join(' ')].where((t) => t.isNotEmpty).join('\n\n'),
        'labels': {
          'preparing': tr('يجهّز المشاهد…'),
          'recording': tr('يُنتج الفيديو… أبقِ الشاشة مفتوحة'),
          'ready': tr('الفيديو جاهز'),
          'webmNote': tr('متصفحك يحفظ بصيغة WebM؛ للحصول على MP4 استخدم Safari أو أحدث Chrome'),
          'download': tr('تنزيل'),
          'formats': {for (final f in const ['story', 'square', 'wide']) f: _sizeShort(f)},
          'share': tr('مشاركة'),
          'close': tr('إغلاق'),
          'cancel': tr('إلغاء'),
        },
      };
      final r = await makeVideo(jsonEncode(cfg));
      if (!mounted) return;
      if (r.startsWith('error:')) {
        showSnack(context, r.contains('interrupted') ? tr('توقّف إنتاج الفيديو لأن الشاشة قُفلت أو خرجت من التطبيق؛ أعد المحاولة وأبقِ الشاشة مفتوحة') : r.contains('unsupported') ? tr('متصفحك لا يدعم إنتاج الفيديو؛ جرّب أحدث Chrome أو Safari') : '${tr('تعذّر إنتاج الفيديو، حاول مرة أخرى')} (${r.substring(6).trim()})');
      }
    } catch (e) {
      closeDialog();
      if (mounted) showSnack(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      status.dispose();
    }
  }

  String _sceneLabel(Map<String, dynamic> sc) => switch (sc['k']) {
        'hook' => tr('البداية'),
        'title' => sc['tone'] == 'warn' ? tr('المشكلة') : tr('الخدمة'),
        'list' => sc['mark'] == 'x' ? tr('الأخطاء الشائعة') : tr('النقاط'),
        'ba' => tr('قبل وبعد'),
        'cta' => tr('الدعوة'),
        'logo' => tr('الختام'),
        _ => tr('مشهد'),
      };

  /// مراجعة سيناريو الفيديو قبل إنتاج الصوت: اختيار البداية، وتعديل نص البداية على الشاشة،
  /// وتعديل ما يقوله المعلّق في كل مشهد. يعدّل [scenes] مباشرة.
  Future<bool> _reviewScript(List<Map<String, dynamic>> scenes, List<({String text, String vo, String style})> hooks) async {
    var sel = 0;
    final hookText = TextEditingController(text: '${scenes.first['text'] ?? ''}');
    final vo = [for (final sc in scenes) TextEditingController(text: '${sc['vo'] ?? ''}')];
    try {
      final ok = await showFormSheet<bool>(
        context,
        StatefulBuilder(
          builder: (ctx, setSheet) => SheetBody(
            title: tr('مراجعة السيناريو'),
            submitLabel: tr('إنشاء الفيديو'),
            onSubmit: () {
              primeAudio(); // يجب أن تكون مباشرة عند الضغط
              Navigator.pop(ctx, true);
            },
            children: [
              if (hooks.length >= 2) ...[
                Text(tr('أول ثانية ونصف تحدد هل يكمل المشاهد أو يتجاوز. اختر البداية الأقوى:'), style: TextStyle(color: AppColors.muted)),
                for (var i = 0; i < hooks.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setSheet(() {
                        sel = i;
                        hookText.text = hooks[i].text;
                        vo.first.text = hooks[i].vo;
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: sel == i ? AppColors.accent : AppColors.divider, width: sel == i ? 2 : 1),
                          color: sel == i ? AppColors.primarySoft : null,
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_hookStyleLabel(hooks[i].style), style: TextStyle(fontSize: 12, color: AppColors.accentText, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(hooks[i].text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              Text(tr('نص التعليق الصوتي'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(tr('هذا ما سيقوله المعلّق في كل مشهد. عدّل أي جملة قبل الإنتاج، واترك الحقل فارغًا ليبقى المشهد بلا صوت.'),
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 10),
              TextField(
                controller: hookText,
                decoration: InputDecoration(labelText: tr('نص البداية على الشاشة')),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < scenes.length; i++) ...[
                TextField(
                  controller: vo[i],
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(labelText: '🔊 ${_sceneLabel(scenes[i])}'),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      );
      if (ok != true) return false;
      final h = hookText.text.trim();
      if (h.isNotEmpty) scenes.first['text'] = h;
      for (var i = 0; i < scenes.length; i++) {
        scenes[i]['vo'] = vo[i].text.trim();
      }
      return true;
    } finally {
      hookText.dispose();
      for (final c in vo) {
        c.dispose();
      }
    }
  }

  String _sizeLabel(String f) => switch (f) {
        'square' => tr('مربع 1:1 · منشور'),
        'wide' => tr('عريض 16:9 · يوتيوب ولينكدإن'),
        _ => tr('طولي 9:16 · ريلز وتيك توك'),
      };

  String _sizeShort(String f) => switch (f) {
        'square' => '1:1',
        'wide' => '16:9',
        _ => '9:16',
      };

  String _templateLabel(String t) => switch (t) {
        'problem' => tr('مشكلة ← حل'),
        'before_after' => tr('قبل وبعد'),
        'mistakes' => tr('٣ أخطاء شائعة'),
        _ => tr('عرض خدمة'),
      };

  String _templateHint(String t) => switch (t) {
        'problem' => tr('يبدأ بمشكلة يعرفها العميل، ثم يعرض الخدمة كحل.'),
        'before_after' => tr('مقارنة بين حال المنشأة قبل الخدمة وبعدها.'),
        'mistakes' => tr('ثلاثة أخطاء شائعة، ثم كيف تتجنبها مع Zypro. مناسب للمحتوى التثقيفي.'),
        _ => tr('الخدمة ونقاطها ثم الدعوة لطلبها.'),
      };

  String _hookStyleLabel(String s) => switch (s) {
        'question' => tr('سؤال مباشر'),
        'number' => tr('رقم أو حقيقة'),
        'pain' => tr('مشكلة العميل'),
        _ => tr('بداية'),
      };

  Future<bool> _save({PostStatus? status, String? msg}) async {
    _sync();
    final p = _p!;
    final prev = p.status;
    if (status != null) p.status = status;
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      final saved = await ref.read(marketingRepoProvider).save(p);
      p.id = saved.id;
      p.publishedAt = saved.publishedAt;
    }, success: msg ?? tr('حُفظ المنشور'));
    if (!ok) p.status = prev;
    if (mounted) {
      setState(() {
        _saving = false;
        if (ok) _dirty = false;
      });
    }
    if (ok) ref.invalidate(marketingPostsProvider);
    return ok;
  }

  Future<String?> _png() async {
    final boundary = _artKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final img = await boundary.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    return 'data:image/png;base64,${base64Encode(data.buffer.asUint8List())}';
  }

  String get _fileName {
    final t = (_p!.content.headline.trim().isNotEmpty ? _p!.content.headline : 'zypro-post')
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-');
    return 'zypro-${_p!.format.db}-${t.length > 40 ? t.substring(0, 40) : t}.png';
  }

  Future<void> _download() async {
    final url = await _png();
    if (url == null) return;
    downloadDataUrl(_fileName, url);
    if (mounted) showSnack(context, tr('نُزّلت الصورة'));
  }

  Future<void> _share() async {
    final url = await _png();
    if (url == null) return;
    final text = [_caption.text.trim(), _p!.hashtags.join(' ')].where((t) => t.isNotEmpty).join('\n\n');
    final r = await shareImage(_fileName, url, text);
    if (!mounted) return;
    if (r == 'downloaded') showSnack(context, tr('نُزّلت الصورة؛ انسخ النص من خانة نص المنشور'));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _p!.scheduledFor ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (d == null) return;
    setState(() {
      _p!.scheduledFor = d;
      _dirty = true;
    });
  }

  Future<void> _delete() async {
    final id = _p!.id;
    if (id == null) {
      context.pop();
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('حذف المنشور؟')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('حذف'))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    if (await runAction(context, () => ref.read(marketingRepoProvider).delete(id), success: tr('حُذف المنشور'))) {
      ref.invalidate(marketingPostsProvider);
      if (mounted) context.pop();
    }
  }

  bool _can(String k) => ref.watch(profileProvider).valueOrNull?.can(k) ?? false;

  @override
  Widget build(BuildContext context) {
    final canApprove = _can(Permissions.marketingApprove);
    if (_p == null) {
      if (widget.postId == 'new') {
        _load(MarketingPost());
      } else {
        final all = ref.watch(marketingPostsProvider);
        final found = all.valueOrNull?.where((x) => x.id == widget.postId).firstOrNull;
        if (found == null) {
          return Scaffold(
            appBar: sectionAppBar(tr('منشور')),
            body: AsyncBody<List<MarketingPost>>(
              value: all,
              onRetry: () => ref.invalidate(marketingPostsProvider),
              builder: (_) => EmptyState(tr('المنشور غير موجود')),
            ),
          );
        }
        _load(MarketingPost.fromMap({...found.toRow(), 'id': found.id, 'published_at': found.publishedAt?.toIso8601String()}));
      }
    }
    final p = _p!;
    final dateText = p.scheduledFor == null
        ? tr('بدون موعد')
        : '${p.scheduledFor!.year}/${p.scheduledFor!.month}/${p.scheduledFor!.day}';

    Widget field(TextEditingController c, String label, {int lines = 1, int? max}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: c,
            minLines: lines,
            maxLines: lines == 1 ? 1 : lines + 4,
            maxLength: max,
            textDirection: p.lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
            decoration: InputDecoration(labelText: label, counterText: ''),
            onChanged: (_) => _changed(),
          ),
        );

    Widget chips<T>(List<T> values, T selected, String Function(T) label, void Function(T) onSel) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in values)
              ChoiceChip(
                label: Text(label(v)),
                selected: v == selected,
                showCheckmark: false,
                selectedColor: AppColors.inkBlock,
                labelStyle: TextStyle(color: v == selected ? AppColors.onInkBlock : AppColors.ink),
                onSelected: (_) => setState(() {
                  onSel(v);
                  _dirty = true;
                }),
              ),
          ],
        );

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(tr('لديك تعديلات غير محفوظة')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('خروج بدون حفظ'))),
              FilledButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('متابعة التعديل'))),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          setState(() => _dirty = false);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: sectionAppBar(
          p.id == null ? tr('منشور جديد') : tr('تعديل منشور'),
          subtitle: p.status.label,
          actions: [
            if (_can(Permissions.marketingDelete)) IconButton(tooltip: tr('حذف'), onPressed: _delete, icon: const Icon(Icons.delete_outline)),
            FilledButton(
              onPressed: _saving ? null : () => _save(),
              child: Text(tr('حفظ')),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          children: [
            // ١) الموضوع والكتابة بالذكاء الاصطناعي
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('عن ماذا المنشور؟'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 10),
                  chips(PostKind.values, p.kind, (k) => k.label, (k) => p.kind = k),
                  const SizedBox(height: 10),
                  if (p.kind == PostKind.offer) ...[
                    Builder(builder: (_) {
                      ref.watch(servicesTreeProvider);
                      final names = _serviceNames();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (names.isNotEmpty)
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (var i = 0; i < names.length; i++)
                                  InputChip(
                                    label: Text(names[i], style: const TextStyle(fontSize: 13)),
                                    onDeleted: () => setState(() {
                                      _services.removeAt(i);
                                      _sync();
                                      _dirty = true;
                                    }),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 6),
                          OutlinedButton.icon(
                            onPressed: _pickServices,
                            icon: const Icon(Icons.playlist_add),
                            label: Text(names.isEmpty ? tr('اختر الخدمات حسب الجهة والتصنيف') : tr('تعديل الخدمات')),
                          ),
                          if (names.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(tr('يُكتب المحتوى من وصف هذه الخدمات في دفترة'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                            ),
                          const SizedBox(height: 10),
                        ],
                      );
                    }),
                  ],
                  TextField(
                    controller: _topic,
                    minLines: 2,
                    maxLines: 6,
                    decoration: InputDecoration(
                      hintText: p.kind == PostKind.update
                          ? tr('الصق نص التحديث أو رابطه، مثال: قوى تلزم المنشآت بتوثيق العقود قبل…')
                          : (p.kind == PostKind.offer
                              ? tr('ملاحظات إضافية (اختياري)، مثال: موجّه للمنشآت الصغيرة، أو عرض لفترة محدودة')
                              : tr('مثال: عرض على تسجيل الموردين في أرامكو وسابك للمنشآت الصغيرة')),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: _writing ? null : _write,
                    style: FilledButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.onAccent),
                    icon: _writing
                        ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onAccent))
                        : const Icon(Icons.auto_awesome),
                    label: Text(_writing
                        ? tr('يكتب المحتوى…')
                        : (p.content.isEmpty || _topic.text.trim().isNotEmpty || _services.isNotEmpty ? tr('اكتب المحتوى بالذكاء الاصطناعي') : tr('حسّن المحتوى الحالي'))),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ٢) المعاينة
            CardBox(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  chips(PostFormat.values, p.format, (f) => '${f.label} · ${f.where}', (f) => p.format = f),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: chips(PostTemplate.values, p.template, (t) => t.label, (t) => p.template = t)),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [ButtonSegment(value: 'ar', label: Text('ع')), ButtonSegment(value: 'en', label: Text('EN'))],
                        selected: {p.lang},
                        onSelectionChanged: (s) => setState(() {
                          p.lang = s.first;
                          _dirty = true;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: p.format == PostFormat.story ? 560 : 420),
                      child: AspectRatio(
                        aspectRatio: p.format.w / p.format.h,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: FittedBox(
                            child: RepaintBoundary(key: _artKey, child: PostArt(post: p)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(onPressed: _download, icon: const Icon(Icons.download), label: Text(tr('تنزيل الصورة'))),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(onPressed: _share, icon: const Icon(Icons.ios_share), label: Text(tr('مشاركة'))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _makeVideo,
                    style: FilledButton.styleFrom(backgroundColor: AppColors.inkBlock, foregroundColor: AppColors.onInkBlock),
                    icon: const Icon(Icons.movie_creation_outlined),
                    label: Text(tr('إنشاء فيديو (موشن)')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ٣) نصوص التصميم
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('نصوص التصميم'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(tr('الأيقونات'), style: TextStyle(color: AppColors.muted)),
                      const SizedBox(width: 10),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _pickIcons(main: true),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                          child: Icon(postIcon(_icon.isEmpty ? null : _icon), color: AppColors.onAccent),
                        ),
                      ),
                      const SizedBox(width: 8),
                      for (final k in _icons)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _pickIcons(main: false),
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(color: AppColors.neutralSoft, shape: BoxShape.circle),
                              child: Icon(postIcon(k), size: 20, color: AppColors.ink),
                            ),
                          ),
                        ),
                      TextButton(onPressed: () => _pickIcons(main: false), child: Text(_icons.isEmpty ? tr('أضف أيقونات صغيرة') : tr('تعديل'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  field(_tag, tr('الوسم الصغير (مثل: خدمات مميزة)'), max: 40),
                  field(_headline, tr('العنوان الرئيسي'), lines: 2, max: 120),
                  field(_subline, tr('السطر الفرعي'), lines: 2, max: 200),
                  for (var i = 0; i < 4; i++) field(_bullets[i], tr('نقطة {0}', [i + 1]), max: 60),
                  field(_cta, tr('الدعوة (مثل: اطلب الخدمة الآن)'), max: 60),
                  if (p.kind == PostKind.update || _source.text.isNotEmpty) field(_source, tr('المصدر'), max: 120),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ٤) نص المنشور
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(tr('نص المنشور'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: [_caption.text.trim(), p.hashtags.join(' ')].where((t) => t.isNotEmpty).join('\n\n')));
                          showSnack(context, tr('نُسخ النص'));
                        },
                        icon: const Icon(Icons.copy, size: 18),
                        label: Text(tr('نسخ')),
                      ),
                    ],
                  ),
                  field(_caption, tr('النص الذي يُكتب مع الصورة'), lines: 4, max: 2000),
                  field(_hashtags, tr('الوسوم (#)'), max: 300),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ٥) التقويم والاعتماد
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field(_title, tr('اسم داخلي للمنشور (اختياري)'), max: 120),
                  Row(
                    children: [
                      Icon(Icons.event, color: AppColors.muted),
                      const SizedBox(width: 8),
                      Expanded(child: Text(tr('موعد النشر: {0}', [dateText]))),
                      TextButton(onPressed: _pickDate, child: Text(tr('تحديد'))),
                      if (p.scheduledFor != null)
                        IconButton(
                          tooltip: tr('إزالة الموعد'),
                          onPressed: () => setState(() {
                            p.scheduledFor = null;
                            _dirty = true;
                          }),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (canApprove && p.status == PostStatus.draft)
                    FilledButton.icon(
                      onPressed: _saving ? null : () => _save(status: PostStatus.approved, msg: tr('اعتُمد المنشور')),
                      icon: const Icon(Icons.verified_outlined),
                      label: Text(tr('اعتماد المنشور')),
                    ),
                  if (canApprove && p.status == PostStatus.approved)
                    FilledButton.icon(
                      onPressed: _saving ? null : () => _save(status: PostStatus.published, msg: tr('سُجّل كمنشور')),
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(tr('تم نشره')),
                    ),
                  if (canApprove && p.status != PostStatus.draft)
                    TextButton(
                      onPressed: _saving ? null : () => _save(status: PostStatus.draft, msg: tr('أُعيد إلى المسودات')),
                      child: Text(tr('إعادة إلى المسودات')),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/i18n.dart';

/// نوع المنشور
enum PostKind {
  offer('offer', 'ترويج خدمة'),
  update('update', 'تحديث نظامي'),
  tip('tip', 'نصيحة'),
  general('general', 'عام');

  const PostKind(this.db, this.labelAr);
  final String db;
  final String labelAr;
  String get label => tr(labelAr);
  static PostKind from(String? v) => values.firstWhere((e) => e.db == v, orElse: () => offer);
}

/// مقاس الصورة
enum PostFormat {
  square('square', 'مربع', 1080, 1080, 'إنستغرام · لينكدإن'),
  story('story', 'طولي', 1080, 1920, 'ستوري · حالة واتساب'),
  wide('wide', 'عريض', 1200, 675, 'X · لينكدإن');

  const PostFormat(this.db, this.labelAr, this.w, this.h, this.whereAr);
  final String db;
  final String labelAr;
  final double w;
  final double h;
  final String whereAr;
  String get label => tr(labelAr);
  String get where => tr(whereAr);
  static PostFormat from(String? v) => values.firstWhere((e) => e.db == v, orElse: () => square);
}

/// قالب التصميم
enum PostTemplate {
  navy('navy', 'كحلي'),
  light('light', 'فاتح'),
  mint('mint', 'نعناعي');

  const PostTemplate(this.db, this.labelAr);
  final String db;
  final String labelAr;
  String get label => tr(labelAr);
  static PostTemplate from(String? v) => values.firstWhere((e) => e.db == v, orElse: () => navy);
}

enum PostStatus {
  draft('draft', 'مسودة'),
  approved('approved', 'معتمد'),
  published('published', 'منشور');

  const PostStatus(this.db, this.labelAr);
  final String db;
  final String labelAr;
  String get label => tr(labelAr);
  static PostStatus from(String? v) => values.firstWhere((e) => e.db == v, orElse: () => draft);
}

/// محتوى التصميم نفسه
class PostContent {
  PostContent({
    this.headline = '',
    this.subline = '',
    this.bullets = const [],
    this.cta = '',
    this.tag = '',
    this.source = '',
    this.services = const [],
    this.icon = '',
    this.icons = const [],
  });

  String headline;
  String subline;
  List<String> bullets;
  String cta;
  String tag;
  String source;
  List<int> services; // خدمات دفترة التي بُني عليها المنشور
  String icon; // الأيقونة الرئيسية في التصميم (مفاتيح post_icons.dart)
  List<String> icons; // أيقونات صغيرة حولها

  bool get isEmpty => headline.trim().isEmpty && subline.trim().isEmpty;

  factory PostContent.fromMap(Map<String, dynamic>? m) => PostContent(
        headline: (m?['headline'] ?? '') as String,
        subline: (m?['subline'] ?? '') as String,
        bullets: ((m?['bullets'] ?? const []) as List).map((e) => '$e').toList(),
        cta: (m?['cta'] ?? '') as String,
        tag: (m?['tag'] ?? '') as String,
        source: (m?['source'] ?? '') as String,
        services: ((m?['services'] ?? const []) as List).map((e) => int.tryParse('$e') ?? 0).where((e) => e > 0).toList(),
        icon: (m?['icon'] ?? '') as String,
        icons: ((m?['icons'] ?? const []) as List).map((e) => '$e').toList(),
      );

  Map<String, dynamic> toMap() => {
        'headline': headline.trim(),
        'subline': subline.trim(),
        'bullets': bullets.map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        'cta': cta.trim(),
        'tag': tag.trim(),
        'source': source.trim(),
        if (services.isNotEmpty) 'services': services,
        if (icon.isNotEmpty) 'icon': icon,
        if (icons.isNotEmpty) 'icons': icons,
      };
}

class MarketingPost {
  MarketingPost({
    this.id,
    this.title = '',
    this.kind = PostKind.offer,
    this.lang = 'ar',
    this.format = PostFormat.square,
    this.template = PostTemplate.navy,
    PostContent? content,
    this.caption = '',
    this.hashtags = const [],
    this.status = PostStatus.draft,
    this.scheduledFor,
    this.publishedAt,
    this.updatedAt,
  }) : content = content ?? PostContent();

  String? id;
  String title;
  PostKind kind;
  String lang;
  PostFormat format;
  PostTemplate template;
  PostContent content;
  String caption;
  List<String> hashtags;
  PostStatus status;
  DateTime? scheduledFor;
  DateTime? publishedAt;
  DateTime? updatedAt;

  String get displayTitle =>
      title.trim().isNotEmpty ? title.trim() : (content.headline.trim().isNotEmpty ? content.headline.trim() : tr('منشور بدون عنوان'));

  factory MarketingPost.fromMap(Map<String, dynamic> m) => MarketingPost(
        id: m['id'] as String,
        title: (m['title'] ?? '') as String,
        kind: PostKind.from(m['kind'] as String?),
        lang: (m['lang'] ?? 'ar') as String,
        format: PostFormat.from(m['format'] as String?),
        template: PostTemplate.from(m['template'] as String?),
        content: PostContent.fromMap(Map<String, dynamic>.from((m['content'] ?? const {}) as Map)),
        caption: (m['caption'] ?? '') as String,
        hashtags: ((m['hashtags'] ?? const []) as List).map((e) => '$e').toList(),
        status: PostStatus.from(m['status'] as String?),
        scheduledFor: m['scheduled_for'] == null ? null : DateTime.tryParse('${m['scheduled_for']}'),
        publishedAt: m['published_at'] == null ? null : DateTime.tryParse('${m['published_at']}')?.toLocal(),
        updatedAt: m['updated_at'] == null ? null : DateTime.tryParse('${m['updated_at']}')?.toLocal(),
      );

  Map<String, dynamic> toRow() => {
        'title': title.trim(),
        'kind': kind.db,
        'lang': lang,
        'format': format.db,
        'template': template.db,
        'content': content.toMap(),
        'caption': caption.trim(),
        'hashtags': hashtags,
        'status': status.db,
        'scheduled_for': scheduledFor == null
            ? null
            : '${scheduledFor!.year.toString().padLeft(4, '0')}-${scheduledFor!.month.toString().padLeft(2, '0')}-${scheduledFor!.day.toString().padLeft(2, '0')}',
      };
}

/// نتيجة مساعد الكتابة
class AiPost {
  AiPost(this.content, this.caption, this.hashtags);
  final PostContent content;
  final String caption;
  final List<String> hashtags;
}

class MarketingRepository {
  SupabaseClient get _db => Supabase.instance.client;

  Future<List<MarketingPost>> posts() async {
    final rows = await _db
        .from('marketing_posts')
        .select()
        .isFilter('deleted_at', null)
        .order('scheduled_for', ascending: true, nullsFirst: false)
        .order('updated_at', ascending: false)
        .limit(300);
    return (rows as List).map((r) => MarketingPost.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  Future<MarketingPost> save(MarketingPost p) async {
    final row = p.toRow();
    final res = p.id == null
        ? await _db.from('marketing_posts').insert(row).select().single()
        : await _db.from('marketing_posts').update(row).eq('id', p.id!).select().single();
    return MarketingPost.fromMap(Map<String, dynamic>.from(res));
  }

  Future<void> delete(String id) =>
      _db.from('marketing_posts').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  Future<AiPost> write({
    required String topic,
    required PostKind kind,
    required String lang,
    required PostFormat format,
    List<int> services = const [],
    PostContent? current,
  }) async {
    Map<String, dynamic> d;
    try {
      final res = await _db.functions.invoke('marketing-ai', body: {
        'topic': topic,
        'kind': kind.db,
        'lang': lang,
        'format': format.db,
        if (services.isNotEmpty) 'service_ids': services,
        if (current != null && !current.isEmpty) 'current': current.toMap(),
      });
      d = Map<String, dynamic>.from((res.data ?? const {}) as Map);
    } on FunctionException catch (e) {
      final det = e.details;
      throw Exception(_aiError(det is Map ? '${det['error']}' : 'ai'));
    }
    if (d['error'] != null) throw Exception(_aiError('${d['error']}'));
    return AiPost(
      PostContent.fromMap(d),
      (d['caption'] ?? '') as String,
      ((d['hashtags'] ?? const []) as List).map((e) => '$e').toList(),
    );
  }

  /// سيناريو الفيديو من محتوى المنشور (marketing-ai بوضع video)
  Future<Map<String, String>> videoScript(MarketingPost p, {String template = 'service', String dialect = 'msa'}) async {
    try {
      final res = await _db.functions.invoke('marketing-ai', body: {
        'mode': 'video',
        'template': template,
        'dialect': dialect,
        'topic': p.content.headline.isNotEmpty ? p.content.headline : p.title,
        'kind': p.kind.db,
        'lang': p.lang,
        'format': p.format.db,
        if (p.content.services.isNotEmpty) 'service_ids': p.content.services,
        'current': p.content.toMap(),
      });
      final d = Map<String, dynamic>.from((res.data ?? const {}) as Map);
      if (d['error'] != null) throw Exception(_aiError('${d['error']}'));
      return d.map((k, v) => MapEntry(k, '$v'));
    } on FunctionException catch (e) {
      final det = e.details;
      throw Exception(_aiError(det is Map ? '${det['error']}' : 'ai'));
    }
  }

  /// التعليق الصوتي (Azure). يعيد null إن لم تُضف مفاتيح الخدمة بعد.
  Future<List<String>?> voiceover({required String lang, required String voice, required List<String> texts, String dialect = 'msa', String voiceId = ''}) async {
    try {
      final res = await _db.functions.invoke('marketing-tts', body: {
        'lang': lang, 'voice': voice, 'dialect': dialect, 'texts': texts,
        if (voiceId.isNotEmpty) 'voice_id': voiceId,
      });
      final d = Map<String, dynamic>.from((res.data ?? const {}) as Map);
      return ((d['audio'] ?? const []) as List).map((e) => '$e').toList();
    } on FunctionException catch (e) {
      final det = e.details;
      final code = det is Map ? '${det['error']}' : '';
      if (code == 'not_configured' || e.status == 404) return null;
      if (code == 'bad_key') throw Exception(tr('مفتاح خدمة الصوت غير صحيح'));
      if (code == 'saudi_not_configured') {
        throw Exception(tr('اللهجة السعودية تحتاج ربط ElevenLabs: أضف المفتاح ELEVENLABS_API_KEY في Supabase، أو اختر الفصحى.'));
      }
      return null; // أي تعذّر آخر: نكمل الفيديو بنص على الشاشة بدل الإيقاف
    } catch (_) {
      return null;
    }
  }

  /// أصوات حساب ElevenLabs (أصواتك المضافة أولًا). يُحفظ في الذاكرة طوال الجلسة.
  static ({List<TtsVoice> voices, String defaultSaudi})? _voicesCache;
  Future<({List<TtsVoice> voices, String defaultSaudi})> ttsVoices({bool force = false}) async {
    if (!force && _voicesCache != null) return _voicesCache!;
    try {
      final res = await _db.functions.invoke('marketing-tts', body: {'action': 'list_voices'});
      final d = Map<String, dynamic>.from((res.data ?? const {}) as Map);
      final list = [for (final v in (d['voices'] ?? const []) as List) TtsVoice.fromJson(Map<String, dynamic>.from(v as Map))];
      return _voicesCache = (voices: list, defaultSaudi: '${d['default_saudi'] ?? ''}');
    } on FunctionException catch (e) {
      final det = e.details;
      final code = det is Map ? '${det['error']}' : '';
      if (code == 'saudi_not_configured') throw Exception(tr('أضف مفتاح ElevenLabs أولًا'));
      if (code == 'bad_key') throw Exception(tr('مفتاح خدمة الصوت غير صحيح'));
      throw Exception(tr('تعذّر جلب الأصوات من ElevenLabs'));
    }
  }

  String _aiError(String code) => switch (code) {
        'forbidden' => tr('ليست لديك صلاحية إنشاء محتوى التسويق'),
        'not_configured' => tr('مفتاح الذكاء الاصطناعي غير مضاف'),
        'no_topic' => tr('اكتب موضوع المنشور'),
        _ => tr('تعذّر توليد المحتوى، حاول مرة أخرى'),
      };
}

final marketingRepoProvider = Provider((_) => MarketingRepository());

/// صوت من حساب ElevenLabs
class TtsVoice {
  const TtsVoice({required this.id, required this.name, this.category = '', this.accent = '', this.gender = ''});
  final String id, name, category, accent, gender;
  bool get premade => category == 'premade';
  String get label => [name, if (accent.isNotEmpty) accent].join(' · ');
  factory TtsVoice.fromJson(Map<String, dynamic> j) => TtsVoice(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        category: '${j['category'] ?? ''}',
        accent: '${j['accent'] ?? ''}',
        gender: '${j['gender'] ?? ''}',
      );
}
final marketingPostsProvider = FutureProvider<List<MarketingPost>>((ref) => ref.watch(marketingRepoProvider).posts());

/// خدمة في شجرة الخدمات (الجهة/القسم › التصنيف الرئيسي › الفرعي)
class ServiceNode {
  ServiceNode(this.id, this.ar, this.en, this.path, this.pathEn);
  final int id;
  final String ar;
  final String en;
  final List<String> path;
  final List<String> pathEn;
  String get name => L.isEn ? en : ar;
  List<String> get levels => L.isEn ? pathEn : path;
}

/// تُولَّد من store/daftra/i18n/build.py (نفس تصنيف المتجر)
final servicesTreeProvider = FutureProvider<List<ServiceNode>>((ref) async {
  final raw = jsonDecode(await rootBundle.loadString('assets/data/services_tree.json')) as List;
  return raw.map((e) {
    final m = Map<String, dynamic>.from(e as Map);
    return ServiceNode(
      m['id'] as int,
      m['ar'] as String,
      m['en'] as String,
      (m['p'] as List).map((x) => '$x').toList(),
      (m['pe'] as List).map((x) => '$x').toList(),
    );
  }).toList();
});

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'i18n.dart';
import 'theme.dart';

/// الترجمة التلقائية لما يكتبه المستخدمون (عناوين الطلبات، الوصف، الملاحظات...).
/// النص الأصلي يبقى كما هو في قاعدة البيانات؛ الترجمة للعرض فقط وتُحفظ مؤقتًا:
/// في الذاكرة، وعلى الجهاز، وعلى الخادم (جدول translations) فلا يُترجم النص إلا مرة واحدة.
class AutoTranslate {
  AutoTranslate._();

  static const _prefsKey = 'tr_cache_v3';
  static const _verKey = 'tr_cache_server_v';
  static const _maxStored = 1500;

  static final Map<String, String> _mem = {};
  static final Set<String> _pending = {};
  static final Map<String, DateTime> _failed = {}; // يُعاد المحاولة بعد دقيقة
  static final List<String> _queue = [];
  static Timer? _timer;
  static bool _loaded = false;

  /// يتغير عند وصول ترجمات جديدة فتُعاد رسمة النصوص
  static final ValueNotifier<int> version = ValueNotifier(0);

  /// يمكن إيقافها من الإعدادات لاحقًا
  static bool enabled = true;

  static final _arabic = RegExp(r'[؀-ۿ]');
  static final _latin = RegExp(r'[A-Za-z]');

  /// لغة النص: 'ar' أو 'en' أو null (أرقام/رموز فقط)
  static String? detect(String s) {
    final ar = _arabic.allMatches(s).length;
    final en = _latin.allMatches(s).length;
    if (ar + en < 2) return null;
    return ar >= en ? 'ar' : 'en';
  }

  /// هل يحتاج النص ترجمة للغة [target]؟ للإنجليزية: أي كلمة عربية (حتى في نص مختلط مثل «شركة Zypro»)؛
  /// للعربية: إذا كان النص إنجليزيًا في أغلبه.
  static bool needs(String s, String target) {
    if (target == 'en') return _arabic.hasMatch(s);
    return detect(s) == 'en';
  }

  static String _key(String target, String text) => '$target\u0001$text';

  static void _load() {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = appPrefs?.getString(_prefsKey);
      if (raw == null) return;
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      m.forEach((k, v) => _mem[k] = '$v');
    } catch (_) {}
  }

  static void _save() {
    try {
      final entries = _mem.entries.toList();
      final keep = entries.length > _maxStored ? entries.sublist(entries.length - _maxStored) : entries;
      appPrefs?.setString(_prefsKey, jsonEncode({for (final e in keep) e.key: e.value}));
    } catch (_) {}
  }

  /// يعيد الترجمة إن كانت متاحة، أو null (ويطلبها في الخلفية) إن احتاج النص ترجمة.
  static String? lookup(String text) {
    if (!enabled) return null;
    final t = text.trim();
    if (t.isEmpty) return null;
    final target = L.code;
    if (!needs(t, target)) return null;
    _load();
    final k = _key(target, t);
    final hit = _mem[k];
    // نتجاهل «ترجمة» بقيت بلغة الأصل (من نسخة سابقة)
    if (hit != null && !needs(hit, target)) return hit;
    if (hit != null) _mem.remove(k);
    final f = _failed[k];
    if (f != null && DateTime.now().difference(f) > const Duration(minutes: 1)) _failed.remove(k);
    if (!_pending.contains(k) && !_failed.containsKey(k)) {
      _pending.add(k);
      _queue.add(t);
      _timer ??= Timer(const Duration(milliseconds: 60), _flush);
    }
    return null;
  }

  /// الترجمة إن توفرت، وإلا النص كما هو (تُطلب في الخلفية)
  static String tx(String text) => lookup(text) ?? text;

  static Future<void> _flush() async {
    _timer = null;
    if (_queue.isEmpty) return;
    final target = L.code;
    final batch = _queue.take(40).toList();
    _queue.removeRange(0, batch.length);
    if (_queue.isNotEmpty) _timer = Timer(const Duration(milliseconds: 60), _flush);
    try {
      final res = await Supabase.instance.client.functions
          .invoke('translate', body: {'target': target, 'texts': batch});
      final data = res.data is Map ? res.data as Map : const {};
      final out = (data['translations'] as List?) ?? const [];
      // الخادم صحّح ترجمات محفوظة: نمسح ذاكرة الجهاز
      final v = data['v'];
      if (v is int && appPrefs?.getInt(_verKey) != v) {
        appPrefs?.setInt(_verKey, v);
        _mem.clear();
        _failed.clear();
      }
      for (var i = 0; i < batch.length; i++) {
        final k = _key(target, batch[i]);
        _pending.remove(k);
        final v = i < out.length ? out[i] : null;
        if (v is String && v.trim().isNotEmpty && !needs(v, target)) {
          _mem[k] = v.trim();
        } else {
          _failed[k] = DateTime.now();
        }
      }
      _save();
    } catch (_) {
      for (final t in batch) {
        final k = _key(target, t);
        _pending.remove(k);
        _failed[k] = DateTime.now();
      }
    }
    version.value++;
  }
}

/// يعيد بناء ما بداخله عند وصول ترجمات جديدة؛ استخدم داخله AutoTranslate.tx() لأجزاء نص مركّب
/// (مثل «العميل · المكان»).
class AutoBuilder extends StatelessWidget {
  const AutoBuilder({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: AutoTranslate.version,
        builder: (context, _, __) => builder(context),
      );
}

/// نص يكتبه المستخدم ويظهر مترجمًا تلقائيًا حسب لغة التطبيق.
/// [showSource]: يعرض أسفله «مترجم · عرض الأصل» للتبديل (للنصوص الطويلة في صفحات التفاصيل).
class AutoText extends StatefulWidget {
  const AutoText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.showSource = false,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool showSource;

  @override
  State<AutoText> createState() => _AutoTextState();
}

class _AutoTextState extends State<AutoText> {
  bool _original = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AutoTranslate.version,
      builder: (context, _, __) {
        final translated = AutoTranslate.lookup(widget.text);
        final shown = (translated == null || _original) ? widget.text : translated;
        final text = Text(
          shown,
          style: widget.style,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          textAlign: widget.textAlign,
        );
        if (!widget.showSource || translated == null) return text;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            text,
            const SizedBox(height: 4),
            InkWell(
              onTap: () => setState(() => _original = !_original),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.translate_rounded, size: 13, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Text(
                    _original ? tr('عرض الترجمة') : tr('مترجم · عرض الأصل'),
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

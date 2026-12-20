import 'package:supabase_flutter/supabase_flutter.dart';

/// ترجمة نصوص العقود من العربية إلى الإنجليزية بصياغة قانونية
/// (الدالة translate بنمط legal؛ تُحفظ النتائج على الخادم فلا يُترجم النص نفسه مرتين)
class LegalTranslate {
  LegalTranslate._();

  static final Map<String, String> _mem = {};
  static final _arabic = RegExp(r'[؀-ۿ]');

  /// هل يحتاج النص إلى ترجمة (يحتوي حروفًا عربية)
  static bool needs(String s) => _arabic.hasMatch(s);

  /// يُرجع الترجمة، أو null عند الفشل
  static Future<String?> toEnglish(String text) async {
    final t = text.trim();
    if (t.isEmpty) return '';
    if (!needs(t)) return t;
    final hit = _mem[t];
    if (hit != null) return hit;
    try {
      final res = await Supabase.instance.client.functions
          .invoke('translate', body: {'target': 'en', 'style': 'legal', 'texts': [t]});
      final data = res.data is Map ? res.data as Map : const {};
      final out = (data['translations'] as List?) ?? const [];
      final v = out.isNotEmpty ? out.first : null;
      if (v is String && v.trim().isNotEmpty && !needs(v)) {
        _mem[t] = v.trim();
        return v.trim();
      }
    } catch (_) {}
    return null;
  }

  /// نص لاتيني (اسم أو صفة) بالعربي، أو null عند الفشل
  static Future<String?> toArabic(String text) async {
    final t = text.trim();
    if (t.isEmpty) return '';
    if (needs(t)) return t;
    final key = 'ar\u0001$t';
    final hit = _mem[key];
    if (hit != null) return hit;
    try {
      final res = await Supabase.instance.client.functions.invoke('translate', body: {'target': 'ar', 'texts': [t]});
      final data = res.data is Map ? res.data as Map : const {};
      final out = (data['translations'] as List?) ?? const [];
      final v = out.isNotEmpty ? out.first : null;
      if (v is String && v.trim().isNotEmpty && needs(v)) {
        _mem[key] = v.trim();
        return v.trim();
      }
    } catch (_) {}
    return null;
  }
}

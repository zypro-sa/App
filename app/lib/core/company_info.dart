import 'package:supabase_flutter/supabase_flutter.dart';

/// بيانات الشركة من لوحة التحكم (org_settings): تظهر في ترويسة المستندات والتقارير وتذييلها،
/// وخانة Zypro في العقود، وتذييل منشورات التسويق. القيم هنا احتياطية حتى تُحمَّل.
class CompanyInfo {
  CompanyInfo._();
  static String nameAr = 'شركة زدايبروا لخدمات وحلول الأعمال';
  static String nameEn = 'Zypro Business Services & Solutions Company';
  static String cr = '7050191373';
  static String vat = '311086877500003';
  static String cityAr = 'الجبيل – المملكة العربية السعودية';
  static String cityEn = 'Jubail – Kingdom of Saudi Arabia';
  static String phone = '920002001';
  static String website = 'www.zypro.sa';
  static String email = 'info@zypro.sa';
  static int meetingReminderMinutes = 120;

  static const _cols =
      'company_name_ar, company_name_en, cr_number, vat_number, city_ar, city_en, phone, website, email, meeting_reminder_minutes';

  /// المدينة وحدها (قبل الشرطة): «الجبيل» / «Jubail»
  static String get cityShortAr => cityAr.split('–').first.trim();
  static String get cityShortEn => cityEn.split('–').first.trim();

  /// سطر التذييل في المستندات: الهاتف · الموقع · البريد · المدينة
  static List<String> get footer => [phone, website, email, '$cityShortEn, KSA'].where((s) => s.trim().isNotEmpty).toList();

  static DateTime? _loadedAt;

  static Future<void> load({bool force = false}) async {
    if (!force && _loadedAt != null && DateTime.now().difference(_loadedAt!) < const Duration(minutes: 5)) return;
    try {
      final m = await Supabase.instance.client.from('org_settings').select(_cols).eq('id', 1).maybeSingle();
      if (m != null) _apply(m);
      _loadedAt = DateTime.now();
    } catch (_) {}
  }

  static String _s(Object? v, String fallback) => (v is String && v.trim().isNotEmpty) ? v.trim() : fallback;

  static void _apply(Map<String, dynamic> m) {
    nameAr = _s(m['company_name_ar'], nameAr);
    nameEn = _s(m['company_name_en'], nameEn);
    cr = _s(m['cr_number'], cr);
    vat = _s(m['vat_number'], vat);
    cityAr = _s(m['city_ar'], cityAr);
    cityEn = _s(m['city_en'], cityEn);
    phone = _s(m['phone'], phone);
    website = _s(m['website'], website);
    email = _s(m['email'], email);
    meetingReminderMinutes = (m['meeting_reminder_minutes'] as num?)?.toInt() ?? meetingReminderMinutes;
  }

  /// يحفظها المالك من لوحة التحكم
  static Future<void> save(Map<String, dynamic> values) async {
    final m = await Supabase.instance.client
        .from('org_settings')
        .update({...values, 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', 1)
        .select(_cols)
        .single();
    _apply(m);
    _loadedAt = DateTime.now();
  }
}

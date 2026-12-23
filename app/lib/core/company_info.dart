import 'package:supabase_flutter/supabase_flutter.dart';

/// بيانات الشركة من لوحة التحكم (org_settings): تظهر في ترويسة المستندات والتقارير وتذييلها،
/// وخانة Zypro في العقود، وتذييل منشورات التسويق. القيم هنا احتياطية حتى تُحمَّل.
class CompanyInfo {
  CompanyInfo._();
  static String nameAr = 'شركة زدايبروا لخدمات وحلول الأعمال';
  static String nameEn = 'Zypro Business Services & Solutions Company';
  static String cr = '7050191373';
  static String vat = '315041812700003'; // شهادة ضريبة القيمة المضافة المحدّثة (نافذة من 2026/12/01)
  static String cityAr = 'الجبيل – المملكة العربية السعودية';
  static String cityEn = 'Jubail – Kingdom of Saudi Arabia';
  static String phone = '920002001';
  static String website = 'www.zypro.sa';
  static String email = 'info@zypro.sa';
  static int meetingReminderMinutes = 120;

  // هوية الفيديو (لوحة التحكم ← هوية الفيديو)
  static String videoAccent = '#18C894';
  static String videoCtaAr = 'اطلب الخدمة الآن';
  static String videoCtaEn = 'Request the service now';
  static String videoTaglineAr = 'لخدمات وحلول الأعمال';
  static String videoTaglineEn = 'Business Services & Solutions';
  static String videoOutroVoAr = '';
  static String videoOutroVoEn = '';
  static bool videoShowContact = true;
  static String videoDialect = 'msa'; // msa | saudi
  static String videoVoiceId = ''; // صوت ElevenLabs الافتراضي للتعليق السعودي (فارغ = فهد)

  // رسائل الجوال التلقائية للاجتماعات (تقنيات)
  static bool smsEnabled = true, smsTeam = true, smsThanks = true;
  static int smsReminderMinutes = 1440;
  static Map<String, String> smsTemplates = {}; // النصوص المعدّلة (المفتاح الغائب = الافتراضي)

  static const _cols =
      'company_name_ar, company_name_en, cr_number, vat_number, city_ar, city_en, phone, website, email, meeting_reminder_minutes, '
      'video_accent, video_cta_ar, video_cta_en, video_tagline_ar, video_tagline_en, video_outro_vo_ar, video_outro_vo_en, video_show_contact, video_dialect, video_voice_id, '
      'sms_enabled, sms_team, sms_thanks, sms_reminder_minutes, sms_templates';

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
    videoAccent = _s(m['video_accent'], videoAccent);
    videoCtaAr = _s(m['video_cta_ar'], videoCtaAr);
    videoCtaEn = _s(m['video_cta_en'], videoCtaEn);
    videoTaglineAr = _s(m['video_tagline_ar'], videoTaglineAr);
    videoTaglineEn = _s(m['video_tagline_en'], videoTaglineEn);
    videoOutroVoAr = (m['video_outro_vo_ar'] as String?)?.trim() ?? videoOutroVoAr;
    videoOutroVoEn = (m['video_outro_vo_en'] as String?)?.trim() ?? videoOutroVoEn;
    videoShowContact = m['video_show_contact'] as bool? ?? videoShowContact;
    videoDialect = m['video_dialect'] == 'saudi' ? 'saudi' : 'msa';
    videoVoiceId = (m['video_voice_id'] as String?) ?? '';
    smsEnabled = m['sms_enabled'] as bool? ?? smsEnabled;
    smsTeam = m['sms_team'] as bool? ?? smsTeam;
    smsThanks = m['sms_thanks'] as bool? ?? smsThanks;
    smsReminderMinutes = (m['sms_reminder_minutes'] as num?)?.toInt() ?? smsReminderMinutes;
    final t = m['sms_templates'];
    if (t is Map) smsTemplates = {for (final e in t.entries) '${e.key}': '${e.value}'};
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

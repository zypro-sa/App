import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_settings.dart';
import 'core/config.dart';
import 'core/i18n.dart';
import 'core/push/push.dart';
import 'core/router.dart';
import 'core/security.dart';
import 'core/theme.dart';
import 'data/repository.dart';
import 'data/section_repository.dart';
import 'features/auth/lock_screen.dart';
import 'core/company_info.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  try {
    appPrefs = await SharedPreferences.getInstance();
  } catch (_) {
    appPrefs = null;
  }
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseKey,
  );
  await _handleRecoveryLink();
  unawaited(CompanyInfo.load());
  await applyStartupSecurity();
  runApp(const ProviderScope(child: PersonalAssistantApp()));
}

/// رسالة تظهر أعلى الشاشة بعد فتح رابط من الإيميل (تأكيد تغيير البريد)
final authLinkNotice = ValueNotifier<String?>(null);

/// روابط الإيميل بصيغة token_hash (?token_hash=…&type=recovery أو type=email_change):
/// تعمل حتى لو فُتح الرابط في متصفح غير الذي طُلب منه (مثل تطبيق الجوال المثبّت ثم Safari)،
/// بخلاف رابط ?code= الذي يحتاج نفس المتصفح.
Future<void> _handleRecoveryLink() async {
  final q = Uri.base.queryParameters;
  final hash = q['token_hash'];
  final type = q['type'];
  if (hash == null || hash.isEmpty) return;
  final auth = Supabase.instance.client.auth;
  if (type == 'recovery') {
    try {
      await auth.verifyOTP(tokenHash: hash, type: OtpType.recovery);
      passwordRecovery.value = true;
    } catch (_) {
      // رابط مستخدم أو منتهي: تظهر صفحة الدخول ويمكن طلب رابط جديد
    }
  } else if (type == 'email_change') {
    try {
      final res = await auth.verifyOTP(tokenHash: hash, type: OtpType.emailChange);
      // تغيير البريد الآمن يحتاج رابطين (القديم والجديد): الأول لا يُرجع جلسة
      authLinkNotice.value = res.session == null
          ? tr('تم تأكيد هذا الرابط. افتح رابط التأكيد الآخر المرسل إلى البريد الثاني لإكمال تغيير البريد.')
          : tr('تم تغيير البريد الإلكتروني بنجاح. استخدم البريد الجديد عند تسجيل الدخول.');
    } catch (_) {
      authLinkNotice.value = tr('رابط تغيير البريد غير صالح أو منتهي. اطلب التغيير من جديد من صفحة حسابي.');
    }
  }
}

class PersonalAssistantApp extends ConsumerStatefulWidget {
  const PersonalAssistantApp({super.key});

  @override
  ConsumerState<PersonalAssistantApp> createState() => _PersonalAssistantAppState();
}

class _PersonalAssistantAppState extends ConsumerState<PersonalAssistantApp> with WidgetsBindingObserver {
  String? _applied;
  DateTime? _hiddenAt;
  Timer? _activeTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // نسجّل النشاط دوريًا حتى لو أغلق النظام الصفحة فجأة (آيفون عند نقص الذاكرة)
    if (!appLocked.value) AuthPrefs.markActive();
    _activeTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed && !appLocked.value) AuthPrefs.markActive();
    });
    // عند تسجيل الخروج يُرفع القفل
    Supabase.instance.client.auth.onAuthStateChange.listen((s) {
      if (s.session == null) {
        appLocked.value = false;
      } else {
        _refreshPush();
      }
    });
  }

  bool _pushRefreshed = false;

  /// يحدّث اشتراك إشعارات هذا الجهاز مرة عند الفتح (يسجّل مصدره)
  Future<void> _refreshPush() async {
    if (_pushRefreshed) return;
    _pushRefreshed = true;
    try {
      final sub = await PushSupport.current();
      if (sub != null) await ref.read(sectionRepoProvider).savePushSubscription(sub, null);
    } catch (_) {}
  }

  // إعادة القفل بعد ٥ دقائق في الخلفية
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      _hiddenAt ??= DateTime.now();
      if (!appLocked.value) AuthPrefs.markActive();
    } else if (state == AppLifecycleState.resumed) {
      final at = _hiddenAt;
      _hiddenAt = null;
      if (at != null && DateTime.now().difference(at) > const Duration(minutes: 5)) lockIfNeeded();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activeTimer?.cancel();
    super.dispose();
  }

  // مظهر الجوال تغيّر (مثل الوضع الليلي التلقائي)
  @override
  void didChangePlatformBrightness() {
    if (ref.read(appSettingsProvider).themeMode == ThemeMode.system) setState(() {});
  }

  /// إعادة بناء كل الشاشات المفتوحة لتأخذ الألوان والنصوص الجديدة.
  void _rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    if (mounted) (context as Element).visitChildren(visit);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);

    // لغة العضو المحفوظة في ملفه (لأول دخول على الجهاز)
    ref.listen(profileProvider, (_, next) {
      ref.read(appSettingsProvider.notifier).adoptProfileLocale(next.valueOrNull?.locale);
    });

    final platformDark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    final dark = switch (settings.themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system => platformDark,
    };
    AppColors.dark = dark;
    L.code = settings.locale;
    AppIcons.ltr = L.isEn;

    final key = '${dark ? 'd' : 'l'}-${settings.locale}';
    if (_applied != null && _applied != key) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
    }
    _applied = key;

    return MaterialApp.router(
      title: 'Zypro',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      themeMode: ThemeMode.light, // الألوان تُحسب في buildTheme حسب الاختيار
      routerConfig: appRouter,
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: appLocked,
        builder: (context, locked, _) => Stack(
          children: [
            if (child != null) AbsorbPointer(absorbing: locked, child: ExcludeSemantics(excluding: locked, child: child)),
            if (locked) const Positioned.fill(child: LockScreen()),
            ValueListenableBuilder<String?>(
              valueListenable: authLinkNotice,
              builder: (context, msg, _) => msg == null
                  ? const SizedBox.shrink()
                  : Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: SafeArea(
                        child: Material(
                          color: AppColors.accent,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 4, 10),
                            child: Row(children: [
                              Expanded(child: Text(msg, style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w600))),
                              IconButton(
                                icon: const Icon(Icons.close, color: AppColors.onAccent),
                                onPressed: () => authLinkNotice.value = null,
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      locale: Locale(settings.locale),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

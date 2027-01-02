import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'data/app_lock_service.dart';
import 'data/app_settings.dart';
import 'data/boot_reload.dart';
import 'data/chat_font_loader.dart';
import 'data/theme_mode_service.dart';
import 'data/web_notification_open.dart';
import 'dev/media_bench.dart';
import 'data/crash_reporting.dart';
import 'data/db_error_sink.dart';
import 'data/timed_http_client.dart';
import 'data/notification_service.dart';
import 'data/perf_log.dart';
import 'data/push_service.dart';
import 'features/maintenance/maintenance_gate.dart';
import 'firebase_options.dart';
import 'supabase_config.dart';
import 'theme/app_theme.dart';
import 'theme/palette_store.dart';
import 'theme/arabic_material_localizations.dart';
import 'core/perf/image_cache_budget.dart';
import 'core/settings/app_settings_store.dart';
import 'core/settings/notification_alerts.dart';
import 'design/keyboard_inset.dart';

/// سقف اللي قبل `runApp`.
///
/// ١٥ ثانية: أطول من أي إقلاع طبيعي حتى على نت بطيء، وأقصر من إن المستخدم
/// يحس إن التطبيق مات.
const Duration kBootDeadline = Duration(seconds: 15); // design-lint: ok (سقف إقلاع مقصود)

/// Supabase اتهيّأت خلاص. «جرّب تاني» بيعيد التهيئة من غير ما ينادي
/// `Supabase.initialize` تاني (النداء التاني مش مضمون في المكتبة).
bool _supabaseReady = false;

/// بيسابق [steps] بسقف زمني.
///
/// بيرجّع نتيجة [steps] لو خلصت قبل [limit]، و`null` لو عدّى السقف أو رمت.
/// **ما بيلغيش [steps]**: الشغل اللي لسه شغال بيكمّل في الخلفية بعد ما
/// الإقلاع يعدّي — ده المقصود بالظبط: التطبيق يفتح، والخطوة تخلص لوحدها.
@visibleForTesting
Future<T?> runBootWithDeadline<T>(
  Future<T> Function() steps, {
  Duration limit = kBootDeadline,
}) {
  final completer = Completer<T?>();
  final timer = Timer(limit, () {
    if (!completer.isCompleted) completer.complete(null);
  });
  Future<T>.sync(steps).then(
    (T value) {
      timer.cancel();
      if (!completer.isCompleted) completer.complete(value);
    },
    onError: (Object error, StackTrace stack) {
      // خطأ مش إقلاع متوقف: [_bootBeforeRunApp] بتمسك أخطاءها بنفسها،
      // وده شبكة أمان لو حاجة طلعت من غيرها.
      timer.cancel();
      if (!completer.isCompleted) completer.complete(null);
    },
  );
  return completer.future;
}

Future<void> main() async {
  final coldStart = DateTime.now();
  PerfLog.beginBoot(coldStart);
  WidgetsFlutterBinding.ensureInitialized();
  // سقف كاش الصور في الرام (الافتراضي ١٠٠ ميجا/١٠٠٠ صورة كثير على جهاز ضعيف).
  applyImageCacheBudget();
  // قياس كيبورد الويب (visualViewport): Flutter مابيبلّغش بارتفاع الكيبورد
  // على الويب، فالشيتات محتاجة الرقم ده من المتصفح نفسه.
  KeyboardInset.start();
  // خط المحادثة (١٥٩ ك.ب) بيتحمّل وقت التشغيل مش مع أول فريم — بنبدأه
  // هنا بدل شاشة القايمة، عشان يبقى جاهز قبل ما حد يفتح محادثة. الشات
  // بيستناه بسقف ١٢٠٠ms لو لسه مش جاهز (تكلفة ثابتة في وش الفتح).
  ChatFontLoader.kickAtBoot();
  // أول إطار مرسوم = الإقلاع البارد اللي المستخدم حاسسه
  WidgetsBinding.instance.addPostFrameCallback((_) {
    PerfLog.record(
      'cold_start',
      DateTime.now().difference(coldStart).inMilliseconds,
    );
  });

  // قياس الضغط على الجهاز: بيشتغل بس لو البناء اتعمل بـ
  // --dart-define=MEDIA_BENCH=1 (شغل قياس، مش في نسخة المستخدم).
  if (mediaBenchEnabled) {
    Future<void>.microtask(runMediaBench);
  }

  if (!SupabaseConfig.isConfigured) {
    runApp(const SetupNeededApp());
    return;
  }

  // كل اللي قبل `runApp` بيسابق مؤقت. قبل كده كان `await` ورا التاني من
  // غير سقف، فأي خطوة بتعلّق كانت بتسيب المستخدم على شاشة النظام للأبد:
  // `runApp` عمره ما بيتنفذ، فمفيش واجهة ولا زرار ولا طريق للرجوع.
  final bool? booted = await runBootWithDeadline(_bootBeforeRunApp);
  if (booted == true) {
    _startApp();
  } else if (booted == null) {
    // عدّى السقف ومش عارفين مين اللي علّق. منفتحش التطبيق على طول: لو
    // اللي علّق هو قفل التطبيق، الفتح معناه فتح مكشوف. شاشة فيها زرار
    // أحسن من انتظار مفتوح، والمستخدم ليه طريق يرجع منه.
    runApp(
      BootFailedApp(
        detail: 'التهيئة اتأخرت أكتر من ${kBootDeadline.inSeconds} ثانية',
        onRetry: _retryBoot,
      ),
    );
  }
  // `false`: شاشة الفشل اتعرضت خلاص جوه [_bootBeforeRunApp].
}

/// كل اللي لازم يخلص قبل أول إطار.
///
/// `true` = كمّل للتطبيق، `false` = شاشة فشل اتعرضت خلاص.
Future<bool> _bootBeforeRunApp() async {
  // فايربيز: الإشعارات + تسجيل الأخطاء. بيتعمل قبل Supabase عشان أي خطأ
  // في الإقلاع (Supabase نفسه مثلًا) يتبعت لـ Crashlytics.
  // معالج إشعارات الخلفية لازم يتسجل قبل runApp.
  if (FirebaseConfig.isConfigured) {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: FirebaseConfig.options);
      }
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      // بعد initializeApp: التقاط أخطاء الواجهة والـ zone الرئيسي.
      await CrashReporting.init();
    } catch (error, stack) {
      // من غير Firebase التطبيق شغال، بس مفيش إشعارات بعيدة ولا تقارير أخطاء.
      // بنسيب أثر في اللوج بدل ما الفشل يضيع تمامًا: `adb logcat` على الجهاز
      // هو المكان الوحيد اللي بيبان فيه قبل ما أي تقارير تشتغل.
      debugPrint('[boot] firebase init failed: $error\n$stack');
    }
  }

  // Supabase: من غيرها مفيش تطبيق أصلًا. أي استثناء هنا كان بيطلع قبل
  // `runApp`، فالمستخدم بيشوف شاشة فاضية من غير رسالة ومن غير أي طريق
  // للرجوع. بقى بيقع على شاشة بتقول السبب.
  if (!_supabaseReady) {
    try {
      // نفس العميل بيتستخدم للتحضير — عشان الاتصال اللي بيفتحه التحضير
      // هو اللي النداءات الحقيقية بتلاقيه في البركة. عميل تاني معناه بركة
      // اتصالات تانية، والتحضير يبقى دفع تكلفة الاتصال مرتين.
      final http.Client supabaseClient = createSupabaseHttpClient();
      SupabaseConnectionWarmup.configure(
        client: supabaseClient,
        baseUrl: SupabaseConfig.supabaseUrl,
      );
      // التحضير بيبدأ قبل initialize وبنفس العميل اللي أول تركيز على
      // الكومبوزر هيستخدمه مرة تانية قبل إرسال أول رسالة.
      unawaited(SupabaseConnectionWarmup.warmAtBoot());
      await Supabase.initialize(
        url: SupabaseConfig.supabaseUrl,
        // في النسخ الجديدة من supabase_flutter الاسم بقى publishableKey
        // (نفس المفتاح القديم اللي اسمه anon key).
        publishableKey: SupabaseConfig.supabaseAnonKey,
        // سقف زمني على كل طلب: من غير كده أي اتصال «بيعلّق» بيسيب الشاشة
        // على سبينر للأبد (١٦٧ نداء شبكة، ٨ بس عليهم مهلة). التفاصيل في
        // `timed_http_client.dart`.
        httpClient: supabaseClient,
      );
      _supabaseReady = true;
      // عيون الأخطاء في القاعدة: Crashlytics بتسجّل، بس مفيش حد بيقراها من
      // غير حساب فايربيز. الجدول ده أي حد عنده صلاحية قاعدة بيقراه.
      DbErrorSink.install(Supabase.instance.client);
    } catch (error, stack) {
      debugPrint('[boot] supabase init failed: $error\n$stack');
      runApp(BootFailedApp(detail: '$error', onRetry: _retryBoot));
      return false;
    }
  }

  // إشعارات الرسايل: القناة بس. إذن الإشعارات (أندرويد 13+) بيتطلب
  // بعد تسجيل الدخول ومعاه شرح بالعربي — مش على شاشة فاضية.
  //
  // الإشعارات مش شرط للإقلاع: لو فشلت، التطبيق بيفتح من غير إشعارات
  // بدل ما يقف.
  try {
    // **مش `await`.** ده اللي كان بيعلّق الإقلاع: على الويب `_initWeb`
    // بينتظر `web_notify.requestPermission()`، ووعد المتصفح ده ممكن ما
    // يتردّش عليه خالص (تاب في الخلفية، إذن مرفوض بصمت) — فالتطبيق كان
    // بيفضل على شاشة التحميل للأبد. الإشعارات مش شرط إقلاع، فبتكمّل لوحدها
    // بعد ما التطبيق يفتح.
    unawaited(
      NotificationService.instance.init().catchError((
        Object error,
        StackTrace stack,
      ) {
        debugPrint('[boot] notifications init failed: $error\n$stack');
      }),
    );
    // الدوس على إشعار محلي يمشي في نفس مسار الدوس على إشعار FCM.
    NotificationService.instance.onOpenChat = PushService.instance.openChat;
    // مكالمات: اشتراك CallKit بيتعمل في app.dart جوه دورة حياة التطبيق،
    // مش هنا — مكان واحد بس عشان محدش يظبط حاجة في الاتنين.
    // الويب: الإشعار بيطلع من الـservice worker، والدوس عليه بيوصل هنا
    // (لينك ?chat=<id> أو رسالة من الـSW). على الموبايل دي دالة فاضية.
    listenForNotificationClicks();
  } catch (error, stack) {
    debugPrint('[boot] notifications init failed: $error\n$stack');
  }

  // أندرويد 15 بيفرض edge-to-edge؛ بنقولها صريح ونخلي الأشرطة شفافة
  // عشان الشريط السفلي ما يغطّيش مربع الكتابة ولا الأزرار.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  // كل اللي تحت ده مستقل: بيتقرا من التخزين المحلي ومحدش فيهم محتاج
  // نتيجة التاني. كانوا ست `await` ورا بعض، فزمن الإقلاع كان **مجموع**
  // الستة بدل أطولهم.
  //
  // اللي يفضل **قبل** أول إطار هو اللي بيحدد شكل أول إطار: الثيم،
  // الباليت، إعدادات الجهاز (حجم الخط)، والقفل. تأجيل أي واحد منهم
  // معناه إن الشاشة تفتح بشكل وبعدين تنط لشكل تاني.
  //
  // AppSettingsStore قبل AppSettings: التاني بينادي الأول جواه.
  //
  // دي إعدادات محلية بتحدد شكل أول إطار (الثيم/الباليت/حجم الخط) والقفل:
  // لو واحدة منهم رمت، التطبيق بيقف — بس بشاشة بتقول السبب بدل شاشة
  // فاضية. مش بنكمل بالافتراضي عن قصد: القفل لو فشل في القراءة معناها
  // التطبيق يفتح مكشوف.
  try {
    await AppSettingsStore.instance.load();
    await Future.wait(<Future<void>>[
      ThemeModeService.instance.load(),
      // الباليت المختارة: من غير السطر ده التطبيق بيرجع للافتراضي كل تشغيل.
      PaletteStore.load(),
      // إعدادات الجهاز (نغمة/اهتزاز/معاينة/حجم خط/عدّاد الشبكة).
      AppSettings.instance.load(),
      // قفل التطبيق: الحالة بتتقرأ من التخزين، فلو القفل مفعّل التطبيق
      // بيفتح على شاشة القفل من غير ما محتوى يبان لحظة.
      AppLockService.instance.load(),
    ]);
  } catch (error, stack) {
    debugPrint('[boot] local settings failed: $error\n$stack');
    runApp(BootFailedApp(detail: '$error', onRetry: _retryBoot));
    return false;
  }
  return true;
}

/// بيدخل التطبيق. بيتنادى من الإقلاع العادي ومن «جرّب تاني».
void _startApp() {
  // بوابة الصيانة حوالين التطبيق كله: بتقرا `app_remote_config` مرة عند
  // الإقلاع، وبتقفل **بس** لو الصيانة شغالة واللي قدامنا مش المالك. أي فشل
  // قراءة (نت واقف/مفيش جلسة) بيسيب التطبيق يفتح عادي.
  runApp(const MaintenanceGate(child: MessengerApp()));
  // أنواع تنبيهات الإشعارات مالهاش لازمة لأول إطار: مش بتتقرا غير وقت
  // عرض إشعار، والمستهلك نفسه بينادي `load()` قبل ما يستخدمها
  // (`notification_service.dart`)، فالتأجيل هنا مش بيفقد حاجة.
  unawaited(NotificationAlertStore.instance.load().catchError((Object _) {}));
}

/// «جرّب تاني» من شاشة فشل الإقلاع.
///
/// ويب: إعادة تحميل نظيفة ([cleanBootReload]) — بتمسح كاش الـservice
/// worker الأول، لأن `location.reload()` لوحده بيرجّع نفس الملفات المتكاشة
/// فالإقلاع بيفشل بنفس السبب تاني.
/// موبايل: بنعيد التهيئة ونكمّل للتطبيق من غير ما نقفل العملية.
Future<void> _retryBoot() async {
  if (await cleanBootReload()) return;
  if (await _bootBeforeRunApp()) _startApp();
}

/// شاشة بتظهر لو بيانات Supabase لسه مكانها فاضي.
/// أحسن من كراش غامض في وشه.
class SetupNeededApp extends StatelessWidget {
  const SetupNeededApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      // نفس سبب app.dart: شاشة الطوارئ دي كمان لازم تعلن عربي.
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      // نفس delegates التطبيق الرئيسي، ومنها [ArabicCupertinoLocalizations]:
      // الـdelegate الافتراضي بيدعم `en` بس، و`MaterialApp` بيطبع Warning
      // (وبيفشّل التستات) لما اللغة عربي.
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        ArabicMaterialLocalizations.delegate,
        ArabicCupertinoLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      theme: AppTheme.dark(),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(Space.u28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.settings_suggest, size: Sizes.iconDisplay, color: AppTheme.seed),
                  SizedBox(height: Space.u18),
                  Text(
                    'محتاج بيانات Supabase الأول',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: Space.u12),
                  Text(
                    'افتح الملف lib/supabase_config.dart وحط فيه:\n'
                    'supabaseUrl و supabaseAnonKey\n'
                    'من Project Settings → API في لوحة Supabase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.7), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شاشة بتظهر لو الإقلاع نفسه فشل (Supabase أو إعدادات الجهاز المحلية).
///
/// قبل كده كان الاستثناء بيطلع قبل `runApp`، والمستخدم بيشوف شاشة فاضية
/// من غير رسالة ومن غير أي طريق للرجوع. الشكل هنا نفس أسلوب
/// [SetupNeededApp] عن قصد: نفس الخط والاتجاه والألوان.
class BootFailedApp extends StatefulWidget {
  const BootFailedApp({super.key, required this.detail, this.onRetry});

  /// نص الاستثناء — بيتعرض صغير تحت عشان لو المشكلة كمّلت، المستخدم
  /// يبعتها في صورة ونعرف السبب من غير لوج من الكمبيوتر.
  final String detail;

  /// إعادة المحاولة. الويب بيعيد تحميل الصفحة من الشبكة بعد مسح الكاش،
  /// والموبايل بيعيد التهيئة. `null` = من غير زرار.
  final Future<void> Function()? onRetry;

  @override
  State<BootFailedApp> createState() => _BootFailedAppState();
}

class _BootFailedAppState extends State<BootFailedApp> {
  bool _busy = false;

  Future<void> _retry() async {
    final retry = widget.onRetry;
    if (retry == null || _busy) return;
    setState(() => _busy = true);
    try {
      await retry();
    } finally {
      // المحاولة فشلت ولسه على نفس الشاشة: الزرار يرجع يشتغل. لو التطبيق
      // فتح، الشاشة اتشالت و`mounted` بتبقى false.
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      // نفس سبب [SetupNeededApp].
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        ArabicMaterialLocalizations.delegate,
        ArabicCupertinoLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(Space.u28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(Icons.error_outline, size: Sizes.iconDisplay, color: AppTheme.seed),
                  const SizedBox(height: Space.u18),
                  const Text(
                    'التطبيق مش قادر يبدأ',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Space.u12),
                  const Text(
                    'حصل خطأ وأنا بجهّز التطبيق. جرّب تاني، ولو المشكلة '
                    'كمّلت اقفله من قائمة المهام وافتحه تاني وابعت الصورة دي.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.7), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                  ),
                  const SizedBox(height: Space.u18),
                  SelectableText(
                    widget.detail,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, height: 1.5), // design-lint: ok (نص تشخيصي صغير مقصود)
                  ),
                  if (widget.onRetry != null) ...<Widget>[
                    const SizedBox(height: Space.u18),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => unawaited(_retry()),
                      icon: _busy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) // design-lint: ok (مؤشر صغير جوه الزرار)
                          : const Icon(Icons.refresh),
                      label: Text(_busy ? 'بنجرّب…' : 'جرّب تاني'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

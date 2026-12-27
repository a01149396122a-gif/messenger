import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'data/app_lock_service.dart';
import 'data/app_settings.dart';
import 'data/theme_mode_service.dart';
import 'data/web_notification_open.dart';
import 'dev/media_bench.dart';
import 'data/crash_reporting.dart';
import 'data/timed_http_client.dart';
import 'data/notification_service.dart';
import 'data/perf_log.dart';
import 'data/push_service.dart';
import 'firebase_options.dart';
import 'supabase_config.dart';
import 'theme/app_theme.dart';
import 'theme/palette_store.dart';
import 'theme/arabic_material_localizations.dart';
import 'core/perf/image_cache_budget.dart';
import 'core/settings/app_settings_store.dart';
import 'core/settings/notification_alerts.dart';
import 'design/keyboard_inset.dart';

Future<void> main() async {
  final coldStart = DateTime.now();
  PerfLog.beginBoot(coldStart);
  WidgetsFlutterBinding.ensureInitialized();
  // سقف كاش الصور في الرام (الافتراضي ١٠٠ ميجا/١٠٠٠ صورة كثير على جهاز ضعيف).
  applyImageCacheBudget();
  // قياس كيبورد الويب (visualViewport): Flutter مابيبلّغش بارتفاع الكيبورد
  // على الويب، فالشيتات محتاجة الرقم ده من المتصفح نفسه.
  KeyboardInset.start();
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
  try {
    await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      // في النسخ الجديدة من supabase_flutter الاسم بقى publishableKey
      // (نفس المفتاح القديم اللي اسمه anon key).
      publishableKey: SupabaseConfig.supabaseAnonKey,
      // سقف زمني على كل طلب: من غير كده أي اتصال «بيعلّق» بيسيب الشاشة على
      // سبينر للأبد (١٦٧ نداء شبكة، ٨ بس عليهم مهلة). التفاصيل في
      // `timed_http_client.dart`.
      httpClient: createSupabaseHttpClient(),
    );
  } catch (error, stack) {
    debugPrint('[boot] supabase init failed: $error\n$stack');
    runApp(BootFailedApp(detail: '$error'));
    return;
  }

  // إشعارات الرسايل: القناة بس. إذن الإشعارات (أندرويد 13+) بيتطلب
  // بعد تسجيل الدخول ومعاه شرح بالعربي — مش على شاشة فاضية.
  //
  // الإشعارات مش شرط للإقلاع: لو فشلت، التطبيق بيفتح من غير إشعارات
  // بدل ما يقف.
  try {
    await NotificationService.instance.init();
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
    runApp(BootFailedApp(detail: '$error'));
    return;
  }
  runApp(const MessengerApp());
  // أنواع تنبيهات الإشعارات مالهاش لازمة لأول إطار: مش بتتقرا غير وقت
  // عرض إشعار، والمستهلك نفسه بينادي `load()` قبل ما يستخدمها
  // (`notification_service.dart`)، فالتأجيل هنا مش بيفقد حاجة.
  unawaited(NotificationAlertStore.instance.load().catchError((Object _) {}));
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
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        ArabicMaterialLocalizations.delegate,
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
                  Icon(Icons.settings_suggest, size: 56, color: AppTheme.seed),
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
class BootFailedApp extends StatelessWidget {
  const BootFailedApp({super.key, required this.detail});

  /// نص الاستثناء — بيتعرض صغير تحت عشان لو المشكلة كمّلت، المستخدم
  /// يبعتها في صورة ونعرف السبب من غير لوج من الكمبيوتر.
  final String detail;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        ArabicMaterialLocalizations.delegate,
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
                  const Icon(Icons.error_outline, size: 56, color: AppTheme.seed),
                  const SizedBox(height: Space.u18),
                  const Text(
                    'التطبيق مش قادر يبدأ',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Space.u12),
                  const Text(
                    'حصل خطأ وأنا بجهّز التطبيق. اقفله من قائمة المهام وافتحه '
                    'تاني. لو المشكلة كمّلت، ابعت الصورة دي.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.7), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                  ),
                  const SizedBox(height: Space.u18),
                  SelectableText(
                    detail,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, height: 1.5), // design-lint: ok (نص تشخيصي صغير مقصود)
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

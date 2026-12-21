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
import 'dev/media_bench.dart';
import 'data/crash_reporting.dart';
import 'data/notification_service.dart';
import 'data/frame_metrics.dart';
import 'data/perf_log.dart';
import 'data/push_service.dart';
import 'firebase_options.dart';
import 'supabase_config.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  final coldStart = DateTime.now();
  PerfLog.beginBoot(coldStart);
  WidgetsFlutterBinding.ensureInitialized();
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
    } catch (_) {
      // من غير Firebase التطبيق شغال، بس مفيش إشعارات بعيدة ولا تقارير أخطاء
    }
  }

  await Supabase.initialize(
    url: SupabaseConfig.supabaseUrl,
    // في النسخ الجديدة من supabase_flutter الاسم بقى publishableKey
    // (نفس المفتاح القديم اللي اسمه anon key).
    publishableKey: SupabaseConfig.supabaseAnonKey,
  );


  // إشعارات الرسايل: القناة بس. إذن الإشعارات (أندرويد 13+) بيتطلب
  // بعد تسجيل الدخول ومعاه شرح بالعربي — مش على شاشة فاضية.
  //
  // التهيئة اتأجلت لبعد أول فريم (شوف تحت): مفيش إشعار هيوصل في أول
  // 200 مللي ثانية، ومفيش داعي المستخدم يستنى إنشاء القنوات وتحميل
  // الإعدادات قبل ما يشوف أي حاجة.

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

  await ThemeModeService.instance.load();
  // إعدادات الجهاز (نغمة/اهتزاز/معاينة/حجم خط/عدّاد الشبكة) قبل أول إطار،
  // عشان الشاشة ما تفتحش بحجم خط افتراضي وبعدين تنط.
  await AppSettings.instance.load();
  // قفل التطبيق قبل أول إطار: الحالة بتتقرأ من التخزين، فلو القفل مفعّل
  // التطبيق بيفتح على شاشة القفل من غير ما محتوى يبان لحظة.
  await AppLockService.instance.load();
  runApp(const MessengerApp());
  // الحاجات اللي مش شرط لأول فريم بتتعمل بعده: التقاط الأخطاء وخدمة
  // الإشعارات. كانت بتتعمل قبل runApp وبتزود الإقلاع البارد من غير أي
  // فايدة يشوفها المستخدم.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(CrashReporting.init());
    unawaited(
      NotificationService.instance.init().then((_) {
        // الدوس على إشعار محلي يمشي في نفس مسار الدوس على إشعار FCM.
        NotificationService.instance.onOpenChat = PushService.instance.openChat;
      }),
    );
  });
  // قياس الفريمات والذاكرة وعدّاد المؤقتات: بيشتغل بس لو البناء اتعمل بـ
  // --dart-define=PERF_TRACE=true، وصفر تكلفة في نسخة المستخدم.
  FrameMetrics.start();
  PerfLog.startWakeupLog();
}

/// شاشة بتظهر لو بيانات Supabase لسه مكانها فاضي.
/// أحسن من كراش غامض في وشه.
class SetupNeededApp extends StatelessWidget {
  const SetupNeededApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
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

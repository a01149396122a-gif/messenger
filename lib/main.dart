import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'data/network_status.dart';
import 'data/theme_mode_service.dart';
import 'data/time_format_service.dart';
import 'data/crash_reporting.dart';
import 'features/calls/call_kit_service.dart';
import 'data/notification_service.dart';
import 'data/perf_log.dart';
import 'data/push_service.dart';
import 'firebase_options.dart';
import 'supabase_config.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  final coldStart = DateTime.now();
  WidgetsFlutterBinding.ensureInitialized();
  // أول إطار مرسوم = الإقلاع البارد اللي المستخدم حاسسه
  WidgetsBinding.instance.addPostFrameCallback((_) {
    PerfLog.record(
      'cold_start',
      DateTime.now().difference(coldStart).inMilliseconds,
    );
  });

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
  await NotificationService.instance.init();
  // الدوس على إشعار محلي يمشي في نفس مسار الدوس على إشعار FCM.
  NotificationService.instance.onOpenChat = PushService.instance.openChat;

  // مكالمات: واجهة المكالمة الواردة (شاشة القفل + الإشعار) وقبول/رفض منها.
  await CallKitService.instance.init();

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
  // إعداد 12/24 ساعة قبل أول إطار: من غيره أول رسالة تظهر بنظام غلط
  // لحظة، وبعدها تتغيّر — أوحش من إنها تستنى.
  await TimeFormatService.instance.load();
  // نوع الشبكة (موبايل/واي فاي) لتحذير استهلاك الباقة في معاينة المرفقات.
  unawaited(NetworkStatus.instance.start());
  runApp(const MessengerApp());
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
              padding: EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.settings_suggest, size: 56, color: AppTheme.seed),
                  SizedBox(height: 18),
                  Text(
                    'محتاج بيانات Supabase الأول',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'افتح الملف lib/supabase_config.dart وحط فيه:\n'
                    'supabaseUrl و supabaseAnonKey\n'
                    'من Project Settings → API في لوحة Supabase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.7),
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

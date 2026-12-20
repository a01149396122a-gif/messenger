import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'data/app_settings.dart';
import 'data/theme_mode_service.dart';
import 'data/crash_reporting.dart';
import 'features/calls/call_kit_service.dart';
import 'data/notification_service.dart';
import 'data/perf_log.dart';
import 'data/push_service.dart';
import 'firebase_options.dart';
import 'supabase_config.dart';
import 'theme/app_theme.dart';

/// تتبع الإقلاع: كل خطوة قبل أول إطار بتطبع وقتها في logcat.
///
/// ليه؟ «الإقلاع بطيء» مش رقم. بنحتاج نعرف أنهي خطوة بالظبط بتاخد الوقت:
/// فايربيز، Supabase، الإشعارات، ولا قراءة التخزين. بيتقري بـ:
///   adb logcat | grep boot
/// السطور دي بتطلع في نسخة الإصدار كمان، ومش فيها أي بيانات مستخدم.
/// تقدر تتقفل من هنا لو خلصنا القياس.
const bool kBootTrace = true;

/// خطوات الإقلاع اللي بتتأجل لبعد أول إطار — للقياس **واحدة واحدة**.
///
/// فاضية = كل حاجة زي ما هي بالحرف (السلوك الأصلي). عشان تقيس خطوة، حط
/// اسمها هنا، اعمل بناء، وقيس 10 إقلاعات باردة، وبعدين شيلها أو سيبها.
/// القيم المتاحة: 'crashlytics'، 'notifications'، 'callkit'.
const Set<String> kDeferBootSteps = <String>{};

void _bootMark(String step, DateTime startedAt) {
  if (!kBootTrace) return;
  final ms = DateTime.now().difference(startedAt).inMilliseconds;
  debugPrint('[boot] $step ${ms}ms');
}

Future<void> main() async {
  final coldStart = DateTime.now();
  WidgetsFlutterBinding.ensureInitialized();
  var mark = coldStart;
  // أول إطار مرسوم = الإقلاع البارد اللي المستخدم حاسسه
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final total = DateTime.now().difference(coldStart).inMilliseconds;
    PerfLog.record('cold_start', total);
    // الخطوات المؤجلة بتتنفذ بعد أول إطار دايمًا — مش مربوطة بالتتبع.
    unawaited(_runDeferredBootSteps());
    if (kBootTrace) {
      debugPrint('[boot] first_frame ${total}ms');
      // حجم التخزين المحلي: كاش الرسايل بيكبر مع الاستخدام، وقراءته كلها
      // بتحصل عند أول getInstance قبل أول إطار. الرقم ده بيقول إذا كان
      // هو سبب التباطؤ.
      unawaited(() async {
        try {
          final prefs = await SharedPreferences.getInstance();
          var stringBytes = 0;
          for (final key in prefs.getKeys()) {
            final value = prefs.get(key);
            if (value is String) stringBytes += value.length;
          }
          debugPrint('[boot] prefs keys=${prefs.getKeys().length} strings=${stringBytes}B');
        } catch (_) {}
      }());
    }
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
      _bootMark('firebase', mark);
      mark = DateTime.now();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      // بعد initializeApp: التقاط أخطاء الواجهة والـ zone الرئيسي.
      if (!kDeferBootSteps.contains('crashlytics')) {
        await CrashReporting.init();
        _bootMark('crashlytics', mark);
        mark = DateTime.now();
      }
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
  _bootMark('supabase', mark);
  mark = DateTime.now();


  // إشعارات الرسايل: القناة بس. إذن الإشعارات (أندرويد 13+) بيتطلب
  // بعد تسجيل الدخول ومعاه شرح بالعربي — مش على شاشة فاضية.
  if (!kDeferBootSteps.contains('notifications')) {
    await NotificationService.instance.init();
    _bootMark('notifications', mark);
    mark = DateTime.now();
  }
  // الدوس على إشعار محلي يمشي في نفس مسار الدوس على إشعار FCM.
  NotificationService.instance.onOpenChat = PushService.instance.openChat;

  // مكالمات: واجهة المكالمة الواردة (شاشة القفل + الإشعار) وقبول/رفض منها.
  if (!kDeferBootSteps.contains('callkit')) {
    await CallKitService.instance.init();
    _bootMark('callkit', mark);
    mark = DateTime.now();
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

  _bootMark('system_ui', mark);
  mark = DateTime.now();

  await ThemeModeService.instance.load();
  _bootMark('theme_prefs', mark);
  mark = DateTime.now();
  await AppSettings.instance.load();
  _bootMark('app_settings', mark);
  runApp(const MessengerApp());
}

/// بتنفّذ الخطوات المؤجلة بعد أول إطار، بنفس ترتيبها الأصلي.
Future<void> _runDeferredBootSteps() async {
  if (kDeferBootSteps.isEmpty) return;
  var mark = DateTime.now();
  if (kDeferBootSteps.contains('crashlytics')) {
    try {
      await CrashReporting.init();
    } catch (_) {}
    _bootMark('deferred_crashlytics', mark);
    mark = DateTime.now();
  }
  if (kDeferBootSteps.contains('notifications')) {
    try {
      await NotificationService.instance.init();
    } catch (_) {}
    _bootMark('deferred_notifications', mark);
    mark = DateTime.now();
  }
  if (kDeferBootSteps.contains('callkit')) {
    try {
      await CallKitService.instance.init();
    } catch (_) {}
    _bootMark('deferred_callkit', mark);
  }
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
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold), // design-lint: ok
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'افتح الملف lib/supabase_config.dart وحط فيه:\n'
                    'supabaseUrl و supabaseAnonKey\n'
                    'من Project Settings → API في لوحة Supabase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.7), // design-lint: ok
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

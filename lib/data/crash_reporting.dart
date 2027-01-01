
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import 'app_version.dart';

/// تسجيل الأخطاء في Firebase Crashlytics.
///
/// فايربيز متضاف عندنا أصلاً للإشعارات، فمفيش حساب جديد ولا كارت.
/// اللي بيتسجل:
///   * أي خطأ في الواجهة (build/draw) — ده كان بيقفل التطبيق من غير أثر.
///   * أي Future بيرمي من غير try (أخطاء الـ zone الرئيسي).
///   * أخطاء مش قاتلة بنسجلها بنفسنا (رفع فشل، إرسال فشل...) بـ [record].
///
/// كل حاجة هنا جوّه try: لو Crashlytics نفسه وقع، التطبيق يكمل عادي.
class CrashReporting {
  CrashReporting._();

  static bool _ready = false;

  /// true معناها إن الالتقاط شغال فعلًا — الاختبارات والواجهة بيسألوا عليها.
  static bool get isReady => _ready;

  static Future<void> init() async {
    if (!FirebaseConfig.isConfigured) return;
    FirebaseCrashlytics crashlytics;
    try {
      crashlytics = FirebaseCrashlytics.instance;
    } catch (_) {
      // من غير Crashlytics التطبيق شغال عادي
      return;
    }

    // المعالجات بتتركب الأول، قبل أي نداء ممكن يرمي.
    //
    // setCrashlyticsCollectionEnabled وsetCustomKey نداءات على القناة
    // الأصلية، ولو واحد فيهم فشل كان الـcatch اللي تحت بيبلع الخطأ كله
    // والتطبيق بيفضل من غير أي التقاط للأخطاء — وده بالظبط الوقت اللي
    // محتاجينه فيه.
    //
    // أخطاء الواجهة: التطبيق بيرسم إطار ومش قادر يكمل — دي fatal.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
      try {
        crashlytics.recordFlutterFatalError(details);
      } catch (_) {
        // مفيش حاجة تتعمل
      }
    };

    // أخطاء غير ملتقطة في الـ zone الرئيسي (await من غير catch).
    // بنرجّع true عشان النظام ميعتبرهاش crash ويقفل التطبيق.
    PlatformDispatcher.instance.onError = (error, stack) {
      try {
        crashlytics.recordError(error, stack, fatal: true);
      } catch (_) {
        // مفيش حاجة تتعمل
      }
      return true;
    };

    try {
      // في وضع التطوير بنقفل الجمع: أخطاء الشغل مش أخطاء المستخدمين،
      // وبتوصل التقارير مليانة ضوضاء.
      await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
      _ready = true;

      // نسخة البناء اللي المستخدم شغال عليها ("0.3.139+185"): رقم إصدار،
      // مش بيانات شخصية، وبيخلي التقرير يقول العطل ده في أنهي بناء.
      final build = await AppVersion.label();
      if (build != null && build.isNotEmpty) {
        await crashlytics.setCustomKey('build', build);
      }
    } catch (_) {
      // من غير Crashlytics التطبيق شغال عادي
    }
  }

  /// خطأ مش قاتل: العملية فشلت بس التطبيق مكمّل (رفع ملف، إرسال رسالة،
  /// دالة سيرفر رجّعت خطأ). [reason] بتظهر في لوحة Crashlytics كتصنيف،
  /// و[information] سطور سياق خفيفة بتتحط مع التقرير نفسه.
  static void record(
    Object error,
    StackTrace? stack, {
    String? reason,
    List<String> information = const <String>[],
  }) {
    if (!_ready) return;
    try {
      FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        information: information,
        fatal: false,
      );
    } catch (_) {
      // مفيش حاجة تتعمل
    }
  }

  /// خطأ مش متوقع في مسار حسّاس (مكالمة، تسجيل صوت): بيتسجل non-fatal
  /// مع تصنيف ومرحلة وسياق خفيف.
  ///
  /// [stage] اسم المرحلة، و[callId] رقم المكالمة اللي السيرفر ولّده،
  /// و[mime] نوع الملف — كلهم قيم تقنية مش بيانات شخصية.
  /// ممنوع يتبعت هنا أي محتوى رسالة أو اسم أو رقم تليفون.
  static void recordUnexpected(
    Object error,
    StackTrace? stack, {
    required String reason,
    String? stage,
    String? callId,
    String? mime,
  }) {
    final information = <String>[];
    if (stage != null && stage.isNotEmpty) information.add('stage=$stage');
    if (callId != null && callId.isNotEmpty) information.add('call_id=$callId');
    if (mime != null && mime.isNotEmpty) information.add('mime=$mime');
    record(error, stack, reason: reason, information: information);
  }

  /// سطر في سجل الجلسة — بيتشاف مع أي تقرير خطأ جاي بعديه.
  static void log(String message) {
    if (!_ready) return;
    try {
      FirebaseCrashlytics.instance.log(message);
    } catch (_) {
      // مفيش حاجة تتعمل
    }
  }
}

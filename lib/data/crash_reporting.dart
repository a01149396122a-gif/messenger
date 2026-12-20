import 'dart:ui';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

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
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      // في وضع التطوير بنقفل الجمع: أخطاء الشغل مش أخطاء المستخدمين،
      // وبتوصل التقارير مليانة ضوضاء.
      await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
      _ready = true;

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
    } catch (_) {
      // من غير Crashlytics التطبيق شغال عادي
    }
  }

  /// خطأ مش قاتل: العملية فشلت بس التطبيق مكمّل (رفع ملف، إرسال رسالة،
  /// دالة سيرفر رجّعت خطأ). [reason] بتظهر في لوحة Crashlytics كتصنيف.
  static void record(Object error, StackTrace? stack, {String? reason}) {
    if (!_ready) return;
    try {
      FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        fatal: false,
      );
    } catch (_) {
      // مفيش حاجة تتعمل
    }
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

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_version.dart';
import 'client_log_policy.dart';

/// عيون الأخطاء في القاعدة.
///
/// Crashlytics بتسجّل الأخطاء، بس مش حد بيقراها من غير حساب فايربيز. جدول
/// `client_error_logs` في القاعدة هو المكان اللي أي حد عنده صلاحية قاعدة
/// يقدر يقرا منه — وكان **ميّت**: آخر صف ٢٧ ديسمبر وبيلد ٢٧٦، لأن
/// [ClientLogPolicy.shouldUpload] كانت بتمنع أي كتابة في release. يعني
/// النسخة اللي الناس بتستخدمها فعليًا مالهاش أي أثر للأخطاء.
///
/// اللي هنا: أول ما القاعدة تجهز، بنربط معالجين عالميين بيبعتوا سطر للجدول:
///   * `FlutterError.onError` — خطأ في البناء/الرسم (اللي كان بيقفل التطبيق
///     من غير أثر).
///   * `PlatformDispatcher.instance.onError` — Future رمى من غير try.
///
/// **بنحترم المعالج اللي قبله** (Crashlytics): بننادي عليه الأول وبعدين
/// نسجّل، فمفيش تقرير بيضيع ومفيش واحد بيغطي على التاني.
class DbErrorSink {
  DbErrorSink._();

  static bool _installed = false;

  /// نفس الرسالة مرتين بس في الجلسة، وسقف ٤٠ سطر: خطأ متكرر (زي خطأ شبكة
  /// كل ثانية) ما يغرقش الجدول ويكلّف رحلات شبكة على نت المستخدم.
  static const int _maxRowsPerSession = 40;
  static const int _maxSameMessage = 2;
  static final Map<String, int> _seen = <String, int>{};
  static int _total = 0;

  /// اختبارات: تصفير العدّادات.
  @visibleForTesting
  static void resetThrottle() {
    _seen.clear();
    _total = 0;
  }

  /// اختبارات: هل اتركّب.
  static bool get isInstalled => _installed;

  /// بيربط المعالجين. بيتنادى مرة واحدة بعد `Supabase.initialize`.
  static void install(SupabaseClient db) {
    if (_installed) return;
    _installed = true;

    final FlutterExceptionHandler? previousFlutter = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      previousFlutter?.call(details);
      report(db, details.exceptionAsString(), details.stack, 'flutter_error');
    };

    // نوع `PlatformDispatcher.onError` في الـSDK بيرجّع void، فمفيش قيمة
    // نرجّعها منه (محاولة استخدام ناتجه كانت خطأ ترجمة: use_of_void_result).
    // بننادي اللي قبله (Crashlytics) وبنسجّل، وبعدين نرجّع false: يعني
    // «مش أنا اللي تعاملت» — النظام يكمل مساره العادي زي ما كان.
    final void Function(Object, StackTrace)? previousPlatform =
        PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      previousPlatform?.call(error, stack);
      report(db, '$error', stack, 'uncaught');
      return false;
    };
  }

  /// بيسجّل سطر واحد. كل حاجة جوّه try — الشاشة أهم من اللوج.
  static void report(
    SupabaseClient db,
    String message,
    StackTrace? stack,
    String screen,
  ) {
    if (!ClientLogPolicy.shouldUpload(isError: true)) return;
    // الحساب على أول سطر من الرسالة: الـstack بيختلف كل مرة، فالمفتاح
    // لازم يكون السبب مش المسار الكامل.
    final String key = message.split('\n').first;
    final int n = (_seen[key] ?? 0) + 1;
    if (n > _maxSameMessage || _total >= _maxRowsPerSession) return;
    _seen[key] = n;
    _total++;
    try {
      final String uid = db.auth.currentUser?.id ?? '';
      final String text = stack == null || stack == StackTrace.empty
          ? message
          : '$message\n\n${stack.toString().split('\n').take(12).join('\n')}';
      unawaited(db
          .from('client_error_logs')
          .insert(ClientLogPolicy.row(
            message: text,
            screen: screen,
            build: AppVersion.buildNumber,
            isError: true,
            userId: uid.isEmpty ? null : uid,
          ))
          .then((_) {}, onError: (Object _) {}));
    } catch (_) {
      // اللوج ما بيكسر التطبيق.
    }
  }
}

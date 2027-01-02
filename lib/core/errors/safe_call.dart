import 'package:flutter/foundation.dart';

import '../../data/crash_reporting.dart';
import '../../data/offline_error.dart';

/// تنفيذ عملية «أفضل جهد»: فشلها ما يوقفش الشاشة، بس ما يختفيش كمان.
///
/// **المشكلة اللي بتحلها:** الميزة فيها عشرات من الـcatch الصامت الفاضي. الشكل ده // design-lint: ok (شرح في تعليق، مش كود)
/// بيسكت عن كل حاجة بنفس الطريقة: انقطاع نت، خطأ صلاحيات (RLS)، وترحيل
/// قاعدة لسه ما اتطبقش، وخطأ برمجة حقيقي (`TypeError`/`StateError`).
/// النتيجة إن العطل الحي بيبان كأنه «قائمة فاضية» ومحدش يقدر يشخصه.
///
/// **القاعدة هنا:**
///   * فشل الشبكة المتوقع → مفيش تقرير (المستخدم شايف إنه أوفلاين أصلًا).
///   * أي فشل تاني → [CrashReporting.record] بـ[stage] كتصنيف، وبيرجع
///     القيمة البديلة عشان الشاشة تكمل.
Future<T?> runBestEffort<T>(
  Future<T> Function() action, {
  required String stage,
  T? fallback,
  bool ignoreOffline = true,
}) async {
  try {
    return await action();
  } catch (error, stack) {
    if (ignoreOffline && isOfflineError(error)) return fallback;
    CrashReporting.record(error, stack, reason: stage);
    // في التطوير بنشوفها في الكونسول: Crashlytics مقفول في وضع التصحيح.
    if (kDebugMode) debugPrint('best-effort failed [$stage]: $error');
    return fallback;
  }
}

/// تصنيفات اتسجلت في الجلسة دي — عشان المسارات المتكررة ما تلوّثش التقارير.
final Set<String> _reportedOnce = <String>{};

/// تسجيل خطأ **مرة واحدة لكل تصنيف في الجلسة**.
///
/// للمسارات اللي بتتكرر (polling، مزامنة، دورات تأمين): لو الحاجة واقفة،
/// كل دورة كل ثانية هتولّد نفس التقرير. مرة واحدة بتقول لنا إن العطل
/// موجود، والتكرار بيحوّل لوحة Crashlytics لضجيج.
void recordOncePerSession(
  Object error,
  StackTrace? stack, {
  required String stage,
  bool ignoreOffline = true,
}) {
  if (ignoreOffline && isOfflineError(error)) return;
  if (!_reportedOnce.add(stage)) return;
  CrashReporting.record(error, stack, reason: stage);
  if (kDebugMode) debugPrint('best-effort failed (once) [$stage]: $error');
}

/// للاختبارات: يصفّر الذاكرة عشان التصنيف يتسجل تاني.
@visibleForTesting
void resetOncePerSession() => _reportedOnce.clear();

/// للاختبارات: هل التصنيف ده اتسجل في الجلسة دي؟ (بيسأل عن التصنيف بس —
/// مفيش محتوى ولا معرّفات محفوظة هنا أصلًا).
@visibleForTesting
bool reportedThisSession(String stage) => _reportedOnce.contains(stage);

/// نسخة متزامنة للعمليات اللي مش بترجع Future (فك ترميز، حساب).
T? runBestEffortSync<T>(
  T Function() action, {
  required String stage,
  T? fallback,
  bool ignoreOffline = true,
}) {
  try {
    return action();
  } catch (error, stack) {
    if (ignoreOffline && isOfflineError(error)) return fallback;
    CrashReporting.record(error, stack, reason: stage);
    if (kDebugMode) debugPrint('best-effort failed [$stage]: $error');
    return fallback;
  }
}

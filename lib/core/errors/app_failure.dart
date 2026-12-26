import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, PostgrestException;

import '../../data/crash_reporting.dart';
import '../../data/offline_error.dart';
import '../../data/request_timeout.dart';
import 'server_messages.dart';

/// نوع الفشل — اللي بيحدد الرسالة والتصرف (يعيد؟ يقول للمستخدم يستنى؟).
enum FailureKind {
  /// مفيش نت عند المستخدم.
  offline,

  /// الشبكة موجودة والسيرفر ماردّش في الوقت.
  timeout,

  /// صلاحيات (RLS / محظور / مش عضو).
  permission,

  /// الحاجة مش موجودة (اسم مستخدم، محادثة، رسالة).
  notFound,

  /// موجودة بالفعل (اسم مستخدم محجوز، عضو مكرر).
  conflict,

  /// السيرفر رفض التنفيذ لسبب تاني.
  server,

  /// حاجة مش معروفة — رسالة عامة، والتفصيل في اللوج.
  unknown,
}

/// خطأ واحد بشكل واحد، برسالة عربية مفهومة وتفصيل تقني للّوج.
///
/// **المشكلة اللي بيحلها:** ٢٤٨ `catch` صامت في التطبيق. الشكل ده بيسكت
/// عن كل حاجة بنفس الطريقة، والشاشة بتفضل على سبينر أو بتقول «مفيش
/// نتايج» وهي أصلاً فشلت. والكود التقني (`PGRST116`, `42501`) مش حاجة
/// تتقال للمستخدم.
///
/// القاعدة: [message] للمستخدم، [detail] للّوج. عمرهم ما يتبادلوا.
class AppFailure {
  const AppFailure({
    required this.kind,
    required this.message,
    this.detail,
  });

  final FailureKind kind;

  /// الرسالة العربية اللي تتعرض للمستخدم.
  final String message;

  /// كود/تفصيل تقني — للّوج بس.
  final String? detail;

  static const String retryLabel = 'جرّب تاني';

  /// ترجمة أي استثناء لفشل مفهوم.
  factory AppFailure.from(Object error) {
    if (error is RequestTimeout) {
      return AppFailure(
        kind: FailureKind.timeout,
        message: RequestTimeout.message,
        detail: error.toString(),
      );
    }
    if (error is PostgrestException) {
      final String code = error.code ?? '';
      if (code == 'PGRST116' || code == '404') {
        return AppFailure(
          kind: FailureKind.notFound,
          message: 'مفيش حاجة بالاسم ده.',
          detail: code,
        );
      }
      if (code == '403' || code == '42501') {
        return AppFailure(
          kind: FailureKind.permission,
          message: 'مش مسموح بالعملية دي.',
          detail: code,
        );
      }
      // 22023 بتيجي من `raise exception` في دوال التعديل/الحذف ورسالتها
      // إنجليزية ومفهومة (نافذة قفلت، محتوى فاضي، طلبات كتير). قبل كده
      // كان أي 23xxx بيتقال عنه «الحاجة دي موجودة بالفعل».
      final String? known = serverMessageArabic(error.message);
      if (known != null) {
        return AppFailure(
          kind: FailureKind.permission,
          message: known,
          detail: code.isEmpty ? error.message : code,
        );
      }
      if (code.startsWith('23')) {
        return AppFailure(
          kind: FailureKind.conflict,
          message: 'الحاجة دي موجودة بالفعل.',
          detail: code,
        );
      }
      if (code == '57014') {
        return AppFailure(
          kind: FailureKind.timeout,
          message: 'الطلب خد وقت أطول من اللازم — جرّب تاني.',
          detail: code,
        );
      }
      return AppFailure(
        kind: FailureKind.server,
        message: 'السيرفر مش قادر ينفّذ الطلب — جرّب تاني.',
        detail: code.isEmpty ? error.message : code,
      );
    }
    if (error is AuthException) {
      return AppFailure(
        kind: FailureKind.permission,
        message: 'الجلسة خلصت — ادخل تاني.',
        detail: error.message,
      );
    }
    if (isOfflineError(error)) {
      return AppFailure(
        kind: FailureKind.offline,
        message: 'مفيش نت — جرّب تاني لما الشبكة ترجع.',
        detail: error.toString(),
      );
    }
    return AppFailure(
      kind: FailureKind.unknown,
      message: 'حصل خطأ — جرّب تاني.',
      detail: error.toString(),
    );
  }
}


/// رسالة فشل عملية حذف/تعديل على السيرفر.
///
/// الفشل اللي عمره ما هينجح (الدالة نفسها مش موجودة على السيرفر: PGRST202
/// أو 42883) ليه رسالة مختلفة عن فشل عابر — قبل كده الاتنين كانوا
/// «حصل خطأ غير متوقع» والمستخدم يدوس تاني للأبد.
String deletionFailureMessage(Object error, {required String what}) {
  // السيرفر رد إن الرسالة مش موجودة أو النافذة قفلت (RPC بيرجّع false، أو
  // نسخة أقدم بترمي StateError): بنقول السبب بنص النافذة، مش «حصل خطأ غير
  // متوقع». ده المسار اللي بيحصل لما النافذة تقفل بين رسم القائمة والضغطة.
  if (isMessageGone(error)) {
    if (what.contains('عندي')) return 'الرسالة دي اتشالت خلاص.';
    return deleteWindowClosedText;
  }
  if (error is PostgrestException) {
    final String code = error.code ?? '';
    if (code == 'PGRST202' || code == '42883') {
      return '$what مش متاح على السيرفر دلوقتي — كلّم الدعم';
    }
  }
  return '$what فشل — ${AppFailure.from(error).message}';
}

/// نتيجة عملية محمية: نجحت بقيمة، أو فشلت بفشل مفهوم.
class Guarded<T> {
  const Guarded.ok(T this.value) : failure = null;
  const Guarded.failed(AppFailure this.failure) : value = null;

  final T? value;
  final AppFailure? failure;

  bool get ok => failure == null;
}

/// تنفيذ عملية مع تسجيل الفشل **وإرجاعه** بدل بلعه.
///
/// الشاشة اللي بتستدعيها بتعرض [Guarded.failure] بحالة خطأ فيها «جرّب
/// تاني»، بدل ما تفضل على سبينر أو تقول «مفيش حاجة» وهي مش عارفة.
Future<Guarded<T>> guard<T>(
  Future<T> Function() action, {
  required String stage,
}) async {
  try {
    return Guarded<T>.ok(await action());
  } catch (error, stack) {
    final AppFailure failure = AppFailure.from(error);
    // الشبكة/المهلة مش عيوب برمجية: المستخدم شايفها، ومش محتاجة تقرير.
    if (failure.kind != FailureKind.offline &&
        failure.kind != FailureKind.timeout) {
      CrashReporting.record(error, stack, reason: stage);
    }
    if (kDebugMode) debugPrint('guarded failed [$stage]: $error');
    return Guarded<T>.failed(failure);
  }
}

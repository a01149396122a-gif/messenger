/// نصوص فشل بدء التسجيل — مكان واحد للاتنين:
///
/// * `VoiceService.startDetailed()` بيرجّع [VoiceStartResult] والواجهة
///   بتترجمه بـ[voiceProblemText].
/// * ماكينة التسجيل في الشات (`VoiceRecordController`) بترمي الاستثناء
///   نفسه من محوّل المتصفح، والواجهة بتترجمه بـ[voiceRecorderErrorText].
///
/// قبل كده المسار التاني كان بيرد على كل حاجة بـ«جرّب تاني» — حتى لما
/// الإذن مقفول، وإعادة المحاولة مش هتنجح أبداً. المستخدم ما كانش يعرف
/// إن فيه إذن محتاج يفتحه.
library;

import 'package:flutter/foundation.dart';

import '../../../data/voice_service.dart';

/// رسالة الفشل لسبب معروف. فاضي معناها «مفيش فشل».
String voiceProblemText(VoiceStartResult result) {
  return switch (result) {
    VoiceStartResult.noDevice => 'مفيش ميك متاح على الجهاز',
    VoiceStartResult.denied => kIsWeb
        ? 'إذن المايك مقفول — افتحه من إعدادات المتصفح واسمح بالميك'
        : 'الإذن مرفوض — افتح إعدادات التطبيق واسمح بالميك',
    VoiceStartResult.busy => 'الميك مشغول بتطبيق تاني',
    VoiceStartResult.unsupported => 'التسجيل مش متاح في المتصفح ده — جرّب كروم أو سفاري',
    VoiceStartResult.failed => 'مش قادر أبدأ التسجيل — جرّب تاني',
    VoiceStartResult.ok => '',
  };
}

/// رسالة الفشل لاستثناء جاي من مسجّل الصوت.
///
/// التصنيف نفسه اللي `VoiceService` بيستخدمه، فالحالتين بيتكلموا بنفس
/// الكلام: إذن مقفول ≠ مفيش مايك ≠ فشل عابر.
String voiceRecorderErrorText(Object error) =>
    voiceProblemText(VoiceService.classifyStartError(error));

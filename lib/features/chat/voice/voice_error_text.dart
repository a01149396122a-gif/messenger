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
    // على الويب «مرفوض» بيشمل كمان الصفحة اللي مش https أو الـiframe اللي
    // مش سامح بالميك (SecurityError) — الاتنين مش إذن مقفول بالمعنى
    // الحرفي، فالنص بيغطي الحالتين بدل ما يوجّه المستخدم لمكان غلط.
    VoiceStartResult.denied => kIsWeb
        ? 'المتصفح مش سامح بالميك — افتح إعدادات الموقع واسمح بالميك '
            '(ولازم تكون الصفحة https)'
        : 'الإذن مرفوض — افتح إعدادات التطبيق واسمح بالميك',
    VoiceStartResult.busy => 'الميك مشغول بتطبيق تاني',
    // «جرّب كروم أو سفاري» كلام متصفح. على أندرويد الجهاز نفسه هو اللي
    // مش بيدعم النوع، ونص المتصفح كان بيطلع له وهو مش على متصفح خالص.
    VoiceStartResult.unsupported => kIsWeb
        ? 'التسجيل مش متاح في المتصفح ده — جرّب كروم أو سفاري'
        : 'الجهاز مش بيدعم نوع التسجيل ده',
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

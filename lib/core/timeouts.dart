/// مهل الشبكة والبيزنس.
///
/// دي مش حركة: قيم بتحدد امتى نعتبر الطلب فشل، وامتى نسأل السيرفر تاني،
/// وقد إيه يفضل إعداد زي الكتم. المدد اللي بتظهر على الشاشة في `Dwell`،
/// والحركة نفسها في `WaMotion`.
library;

abstract final class Timeouts {
  /// أقصى انتظار لتحميل الحالات.
  static const Duration statusLoad = Duration(seconds: 15);

  /// كل قد إيه نسأل على حالات جديدة.
  static const Duration statusPoll = Duration(seconds: 60);

  /// بعد قد إيه من غير تفاعل نعتبر المشاهد ساب الحالات.
  static const Duration statusIdle = Duration(minutes: 5);

  /// أقصى انتظار لتنزيل ملف.
  static const Duration download = Duration(seconds: 30);

  /// سقف انتظار لقطة الإقلاع (`boot_snapshot`) على شاشة القايمة.
  ///
  /// النداء ده هو اللي بيقفل أول رسم للقايمة، فمن غير سقف الشاشة تفضل على
  /// مؤشر التحميل. بس السقف لازم يفضل **أقل** من مهلة طبقة الشبكة
  /// (`RequestTimeouts.standard` = ٢٠ث) وإلا الشاشة تستنى أطول من اللي
  /// الشبكة نفسها بتستناه. الرقم هنا ١٢ ثانية زي اللي كان مكتوب جوه
  /// الشاشة بالحرف — اتنقل هنا عشان يبقى في مكان واحد مع باقي المهل.
  static const Duration bootSnapshot = Duration(seconds: 12); // design-lint: ok (مهلة شبكة)

  /// أقصى انتظار لطلب عادي (تأكيد إرسال رسالة).
  static const Duration requestDefault = Duration(seconds: 10);

  /// استنى قد إيه قبل إعادة محاولة تحميل أو إرسال.
  static const Duration retryBackoff = Duration(milliseconds: 250);

  /// زيادة صغيرة فوق ميعاد إعادة المحاولة عشان ما نتصادمش معاه.
  static const Duration retryJitter = Duration(milliseconds: 5);

  /// تأخير البحث بعد آخر حرف.
  static const Duration searchDebounce = Duration(milliseconds: 400);

  /// نافذة منع تكرار نفس الحدث.
  static const Duration eventDedupe = Duration(seconds: 1);

  /// بعد ما مكالمة صوتية تتصل: استنى قد إيه قبل ما نحكم إن مفيش صوت واصل
  /// من الطرف التاني. أطول من أي إقلاع طبيعي للصوت، وأقصر من إن المستخدم
  /// يفضل قاعد مستني من غير ما يعرف السبب.
  static const Duration callAudioWatchdog = Duration(seconds: 10);

  /// استنى قد إيه قبل تثبيت حالة إيقاف التسجيل.
  static const Duration pauseSettle = Duration(seconds: 1);

  /// إعداد الكتم الافتراضي (٨ ساعات).
  static const Duration mutePreset = Duration(hours: 8);

  /// أقصى طول لتسجيل فيديو.
  static const Duration maxVideoRecording = Duration(seconds: 60);

  /// نبضة ساعة التسجيل.
  static const Duration recordingTick = Duration(seconds: 1);

  /// مدد استطلاع الرأي المعروضة للمستخدم.
  static const Duration poll1h = Duration(hours: 1);
  static const Duration poll3h = Duration(hours: 3);
  static const Duration poll24h = Duration(hours: 24);
}

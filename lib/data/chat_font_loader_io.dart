import 'dart:io';

/// بنجرّي في بيئة الاختبارات؟
///
/// `flutter test` بيحط `FLUTTER_TEST=true` في بيئة العملية. التحميل وقت
/// التشغيل مش محتاجينه هناك (الاختبارات بتحمّل الخط بنفسها من
/// `flutter_test_config.dart`)، وأسوأ من كده: `FontLoader.load` بيبلّغ
/// `SystemFonts` فيجدول إعادة تخطيط بعد ما شجرة الودجت بتاعة الاختبار
/// بتتشال، فالاختبار بيفشل بـ«An animation is still running even after the
/// widget tree was disposed».
bool get runningUnderFlutterTest =>
    Platform.environment.containsKey('FLUTTER_TEST');

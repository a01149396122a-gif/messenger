// رسالة صوت صفر بايت: ممنوع تتحول لفقاعة في الشات.
//
// ده العيب اللي وصل لعبدالله: رسالة صوت بتطلع فاضية. السبب إن كل تستات
// الصوت بتفترض إن التسجيل رجّع بايتات — مفيش fake recorder. الملف ده
// بيستخدم واحد (`test/support/fake_voice_recorder.dart`) على الخطاف
// `VoiceService.debugStopOverride`.
//
// الملف ده فيه التستين اللي بيعدّوا (على مستوى الخدمة). تست الشاشة
// نفسه محفوظ في `test/quality/wip/voice_screen_zero_byte_test.dart.wip`
// لحد ما نعرف ليه الشاشة مش بترسم الفقاعة في بيئة التست.
//
// بيتشغل بـ: flutter test test/quality/voice_zero_byte_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/data/voice_service.dart';

import '../support/fake_voice_recorder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(FakeVoiceRecorder.uninstall);

  test('التسجيل الصفر بايت بيترفض من الخدمة نفسها', () async {
    FakeVoiceRecorder.installEmpty();
    final rec = await VoiceService.instance.stop();
    expect(rec, isNull, reason: 'أقل من ١ كيلو مش رسالة صوتية');
    expect(FakeVoiceRecorder.stops, 1, reason: 'الخطاف اتنادى فعلًا');
  });

  testWidgets('تسجيل سليم بيعدي (الحارس مش قافل كل حاجة)', (tester) async {
    FakeVoiceRecorder.installValid(bytes: 4096, ms: 2500);
    final rec = await VoiceService.instance.stop();
    expect(rec, isNotNull);
    expect(rec!.size, 4096);
    expect(FakeVoiceRecorder.stops, 1);
  });
}

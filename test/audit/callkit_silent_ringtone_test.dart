// نغمة إشعار المكالمة الواردة: «صامت» و«باهت» بيمرّروا ملف صوت صامت،
// و«صوت واهتزاز» بيفضل على نغمة النظام الافتراضية زي النهارده.
//
// الاختبار ده بيقيس الباراميتر اللي الكود بيبنيه — مش صوت مسموع، ومش
// تشغيل حقيقي للـisolate الخلفي. مفيش تشغيل للتطبيق هنا.
//
// flutter test test/audit/callkit_silent_ringtone_test.dart
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/notification_alerts.dart';
import 'package:messenger/features/calls/call_kit_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

CallKitParams _params() => CallKitService.incomingParams(
      callId: 'call-1',
      chatId: 'chat-1',
      callerId: 'u-2',
      callerName: 'سارة',
    );

/// نغمة الإشعار الواردة زي ما الكود بيبنيها. النوع nullable لأن البلجن
/// نفسه بيعرّف `ringtonePath` كـ`String?`.
String? _ringtonePath() => _params().android?.ringtonePath;

/// شكل الشاشة — nullable زي تعريف البلجن (`bool? isShowFullLockedScreen`).
bool? _fullScreen() => _params().android?.isShowFullLockedScreen;

void _set(NotificationAlert alert) {
  NotificationAlertStore.instance.of(NotificationKind.call).value = alert;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NotificationAlertStore.instance.reset();
  });

  test('صوت واهتزاز: مفيش ملف صامت، والنغمة الافتراضية زي النهارده', () {
    _set(NotificationAlert.loud);
    expect(CallKitService.alertIsSilent(), isFalse);
    expect(_ringtonePath(), 'system_ringtone_default');
  });

  test('صامت: بيتمرّر اسم ملف الصوت الصامت', () {
    _set(NotificationAlert.silent);
    expect(CallKitService.alertIsSilent(), isTrue);
    expect(_ringtonePath(), 'call_silent');
  });

  test('باهت: بيتمرّر اسم ملف الصوت الصامت كمان', () {
    _set(NotificationAlert.faded);
    expect(CallKitService.alertIsSilent(), isTrue);
    expect(_ringtonePath(), 'call_silent');
  });

  test('قيمة محفوظة في تخزين وهمي: الباراميتر بيتغيّر بعد التحميل', () async {
    // ده إثبات على مستوى الوحدة إن القيمة المحفوظة بتحكم الباراميتر.
    // مش إثبات إن الـisolate الخلفي الحقيقي بيقرا الإعداد وقت المكالمة.
    SharedPreferences.setMockInitialValues(<String, Object>{
      NotificationAlertStore.keyFor(NotificationKind.call): 'silent',
    });
    NotificationAlertStore.instance.reset();
    await NotificationAlertStore.instance.load();
    expect(_ringtonePath(), 'call_silent');
  });

  test('شكل الشاشة مش اتغيّر: الاختيار بيتحكم في الصوت بس', () {
    _set(NotificationAlert.loud);
    final bool? full = _fullScreen();
    _set(NotificationAlert.silent);
    expect(_fullScreen(), full);
  });
}

// صف «المكالمات» في صفحة الإشعارات لازم يوصل للرنّال الحقيقي:
// «صامت» معناها مفيش رنين ولا اهتزاز — مش اختيار بيتحفظ وبيتعرض وبس.
//
// الاختبار بيشوف السلوك من بره: `CallRinger.isRinging` بعد `start()`.
// في بيئة الاختبار مفيش مشغّل صوت، فالمؤشر اللي بيتقاس هو مؤقت الاهتزاز —
// ونفس ده اللي بيوقّف الرنين كله لما الشكل يبقى «صامت».
//
// flutter test test/audit/call_alert_ringer_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/core/settings/notification_alerts.dart';
import 'package:messenger/features/calls/call_ringer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // التخزين الوهمي لازم قبل أي قراءة: `CallSoundPrefs.load()` بتقرا
    // SharedPreferences، ومن غير الموك بيتفرق استثناء.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // أول مرة just_audio يلمس المنصة ببعت `disposeAllPlayers` من غير انتظار،
    // ومفيش بلجن صوت في الاختبار، فالاستثناء بيطلع في الـzone ومش بيتلقط
    // بـtry/catch جوه الرنّال. بنحرقه مرة واحدة هنا عشان مايفشّلش أول اختبار.
    final Completer<void> warmed = Completer<void>();
    runZonedGuarded(() async {
      await CallRinger.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await CallRinger.instance.stop();
      if (!warmed.isCompleted) warmed.complete();
    }, (Object error, StackTrace stack) {
      // صوت الاختبار مش موجود أصلًا — مش ده اللي بنقيسه.
    });
    await warmed.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettingsStore.instance.resetForTest();
    NotificationAlertStore.instance.reset();
  });

  tearDown(() async {
    // المؤقت بيتقفل، وإلا الاختبار بيخلص ومؤقت شغّال.
    await CallRinger.instance.stop();
  });

  test('شكل «صامت» للمكالمات بيمنع رنين المكالمة الواردة بالكامل', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.call, NotificationAlert.silent);

    await CallRinger.instance.start();

    expect(CallRinger.instance.isRinging, isFalse,
        reason: 'المستخدم ظبط المكالمات على صامت والتليفون لسه بيرن');
  });

  test('شكل «باهت» بيقفل رنين المكالمة الواردة كمان', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.call, NotificationAlert.faded);

    await CallRinger.instance.start();

    expect(CallRinger.instance.isRinging, isFalse);
  });

  test('شكل «صوت واهتزاز» بيسيب المكالمة الواردة ترن زي الأول', () async {
    // الافتراضي «صوت واهتزاز» — الرنين بيكمل.
    await CallRinger.instance.start();

    expect(CallRinger.instance.isRinging, isTrue);
  });

  test('الرجوع من «صامت» لـ«صوت واهتزاز» بيرجّع الرنين', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.call, NotificationAlert.silent);
    await CallRinger.instance.start();
    expect(CallRinger.instance.isRinging, isFalse);

    await CallRinger.instance.stop();
    await NotificationAlertStore.instance
        .set(NotificationKind.call, NotificationAlert.loud);
    await CallRinger.instance.start();

    expect(CallRinger.instance.isRinging, isTrue);
  });

  test('«صامت» على المكالمات مش بيقفل نغمة المكالمة الصادرة', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.call, NotificationAlert.silent);

    await CallRinger.instance.start(outgoing: true);

    expect(CallRinger.instance.isRinging, isTrue,
        reason: 'نغمة الانتظار رد فعل على دوسة المستخدم، مش إشعار وارد');
  });

  test('«صامت» على نوع تاني مش بيأثر على رنين المكالمات', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.status, NotificationAlert.silent);
    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.silent);

    await CallRinger.instance.start();

    expect(CallRinger.instance.isRinging, isTrue);
  });
}

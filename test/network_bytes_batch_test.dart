// أداء: عدّاد استهلاك الشبكة بيتكتب على القرص مجمّع، مش مع كل ملف بينزل.
//
// `SharedPreferences.setInt` بيعيد كتابة الملف كله + `fsync` (الملف بيوصل
// ~0.9MB). `MediaCache` بينادي `addNetworkBytes` بعد كل صورة/ملف، فتنزيل
// عشرين صورة ورا بعض كان عشرين كتابة على نفس الملف جوه `writeTimeout` (3s)
// اللي الكاش بيستناه قبل ما يكمّل.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // `flutter_test_config.dart` بيقفل التجميع لكل التستات (المؤقت المعلّق
  // بيكسر `!timersPending`)، فالتست ده كان بيقيس مسار «كتابة فورية» ويطالب
  // بتجميع — مستحيل يعدّي. هنا بنفتح مسار الإنتاج صريح، زي
  // `app_settings_network_flush_test.dart`.
  setUp(() {
    AppSettings.batchNetworkFlush = true;
  });

  tearDown(() {
    AppSettings.instance.cancelPendingFlush();
    AppSettings.batchNetworkFlush = false;
  });

  test('عشرين تنزيل = صفر كتابة لحد الدفعة', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AppSettings settings = AppSettings.instance;
    await settings.load();

    for (int i = 0; i < 20; i++) {
      await settings.addNetworkBytes(1000);
    }

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getInt('net_bytes_v1') ?? 0,
      0,
      reason: 'العدّاد اتكتب على القرص مع كل تنزيل — المفروض يتجمّع',
    );
    expect(settings.networkBytes.value, 20000, reason: 'العدّاد في الذاكرة');

    await settings.flushNetworkBytes();
    expect(prefs.getInt('net_bytes_v1'), 20000,
        reason: 'الدفعة ما وصلتش القرص');
  });

  test('التصفير بيلغي الدفعة المعلّقة', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AppSettings settings = AppSettings.instance;
    await settings.load();

    await settings.addNetworkBytes(5000);
    await settings.resetNetworkBytes();
    await settings.flushNetworkBytes();

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('net_bytes_v1'), 0,
        reason: 'دفعة قديمة كتبت فوق التصفير');
  });

  test('التصفير أثناء كتابة شغّالة ما بيتكتبش فوقه رقم قديم', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AppSettings settings = AppSettings.instance;
    await settings.load();

    await settings.addNetworkBytes(9000);
    // الكتابة والتصفير في نفس اللحظة.
    await Future.wait<void>(<Future<void>>[
      settings.flushNetworkBytes(),
      settings.resetNetworkBytes(),
    ]);
    await settings.flushNetworkBytes();

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('net_bytes_v1'), 0,
        reason: 'كتابة قديمة خلصت بعد التصفير وكتبت 9000');
  });
}

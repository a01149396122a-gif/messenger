import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تغطية مسار تجميع عدّاد الشبكة في الإنتاج.
///
/// `flutter_test_config.dart` بيقفل `batchNetworkFlush` لكل التستات (المؤقت
/// المعلّق بيكسر `!timersPending`)، وده معناه إن المسار ده مكانش متغطي خالص.
/// هنا بنفتحه صريح ونقيس اللي الإنتاج بيعتمد عليه فعلًا: العدّاد بيتكتب على
/// القرص عند `flushNetworkBytes()` — اللي `paused` بينادي عليه — مش كل ملف.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const key = 'net_bytes_v1';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettings.batchNetworkFlush = true;
    AppSettings.instance.networkBytes.value = 0;
  });

  tearDown(() {
    AppSettings.instance.cancelPendingFlush();
    AppSettings.batchNetworkFlush = false;
  });

  test('التجميع: مفيش كتابة على القرص قبل الـflush، والعدّاد في الذاكرة بيتحدّث',
      () async {
    await AppSettings.instance.addNetworkBytes(1200);

    expect(AppSettings.instance.networkBytes.value, 1200,
        reason: 'العدّاد في الذاكرة لازم يتحدّث فورًا — الواجهة بتقرا منه');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(key), isNull,
        reason: 'القرص اتكتب قبل الـflush — يعني التجميع مش شغال');
  });

  test('flushNetworkBytes بيكتب القيمة الحالية على القرص', () async {
    await AppSettings.instance.addNetworkBytes(500);
    await AppSettings.instance.addNetworkBytes(700);
    await AppSettings.instance.flushNetworkBytes();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(key), 1200,
        reason: 'الـflush مش كتب مجموع العدّاد — paused هيفقد الأرقام');
  });
}

// إقلاع بارد: التخزين فيه قيم غير الافتراضي قبل أي شاشة، والسينجلتون
// لسه ما اتحمّلش (عملية جديدة = إعادة تشغيل حقيقية). الشاشات لازم تعرض
// القيم دي، مش الافتراضيات — ده الطرف التاني من «بيتحفظ بعد إعادة التشغيل».
//
// flutter test test/audit/settings_cold_start_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/controls_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/lists_settings_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fake_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}

Future<List<bool>> _switchValues(WidgetTester tester) async =>
    tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value).toList();

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: screen));
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // القيم دي بتتكتب قبل أي `load()` — زي تطبيق فتح لأول مرة بعد ما
    // المستخدم قفل الحاجات دي في الجلسة اللي فاتت.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'notif_sound_v1': false,
      'notif_vibrate_v1': false,
      'notif.hide_preview': true,
      'image_original_v1': true,
      'video_original_v1': true,
      'ux.reduce_motion': true,
      'chat.enter_sends': true,
      'ux.haptics_enabled': false,
    });
    try {
      await Supabase.initialize(
          url: 'https://audit.supabase.co', anonKey: 'audit-anon-key');
    } catch (_) {}
  });

  testWidgets('cold start: الإشعارات', (t) async {
    await _pump(t, const NotificationsSettingsScreen());
    final values = await _switchValues(t);
    // الصوت، الاهتزاز، نص الرسالة — كلهم مقفولين في التخزين.
    final ok = values.length >= 3 &&
        values[0] == false &&
        values[1] == false &&
        values[2] == false;
    // ignore: avoid_print
    print('COLD|notifications|${ok ? "PASS" : "FAIL"}|values=$values'
        '|preview=${AppSettings.instance.notificationPreview.value}');
  });

  testWidgets('cold start: البيانات والتخزين', (t) async {
    await _pump(t, DataStorageScreen(repository: FakeRepository()));
    final values = await _switchValues(t);
    final ok = values.length >= 2 && values[0] == true && values[1] == true;
    // ignore: avoid_print
    print('COLD|data-storage|${ok ? "PASS" : "FAIL"}|values=$values');
  });

  testWidgets('cold start: المظهر', (t) async {
    await _pump(t, const AppearanceScreen());
    final values = await _switchValues(t);
    final ok = values.isNotEmpty && values.first == true;
    // ignore: avoid_print
    print('COLD|appearance|${ok ? "PASS" : "FAIL"}|values=$values'
        '|reduceMotion=${AppSettingsStore.instance.reduceMotion.value}');
  });

  testWidgets('cold start: عناصر التحكم', (t) async {
    await _pump(t, const ControlsSettingsScreen());
    final values = await _switchValues(t);
    final ok = values.length >= 2 && values[0] == true && values[1] == false;
    // ignore: avoid_print
    print('COLD|controls|${ok ? "PASS" : "FAIL"}|values=$values'
        '|enterSends=${AppSettingsStore.instance.enterSends.value}'
        '|haptics=${AppSettingsStore.instance.hapticsEnabled.value}');
  });

  testWidgets('cold start: القوائم بتبني الشرائح من التخزين', (t) async {
    await _pump(t, const ListsSettingsScreen());
    final values = await _switchValues(t);
    // ignore: avoid_print
    print('COLD|lists|values=$values');
  });
}

// إعدادات المكالمات: كل خيار بيتغيّر، بيتحفظ، وبيوصل للمستهلك الحقيقي
// (الرنّال أو باراميترز إشعار CallKit) — مش مجرد صف بيعرض اختيار.
//
// flutter test test/audit/call_settings_behavior_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_kit_service.dart';
import 'package:messenger/features/calls/call_ringer.dart';
import 'package:messenger/features/calls/call_ringtone_screen.dart';
import 'package:messenger/features/calls/call_settings_screen.dart';
import 'package:messenger/features/calls/call_sound_prefs.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: screen));
  await _settle(tester);
}

Future<String?> _pref(String key) async =>
    (await SharedPreferences.getInstance()).getString(key);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
          url: 'https://audit.supabase.co', anonKey: 'audit-anon-key');
    } catch (_) {}
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettingsStore.instance.resetForTest();
  });

  testWidgets('نغمة الرنين: بتتغير وبتتحفظ وبتظهر في الصف', (t) async {
    await _pump(t, const CallSettingsScreen());
    // الصف بيوري النغمة الحالية (الافتراضي: نغمة رسايل).
    final before = find.text('نغمة رسايل').evaluate().length;
    await t.tap(find.text('نغمة الرنين'), warnIfMissed: false);
    await _settle(t);
    final opened = find.byType(CallRingtoneScreen).evaluate().isNotEmpty;
    await t.tap(find.text('صامت').last, warnIfMissed: false);
    await _settle(t);
    final saved = await _pref(CallSoundPrefs.storageKey);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await _settle(t);
    final rowShowsSilent = find.text('صامت').evaluate().isNotEmpty;
    // ignore: avoid_print
    print('CALLSET|ringtone|'
        '${opened && saved == 'silent' && rowShowsSilent ? "PASS" : "FAIL"}'
        '|opened=$opened|saved=$saved|row=صامت:$rowShowsSilent|before=$before');
  });

  testWidgets('الاهتزاز: السويتش بيحفظ وبيوصل للرنّال', (t) async {
    await _pump(t, const CallSettingsScreen());
    final before = CallRinger.vibrationAllowed();
    await t.tap(find.byType(Switch).first, warnIfMissed: false);
    await _settle(t);
    final after = CallRinger.vibrationAllowed();
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getBool(AppSettingsStore.keyCallVibrate);
    final shown = t.widget<Switch>(find.byType(Switch).first).value;
    // ignore: avoid_print
    print('CALLSET|vibrate|'
        '${before != after && stored == after && shown == after ? "PASS" : "FAIL"}'
        '|allowed=$before→$after|stored=$stored|switch=$shown');
  });

  testWidgets('شكل الإشعار: الاختيار بيوصل لباراميترز CallKit', (t) async {
    await _pump(t, const CallSettingsScreen());
    CallKitParams params() => CallKitService.incomingParams(
          callId: 'call-1',
          chatId: 'chat-1',
          callerId: 'u-2',
          callerName: 'سارة',
        );
    final full = params().android?.isShowFullLockedScreen;
    await t.tap(find.text('شريط أعلى'), warnIfMissed: false);
    await _settle(t);
    final banner = params().android?.isShowFullLockedScreen;
    final storedBanner = await _pref(AppSettingsStore.keyCallNotificationStyle);
    await t.tap(find.text('شاشة كاملة'), warnIfMissed: false);
    await _settle(t);
    final backToFull = params().android?.isShowFullLockedScreen;
    // ignore: avoid_print
    print('CALLSET|style|'
        '${full == true && banner == false && backToFull == true && storedBanner == 'banner' ? "PASS" : "FAIL"}'
        '|full=$full|banner=$banner|back=$backToFull|stored=$storedBanner');
  });

  testWidgets('سجل المكالمات: أيقونة الإعدادات بتفتح الشاشة', (t) async {
    await _pump(t, const CallHistoryScreen());
    final icon = find.byTooltip('إعدادات المكالمات');
    // ignore: avoid_print
    print('CALLSET|history-entry|${icon.evaluate().isNotEmpty ? "موجودة" : "ناقصة"}');
    if (icon.evaluate().isEmpty) return;
    await t.tap(icon, warnIfMissed: false);
    await _settle(t);
    // ignore: avoid_print
    print('CALLSET|history-opens|'
        '${find.byType(CallSettingsScreen).evaluate().isNotEmpty ? "PASS" : "FAIL"}');
  });

  testWidgets('الاختيار بيعيش بعد إعادة الرسم (مش حالة شاشة)', (t) async {
    await _pump(t, const CallSettingsScreen());
    await t.tap(find.text('شريط أعلى'), warnIfMissed: false);
    await _settle(t);
    // شاشة جديدة من الأول: القيمة لازم تيجي من الستور مش من setState.
    await _pump(t, const CallSettingsScreen());
    final radio = t
        .widgetList<Icon>(find.byIcon(Icons.radio_button_checked))
        .length;
    final store = AppSettingsStore.instance.callNotificationStyle.value;
    // ignore: avoid_print
    print('CALLSET|persist|${store == CallNotificationStyle.banner ? "PASS" : "FAIL"}'
        '|store=$store|selected-icons=$radio');
  });
}

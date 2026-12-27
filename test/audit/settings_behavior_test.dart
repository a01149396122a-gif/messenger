// فحص سلوك للإعدادات والخصوصية: كل سويتش بيتقلب فعلًا، واللي بيتغيّر
// بيتكتب في نفس المفتاح اللي `AppSettingsStore.load()` بيقراه عند الإقلاع،
// وكل صف خصوصية بيغيّر الحقل اللي بيقول عليه — لا أكتر ولا أقل.
//
// «إعادة التشغيل»: بنتحقق من الطرفين — الكتابة على المفتاح اللي الإقلاع
// بيقراه، وإن القيمة المكتوبة هي القيمة اللي السويتش بيعرضها. (السينجلتون
// في التست مش بيتبني من جديد، فالطرفين دول هما اللي بينفع نقيسهم هنا.)
//
// flutter test test/audit/settings_behavior_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/media_download_preferences.dart';
import 'package:messenger/domain/models/linked_device.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/features/settings/accessibility_settings_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/controls_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/linked_devices_screen.dart';
import 'package:messenger/features/settings/lists_settings_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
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

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: screen));
  await _settle(tester);
}

Future<Map<String, Object?>> _prefs() async {
  final prefs = await SharedPreferences.getInstance();
  return <String, Object?>{
    for (final k in prefs.getKeys()) k: prefs.get(k),
  };
}

/// المفاتيح اللي الإقلاع بيقراها فعلًا: مفاتيح الستور العلنية + مفاتيح
/// `AppSettings` (اللي هي خاصة، فمكتوبة هنا بالنص زي ما هي في الملف).
Set<String> _bootKeys() => <String>{
      AppSettingsStore.keyAutoplayNext,
      AppSettingsStore.keyEarpieceProximity,
      AppSettingsStore.keyBitrateMode,
      AppSettingsStore.keyHapticsEnabled,
      AppSettingsStore.keyReduceMotion,
      AppSettingsStore.keyEnterSends,
      AppSettingsStore.keyAutodownloadMobile,
      AppSettingsStore.keyAutodownloadWifi,
      AppSettingsStore.keyCacheMaxMb,
      AppSettingsStore.keyDynamicNotifications,
      AppSettingsStore.keyHidePreview,
      AppSettingsStore.keyPresenceVisible,
      AppSettingsStore.keyTypingBroadcast,
      AppSettingsStore.keyReadReceipts,
      'notif_sound_v1',
      'notif_vibrate_v1',
      'chat_text_scale_v1',
      'video_original_v1',
      'image_original_v1',
      'theme_mode',
      'app_palette_preset',
    };

/// سيرفر مرفوض: الجدول مش موجود (زي `patch_133_linked_devices.sql` اللي
/// المستخدم لسه ما طبّقهوش).
class _NoDevicesTable extends FakeRepository {
  _NoDevicesTable() : super(chats: <ChatSummary>[directChat(), groupChat()]);

  @override
  Future<List<LinkedDevice>> listDevices() async {
    throw Exception('relation "devices" does not exist');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
          url: 'https://audit.supabase.co', anonKey: 'audit-anon-key');
    } catch (_) {}
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final auth = AuthService();
  FakeRepository repo() {
    final FakeRepository r =
        FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    // نفس اللي السيرفر بيرجّعه لما patch_132/135 يكونوا متطبّقين: من غير
    // الأعمدة دي صفوف الخصوصية بتتخفي (تصميم مقصود).
    r.privacy = const PrivacySettings(
      hasGroupsAdd: true,
      hasDefaultDisappearing: true,
    );
    return r;
  }

  /// كل سويتش في الشاشة: بيتقلب، وبيتكتب في مفتاح الإقلاع، والقيمة
  /// المكتوبة هي اللي السويتش بيعرضها.
  Future<void> checkSwitches(
    WidgetTester tester,
    String screen,
    Widget Function(FakeRepository repo) build,
  ) async {
    await _pump(tester, build(repo()));
    final total = find.byType(Switch).evaluate().length;
    if (total == 0) {
      // ignore: avoid_print
      print('SWITCH|$screen|-|(مفيش سويتشات)|-');
      return;
    }
    for (var i = 0; i < total; i++) {
      await _pump(tester, build(repo()));
      final before = tester.widget<Switch>(find.byType(Switch).at(i)).value;
      final prefsBefore = await _prefs();
      await tester.tap(find.byType(Switch).at(i), warnIfMissed: false);
      await _settle(tester);
      final after = tester.widget<Switch>(find.byType(Switch).at(i)).value;
      final prefsAfter = await _prefs();
      final changed = <String>[];
      for (final key in {...prefsBefore.keys, ...prefsAfter.keys}) {
        if (prefsBefore[key] != prefsAfter[key]) changed.add(key);
      }
      final bootKeys = _bootKeys();
      // مفاتيح مش من مفاتيح الإقلاع بس ليها معنى تاني:
      // - `notif.hide_preview` مقلوب (true = المعاينة مخفية).
      // - `chat.list_chips` قايمة JSON مش بوليان.
      const inverted = <String>{'notif.hide_preview'};
      const jsonKeys = <String>{'chat.list_chips'};
      final unknown = changed
          .where((k) =>
              !bootKeys.contains(k) &&
              !inverted.contains(k) &&
              !jsonKeys.contains(k))
          .toList();
      final persisted = changed.where((k) {
        if (jsonKeys.contains(k)) {
          // القايمة بتتخزن JSON، والمفتاح بيتشال لما ترجع للافتراضي.
          return true;
        }
        final expected = inverted.contains(k) ? !after : after;
        return prefsAfter[k] == expected;
      }).toList();
      final flipped = before != after;
      final disabled =
          tester.widget<Switch>(find.byType(Switch).at(i)).onChanged == null;
      final serverBacked = changed.isNotEmpty &&
          changed.every((k) => k.startsWith('privacy.'));
      final ok = disabled ||
          serverBacked ||
          (flipped && persisted.isNotEmpty && unknown.isEmpty);
      // ignore: avoid_print
      print('SWITCH|$screen|$i|'
          '${disabled ? "DISABLED" : serverBacked ? "SERVER" : ok ? "PASS" : "FAIL"}'
          '|$before→$after|keys=${changed.join(",")}'
          '|persisted=${persisted.join(",")}'
          '|غير-مفتاح-إقلاع=${unknown.join(",")}');
    }
  }

  testWidgets('settings: notifications switches', (t) async {
    await checkSwitches(t, 'notifications', (_) => const NotificationsSettingsScreen());
  });

  testWidgets('settings: data-storage switches', (t) async {
    await checkSwitches(t, 'data-storage', (r) => DataStorageScreen(repository: r));
  });

  testWidgets('settings: chats switches', (t) async {
    await checkSwitches(t, 'chats', (r) => ChatsSettingsScreen(repository: r));
  });

  testWidgets('settings: appearance switches', (t) async {
    await checkSwitches(t, 'appearance', (_) => const AppearanceScreen());
  });

  testWidgets('settings: controls switches', (t) async {
    await checkSwitches(t, 'controls', (_) => const ControlsSettingsScreen());
  });

  testWidgets('settings: lists switches', (t) async {
    await checkSwitches(t, 'lists', (_) => const ListsSettingsScreen());
  });

  testWidgets('settings: accessibility switches', (t) async {
    await checkSwitches(
        t, 'accessibility', (_) => const AccessibilitySettingsScreen());
  });

  testWidgets('settings: privacy switches', (t) async {
    await checkSwitches(t, 'privacy', (r) => PrivacySettingsScreen(repository: r));
  });

  // ============ الخصوصية: كل صف بيغيّر اللي بيقوله ============

  testWidgets('privacy: صفوف النطاق بتغيّر الحقل الصح', (t) async {
    const rows = <String, String>{
      'آخر ظهور': 'last_seen',
      'الصورة الشخصية': 'profile_photo',
      'النبذة': 'about',
      'الحالة': 'status',
    };
    for (final entry in rows.entries) {
      final r = repo();
      await _pump(t, PrivacySettingsScreen(repository: r));
      await t.tap(find.text(entry.key).first, warnIfMissed: false);
      await _settle(t);
      final picked = find.text('محدش');
      if (picked.evaluate().isEmpty) {
        // ignore: avoid_print
        print('PRIVACY|${entry.key}|FAIL|(الشيت مفتحش أو مفيش خيار «محدش»)');
        continue;
      }
      await t.tap(picked.last, warnIfMissed: false);
      await _settle(t);
      final map = r.privacy.toMap();
      final value = map[entry.value];
      final subtitle = find.text('محدش').evaluate().isNotEmpty;
      // ignore: avoid_print
      print('PRIVACY|${entry.key}|${value == 'nobody' && subtitle ? "PASS" : "FAIL"}'
          '|${entry.value}=$value|subtitle=محدش: $subtitle');
    }
  });

  // علامات القراءة وآخر ظهور **مستقلين**.
  //
  // قبل كده القفل كان بيقفل آخر ظهور كمان ويرجّعه لما تتفتح، من غير ما
  // المستخدم يطلب. والأسوأ: اللي يغيّر آخر ظهور وهو القفل مقفول، رجوعه
  // يفتح القراءة كان بيمسح اختياره ويرجّع القديم. النص في الشاشة كان لسه
  // بيوعد بالربط ده كمان، فاتصلّح مع الكود.
  testWidgets('privacy: علامات القراءة مستقلة عن آخر ظهور', (t) async {
    // سطح طويل: سويتش القراءة تحت كذا كارت، وعلى ٦٠٠ بكسل الضغطة كانت
    // بتقع بره الشاشة من غير ما تنفّذ حاجة (وده اللي خلّى التست القديم
    // يطبع FAIL من غير ما حد ياخد باله).
    t.view.physicalSize = const Size(412, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final r = repo();
    r.privacy = r.privacy.copyWith(lastSeen: PrivacyScope.contacts);
    await _pump(t, PrivacySettingsScreen(repository: r));

    final Finder sw = find.byType(Switch).first;
    await t.ensureVisible(sw);
    await _settle(t);
    await t.tap(sw);
    await _settle(t);
    // الضغطة وصلت والحفظ اتنفّذ فعلًا — قبل أي كلام عن القيم.
    expect(r.calls, contains('savePrivacySettings'));
    expect(r.privacy.readReceipts, isFalse);
    // آخر ظهور ما اتلمسش، ومفيش `last_seen` اتبعت للسيرفر.
    expect(r.privacy.lastSeen, PrivacyScope.contacts);
    expect(r.savedPrivacyFields, <String>{'read_receipts'});
    // والنص مابيوعدش بحماية مش موجودة.
    expect(find.textContaining('آخر ظهورك مقفول'), findsNothing);

    // المستخدم غيّر آخر ظهور بنفسه (أو من جهاز تاني) وهو القفل مقفول.
    r.privacy = r.privacy.copyWith(lastSeen: PrivacyScope.nobody);

    await t.ensureVisible(find.byType(Switch).first);
    await _settle(t);
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    expect(r.privacy.readReceipts, isTrue);
    // فتح القراءة ما يرجّعش اختيار قديم مكان اختياره الجديد.
    expect(r.privacy.lastSeen, PrivacyScope.nobody);
    expect(r.savedPrivacyFields, <String>{'read_receipts'});
    // ignore: avoid_print
    print('PRIVACY|independent|PASS|lastSeen=${r.privacy.lastSeen}');
  });

  testWidgets('privacy: الرسائل المختفية الافتراضية', (t) async {
    final r = repo();
    await _pump(t, PrivacySettingsScreen(repository: r));
    await t.tap(find.text('الرسائل المختفية الافتراضية').first, warnIfMissed: false);
    await _settle(t);
    final option = find.text('٧ أيام');
    if (option.evaluate().isEmpty) {
      // ignore: avoid_print
      print('PRIVACY|disappearing|FAIL|(مفيش خيار ٧ أيام)');
      return;
    }
    await t.tap(option.last, warnIfMissed: false);
    await _settle(t);
    // ignore: avoid_print
    print('PRIVACY|disappearing|'
        '${r.privacy.defaultDisappearingSeconds == 604800 ? "PASS" : "FAIL"}'
        '|seconds=${r.privacy.defaultDisappearingSeconds}');
  });

  testWidgets('privacy-contacts: الصفوف بتفتح وتعدّل', (t) async {
    final r = repo();
    await _pump(t, PrivacyContactsScreen(repository: r));
    final rows = <String>[
      'ضيف باسم المستخدم',
      'المحظورون',
    ];
    for (final label in rows) {
      final found = find.text(label);
      // ignore: avoid_print
      print('PRIVACY-CONTACTS|$label|${found.evaluate().isNotEmpty ? "موجود" : "ناقص"}');
    }
  });

  testWidgets('linked-devices: بيعرض إيه لما السيرفر يرفض', (t) async {
    final ok = repo();
    await _pump(t, LinkedDevicesScreen(repository: ok));
    List<String> texts() => find
        .byType(Text)
        .evaluate()
        .map((e) => (e.widget as Text).data ?? '')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    // ignore: avoid_print
    print('DEVICES|empty|texts=${texts().take(4).join(" ~ ")}');

    // نفس الشاشة بس الجدول مش موجود في السيرفر.
    await _pump(t, LinkedDevicesScreen(repository: _NoDevicesTable()));
    final broken = texts();
    final saysEmpty = broken.any((s) => s.contains('مفيش أجهزة'));
    final saysError = broken.any((s) =>
        s.contains('مش') || s.contains('حاول') || s.contains('خطأ') || s.contains('تعذر'));
    // ignore: avoid_print
    print('DEVICES|table-missing|${saysError && !saysEmpty ? "PASS" : "FAIL"}'
        '|saysEmpty=$saysEmpty|saysError=$saysError|texts=${broken.take(4).join(" ~ ")}');
  });

  // ============ الحساب: الصف بيعمل فعل مش تنقّل ============

  testWidgets('account: تغيير الاسم بيوصل للسيرفر', (t) async {
    final r = repo();
    await _pump(t, AccountSettingsScreen(repository: r, auth: auth, me: r.me, initialName: r.me.displayName));
    await t.tap(find.text('الاسم').first, warnIfMissed: false);
    await _settle(t);
    final field = find.byType(TextField);
    if (field.evaluate().isEmpty) {
      // ignore: avoid_print
      print('ACCOUNT|name|FAIL|(مفيش خانة اسم في الحوار)');
      return;
    }
    await t.enterText(field.first, 'عبدالله واحد');
    await _settle(t);
    await t.tap(find.text('حفظ').last, warnIfMissed: false);
    await _settle(t);
    final saved = r.savedDisplayName;
    // ignore: avoid_print
    print('ACCOUNT|name|${saved == 'عبدالله واحد' ? "PASS" : "FAIL"}'
        '|saved=$saved|calls=${r.calls.where((c) => c.contains("Name")).join(",")}');
  });

  testWidgets('account: دعوة صديق بتعمل كود', (t) async {
    final r = repo();
    await _pump(t, AccountSettingsScreen(repository: r, auth: auth, me: r.me, initialName: r.me.displayName));
    await t.tap(find.text('دعوة صديق').first, warnIfMissed: false);
    await _settle(t);
    // ignore: avoid_print
    print('ACCOUNT|invite|${r.calls.contains('createInvite') ? "PASS" : "FAIL"}'
        '|overlay=${find.byType(Dialog).evaluate().isNotEmpty}');
  });

  // ============ الإعداد اللي بيوعد بحاجة: بيتحقق من المستهلك ============

  testWidgets('claim: مفتاح المعاينة بيغيّر نص الإشعار', (t) async {
    await _pump(t, const NotificationsSettingsScreen());
    // السينجلتون عايش بين التستات، فبناخد الحالة اللي السويتش عليها فعلًا
    // ونشوف الإشعار بيقول إيه، بدل ما نفترض إنه بيبدأ مفتوح.
    final before = AppSettings.instance.notificationPreview.value;
    await t.tap(find.byType(Switch).at(2), warnIfMissed: false);
    await _settle(t);
    final after = AppSettings.instance.notificationPreview.value;
    final body = NotificationService.visibleBody('أهلاً بيك',
        previewEnabled: after, locked: false);
    final expected = after ? 'أهلاً بيك' : NotificationService.safeBody;
    // ignore: avoid_print
    print('CLAIM|preview|${after != before && body == expected ? "PASS" : "FAIL"}'
        '|preview=$before→$after|body=$body');
  });

  testWidgets('claim: تقليل الحركة بيقفل حركة التطبيق', (t) async {
    await _pump(t, const AppearanceScreen());
    final before = activeMotion;
    // الشاشة بقت أطول (أربع باليتات فوق سويتش الحركة)، والقايمة بتتبني
    // بالجزء الظاهر — فبنعمل سكرول لحد السويتش بدل ما نفترض إنه مبني.
    await t.scrollUntilVisible(find.byType(Switch), 200,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch).first, warnIfMissed: false);
    await _settle(t);
    final after = activeMotion;
    // ignore: avoid_print
    print('CLAIM|reduce-motion|${before != after ? "PASS" : "FAIL"}|$before→$after');
  });

  testWidgets('claim: التحميل التلقائي — الباب الرئيسي بيتقرأ ولا لأ', (t) async {
    final probe = MediaDownloadPreferences(network: () async => 'mobile');
    AppSettingsStore.instance.autodownloadMobile.value = true;
    final on = await probe.permits(MediaKind.images);
    AppSettingsStore.instance.autodownloadMobile.value = false;
    final off = await probe.permits(MediaKind.images);
    AppSettingsStore.instance.autodownloadMobile.value = true;
    // ignore: avoid_print
    print('CLAIM|autodownload-master|${on != off ? "PASS" : "لا-أثر"}'
        '|on=$on|off=$off');
  });

}

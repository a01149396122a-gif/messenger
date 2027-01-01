// أداة تدقيق: بتمشي على كل شاشة، وبتدوس كل عنصر تفاعلي موجود، وبتسجّل
// هل الدوسة عملت حاجة ولا لأ. الهدف: مفيش زرار أو مفتاح أو صف «منظر».
//
// الاستخدام: flutter test test/audit/dead_controls_walk_test.dart
// المخرجات: سطر لكل عنصر — AUDIT|<screen>|<idx>|<label>|<effect>|<detail>
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/permissions/permissions_screen.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fake_repository.dart';
import '../fake_status_repository.dart';

class _Obs extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) {
    pushes++;
  }
}

bool _isTappable(Widget w) {
  if (w is InkWell) return w.onTap != null || w.onLongPress != null;
  if (w is GestureDetector) return w.onTap != null;
  if (w is ListTile) return w.onTap != null || w.onLongPress != null;
  if (w is IconButton) return w.onPressed != null;
  if (w is TextButton) return w.onPressed != null;
  if (w is ElevatedButton) return w.onPressed != null;
  if (w is FilledButton) return w.onPressed != null;
  if (w is OutlinedButton) return w.onPressed != null;
  if (w is FloatingActionButton) return w.onPressed != null;
  if (w is SwitchListTile) return w.onChanged != null;
  if (w is Switch) return w.onChanged != null;
  if (w is CheckboxListTile) return w.onChanged != null;
  if (w is RadioListTile) return w.onChanged != null;
  return false;
}

class _Control {
  _Control(this.index, this.label);
  final int index;
  final String label;
}

String _labelOf(Element el) {
  final parts = <String>[];
  void walk(Element e) {
    final w = e.widget;
    if (w is Text && (w.data ?? '').trim().isNotEmpty) parts.add(w.data!.trim());
    if (w is Icon) parts.add(w.icon?.codePoint.toString() ?? '');
    if (w is Tooltip && (w.message ?? '').isNotEmpty) parts.add(w.message!);
    e.visitChildElements(walk);
  }

  walk(el);
  final text = parts.where((p) => p.isNotEmpty).take(3).join(' / ');
  return text.isEmpty ? '?' : text;
}

bool _hasTappableChild(Element el) {
  var found = false;
  void walk(Element e) {
    if (found) return;
    if (_isTappable(e.widget)) {
      found = true;
      return;
    }
    e.visitChildElements(walk);
  }

  el.visitChildElements(walk);
  return found;
}

List<_Control> _controls(WidgetTester tester) {
  final finder = find.byWidgetPredicate(_isTappable);
  final out = <_Control>[];
  final els = finder.evaluate().toList();
  final view = tester.view.physicalSize / tester.view.devicePixelRatio;
  for (var i = 0; i < els.length; i++) {
    final el = els[i];
    if (_hasTappableChild(el)) continue; // ناخد الأعمق بس
    final box = el.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final topLeft = box.localToGlobal(Offset.zero);
    final rect = topLeft & box.size;
    // بره الشاشة = مش عنصر المستخدم شايفه؛ مش بنحاسبه
    if (rect.center.dy < 0 ||
        rect.center.dy > view.height ||
        rect.center.dx < 0 ||
        rect.center.dx > view.width) {
      continue;
    }
    out.add(_Control(i, _labelOf(el)));
  }
  return out;
}

String _signature(WidgetTester tester, FakeRepository repo, _Obs obs) {
  final texts = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    if ((w.data ?? '').isNotEmpty) texts.add(w.data!);
  }
  texts.sort();
  final overlays = find
      .byWidgetPredicate((w) =>
          w is Dialog ||
          w.runtimeType.toString().contains('BottomSheet') ||
          w is SnackBar ||
          w is PopupMenuItem<dynamic>)
      .evaluate()
      .length;
  final settings =
      '${AppSettings.instance.notificationSound.value}/${AppSettings.instance.notificationVibrate.value}/${AppSettings.instance.notificationPreview.value}/${AppSettings.instance.textScale.value}/${AppSettings.instance.videoOriginalQuality.value}/${ThemeModeService.instance.mode.value}';
  return '${obs.pushes}|$overlays|${repo.calls.length}|$settings|${texts.join('~')}';
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  // مؤقتات الشاشات (سبينر فحص التحديث، تأخير حوار الإذن، تنبيهات) لازم
  // تتشرب هنا: الأداة بتشيل الشجرة بعد كل عنصر، ومؤقت شغال وقتها كان
  // بيفشّل الاختبار بحجة إن فيه Timer لسه شغال — مش عيب في الشاشة.
  await tester.pump(const Duration(seconds: 2));
  tester.takeException();
}

Future<void> _pump(
  WidgetTester tester,
  Widget Function() build,
  _Obs obs, {
  double scroll = 0,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      navigatorObservers: <NavigatorObserver>[obs],
      home: build(),
    ),
  );
  await _settle(tester);
  if (scroll > 0) {
    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isNotEmpty) {
      var moved = 0.0;
      while (moved < scroll) {
        await tester.drag(scrollable.first, const Offset(0, -200),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 20));
        moved += 200;
      }
      await _settle(tester);
    }
  }
}

Future<void> _audit(
  WidgetTester tester,
  String screen,
  Widget Function(FakeRepository repo) build, {
  double scroll = 0,
}) async {
  final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
  final obs = _Obs();
  await _pump(tester, () => build(repo), obs, scroll: scroll);
  final controls = _controls(tester);
  if (controls.isEmpty) {
    // ignore: avoid_print
    print('AUDIT|$screen|-|(مفيش عناصر تفاعلية)|none|');
  }
  for (final control in controls) {
    final freshRepo =
        FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    final freshObs = _Obs();
    await _pump(tester, () => build(freshRepo), freshObs, scroll: scroll);
    final before = _signature(tester, freshRepo, freshObs);
    final again = _controls(tester);
    if (again.length != controls.length) {
      // ignore: avoid_print
      print('AUDIT|$screen|${control.index}|${control.label}|unstable|');
      continue;
    }
    final target = find.byWidgetPredicate(_isTappable).at(control.index);
    String detail = '';
    try {
      await tester.tap(target, warnIfMissed: false);
      await _settle(tester);
    } catch (error) {
      detail = error.runtimeType.toString();
    }
    final late = tester.takeException();
    if (late != null) detail = 'exc:${late.runtimeType}';
    final after = _signature(tester, freshRepo, freshObs);
    final effect = before == after ? 'NO-EFFECT' : 'ok';
    // ignore: avoid_print
    print('AUDIT|$screen|${control.index}|${control.label}|$effect|$detail');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
  // أطول مؤقت في الشاشات دي ٥ ثواني (قراءة حالة الأذونات بمهلة). بنشربه
  // مرة واحدة بعد آخر عنصر بدل ما نبطّئ كل دوسة.
  await tester.pump(const Duration(seconds: 6));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // التطبيق الحقيقي بيعمل Supabase.initialize في main؛ الأداة بتفتح
    // الشاشات على طول، فزرار المكالمة كان بيرمي «initialize الأول».
    // عميل وهمي بعنوان غير حقيقي — مفيش أي شبكة بتتفتح منه.
    // التخزين المحلي لازم يبقى وهمي قبل التهيئة (GoTrue بيقراه).
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
        url: 'https://audit.supabase.co',
        anonKey: 'audit-anon-key',
      );
    } catch (_) {
      // لو الفشل حصل، الأداة تكمل — الشاشات بتتعامل مع غياب العميل.
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final auth = AuthService();

  testWidgets('walk: settings screens', (tester) async {
    await _audit(
        tester,
        'settings',
        (repo) => SettingsScreen(
            repository: repo, auth: auth, me: repo.me, onSignOut: () async {}));
    await _audit(
        tester,
        'settings+scroll',
        (repo) => SettingsScreen(
            repository: repo, auth: auth, me: repo.me, onSignOut: () async {}),
        scroll: 600);
    await _audit(tester, 'privacy',
        (repo) => PrivacySettingsScreen(repository: repo));
    await _audit(tester, 'privacy-contacts',
        (repo) => PrivacyContactsScreen(repository: repo));
    await _audit(
        tester, 'data-storage', (repo) => DataStorageScreen(repository: repo));
    await _audit(
        tester, 'notifications', (_) => const NotificationsSettingsScreen());
    await _audit(tester, 'chats-settings',
        (repo) => ChatsSettingsScreen(repository: repo));
    await _audit(tester, 'appearance', (_) => const AppearanceScreen());
    await _audit(
        tester,
        'account-settings',
        (repo) => AccountSettingsScreen(
            repository: repo, auth: auth, me: repo.me, initialName: 'عبدالله'));
    await _audit(tester, 'help', (_) => const HelpScreen());
    await _audit(tester, 'permissions', (_) => const PermissionsScreen());
  });

  testWidgets('walk: profile and lists', (tester) async {
    await _audit(
        tester,
        'profile',
        (repo) => ProfileScreen(repository: repo, auth: auth, me: repo.me));
    await _audit(
        tester,
        'profile+scroll',
        (repo) => ProfileScreen(repository: repo, auth: auth, me: repo.me),
        scroll: 700);
    await _audit(tester, 'blocked',
        (repo) => BlockedUsersScreen(repository: repo));
    await _audit(tester, 'starred', (repo) => StarredScreen(repository: repo));
    await _audit(tester, 'call-history', (_) => const CallHistoryScreen());
    await _audit(tester, 'sign-in', (_) => SignInScreen(auth: auth));
  });

  testWidgets('walk: chats and chat', (tester) async {
    await _audit(
        tester,
        'chat-list',
        (repo) => ChatListScreen(
              repository: repo,
              auth: auth,
              me: repo.me,
              statusRepository: FakeStatusRepository(),
            ));
    await _audit(
        tester,
        'chat',
        (repo) => ChatScreen(repository: repo, me: repo.me, chat: directChat()));
    await _audit(
        tester,
        'group-info',
        (repo) =>
            GroupInfoScreen(repository: repo, chat: groupChat(), me: repo.me));
    await _audit(tester, 'status-composer',
        (_) => StatusComposerScreen(repository: FakeStatusRepository()));
  });
}

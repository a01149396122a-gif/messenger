// قياس أداء خفيف: أول فريم، وعدد الفريمات لحد ما الشاشة تسكن، وحجم شجرة
// الودجتس — لنفس الشاشات اللي المشّاية بتفتحها.
//
// الأرقام دي من flutter_test: الساعة وهمية والـGPU مش موجود، فالميلي ثانية
// هنا **وقت معالجة على الـCPU** مش زمن فريم على تليفون. الفايدة إنها
// بتقارن الشاشات ببعضها وبين إصدار وإصدار، مش إنها رقم مطلق.
//
// flutter test test/audit/perf_frames_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fake_repository.dart';
import '../fake_status_repository.dart';

/// أقصى عدد فريمات بنستناه: سبينر أو أنيميشن مالوش آخر = الشاشة مش ساكنة.
const int _frameCap = 900;

Future<void> _measure(
  WidgetTester tester,
  String name,
  Widget Function() build,
) async {
  await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: const Scaffold(body: Text('warm'))));
  await tester.pump(const Duration(milliseconds: 16));
  tester.takeException();

  final first = Stopwatch()..start();
  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.dark(), home: build()),
  );
  final firstMs = first.elapsedMicroseconds / 1000.0;
  tester.takeException();

  var frames = 0;
  final settle = Stopwatch()..start();
  while (tester.binding.hasScheduledFrame && frames < _frameCap) {
    await tester.pump(const Duration(milliseconds: 16));
    frames++;
    tester.takeException();
  }
  final settleMs = settle.elapsedMicroseconds / 1000.0;
  final widgets = tester.allElements.length;
  // ignore: avoid_print
  print('PERF|$name|first_ms=${firstMs.toStringAsFixed(2)}'
      '|frames=$frames|settle_ms=${settleMs.toStringAsFixed(2)}'
      '|widgets=$widgets|settled=${!tester.binding.hasScheduledFrame}');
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
  FakeRepository repo() =>
      FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);

  Future<void> run(WidgetTester tester, String name, Widget Function() build) =>
      _measure(tester, name, build);

  testWidgets('perf: chat list', (t) async {
    await run(t, 'chat-list', () {
      final r = repo();
      return ChatListScreen(
          repository: r,
          auth: auth,
          me: r.me,
          statusRepository: FakeStatusRepository());
    });
  });

  testWidgets('perf: chat', (t) async {
    await run(t, 'chat', () {
      final r = repo();
      return ChatScreen(repository: r, me: r.me, chat: directChat());
    });
  });

  testWidgets('perf: group info', (t) async {
    await run(t, 'group-info', () {
      final r = repo();
      return GroupInfoScreen(repository: r, chat: groupChat(), me: r.me);
    });
  });

  testWidgets('perf: status composer', (t) async {
    await run(t, 'status-composer',
        () => StatusComposerScreen(repository: FakeStatusRepository()));
  });

  testWidgets('perf: settings', (t) async {
    await run(t, 'settings', () {
      final r = repo();
      return SettingsScreen(
          repository: r, auth: auth, me: r.me, onSignOut: () async {});
    });
  });

  testWidgets('perf: profile', (t) async {
    await run(t, 'profile', () {
      final r = repo();
      return ProfileScreen(repository: r, auth: auth, me: r.me);
    });
  });

  testWidgets('perf: privacy', (t) async {
    await run(t, 'privacy', () {
      final r = repo();
      return PrivacySettingsScreen(repository: r);
    });
  });

  testWidgets('perf: chats settings', (t) async {
    await run(t, 'chats-settings', () {
      final r = repo();
      return ChatsSettingsScreen(repository: r);
    });
  });

  testWidgets('perf: data storage', (t) async {
    await run(t, 'data-storage', () {
      final r = repo();
      return DataStorageScreen(repository: r);
    });
  });

  testWidgets('perf: notifications', (t) async {
    await run(t, 'notifications', () => const NotificationsSettingsScreen());
  });

  testWidgets('perf: account settings', (t) async {
    await run(t, 'account-settings', () {
      final r = repo();
      return AccountSettingsScreen(
          repository: r, auth: auth, me: r.me, initialName: 'عبدالله');
    });
  });

  testWidgets('perf: appearance', (t) async {
    await run(t, 'appearance', () => const AppearanceScreen());
  });

  testWidgets('perf: call history', (t) async {
    await run(t, 'call-history', () => const CallHistoryScreen());
  });

  testWidgets('perf: help', (t) async {
    await run(t, 'help', () => const HelpScreen());
  });

  testWidgets('perf: sign in', (t) async {
    await run(t, 'sign-in', () => SignInScreen(auth: auth));
  });
}

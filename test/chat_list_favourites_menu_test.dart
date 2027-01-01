import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// «الرسائل المميزة بنجمة» في قايمة ⋮ (ب-٧) = شاشة الرسايل اللي عليها
/// نجمة، **مش** «الرسائل المحفوظة» (محادثة رسايل حفظتها لنفسك) — دي
/// بقت صف في القايمة نفسها ومش بند في ⋮ زي واتساب.
///
/// flutter test test/chat_list_favourites_menu_test.dart

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

/// تفكيك الشجرة + عدّي مهلة قطع اتصال Supabase (زي باقي تستات القايمة).
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(seconds: 60));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
        url: 'https://audit.supabase.co',
        anonKey: 'audit-anon-key',
      );
    } catch (_) {}
  });

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{
        'voice_hint_seen_v1': true,
      }));

  testWidgets('«الرسائل المميزة بنجمة» بتفتح شاشة الرسايل المميزة',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        statusRepository: FakeStatusRepository(),
      ),
    ));
    await _settle(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    // النص من مرجع واتساب (ب-٧): «الرسائل المميزة بنجمة».
    await tester.tap(find.text('الرسائل المميزة بنجمة').last);
    await _settle(tester);
    await tester.pumpAndSettle();

    // البند بيفتح شاشة الرسايل المميزة بنجمة — مش محادثة «الرسائل
    // المحفوظة» (رسايل حفظتها لنفسك، ودي حاجة تانية خالص).
    expect(find.byType(StarredScreen), findsOneWidget,
        reason: '«الرسائل المميزة بنجمة» = شاشة النجمة زي واتساب');
    // ومش محادثة «الرسائل المحفوظة»: دي صف في القايمة، مش بند في ⋮.
    expect(find.byType(ChatScreen), findsNothing,
        reason: 'البند بيفتح شاشة النجمة، مش محادثة');

    await _close(tester);
  });
}

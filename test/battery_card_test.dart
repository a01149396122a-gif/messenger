import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/permissions/battery_prompt.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// إعفاء البطارية بقى **شريط** فوق القايمة مش حوار مودال.
///
/// العيب اللي كان: حوار بيتعرض أول فتح، بيحط AbsorbPointer فوق الشاشة
/// كلها، فالمستخدم مش قادر يدوس أي حاجة (ولا البحث) قبل ما يرد عليه —
/// وقبل ما يشوف أي محادثة أصلًا.
Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ChatListScreen(
          repository: repo,
          auth: AuthService(),
          me: repo.me,
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('أول فتح: الشريط ظاهر والقايمة شغالة تحته', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository(
      chats: <ChatSummary>[savedChatSummary(), groupChat(), directChat()],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.byType(BatteryExemptionCard), findsOneWidget);
    expect(find.text('خلّي رسايل تشتغل في الخلفية'), findsOneWidget);

    // مش مودال: القايمة بتستجيب للمس عادي، وزرار البحث بيفتح حقل البحث.
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    expect(find.text('دوّر على محادثة أو رسالة'), findsOneWidget);
  });

  testWidgets('«مش دلوقتي» بيشيل الشريط ويسجّل العلامة', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository(
      chats: <ChatSummary>[savedChatSummary(), groupChat()],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('مش دلوقتي'));
    await tester.pumpAndSettle();

    expect(find.byType(BatteryExemptionCard), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('battery_exemption_prompt_v1'), isTrue);
  });

  testWidgets('«تمام» بيشيل الشريط ويسجّل العلامة', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository(
      chats: <ChatSummary>[savedChatSummary(), groupChat()],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تمام'));
    await tester.pumpAndSettle();

    expect(find.byType(BatteryExemptionCard), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('battery_exemption_prompt_v1'), isTrue);
  });

  testWidgets('بعد ما اتسجل: الشريط مش بيرجع تاني', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
    final repo = FakeRepository(
      chats: <ChatSummary>[savedChatSummary(), groupChat()],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.byType(BatteryExemptionCard), findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الأرشفة: صف «المؤرشفة» فوق القايمة، والمؤرشفة مش بتختلط بالعادية.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('صف المؤرشفة بيظهر ويفتح/يقفل', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[
        directChat(id: 'c1'),
        directChat(id: 'c2'),
      ],
    );
    // c2 مؤرشفة، وc1 عادية.
    repo.flags['c2'] = ChatFlags(archivedAt: DateTime(2026, 12, 19));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: ChatListScreen(
          repository: repo,
          auth: AuthService(),
          me: repo.me,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('المؤرشفة'), findsOneWidget);
    // المؤرشفة مش ظاهرة غير لما الصف يتفتح.
    expect(find.byType(ListTile), findsWidgets);
    final before = tester.widgetList(find.byType(ListTile)).length;
    await tester.tap(find.text('المؤرشفة'));
    await tester.pumpAndSettle();
    final after = tester.widgetList(find.byType(ListTile)).length;
    expect(after, before + 1);
  });
}

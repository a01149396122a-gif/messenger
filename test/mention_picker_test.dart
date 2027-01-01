import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Widget app(FakeRepository repo) => MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(
          repository: repo,
          me: repo.me,
          chat: groupChat(),
        ),
      );

  testWidgets('كتابة @ في جروب بتفتح قايمة الأعضاء والاختيار بيكمّل الاسم',
      (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': []});
    await tester.pumpWidget(app(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '@');
    await tester.pumpAndSettle();

    expect(find.text('منشن'), findsOneWidget);
    // صاحب الرسالة نفسه مش في القايمة.
    expect(find.text('@abdullah'), findsNothing);
    expect(find.text('@sara'), findsOneWidget);

    await tester.tap(find.text('@sara'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller?.text, '@sara ');
  });

  testWidgets('الكتابة بالعربي بعد @ بتفلتر بالاسم المعروض', (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': []});
    await tester.pumpWidget(app(repo));
    await tester.pumpAndSettle();

    // «سا» عربي: أسماء المستخدمين لاتيني (sara) فالفلترة لازم تشتغل بالاسم
    // المعروض، وإلا القايمة كانت ما بتفتحش خالص بعد @ بحروف عربية.
    await tester.enterText(find.byType(TextField).first, '@سا');
    await tester.pumpAndSettle();

    expect(find.text('منشن'), findsOneWidget);
    expect(find.text('@sara'), findsOneWidget);

    await tester.tap(find.text('@sara'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller?.text, '@sara ');
  });

  testWidgets('@ في محادثة فردية ما بيفتحش أي قايمة', (tester) async {
    final repo = FakeRepository(chats: [directChat()], messages: {'chat-1': []});
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '@');
    await tester.pumpAndSettle();

    expect(find.text('منشن'), findsNothing);
  });
}

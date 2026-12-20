import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_config_service.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/update/update_gate.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget app(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('قايمة المحادثات بتعرض المحادثة وبحثها يفلتر', (tester) async {
    final repo = FakeRepository(chats: [directChat(), groupChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
    )));
    await tester.pumpAndSettle();

    expect(find.text('الشلة'), findsAtLeastNWidgets(1));

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'الشلة');
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ListTile, 'الشلة'), findsOneWidget);
  });

  testWidgets('البحث في القايمة بكلمة مش موجودة بيقول مفيش', (tester) async {
    final repo = FakeRepository(chats: [directChat(), groupChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'حاجة مش موجودة');
    await tester.pumpAndSettle();

    expect(find.text('مفيش محادثة بالاسم ده'), findsOneWidget);
  });

  testWidgets('شاشة المحفوظات بتعرض المحفوظ وبتشيله', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'محفوظة')]},
    );
    repo.starred.add('m1');

    await tester.pumpWidget(app(StarredScreen(repository: repo)));
    await tester.pumpAndSettle();

    expect(find.text('محفوظة'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.star));
    await tester.pumpAndSettle();

    expect(repo.starred.contains('m1'), isFalse);
    expect(find.text('مفيش رسايل محفوظة. دوس مطوّل على أي رسالة واختار "احفظ الرسالة".'),
        findsOneWidget);
  });

  testWidgets('تنبيه التحديث بيظهر ويتقفل', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: UpdateGate(
        configLoader: () async => const AppConfig(
          minSupportedBuild: 1,
          latestBuild: 99,
          downloadUrl: 'https://example.com/app.apk',
          releaseNotes: 'فيه حاجات جديدة',
        ),
        buildLoader: () async => 5,
        child: const Scaffold(body: Text('التطبيق')),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('فيه نسخة أحدث'), findsOneWidget);
    await tester.tap(find.text('بعدين'));
    await tester.pumpAndSettle();

    expect(find.text('فيه نسخة أحدث'), findsNothing);
    expect(find.text('التطبيق'), findsOneWidget);
  });

  testWidgets('نسخة قديمة جدًا بتقفل التطبيق من غير زرار بعدين', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: UpdateGate(
        configLoader: () async => const AppConfig(
          minSupportedBuild: 50,
          latestBuild: 99,
          downloadUrl: 'https://example.com/app.apk',
          releaseNotes: '',
        ),
        buildLoader: () async => 5,
        child: const Scaffold(body: Text('التطبيق')),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('لازم تحدّث التطبيق'), findsOneWidget);
    expect(find.text('بعدين'), findsNothing);
  });
}

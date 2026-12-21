import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// البحث في المحفوظات: القايمة كانت بتنزل سطر سطر من غير أي فلترة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('كتابة كلمة بتفلتر المحفوظات', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'عنوان الشغل'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'ميعاد الدكتور'),
        ],
      },
    );
    repo.starred.addAll(<String>['m1', 'm2']);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: StarredScreen(repository: repo),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('عنوان الشغل'), findsOneWidget);
    expect(find.textContaining('ميعاد الدكتور'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'الدكتور');
    await tester.pumpAndSettle();

    expect(find.textContaining('ميعاد الدكتور'), findsOneWidget);
    expect(find.textContaining('عنوان الشغل'), findsNothing);
  });

  testWidgets('بحث من غير نتيجة بيقول مفيش نتيجة', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'حاجة'),
        ],
      },
    );
    repo.starred.add('m1');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: StarredScreen(repository: repo),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('مفيش نتيجة'), findsOneWidget);
  });
}

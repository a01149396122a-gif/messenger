import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _group(String title) => ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: title,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
      ],
      myRole: ChatRole.owner,
      seq: 1,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('العنوان بيجي من الريبو مش من النسخة اللي وقت الفتح',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // اللي اتبعت للشاشة اسمه القديم، والريبو عنده الاسم الجديد.
    final repo = FakeRepository(chats: <ChatSummary>[_group('مجموعة ويب ٢')]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: GroupInfoScreen(
        repository: repo,
        chat: _group('مجموعة اختبار ويب'),
        me: _me,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('مجموعة ويب ٢'), findsOneWidget);
    expect(find.text('مجموعة اختبار ويب'), findsNothing);
    expect(repo.calls, contains('loadChat:g1'));
  });

  test('الـ@ بيلفّ حوالين الاسم كتوكن LTR واحد', () {
    // من غير العزل، «@» في جملة عربية بيتقفّل آخر الاسم («webtestqa2261@»).
    expect(atHandle('webtestqa2261'), '\u2066@webtestqa2261\u2069');
  });
}

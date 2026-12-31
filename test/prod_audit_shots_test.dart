@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// لقطات قبل/بعد لإصلاحات مسح جاهزية الإنتاج، على عرض ٣٦٠.
///
///   SHOT_DIR=before flutter test test/prod_audit_shots_test.dart --update-goldens
///   SHOT_DIR=after  flutter test test/prod_audit_shots_test.dart --update-goldens
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

final String _dir = Platform.environment['SHOT_DIR'] ?? 'after';

ChatSummary _direct({
  String id = 'c1',
  String uid = 'sara',
  String name = 'سارة',
  String preview = 'تمام، نتقابل الساعة ٧',
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 10),
      lastSenderId: uid,
    );

class _HitsFailRepo extends FakeRepository {
  _HitsFailRepo({super.chats});

  @override
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    calls.add('searchAllMessages:$query');
    throw Exception('PGRST202: search_messages missing');
  }
}

class _FullHitsRepo extends FakeRepository {
  _FullHitsRepo({super.chats});

  @override
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    calls.add('searchAllMessages:$query');
    return <MessageSearchHit>[
      for (var i = 0; i < limit; i++)
        MessageSearchHit(
          messageId: 'm$i',
          chatId: 'c1',
          chatTitle: 'سارة',
          senderId: 'sara',
          senderName: 'سارة',
          snippet: 'نكلمك عن القهوة بكرة الصبح $i',
          createdAt: DateTime(2026, 12, 20, 12, i % 60),
        ),
    ];
  }
}

Future<void> _pump(WidgetTester tester, FakeRepository repo) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
  ));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String query) async {
  await tester.tap(find.byKey(const Key('chat_search_bar')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, query);
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

Future<void> _shoot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/prod_audit/$_dir/$name.png'),
  );
  await tester.pump(const Duration(minutes: 2));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('قايمة المحادثات على ٣٦٠', (WidgetTester tester) async {
    await _pump(
      tester,
      FakeRepository(chats: <ChatSummary>[
        _direct(),
        _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي الملف'),
        _direct(id: 'c3', uid: 'khaled', name: 'خالد', preview: 'أبشر'),
      ]),
    );
    await _shoot(tester, 'list_360');
  });

  testWidgets('بحث: فشل بحث الرسايل مع نتيجة دردشة', (WidgetTester tester) async {
    await _pump(tester, _HitsFailRepo(chats: <ChatSummary>[_direct()]));
    await _type(tester, 'سارة');
    await _shoot(tester, 'search_hits_fail');
  });

  testWidgets('بحث: سقف ٣٠ نتيجة', (WidgetTester tester) async {
    await _pump(tester, _FullHitsRepo(chats: <ChatSummary>[_direct()]));
    await _type(tester, 'قهوة');
    await tester.scrollUntilVisible(
      find.textContaining('بيبان أول'),
      400,
      scrollable: find.byType(Scrollable).first,
    ).catchError((Object _) {});
    await tester.pumpAndSettle();
    await _shoot(tester, 'search_cap');
  });
}

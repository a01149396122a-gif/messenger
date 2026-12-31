@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// لقطات الفحص المفكك لقايمة المحادثات والبحث على ٣٦٠.
///   flutter test test/chatlist_search_granular_shots_test.dart --update-goldens
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

final String _dir = Platform.environment['SHOT_DIR'] ?? 'states';

ChatSummary _chat({
  required String id,
  required String name,
  String? preview,
  int minutesAgo = 10,
  int unread = 0,
  ChatType type = ChatType.direct,
}) =>
    ChatSummary(
      id: id,
      type: type,
      title: type == ChatType.group ? name : '',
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
          userId: 'u-$id',
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview ?? 'آخر رسالة في $name',
      lastMessageAt: DateTime(2026, 12, 31, 12, 0)
          .subtract(Duration(minutes: minutesAgo)),
      lastSenderId: 'u-$id',
      unreadCount: unread,
    );

Future<FakeRepository> _pump(
  WidgetTester tester, {
  required List<ChatSummary> chats,
  Map<String, ChatFlags> flags = const <String, ChatFlags>{},
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: chats);
  repo.chatFlags.addAll(flags);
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
  return repo;
}

Future<void> _shoot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/granular/$_dir/$name.png'),
  );
  await tester.pump(const Duration(minutes: 2));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('القايمة الفاضية', (WidgetTester tester) async {
    await _pump(tester, chats: <ChatSummary>[]);
    await _shoot(tester, 'empty');
  });

  testWidgets('الأرشيف مفتوح', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة', preview: 'تمام نتقابل ٧'),
        _chat(id: 'c2', name: 'منى', preview: 'الملف وصل', minutesAgo: 200),
        _chat(id: 'c3', name: 'شلة القهوة', type: ChatType.group, unread: 4),
      ],
      flags: <String, ChatFlags>{
        'c2': ChatFlags(archivedAt: DateTime(2026, 12, 30)),
        'c3': ChatFlags(archivedAt: DateTime(2026, 12, 29)),
      },
    );
    await tester.tap(find.byTooltip('المؤرشفة'));
    await tester.pumpAndSettle();
    await _shoot(tester, 'archived');
  });

  testWidgets('مكتوم + مثبت + غير مقروء', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة', unread: 12, minutesAgo: 3),
        _chat(id: 'c2', name: 'منى', preview: 'الملف وصل', minutesAgo: 40),
        _chat(id: 'c3', name: 'شلة القهوة', type: ChatType.group, minutesAgo: 90),
      ],
      flags: <String, ChatFlags>{
        'c1': ChatFlags(
          mutedUntil: DateTime.now().add(const Duration(days: 3)),
          pinnedAt: DateTime(2026, 12, 30),
        ),
      },
    );
    await _shoot(tester, 'muted_pinned_unread');
  });

  testWidgets('نتايج البحث بأقسامها وفلاترها', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة', preview: 'قهوة بكرة'),
        _chat(id: 'g1', name: 'شلة القهوة', type: ChatType.group),
      ],
    );
    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'قهوة');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await _shoot(tester, 'search_results');
  });

  testWidgets('تأكيد الحذف', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة'),
        _chat(id: 'c2', name: 'منى'),
      ],
    );
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();
    await _shoot(tester, 'delete_confirm');
  });
}

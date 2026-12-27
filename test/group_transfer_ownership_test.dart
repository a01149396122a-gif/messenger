// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

/// تسليم ملكية المجموعة (patch_144).
///
/// القاعدة: البند للمالك بس، وبيختفي لو الدالة مش على السيرفر
/// (`chat_can_transfer_ownership` مش موجودة).

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _group({ChatRole role = ChatRole.owner}) => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: role,
      seq: 12,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: role,
            username: 'abdullah',
            displayName: 'عبدالله'),
        const ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.admin,
            username: 'sara',
            displayName: 'سارة'),
        const ChatMemberInfo(
            userId: 'omar',
            role: ChatRole.member,
            username: 'omar',
            displayName: 'عمر'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<FakeRepository> open(
    WidgetTester tester,
    ChatSummary chat, {
    bool canTransfer = true,
  }) async {
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    repo.canTransferOwnership = canTransfer;
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();
    return repo;
  }

  /// بيفتح منيو العضو [name] ويرجّع البنود الظاهرة.
  Future<List<String>> memberMenu(WidgetTester tester, String name) async {
    final Finder row = find.ancestor(
      of: find.text(name),
      matching: find.byType(GroupMemberRow),
    );
    // الصف ممكن يكون تحت الشاشة (التاب فيها هيدر طويل) — لازم يتشاف الأول.
    await tester.ensureVisible(row);
    await tester.pump();
    await tester.tap(find.descendant(of: row, matching: find.byIcon(Icons.more_vert)));
    await tester.pumpAndSettle();
    final items = <String>[];
    for (final e in find.byType(PopupMenuItem<String>).evaluate()) {
      final w = e.widget as PopupMenuItem<String>;
      final child = w.child;
      if (child is Text && (child.data ?? '').isNotEmpty) items.add(child.data!);
    }
    return items;
  }

  testWidgets('المالك بيشوف «تسليم ملكية المجموعة» على عضو تاني', (tester) async {
    await open(tester, _group());

    final items = await memberMenu(tester, 'عمر');
    expect(items, contains('تسليم ملكية المجموعة'));
  });

  testWidgets('الأدمن مايشوفهاش', (tester) async {
    await open(tester, _group(role: ChatRole.admin));

    final items = await memberMenu(tester, 'عمر');
    expect(items, isNot(contains('تسليم ملكية المجموعة')));
  });

  testWidgets('الدالة مش على السيرفر: البند مش موجود', (tester) async {
    final repo = await open(tester, _group(), canTransfer: false);

    final items = await memberMenu(tester, 'عمر');
    expect(items, isNot(contains('تسليم ملكية المجموعة')));
    expect(repo.calls.where((c) => c.startsWith('chatCanTransferOwnership')),
        isNotEmpty);
  });

  testWidgets('التسليم: تأكيد → نداء للسيرفر → المحادثة بتتقرا تاني',
      (tester) async {
    final repo = await open(tester, _group());

    await memberMenu(tester, 'عمر');
    await tester.tap(find.text('تسليم ملكية المجموعة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('تسلّم الملكية لـ عمر'), findsOneWidget);

    await tester.tap(find.text('سلّمها'));
    await tester.pumpAndSettle();

    expect(
        repo.calls.where((c) => c == 'transferChatOwnership:group-1:omar'),
        isNotEmpty);
    // الأدوار اتقرت من السيرفر بعد التسليم (مش تحديث محلي).
    expect(repo.calls.where((c) => c == 'loadChat:group-1').length,
        greaterThanOrEqualTo(2));
    expect(find.textContaining('اتسلّمت الملكية لـ عمر'), findsOneWidget);
  });

  testWidgets('فشل التسليم: سبب السيرفر بيظهر', (tester) async {
    final repo = await open(tester, _group());
    repo.transferFailure = () => PostgrestException(
          message: 'not a member',
          code: 'P0001',
        );

    await memberMenu(tester, 'عمر');
    await tester.tap(find.text('تسليم ملكية المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سلّمها'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('العضو مش موجود في المجموعة.'), findsOneWidget);
  });

  testWidgets('إلغاء الحوار: مفيش نداء', (tester) async {
    final repo = await open(tester, _group());

    await memberMenu(tester, 'عمر');
    await tester.tap(find.text('تسليم ملكية المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('transferChatOwnership')),
        isEmpty);
  });
}

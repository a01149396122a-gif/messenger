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

/// حذف المجموعة للجميع (patch_145).
///
/// القاعدة: الصف للمالك بس، وبيختفي لو الدالة مش على السيرفر.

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

const ValueKey<String> _rowKey = ValueKey<String>('group_delete_row');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<FakeRepository> open(
    WidgetTester tester,
    ChatSummary chat, {
    bool canDelete = true,
  }) async {
    // شاشة أطول من الافتراضي عشان صف الإعدادات يبقى في المتناول.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    repo.canDeleteChat = canDelete;
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الإعدادات'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    return repo;
  }

  testWidgets('المالك بيشوف الصف', (tester) async {
    await open(tester, _group());
    await tester.ensureVisible(find.byKey(_rowKey));
    await tester.pumpAndSettle();
    expect(find.byKey(_rowKey), findsOneWidget);
    expect(find.text('حذف المجموعة'), findsOneWidget);
  });

  testWidgets('الأدمن مايشوفهوش', (tester) async {
    await open(tester, _group(role: ChatRole.admin));
    expect(find.byKey(_rowKey), findsNothing);
  });

  testWidgets('الدالة مش على السيرفر: الصف مش موجود', (tester) async {
    final repo = await open(tester, _group(), canDelete: false);
    expect(find.byKey(_rowKey), findsNothing);
    expect(repo.calls.where((c) => c.startsWith('chatCanDelete')), isNotEmpty);
  });

  testWidgets('التأكيد بيحذف والشاشة بتقفل', (tester) async {
    final repo = await open(tester, _group());

    await tester.ensureVisible(find.byKey(_rowKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_rowKey));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحذف المجموعة؟'), findsOneWidget);

    await tester.tap(find.text('احذفها'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c == 'deleteChat:group-1'), isNotEmpty);
    expect(repo.deletedChats, contains('group-1'));
    // الشاشة اتقفلت (مفيش معلومات المجموعة على الشاشة).
    expect(find.byType(GroupInfoScreen), findsNothing);
  });

  testWidgets('الإلغاء: مفيش نداء', (tester) async {
    final repo = await open(tester, _group());

    await tester.ensureVisible(find.byKey(_rowKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_rowKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('deleteChat')), isEmpty);
    expect(find.byType(GroupInfoScreen), findsOneWidget);
  });

  testWidgets('فشل الحذف: سبب السيرفر بيظهر والشاشة بتفضل', (tester) async {
    final repo = await open(tester, _group());
    repo.deleteChatFailure = () => PostgrestException(
          message: 'only the owner can do that',
          code: 'P0001',
        );

    await tester.ensureVisible(find.byKey(_rowKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_rowKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('احذفها'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('المالك بس اللي يقدر يعمل ده.'), findsOneWidget);
    expect(find.byType(GroupInfoScreen), findsOneWidget);
  });
}

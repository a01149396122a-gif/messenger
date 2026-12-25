import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_photo.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// صورة المجموعة: التحكم اللي كان ناقص في شاشة المعلومات.
///
/// الشاشة كانت بتعرض الصورة من غير أي وسيلة لتغييرها، مع إن الرفع
/// والحفظ (`chats.photo_url`) موجودين. الاختبار بيدوس الكاميرا الحقيقية
/// ويتأكد إن المسار وصل للسيرفر وللصورة المعروضة.

final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

const ChatMemberInfo _owner = ChatMemberInfo(
  userId: 'owner',
  role: ChatRole.owner,
  username: 'sara',
  displayName: 'سارة',
);
const ChatMemberInfo _me = ChatMemberInfo(
  userId: 'me',
  role: ChatRole.admin,
  username: 'abdullah',
  displayName: 'عبدالله',
);

ChatSummary _group() => const ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: <ChatMemberInfo>[_owner, _me],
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

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GroupPhoto.debugPicker = null;
    GroupPhoto.debugUpload = null;
  });

  tearDown(() {
    GroupPhoto.debugPicker = null;
    GroupPhoto.debugUpload = null;
  });

  Future<FakeRepository> open(WidgetTester tester) async {
    final chat = _group();
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: const AppUser(
        id: 'me',
        username: 'abdullah',
        displayName: 'عبدالله',
        onboarded: true,
      ),
    )));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('الأدمن عنده كاميرا على الصورة، والدوسة بتحفظ المسار',
      (tester) async {
    final repo = await open(tester);
    // قبل الإصلاح: مفيش أي شارة تعديل خالص على الصورة. الشارة في التصميم
    // الموحّد أيقونتها photo_camera_rounded، فالبحث بالاسم مش بالأيقونة.
    expect(find.byTooltip('تغيير صورة المجموعة'), findsOneWidget);

    GroupPhoto.debugPicker = (_) async => _pngBytes;
    GroupPhoto.debugUpload = ({
      required String chatId,
      required String uid,
      required Uint8List jpeg,
    }) async =>
        'chat-media/$chatId/$uid/group.jpg';

    await tester.tap(find.byTooltip('تغيير صورة المجموعة'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('setChatPhoto:group-1'));
    // المتجر المشترك اتحفظ فيه المسار الجديد، فالصورة بتتحدّث في كل
    // مكان ظاهر (القايمة/الهيدر/المعلومات) مش في الشاشة دي بس.
    expect(
      AvatarStore.instance.chatPath('group-1'),
      'chat-media/group-1/me/group.jpg',
    );
  });

  testWidgets('العضو العادي مش بيشوف كاميرا (مش زرار هيترفض)',
      (tester) async {
    final chat = const ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.member,
      seq: 12,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'owner',
          role: ChatRole.owner,
          username: 'sara',
          displayName: 'سارة',
        ),
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.member,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
      ],
    );
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: const AppUser(
        id: 'me',
        username: 'abdullah',
        displayName: 'عبدالله',
        onboarded: true,
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.byTooltip('تغيير صورة المجموعة'), findsNothing);
  });

  testWidgets('إلغاء الاختيار: مفيش رفع ولا تغيير', (tester) async {
    final repo = await open(tester);
    GroupPhoto.debugPicker = (_) async => null;
    await tester.tap(find.byTooltip('تغيير صورة المجموعة'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('setChatPhoto')), isEmpty);
  });
}

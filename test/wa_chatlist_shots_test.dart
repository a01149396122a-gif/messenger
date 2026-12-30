@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// لقطات مطابقة واتساب لقائمة الشات: نفس الشاشة الحقيقية، RTL، الوضع
/// الليلي، بعرض ٤١٢ (موبايل عادي) و٣٢٠ (أصغر موبايل).
///
/// بيتشغل بـ:
///   flutter test test/wa_chatlist_shots_test.dart --update-goldens

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  String? avatar,
  required String preview,
  required int minutes,
  int unread = 0,
  String? type,
  int myReadSeq = 10,
  int theirReadSeq = 0,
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
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
          avatarUrl: avatar,
          lastReadSeq: theirReadSeq,
        ),
      ],
      lastMessageText: preview,
      lastMessageType: type,
      lastMessageAt:
          DateTime(2026, 12, 24, 2, 10).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
      myLastReadSeq: myReadSeq,
    );

FakeRepository _chatsRepo() => FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _direct(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          avatar: avatarWoman1,
          preview: 'تمام، نتقابل الساعة ٧',
          minutes: 2,
          unread: 2,
          myReadSeq: 8,
          theirReadSeq: 10,
        ),
        ChatSummary(
          id: 'g1',
          type: ChatType.group,
          title: 'الشلة',
          myRole: ChatRole.owner,
          seq: 22,
          members: const <ChatMemberInfo>[
            ChatMemberInfo(
              userId: 'me',
              role: ChatRole.owner,
              username: 'abdullah',
              displayName: 'عبدالله',
              avatarUrl: avatarMan1,
            ),
            ChatMemberInfo(
              userId: 'omar',
              role: ChatRole.member,
              username: 'omar',
              displayName: 'عمر',
              avatarUrl: avatarMan3,
            ),
            ChatMemberInfo(
              userId: 'mona',
              role: ChatRole.member,
              username: 'mona',
              displayName: 'منى',
              avatarUrl: avatarWoman2,
            ),
          ],
          lastMessageText: 'عمر: أنا جاي بعد شوية',
          lastMessageAt: DateTime(2026, 12, 24, 1, 31),
          lastSenderId: 'omar',
          unreadCount: 12,
        ),
        _direct(
          id: 'c2',
          uid: 'mona',
          name: 'منى',
          avatar: avatarWoman2,
          preview: 'ابعتلي الملف لما تخلص',
          minutes: 40,
          theirReadSeq: 10,
        ),
        _direct(
          id: 'c3',
          uid: 'khaled',
          name: 'خالد',
          preview: 'أبشر',
          minutes: 120,
          theirReadSeq: 9,
        ),
        _direct(
          id: 'c4',
          uid: 'hoda',
          name: 'هدى',
          avatar: avatarWoman3,
          preview: 'صورة',
          type: 'image',
          minutes: 26 * 60,
        ),
        _direct(
          id: 'c5',
          uid: 'tarek',
          name: 'طارق',
          preview: 'بص، الحاجة اللي كلمتك عليها امبارح محتاجة قرار النهاردة قبل الضهر لأن الشغل بيقف',
          minutes: 3 * 24 * 60,
        ),
      ],
    );

Widget _app({required Widget home}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  for (final double width in <double>[412, 320]) {
    testWidgets('wa chat list ${width.toInt()}', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, width == 412 ? 915 : 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await preloadAvatarImages(tester);
      // فك ترميز الصور في اختبارات الودجت بيتم على الـevent loop الحقيقي،
      // فبنبني الشاشة جوه runAsync بدل ما الأفاتار يطلع دايرة فاضية.
      await tester.runAsync(() async {
        await tester.pumpWidget(_app(
          home: ChatListScreen(
            repository: _chatsRepo(),
            auth: AuthService(),
            me: _me,
            statusRepository: FakeStatusRepository(),
          ),
        ));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await tester.pump();
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/wa_list_${width.toInt()}.png'),
      );
    });
  }
}

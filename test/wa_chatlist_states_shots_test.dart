@Tags(['golden'])
library;

import 'dart:async';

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

/// لقطات كل حالات قائمة الشات: افتراضية، فاضية، تحميل، خطأ، نص طويل،
/// مقياس ١.٣، عرض ٣٢٠، ونهاري. بيتشغل بـ:
///   flutter test test/wa_chatlist_states_shots_test.dart --update-goldens

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

/// ريبو بيتحكم في نتيجة `loadChats`: تحميل ما بيخلصش أو خطأ.
class _StateRepo extends FakeRepository {
  _StateRepo({super.chats, this.mode = _Mode.ok}) : super(me: _me);

  final _Mode mode;
  final Completer<List<ChatSummary>> _pending =
      Completer<List<ChatSummary>>();

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) {
    switch (mode) {
      case _Mode.loading:
        return _pending.future;
      case _Mode.error:
        return Future<List<ChatSummary>>.error(Exception('offline'));
      case _Mode.ok:
        return super.loadChats(offset: offset, limit: limit);
    }
  }
}

enum _Mode { ok, loading, error }

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  String? avatar,
  required String preview,
  required int minutes,
  int unread = 0,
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
        ),
      ],
      lastMessageText: preview,
      lastMessageAt:
          DateTime(2026, 12, 24, 2, 10).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
    );

List<ChatSummary> _chats() => <ChatSummary>[
      _direct(
        id: 'c1',
        uid: 'sara',
        name: 'سارة',
        avatar: avatarWoman1,
        preview: 'تمام، نتقابل الساعة ٧',
        minutes: 2,
        unread: 2,
      ),
      _direct(
        id: 'c2',
        uid: 'mona',
        name: 'منى',
        avatar: avatarWoman2,
        preview: 'ابعتلي الملف لما تخلص',
        minutes: 40,
      ),
      _direct(
        id: 'c3',
        uid: 'khaled',
        name: 'خالد',
        preview: 'أبشر',
        minutes: 120,
      ),
    ];

List<ChatSummary> _longChats() => <ChatSummary>[
      _direct(
        id: 'l1',
        uid: 'long',
        name: 'عبدالرحمن محمد عبدالله السيد الششتاوي',
        avatar: avatarMan2,
        preview:
            'بص، الحاجة اللي كلمتك عليها امبارح محتاجة قرار النهاردة قبل الضهر لأن الشغل بيقف على القرار ده ومحتاجين نعرف رأيك',
        minutes: 1,
        unread: 128,
      ),
      _direct(
        id: 'l2',
        uid: 'long2',
        name: 'شركة النيل للتجارة والتوريدات العامة المحدودة',
        preview: 'تم إرسال الفاتورة رقم ٤٥٧١ لعام ٢٠٢٦',
        minutes: 30,
      ),
    ];

Widget _app({required bool dark, required Widget home, double scale = 1.0}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: 'Cairo'),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      home: home,
    );

Widget _screen(_StateRepo repo) => ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required _StateRepo repo,
    required Size size,
    bool dark = true,
    double scale = 1.0,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        _app(dark: dark, scale: scale, home: _screen(repo)),
      );
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pump();
    });
    if (settle) await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  testWidgets('افتراضية 412', (t) async {
    await shoot(t, 'wa_list_state_default',
        repo: _StateRepo(chats: _chats()), size: const Size(412, 915));
  });

  testWidgets('فاضية 412', (t) async {
    await shoot(t, 'wa_list_state_empty',
        repo: _StateRepo(chats: const <ChatSummary>[]),
        size: const Size(412, 915));
  });

  testWidgets('تحميل 412', (t) async {
    await shoot(t, 'wa_list_state_loading',
        repo: _StateRepo(mode: _Mode.loading),
        size: const Size(412, 915));
  });

  testWidgets('خطأ 412', (t) async {
    await shoot(t, 'wa_list_state_error',
        repo: _StateRepo(mode: _Mode.error), size: const Size(412, 915));
  });

  testWidgets('نص واسم طويل 412', (t) async {
    await shoot(t, 'wa_list_state_long',
        repo: _StateRepo(chats: _longChats()), size: const Size(412, 915));
  });

  testWidgets('مقياس ١.٣ على ٣٢٠', (t) async {
    await shoot(t, 'wa_list_state_320_s13',
        repo: _StateRepo(chats: _chats()),
        size: const Size(320, 700),
        scale: 1.3);
  });

  testWidgets('نص طويل ٣٢٠ مقياس ١.٣', (t) async {
    await shoot(t, 'wa_list_state_long_320_s13',
        repo: _StateRepo(chats: _longChats()),
        size: const Size(320, 700),
        scale: 1.3);
  });
}

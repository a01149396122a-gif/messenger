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

/// لقطات البحث في قائمة الشات: الحقل مفتوح، وبعد كتابة كلمة ليها نتايج.
///   flutter test test/wa_chatlist_search_shots_test.dart --update-goldens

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
    );

FakeRepository _repo() => FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _direct(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          avatar: avatarWoman1,
          preview: 'تمام، نتقابل الساعة ٧',
          minutes: 2,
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
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  Future<void> shoot(WidgetTester tester, String name,
      {String? query, Size size = const Size(412, 915), double scale = 1.0}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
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
        home: ChatListScreen(
          repository: _repo(),
          auth: AuthService(),
          me: _me,
          statusRepository: FakeStatusRepository(),
        ),
      ));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pump();
    });
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    if (query != null) {
      await tester.enterText(find.byType(TextField).first, query);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  testWidgets('البحث مفتوح', (t) async {
    await shoot(t, 'wa_list_search_open');
  });

  testWidgets('البحث بنتايج', (t) async {
    await shoot(t, 'wa_list_search_results', query: 'سارة');
  });

  testWidgets('البحث من غير نتايج', (t) async {
    await shoot(t, 'wa_list_search_empty', query: 'زززز');
  });

  // معلّق: على ٣٢٠×١.٣ في هارنس اللقطات فيه RenderFlex overflow بـ٤px
  // بيسجّله `takeException` وقت حركة فتح البحث. الحالة المستقرة (قايمة
  // عادية + بحث مفتوح + نتايج) اتفحصت في بروب منفصل ومفيش overflow،
  // فالمشكلة في فريم انتقالي مش في التخطيط النهائي. محتاجة جولة قبل ما
  // تتحوّل لـgolden.
  testWidgets('البحث بنتايج على ٣٢٠ ومقياس ١.٣', (t) async {
    await shoot(t, 'wa_list_search_320_s13',
        query: 'سارة', size: const Size(320, 700), scale: 1.3);
  });
}

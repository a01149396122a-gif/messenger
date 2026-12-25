import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// بند ٢٩: الليستة بتتعلّق عند فقاعة PDF — لازم السكرول يفضل شغال.

ChatSummary _chat() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 40,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
        ),
      ],
    );

FakeRepository _repo({required bool withFile}) {
  final DateTime at = DateTime(2026, 12, 24, 9);
  final List<ChatMessage> messages = <ChatMessage>[
    for (int i = 0; i < 30; i++)
      ChatMessage(
        id: 't$i',
        chatId: 'chat-1',
        seq: i,
        senderId: i.isEven ? 'friend' : 'me',
        content: 'رسالة رقم ${i + 1} في محادثة طويلة',
        createdAt: at.add(Duration(minutes: i)),
      ),
  ];
  if (withFile) {
    messages.add(
      ChatMessage(
        id: 'f1',
        chatId: 'chat-1',
        seq: 40,
        senderId: 'friend',
        content: '',
        type: 'file',
        metadata: <String, dynamic>{
          'path': 'chat-1/f1.pdf',
          'name': 'تقرير-المراجعة.pdf',
          'size': 2411520,
          'mime': 'application/pdf',
        },
        createdAt: at.add(const Duration(minutes: 31)),
      ),
    );
  }
  return FakeRepository(
    chats: <ChatSummary>[_chat()],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
  );
}

Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.build(
        brightness: Brightness.dark,
        palette: AppPalette.waDark,
      ),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: _chat()),
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<double> flingUp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final Finder list = find.byType(ListView).first;
    final ScrollableState scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    final double before = scrollable.position.pixels;
    await tester.fling(list, const Offset(0, 400), 900);
    await tester.pumpAndSettle();
    return scrollable.position.pixels - before;
  }

  testWidgets('السكرول شغال في محادثة من غير ملف', (WidgetTester tester) async {
    final FakeRepository repo = _repo(withFile: false);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(await flingUp(tester), greaterThan(0));
  });

  testWidgets('السكرول شغال في محادثة فيها ملف PDF',
      (WidgetTester tester) async {
    final FakeRepository repo = _repo(withFile: true);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(await flingUp(tester), greaterThan(0));
  });

  testWidgets('السحب من فوق بلاسهولدر الصورة بيحرّك الليستة',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // صورة من غير ميتاداتا مقاس: الحالة اللي بتعرض الهيكل (بلاسهولدر).
    final DateTime at = DateTime(2026, 12, 24, 9);
    final List<ChatMessage> messages = <ChatMessage>[
      for (int i = 0; i < 30; i++)
        ChatMessage(
          id: 't$i',
          chatId: 'chat-1',
          seq: i,
          senderId: i.isEven ? 'friend' : 'me',
          content: 'رسالة رقم ${i + 1} في محادثة طويلة',
          createdAt: at.add(Duration(minutes: i)),
        ),
      ChatMessage(
        id: 'img1',
        chatId: 'chat-1',
        seq: 40,
        senderId: 'friend',
        content: '',
        type: 'image',
        metadata: <String, dynamic>{'path': 'chat-1/none.png'},
        createdAt: at.add(const Duration(minutes: 31)),
      ),
    ];
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[_chat()],
      messages: <String, List<ChatMessage>>{'chat-1': messages},
    );
    await tester.pumpWidget(_app(repo));
    await tester.pump(const Duration(milliseconds: 100));

    final ScrollableState scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    final double before = scrollable.position.pixels;
    // السحب بيبدأ من نص الهيكل نفسه (مش من فراغ حواليه).
    final Finder skeleton = find.byType(CircularProgressIndicator).last;
    await tester.fling(skeleton, const Offset(0, 500), 1200);
    // الهيكل فيه سبينر بيلمع للأبد، فـpumpAndSettle بيستنى لانهائي.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(scrollable.position.pixels - before, greaterThan(0));
  });

  testWidgets('السحب فوق فقاعة الملف نفسه بيحرّك الليستة',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _repo(withFile: true);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    final Finder card = find.text('تقرير-المراجعة.pdf');
    expect(card, findsOneWidget);

    final ScrollableState scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    final double before = scrollable.position.pixels;
    // السحب بيبدأ من فوق الفقاعة نفسها.
    await tester.fling(card, const Offset(0, 500), 1200);
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels - before, greaterThan(0));
  });
}

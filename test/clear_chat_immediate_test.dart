// «امسح المحادثة عندي»: النداء للسيرفر فوري، والتوست مايكدبش.
//
// العيب اللي كان: المسح بيتأجل ٦ ثواني (مهلة تراجع) والتوست «اتمسحت»
// بيظهر فورًا قبله. لو الشاشة اتدمرت في المهلة، النداء ممكن ما يوصلش —
// والسيرفر عمره ما بيعرف، والمستخدم شاف نجاح.
//
// بيتشغل بـ: flutter test test/clear_chat_immediate_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// مسح بيتحكم فيه الاختبار: يتعلّق، يفشل، أو ينجح.
class _ClearRepository extends FakeRepository {
  _ClearRepository({super.chats, super.messages});

  Completer<void>? gate;
  Object? error;

  @override
  Future<void> clearChat(String chatId) async {
    calls.add('clearChat:$chatId');
    final held = gate;
    if (held != null) await held.future;
    final failure = error;
    if (failure != null) throw failure;
    cleared.add(chatId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> openChat(WidgetTester tester, FakeRepository repo) async {
    // القائمة ١٠ بنود، وآخرها «امسح المحادثة عندي» — بنكبّر السطح عشان
    // البند يبان من غير سكرول.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapClear(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امسح المحادثة عندي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();
  }

  FakeRepository twoMessages(_ClearRepository repo) => repo;

  testWidgets('«اتمسحت» ما تتقالش قبل ما السيرفر يرد', (tester) async {
    final repo = _ClearRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'هتتمسح'),
        ],
      },
    );
    repo.gate = Completer<void>();
    await openChat(tester, twoMessages(repo));

    await tapClear(tester);

    // النداء اتبعت، والشاشة فضيت — بس السيرفر لسه ما ردش.
    expect(repo.calls.where((String c) => c.startsWith('clearChat')),
        hasLength(1));
    expect(find.text('اتمسحت'), findsNothing,
        reason: 'التوست قال «اتمسحت» والسيرفر لسه ما ردش');

    repo.gate!.complete();
    repo.gate = null;
    await tester.pumpAndSettle();
    expect(find.text('اتمسحت'), findsOneWidget);
  });

  testWidgets('الخروج من الشات فورًا ما بيضيّعش النداء', (tester) async {
    final repo = _ClearRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'هتتمسح'),
        ],
      },
    );
    await openChat(tester, twoMessages(repo));
    await tapClear(tester);

    // المستخدم قفل الشات على طول (قبل أي مهلة).
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump(const Duration(seconds: 7));

    expect(repo.cleared.contains('chat-1'), isTrue,
        reason: 'السيرفر لازم يكون اتمسح قبل ما الشاشة تتقفل');
    expect(
      repo.calls.where((String c) => c.startsWith('clearChat')),
      hasLength(1),
      reason: 'نداء واحد بس: مفيش نسخة من dispose كمان',
    );
  });

  testWidgets('فشل المسح: مفيش «اتمسحت»، الرسايل ترجع، و«حاول تاني» بينجح',
      (tester) async {
    final repo = _ClearRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'هتتمسح'),
        ],
      },
    );
    repo.error = Exception('network down');
    await openChat(tester, twoMessages(repo));

    await tapClear(tester);

    expect(find.text('اتمسحت'), findsNothing);
    expect(find.text('هتتمسح'), findsOneWidget,
        reason: 'المسح فشل: الرسالة ترجع زي ما كانت');
    expect(find.text('حاول تاني'), findsOneWidget,
        reason: 'الفشل لازم يقول للمستخدم يعمل إيه');

    // المحاولة التانية بتنجح.
    repo.error = null;
    await tester.tap(find.text('حاول تاني'));
    await tester.pumpAndSettle();
    expect(repo.cleared.contains('chat-1'), isTrue);
    expect(find.text('اتمسحت'), findsOneWidget);
  });
}

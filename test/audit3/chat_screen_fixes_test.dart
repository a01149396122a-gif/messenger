// عيوب جولة تدقيق ٢٦ ديسمبر في شاشة المحادثة — كل بند بإصلاحه.
//
// اللقطات قبل/بعد في test/audit3/shots_before وshots (بيتولّدوا بـ
// clock_test.dart وprobe3_test.dart مع --update-goldens).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _chat() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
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
          username: 'amr',
          displayName: 'عمرو',
        ),
      ],
    );

List<ChatMessage> _messages() {
  final at = DateTime(2026, 12, 25, 18, 50);
  return <ChatMessage>[
    ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: 'الرسالة دي جاية من عمرو',
      createdAt: at.subtract(const Duration(minutes: 3)),
    ),
    // نسخة كاش/طابور قديمة: بلا seq حقيقي وبلا localStatus.
    ChatMessage(
      id: 'local-m2',
      chatId: 'chat-1',
      seq: 0,
      senderId: 'me',
      content: 'والرسالة دي طالعة مني الساعة ٦:٥٠',
      createdAt: at,
      clientMsgId: 'c-m2',
    ),
    ChatMessage(
      id: 'm3',
      chatId: 'chat-1',
      seq: 3,
      senderId: 'friend',
      content: 'وصلت، تمام',
      createdAt: at.add(const Duration(minutes: 2)),
    ),
  ];
}

FakeRepository _repo() {
  final repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chat()],
    messages: <String, List<ChatMessage>>{'chat-1': _messages()},
    serverMessages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
  );
  repo.readCeiling = 3;
  repo.deliveredCeiling = 3;
  return repo;
}

Widget _app(Widget home, {double width = 320}) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: Size(width, 568),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
  });

  Future<void> pumpChat(WidgetTester tester, {double width = 320}) async {
    tester.view.physicalSize = Size(width, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(ChatScreen(repository: _repo(), me: _me, chat: _chat()), width: width),
    );
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('رسالة قديمة حالتها مجهولة: مفيش ساعة كاذبة', (tester) async {
    await pumpChat(tester);
    expect(find.byIcon(Icons.schedule_rounded), findsNothing,
        reason: 'الحالة المجهولة بتتعرض من غير أيقونة، مش ساعة «بتتبعت»');
    // الوقت نفسه لسه معروض.
    expect(find.textContaining('٦:٥٠'), findsWidgets);
  });

  testWidgets('الكومبوزر على 320: الحقل مقروء والكاميرا ظاهرة',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(Scaffold(
      body: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          ChatComposerBar(
            canWrite: true,
            recording: false,
            startingRecording: false,
            controller: controller,
            focusNode: FocusNode(),
            focused: false,
            sideInset: 0,
            enterSends: true,
            sendingMedia: false,
            sendingText: false,
            sendingVoice: false,
            voiceUnsupported: false,
            recordingLabel: 'جاري التسجيل',
            recordingLimitLabel: '٠:٦٠',
            onKeyEvent: (FocusNode node, KeyEvent event) =>
                KeyEventResult.ignored,
            onChanged: (_) {},
            onSend: () {},
            onStartRecording: () {},
            onCancelRecording: () {},
            onFinishRecording: () {},
            onOpenStickers: () {},
            onOpenAttachments: () {},
            onOpenCamera: () {},
          ),
        ],
      ),
    )));
    await tester.pump();
    final double fieldWidth = tester.getSize(find.byType(TextField)).width;
    expect(fieldWidth, greaterThan(80),
        reason: 'كان ~40dp فالنص بينزل حرف في سطر');
    // الكاميرا بقت ظاهرة على أي عرض: `chat_composer_bar.dart` بيقول
    // «الكاميرا دايمًا ظاهرة، على أي عرض» — الاختفاء تحت عرض معيّن كان
    // بيسيب زرار أساسي من غير بديل واضح. اللي بيمنع الرفع الغلط هو حارس
    // الرفع نفسه، مش إخفاء الزرار.
    expect(find.byTooltip('كاميرا'), findsOneWidget);
    expect(find.byTooltip('مرفقات'), findsOneWidget);
  });

  testWidgets('هيدر التحديد من غير اختيار: «اختر رسايل» ومفيش صورة',
      (tester) async {
    await pumpChat(tester);
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    // `_openChatMenu` بيستنى تحميل المفضلة والقوائم قبل ما يفتح القايمة،
    // فـ`pumpAndSettle` واحدة بترجع قبل ما القايمة تظهر.
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديد رسايل'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('٠ محدد'), findsNothing);
    expect(find.text('اختر رسايل'), findsOneWidget);
    // دايرة الحروف (صورة المحادثة) مش في هيدر التحديد.
    expect(find.text('ع'), findsNothing);
  });

  testWidgets('البحث من غير كتابة: مفيش «مفيش نتايج»', (tester) async {
    await pumpChat(tester);
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    // `_openChatMenu` بيستنى تحميل المفضلة والقوائم قبل ما يفتح القايمة،
    // فـ`pumpAndSettle` واحدة بترجع قبل ما القايمة تظهر.
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.text('بحث في المحادثة'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('مفيش نتايج'), findsNothing);
    expect(find.text('دوّر في الرسايل'), findsOneWidget);
  });
}

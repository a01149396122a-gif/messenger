// أداء: عدّاد التسجيل ما بيعيدش بناء الشات كل ثانية.
//
// `_recTimer` كان بينادي `setState(() => _recSeconds++)` كل ثانية — يعني
// الشات كله (القايمة + الهيدر + الفقاعات) بيتبني ٦٠ مرة في الدقيقة أثناء
// التسجيل. دلوقتي العدّاد `ValueNotifier` والكومبوزر بيسمعه، فسطر
// «بنسجل 0:12» هو اللي بيتبني.
//
// التست سلوكي في الاتجاهين: (١) السطر بيتغيّر فعلًا لما العدّاد يتحرك،
// (٢) الشات ما بيتبناش. لو `ValueListenableBuilder` اتوصل غلط والعدّاد وقف،
// (١) بيفشل — الـgrep على المصدر ما كان هيفشل.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget _composer(ValueNotifier<int> seconds) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ChatComposerBar(
            canWrite: true,
            recording: true,
            startingRecording: false,
            controller: TextEditingController(),
            focusNode: FocusNode(),
            focused: false,
            sideInset: 0,
            enterSends: false,
            sendingMedia: false,
            sendingText: false,
            sendingVoice: false,
            voiceUnsupported: false,
            recordingLabel: 'بنسجل 0',
            recordingSeconds: seconds,
            recordingLabelBuilder: (int s) => 'بنسجل $s',
            recordingLimitLabel: '١٠ دقايق بالكتير',
            onKeyEvent: (FocusNode n, KeyEvent e) => KeyEventResult.ignored,
            onChanged: (String _) {},
            onSend: () {},
            onStartRecording: () {},
            onCancelRecording: () {},
            onFinishRecording: () {},
            onOpenStickers: () {},
            onOpenAttachments: () {},
            onOpenCamera: () {},
          ),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('سطر «بنسجل» بيتغيّر مع العدّاد الحيّ',
      (WidgetTester tester) async {
    final ValueNotifier<int> seconds = ValueNotifier<int>(0);
    addTearDown(seconds.dispose);

    await tester.pumpWidget(_composer(seconds));
    await tester.pump();
    expect(find.text('بنسجل 0'), findsOneWidget);

    seconds.value = 3;
    await tester.pump();
    expect(find.text('بنسجل 3'), findsOneWidget,
        reason: 'السطر ما اتبناش تاني مع العدّاد');

    seconds.value = 12;
    await tester.pump();
    expect(find.text('بنسجل 12'), findsOneWidget);
  });

  testWidgets('عدّاد التسجيل في الشات ما بيعيدش بناء الشات',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final State<ChatScreen> state =
        tester.state<State<ChatScreen>>(find.byType(ChatScreen));

    ChatScreen.debugBuildCount = 0;
    for (int i = 1; i <= 3; i++) {
      // نفس جسم المؤقّت بالحرف: بيحرّك الـnotifier بس.
      // ignore: avoid_dynamic_calls
      (state as dynamic).debugTickRecSeconds();
      await tester.pump();
    }

    expect(
      ChatScreen.debugBuildCount,
      0,
      reason: 'العدّاد لسه بيعيد بناء الشات كله كل ثانية',
    );
  });

  testWidgets('السِّيم: ChatScreen بيوصل العدّاد للكومبوزر',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final State<ChatScreen> state =
        tester.state<State<ChatScreen>>(find.byType(ChatScreen));
    // ignore: avoid_dynamic_calls
    (state as dynamic).debugSetRecording(true, seconds: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // السِّيم: الكومبوزر المبني فعلاً لازم يكون شايل نفس الـnotifier اللي
    // الشات بيحرّكه. لو `recordingSeconds: _recSeconds` اتشال، ده بيبقى
    // null والتست بيفشل — مش بس «مفيش rebuild».
    final ChatComposerBar bar =
        tester.widget<ChatComposerBar>(find.byType(ChatComposerBar));
    expect(bar.recordingSeconds, isNotNull,
        reason: 'الشات مش موصّل العدّاد بالكومبوزر');

    ChatScreen.debugBuildCount = 0;
    // ignore: avoid_dynamic_calls
    (state as dynamic).debugTickRecSeconds();
    await tester.pump();

    expect(bar.recordingSeconds!.value, 1,
        reason: 'الـnotifier اللي الكومبوزر شايله مش هو اللي الشات بيحرّكه');
    expect(ChatScreen.debugBuildCount, 0,
        reason: 'ثانية تسجيل أعادت بناء الشات كله');
  });
}

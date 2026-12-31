// عيب: بعد فشل «حذف للجميع»، الضغطة المطوّلة كانت بتعيد المحاولة بدل ما
// تفتح قائمة الرسالة، فالرسالة كانت بتقفل على المستخدم. الإصلاح: القائمة
// بتفتح دايمًا، وإعادة المحاولة بقت بند جواها.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/wall_clock.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

const String _mine = 'رسالة بتاعتي هحذفها للجميع';
const String _theirs = 'رسالة جاية من عمرو';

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
  final DateTime at = DateTime(2026, 12, 31, 20, 0);
  return <ChatMessage>[
    ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: _theirs,
      createdAt: at,
    ),
    ChatMessage(
      id: 'm2',
      chatId: 'chat-1',
      seq: 2,
      senderId: 'me',
      content: _mine,
      createdAt: at.add(const Duration(minutes: 1)),
    ),
  ];
}

/// ساعة بتتحرك بأمر الاختبار: قفل فتح القائمة ٥٠٠ms بيقيس بيها، فبنعدّيها
/// بدل ما نستنى الوقت الحقيقي.
class _TestClock extends Clock {
  DateTime _now = DateTime(2026, 12, 31, 20, 0);
  void advance(Duration d) => _now = _now.add(d);
  @override
  DateTime now() => _now;
}

/// نفس الريبو الوهمي، بس «حذف للجميع» بيفشل زي الشبكة اللي وقعت.
class _FailingDeleteRepository extends FakeRepository {
  _FailingDeleteRepository()
      : super(
          me: _me,
          chats: <ChatSummary>[_chat()],
          messages: <String, List<ChatMessage>>{'chat-1': _messages()},
          serverMessages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
        );

  int deleteAttempts = 0;

  @override
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    deleteAttempts++;
    throw Exception('network down');
  }
}

Widget _app(Widget home) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: const Size(412, 900),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

/// بند في قائمة الرسالة: التلميح في الكبسولة، وإلا قايمة «⋮».
Future<void> tapMenuItem(WidgetTester tester, String label) async {
  final Finder byTooltip = find.byTooltip(label);
  if (byTooltip.evaluate().isNotEmpty) {
    await tester.tap(byTooltip.first);
    await tester.pumpAndSettle();
    return;
  }
  final Finder more = find.descendant(
    of: find.byType(MessageActionsOverlay),
    matching: find.byIcon(Icons.more_vert),
  );
  if (more.evaluate().isNotEmpty) {
    await tester.tap(more.first);
    await tester.pumpAndSettle();
  }
  final Finder item = find.text(label);
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

/// بيفتح قايمة «⋮» بتاعة الكبسولة (باقي البنود).
Future<void> openOverflow(WidgetTester tester) async {
  final Finder more = find.descendant(
    of: find.byType(MessageActionsOverlay),
    matching: find.byIcon(Icons.more_vert),
  );
  expect(more, findsWidgets, reason: 'زرار «⋮» جوه الكبسولة لازم يكون موجود');
  await tester.tap(more.first);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
  });

  Future<void> pumpChat(
    WidgetTester tester,
    FakeRepository repo,
    _TestClock clock,
  ) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(ChatScreen(repository: repo, me: _me, chat: _chat(), clock: clock)),
    );
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// فشل حذف للجميع مرة واحدة: قائمة ← «حذف للجميع» ← تأكيد.
  Future<void> failDeleteForEveryone(
    WidgetTester tester,
    _FailingDeleteRepository repo,
    _TestClock clock,
  ) async {
    await tester.longPress(find.text(_mine));
    await tester.pumpAndSettle();
    await tapMenuItem(tester, 'حذف للجميع');
    await tester.tap(find.textContaining('حذف للجميع').last);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(repo.deleteAttempts, 1, reason: 'المحاولة الأولى لازم تكون راحت للسيرفر');
    // قفل «القائمة اتفتحت لسه» ٥٠٠ms — بنعدّيه عشان الضغطة الجاية تبقى ضغطة
    // مستخدم حقيقية مش تكرار.
    clock.advance(const Duration(seconds: 10));
    // السنيك ٦ ثواني وبيغطي آخر رسالة — لازم يختفي قبل الضغطة الجاية،
    // وإلا الضغطة بتروح عليه مش على الرسالة.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  }

  testWidgets('بعد فشل «حذف للجميع»: الضغطة المطوّلة بتفتح القائمة',
      (WidgetTester tester) async {
    final _FailingDeleteRepository repo = _FailingDeleteRepository();
    final _TestClock clock = _TestClock();
    await pumpChat(tester, repo, clock);
    await failDeleteForEveryone(tester, repo, clock);

    // الضغطة التانية: القائمة لازم تفتح — ده العيب اللي اتصلح.
    await tester.longPress(find.text(_mine));
    await tester.pumpAndSettle();
    expect(find.byType(MessageActionsOverlay), findsOneWidget,
        reason: 'القائمة لازم تفتح بعد فشل الحذف، مش تعيد المحاولة لوحدها');
    expect(repo.deleteAttempts, 1,
        reason: 'الضغطة المطوّلة مش المفروض تحاول تحذف لوحدها');
  });

  testWidgets('بعد فشل «حذف للجميع»: بند «حاول تاني» أول بند في ⋮',
      (WidgetTester tester) async {
    final _FailingDeleteRepository repo = _FailingDeleteRepository();
    final _TestClock clock = _TestClock();
    await pumpChat(tester, repo, clock);
    await failDeleteForEveryone(tester, repo, clock);

    await tester.longPress(find.text(_mine));
    await tester.pumpAndSettle();
    await openOverflow(tester);
    expect(find.text('حاول تاني: حذف للجميع'), findsOneWidget);

    // والبند بينفّذ: محاولة تانية فعلية.
    await tester.tap(find.text('حاول تاني: حذف للجميع'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(repo.deleteAttempts, 2, reason: 'البند لازم يعيد المحاولة فعلًا');
  });

  testWidgets('رسالة من غير فشل: مفيش بند «حاول تاني»', (WidgetTester tester) async {
    final _FailingDeleteRepository repo = _FailingDeleteRepository();
    final _TestClock clock = _TestClock();
    await pumpChat(tester, repo, clock);
    await tester.longPress(find.text(_theirs));
    await tester.pumpAndSettle();
    await openOverflow(tester);
    expect(find.text('حاول تاني: حذف للجميع'), findsNothing);
    expect(find.text('رد على الرسالة'), findsWidgets);
  });
}

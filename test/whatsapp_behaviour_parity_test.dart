// تلات حاجات اتنقلت لسلوك واتساب نفسه:
// ١) زرار الكاميرا بيفتح الكاميرا مش شيت المرفقات.
// ٢) المحادثة المكتومة: ⋮ بيفضل ⋮، والجرس المشطوب جنب الاسم.
// ٣) الحذف بندين: «حذف للجميع» جوه النافذة، و«حذف عندي» دايمًا.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Future<FakeRepository> _open(WidgetTester tester, {ChatSummary? chat}) async {
  final c = chat ?? directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[c],
    messages: <String, List<ChatMessage>>{
      c.id: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: c.id,
          seq: 1,
          senderId: 'friend',
          content: 'أهلاً بيك',
          type: 'text',
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      ],
    },
  );
  await tester.pumpWidget(_app(repo, c));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('زرار الكاميرا بيفتح الكاميرا مش شيت الإرفاق', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('كاميرا'));
    await tester.pumpAndSettle();

    // شيت الإرفاق بيعرض «إرفاق» و«صورة من المعرض». لو الكاميرا فتحته،
    // هما الاتنين هيبقوا موجودين.
    expect(find.text('إرفاق'), findsNothing,
        reason: 'زرار الكاميرا مش المفروض يفتح شيت المرفقات');
    expect(find.text('صورة من المعرض'), findsNothing);
  });

  testWidgets('زرار المشبك بيفتح شرائح المرفقات — مفيش شيت ميت', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('مرفقات'));
    await tester.pumpAndSettle();
    // الشرائح هي اللي بتفتح، وفيها «المعرض» اللي بياخد صور وفيديو.
    expect(find.text('المعرض'), findsOneWidget);
    expect(find.text('ملفات وصوت'), findsOneWidget);
    expect(find.text('كاميرا'), findsOneWidget);
    // شيت الإرفاق القديم اتشال: بنوده مش موجودة ومحدش بيوصله.
    expect(find.text('إرفاق'), findsNothing);
    expect(find.text('التقاط صورة'), findsNothing);
    expect(find.text('فيديو من المعرض'), findsNothing);
  });

  testWidgets('محادثة مكتومة: ⋮ بيفضل ⋮ والجرس المشطوب جنب الاسم',
      (tester) async {
    final repo = await _open(tester);
    // قبل الكتم.
    expect(find.byIcon(Icons.more_vert), findsOneWidget);
    expect(find.byIcon(Icons.notifications_off_outlined), findsNothing);

    // نكتم من قائمة المحادثة نفسها.
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اكتم ٨ ساعات'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('setChatMute')), isNotEmpty);

    // بعد الكتم: زرار القائمة زي ما هو، والجرس بقى مؤشر جنب الاسم.
    expect(find.byIcon(Icons.more_vert), findsOneWidget,
        reason: '⋮ مبيتحولش لجرس — الزرار بيفضل يقول إنه بيفتح قائمة');
    expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget,
        reason: 'حالة الكتم لازم تبان كأيقونة صغيرة جنب الاسم');

    // والقائمة لسه بتفتح منه.
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء الكتم'), findsOneWidget);
  });

  testWidgets('الحذف: بندين — للجميع وعندي — وكل واحد بيروح مساره',
      (tester) async {
    final repo = await _open(tester);
    await tester.longPress(find.text('أهلاً بيك'));
    await tester.pumpAndSettle();

    expect(find.text('حذف للجميع'), findsOneWidget);
    expect(find.text('حذف عندي'), findsOneWidget);

    // «حذف عندي» بيستخدم deleteMyMessages.
    await tester.ensureVisible(find.text('حذف عندي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف عندي'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')).length, 1);
    expect(repo.calls.where((c) => c == 'deleteMessage:m1'), isEmpty);

    // «حذف للجميع» بيستخدم deleteMessage.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final repo2 = await _open(tester);
    await tester.longPress(find.text('أهلاً بيك'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('حذف للجميع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف للجميع'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(repo2.calls.where((c) => c == 'deleteMessage:m1').length, 1);
    expect(repo2.calls.where((c) => c.startsWith('deleteMyMessages')), isEmpty);
  });
}

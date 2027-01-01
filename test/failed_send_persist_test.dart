import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الرسالة اللي فشلت فشل حقيقي (صلاحيات/محادثة اتشالت) مش شبكة.
///
/// قبل كده كانت بتعيش في الذاكرة بس: المستخدم يقفل التطبيق وتختفي، ويحسب
/// إنها اتبعتت — يعني كلامه ضاع من غير ما حد يقول له. دلوقتي بتتحفظ في
/// الطابور كـfailed، وبتفضل ظاهرة بزر «حاول تاني»، وفيه طريقة يشيلها بيها.
Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NetworkStatus.instance.debugSetOnline(true);
  });

  tearDown(() {
    NetworkStatus.instance.debugSetOnline(true);
    Outbox.instance.useStoreForTest(null);
  });

  testWidgets('رسالة فشلت فشل حقيقي بتفضل ظاهرة بعد إعادة فتح الشات',
      (tester) async {
    // لازم جوه جسم الاختبار: الأقفال بتتبني في الزون، ولو اتبنت في setUp
    // العمليات بتستنى لآخر الاختبار.
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_failed_test'));
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'friend',
            content: 'إزيك',
            createdAt: DateTime(2026, 12, 20, 10, 0),
          ),
        ],
      },
    );
    repo.sendError = Exception('permission denied');

    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'كلام مهم');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    // الفقاعة ظاهرة والفشل متسجل في الطابور (مش في الذاكرة بس).
    expect(find.textContaining('كلام مهم'), findsOneWidget);
    // الحفظ في الطابور بيتم في ميكروتاسك بعد الفشل: نستناه قبل ما نسأل.
    await tester.pump(const Duration(milliseconds: 200));
    final queued = await Outbox.instance.forChat('chat-1');
    expect(queued.length, 1);
    expect(queued.single.failed, isTrue);

    // "قفل التطبيق وفتحه تاني": شاشة جديدة، نفس الطابور على الجهاز.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.textContaining('كلام مهم'), findsOneWidget);
  });

  testWidgets('الضغط المطول على الرسالة الفاشلة بيشيلها من الطابور والشاشة',
      (tester) async {
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_failed_test'));
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'friend',
            content: 'إزيك',
            createdAt: DateTime(2026, 12, 20, 10, 0),
          ),
        ],
      },
    );
    repo.sendError = Exception('permission denied');

    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'كلام فشل');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('كلام فشل'), findsOneWidget);

    // التوست بيقعد ٦ ثواني فوق الكومبوزر وبيغطي الفقاعة: نسيبه يختفي
    // الأول عشان الضغط المطول يوصل للرسالة نفسها.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلام فشل'));
    await tester.pumpAndSettle();
    expect(find.text('شيل الرسالة'), findsOneWidget);

    await tester.tap(find.text('شيل الرسالة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيل'));
    await tester.pumpAndSettle();

    expect(find.textContaining('كلام فشل'), findsNothing);
    expect(await Outbox.instance.forChat('chat-1'), isEmpty);
    // شريط «رسايل فشلت» فوق الكومبوزر بيختفي كمان.
    expect(find.byType(OutboxBar), findsNothing);
  });
}

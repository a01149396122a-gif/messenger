import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// حد السرعة (429 / 53400) مش فشل: الرسالة بتدخل الطابور وتتعاد لوحدها.
///
/// العيب اللي بيتقفل هنا: بعد ما الرسالة كانت بتتحط في الطابور، الكود كان
/// بيزوّد العدّاد بس من غير ما يشغّل مؤقت المحاولة. فلو المستخدم كان لسه
/// واقف في المحادثة ومفيش أي حاجة تانية بتحصل (شبكة بتقطع وترجع، إعادة
/// فتح)، الرسالة كانت تقعد «بتتبعت» للأبد — واللي بعت قبل الحد بثانية
/// بيحسب إنه اتبعت.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Future<void> pumpFrames(WidgetTester tester, [int frames = 30]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void resetOutbox() {
  Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_test'));
}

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

  testWidgets('رسالة اترفضت بحد سرعة بتتعاد لوحدها من غير أي تدخل',
      (tester) async {
    resetOutbox();
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    // أول محاولة بتقرأ المهلة من hint: تلات ثواني، مش الافتراضي ٦٠.
    repo.sendErrors['استنى شوية'] = const PostgrestException(
      message: 'rate limited',
      code: '53400',
      hint: 'retry_after_seconds=3',
    );

    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);

    await tester.enterText(find.byType(TextField).first, 'استنى شوية');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await pumpFrames(tester);

    // لسه ما اتبعتتش: واقفة في الطابور.
    expect(
      repo.sent.where((m) => m.content == 'استنى شوية'),
      isEmpty,
      reason: 'حد السرعة مش إرسال ناجح',
    );
    expect(find.text('استنى شوية'), findsOneWidget,
        reason: 'الفقاعة لازم تفضل ظاهرة للمستخدم');

    // المهلة ٣ ثواني حقيقية، وبعدها نحرّك مؤقت Flutter نفس المدة. لو
    // رجعنا للافتراضي ٦٠ ثانية أو للمؤقت الدوري ١٠ ثواني الاختبار هيفشل.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3200)),
    );
    await tester.pump(const Duration(milliseconds: 3200));
    await pumpFrames(tester, 40);

    expect(
      repo.sent.where((m) => m.content == 'استنى شوية').length,
      1,
      reason: 'الرسالة اللي اتأجلت بحد السرعة لازم تتعاد لوحدها',
    );
    final left = await Outbox.instance.forChat('chat-1');
    expect(left, isEmpty, reason: 'بعد ما اتبعتت مش المفروض تفضل في الطابور');
  });

  testWidgets('رفض السيرفر بيحفظ الرسالة فاشلة في الطابور', (tester) async {
    resetOutbox();
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    // رفض حقيقي (مش شبكة ومش حد سرعة): الرسالة بتتحفظ كـfailed.
    repo.sendErrors['هتفشل'] = const PostgrestException(
      message: 'permission denied',
      code: '42501',
    );

    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);

    await tester.enterText(find.byType(TextField).first, 'هتفشل');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await pumpFrames(tester, 60);

    // الرسالة تفضل ظاهرة، وتتحفظ فاشلة بدل ما تتعاد تلقائيًا أو تضيع.
    expect(find.text('هتفشل'), findsOneWidget);
    final left = await Outbox.instance.forChat('chat-1');
    expect(left, hasLength(1));
    expect(left.single.failed, isTrue);
  });
}

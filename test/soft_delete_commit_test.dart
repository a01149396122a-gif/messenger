import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

/// الحذف الناعم بيدي 6 ثواني تراجع، والنداء للسيرفر بيتبعت بعدهم.
///
/// الباج اللي الاختبار ده بيحرسه: لو المستخدم قفل المحادثة في الست ثواني،
/// المؤقت كان بيتلغي والحذف ما بيتنفذش أبدًا — الرسالة تختفي من الشاشة
/// وترجع تاني أول ما المحادثة تتفتح، يعني المستخدم شافها اتشذفت وهي موجودة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('الخروج قبل مهلة التراجع بينفذ الحذف على السيرفر',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 800);
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          message(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'me',
            content: 'رسالة رقم 1',
            // جوه نافذة «حذف للجميع» (ساعة) — الرسالة القديمة مالهاش
            // غير «حذف عندي».
            createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // قائمة الرسالة: دوسة مطولة وبعدها «حذف».
    //
    // القائمة بقت كارت بيتحرك مع نقطة الضغط (مش شيت من تحت)، فبند «حذف»
    // آخر القايمة ممكن يبقى محتاج سحب على شاشة قصيرة — بنظبّط مكانه الأول
    // زي ما المستخدم بيعمل.
    await tester.longPress(find.text('رسالة رقم 1'));
    await tester.pumpAndSettle();
    await tapMessageMenuLabel(tester, 'حذف للجميع');
    await confirmDeleteDialog(tester, choose: 'حذف للجميع');
    // مش pumpAndSettle: بيقدّم الوقت وممكن يعدّي الست ثواني.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // **مهلة التراجع اتشالت عن قصد** (chat_screen.dart:3029-3036): كانت
    // وعد في الذاكرة بس — المستخدم يقفل التطبيق في الست ثواني، المؤقّت
    // يموت، والرسالة تفضل على السيرفر ومختفية من الشات. «حذف للجميع» بقى
    // بيتنفّذ فورًا زي واتساب، ومفيش زرار تراجع.
    expect(
      repo.calls,
      contains('deleteMessage:m1'),
      reason: 'الحذف لازم يوصل للسيرفر من غير مهلة',
    );
    expect(find.text('تراجع'), findsNothing,
        reason: 'مفيش تراجع لحذف للجميع');

    // الخروج من المحادثة بعد النداء: مفيش استثناء ومفيش setState بعد الإغلاق.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(
      repo.calls,
      contains('deleteMessage:m1'),
      reason: 'الحذف ضاع لما المحادثة اتقفلت — الرسالة هترجع تاني',
    );
    // الشاشة اتقفلت: مفيش setState ولا استخدام لـcontext بعد كده، ومفيش
    // استثناء طلع من الحذف الصامت.
    expect(tester.takeException(), isNull);
  });
}

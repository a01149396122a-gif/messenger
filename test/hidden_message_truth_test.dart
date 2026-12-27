// تدقيق: الرسالة المخفية («حذف عندي») ما ترجعش، والنجاح بيتقال بعد
// ما السيرفر يأكّد بس، والضغط المطول شغّال على الفقاعة كلها مش على النص.
//
// بيتشغل بـ: flutter test test/hidden_message_truth_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

/// سيرفر بيرد على «حذف عندي» بصفر: النداء رجع من غير خطأ، بس مفيش صف
/// إخفاء اتكتب (الرسالة مش موجودة عنده، أو العضوية اتلغت).
class _ZeroDeleteRepository extends FakeRepository {
  _ZeroDeleteRepository({
    super.chats,
    super.messages,
  });

  @override
  Future<int> deleteMyMessages(List<String> messageIds) async {
    calls.add('deleteMyMessages:${messageIds.length}');
    return 0;
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // النطاق مربوط بالمستخدم الحالي: المفتاح بيتحسب من هنا.
    LocalMessageStore.currentUser = 'me';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  testWidgets('رسالة مخفية راجعة من السيرفر ما تظهرش في الشات',
      (tester) async {
    // صف `message_hides` موجود (الطقم متسجل في الكاش)، والسيرفر لسه
    // بيرجّع الرسالة (نسخة قديمة، بث، أو مسار قراءة تاني).
    SharedPreferences.setMockInitialValues(<String, Object>{
      'hidden_v1_me_chat-1': '["m1"]',
    });
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'اختفيت خلاص'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'باقية عادي'),
        ],
      },
    );

    await tester.pumpWidget(_app(repo, directChat()));
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('اختفيت خلاص'), findsNothing,
        reason: 'الرسالة المخفية رجعت للشاشة من مسار السيرفر');
    expect(find.textContaining('باقية عادي'), findsOneWidget,
        reason: 'الفلتر شال رسالة مش مخفية');
  });

  testWidgets('«حذف عندي» بيرجّع الرسالة ويقول الحقيقة لو السيرفر ما سجّلش',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = _ZeroDeleteRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'مش هتتشال'),
        ],
      },
    );

    await tester.pumpWidget(_app(repo, directChat()));
    await _settle(tester);
    await tester.pumpAndSettle();

    final Rect r = tester.getRect(find.text('مش هتتشال').first);
    await tester.longPressAt(Offset(r.left + 6, r.top + 4));
    await _settle(tester);
    await tester.pumpAndSettle();
    // بند القايمة بيفتح دايلوج التأكيد (مش بينفّذ على طول) — القرار
    // النهائي جوه الدايلوج، والتست القديم كان بيقف عند القايمة.
    await tapMessageMenuLabel(tester, 'حذف عندي');
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_for_me')));
    await _settle(tester);
    await tester.pumpAndSettle();

    // وقت التراجع: مفيش «اتشالت» لأن السيرفر لسه ما ردّش.
    expect(find.text('اتشالت من عندك'), findsNothing,
        reason: 'التطبيق قال «اتشالت» قبل ما السيرفر يرد');
    expect(find.text('بيتشال من عندك…'), findsOneWidget,
        reason: 'مفيش حالة انتظار واضحة بعد «حذف عندي»');

    await tester.pump(const Duration(seconds: 7));
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')),
        hasLength(1));
    expect(find.text('اتشالت من عندك'), findsNothing,
        reason: 'قال «اتشالت» والسيرفر رجّع صفر صف');
    expect(find.text('الحذف عندي ما تمّش — الرسالة لسه موجودة'), findsOneWidget,
        reason: 'مفيش رسالة فشل صريحة للمستخدم');
    expect(find.textContaining('مش هتتشال'), findsOneWidget,
        reason: 'الرسالة ما رجعتش للشاشة بعد فشل الحذف');
  });

  testWidgets('الضغط المطول على حشوة الفقاعة بيفتح القائمة', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'فقاعة'),
        ],
      },
    );

    await tester.pumpWidget(_app(repo, directChat()));
    await _settle(tester);
    await tester.pumpAndSettle();

    // نقطة جوه الفقاعة جنب النص: الفقاعة أعرض من النص (صف الوقت
    // والعلامات تحت النص)، والمساحة الجانبية دي كانت ميتة — اللمس كان
    // لازم يقع على النص نفسه عشان القايمة تفتح.
    final Rect text = tester.getRect(find.text('فقاعة').first);
    await tester.longPressAt(Offset(text.left - 10, text.center.dy));
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(messageMenuLabel('رد على الرسالة'), findsOneWidget,
        reason: 'الضغط المطول على الفقاعة (مش النص) ما فتحش القائمة');
  });
}

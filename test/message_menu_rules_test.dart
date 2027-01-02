// البنود اللي بتظهر في قائمة الرسالة لازم تقول الحقيقة: كل بند ظاهر لازم
// ينفّذ اللي اسمه بيقوله، ومفيش بند بيوعد بحاجة السيرفر بيرفضها.
//
// ده اللي كان بيحصل قبل الإصلاح: «تعديل» بيظهر على صورة، وعلى رسالة
// محذوفة، وعلى رسالة عمرها ساعتين — والسيرفر بيرفض التعديل بعد ١٥ دقيقة،
// و«انسخ النص» على صورة كان بيحط مسار التخزين في الحافظة.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Future<FakeRepository> _open(WidgetTester tester, ChatMessage message) async {
  final chat = directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[message],
    },
  );
  await tester.pumpWidget(_app(repo, chat));
  await pumpFrames(tester);
  await tester.pump(const Duration(milliseconds: 350));
  await pumpFrames(tester);
  return repo;
}

ChatMessage _msg({
  String senderId = 'me',
  String content = 'النص',
  String type = 'text',
  Duration age = const Duration(minutes: 2),
  DateTime? deletedAt,
}) =>
    ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: senderId,
      content: content,
      type: type,
      createdAt: DateTime.now().subtract(age),
      deletedAt: deletedAt,
      metadata: type == 'file'
          ? <String, dynamic>{
              'path': content,
              'name': 'photo-1.png',
              'mime': 'image/png',
              'size': 2048,
            }
          : null,
    );

Future<void> _openMenu(WidgetTester tester, String anchor) async {
  await tester.longPress(find.textContaining(anchor).first);
  await pumpFrames(tester);
}

/// القائمة بتتسحب جواها لو البنود أطول من الشاشة.
Future<void> _tapItem(WidgetTester tester, String label) async {
  await tapMessageMenuLabel(tester, label);
  // البند في ⋮ بيفتح دايلوج التأكيد، والاختيار اللي جواه هو اللي بينفّذ.
  await confirmDeleteDialog(tester, choose: label);
}


/// بديل `pumpAndSettle`: شاشة المحادثة فيها مؤشر بيرسم باستمرار، فمفيش
/// «استقرار» — `pumpAndSettle` بيلف لحد مهلته (١٠ دقايق) ويقع بـTimeout.
/// البمبات محدودة بعدد، فبتقيس نفس السلوك من غير ما تستنى استقرار مش هيحصل.
Future<void> pumpFrames(WidgetTester tester, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('رسالة صورة: مفيش تعديل ومفيش نسخ ومفيش مشاركة',
      (tester) async {
    await _open(
      tester,
      _msg(
        content: 'u/me/photo-1.png',
        type: 'file',
      ),
    );
    await _openMenu(tester, 'photo-1.png');

    await expectInMenu(tester, 'تعديل', present: false);
    await expectInMenu(tester, 'انسخ النص', present: false);
    await expectInMenu(tester, 'مشاركة', present: false);
    // الباقي زي ما هو.
    await expectInMenu(tester, 'رد على الرسالة');
    await expectInMenu(tester, 'تحويل');
    await expectInMenu(tester, 'احفظ الرسالة');
  });

  testWidgets('رسالة قديمة: مفيش تعديل، والحذف بقى «حذف عندي»',
      (tester) async {
    // ٣ أيام: أقدم من نافذة الحذف للجميع (٤٨ ساعة بعد patch_161).
    final repo = await _open(
      tester,
      _msg(age: const Duration(days: 3)),
    );
    await _openMenu(tester, 'النص');

    // نافذة التعديل ١٥ دقيقة والسيرفر بيرفض بعدها.
    await expectInMenu(tester, 'تعديل', present: false);
    // بعد نافذة الـ٤٨ ساعة: الحذف للجميع بيختفي، والحذف عندي بيفضل.
    await expectInMenu(tester, 'حذف للجميع', present: false);
    await expectInMenu(tester, 'حذف عندي');

    await _tapItem(tester, 'حذف عندي');
    // بعد مهلة التراجع، النداء لازم يروح للحذف عندي مش للحذف للجميع.
    await tester.pump(const Duration(seconds: 7));
    await pumpFrames(tester);
    expect(repo.calls.where((c) => c == 'deleteMessage:m1'), isEmpty,
        reason: 'الحذف للجميع بعد النافذة مش مسموح');
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')).length, 1);
  });

  testWidgets('رسالة جديدة: الحذف للجميع لسه متاح', (tester) async {
    final repo = await _open(tester, _msg());
    await _openMenu(tester, 'النص');

    // الرسالة الجديدة: البندين موجودين زي واتساب.
    await expectInMenu(tester, 'حذف للجميع');
    await expectInMenu(tester, 'حذف عندي');
    await _tapItem(tester, 'حذف للجميع');
    await tester.pump(const Duration(seconds: 7));
    await pumpFrames(tester);
    expect(repo.calls.where((c) => c == 'deleteMessage:m1').length, 1);
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')), isEmpty);
  });

  testWidgets('رسالة محذوفة: مفيش قائمة رسالة خالص', (tester) async {
    await _open(
      tester,
      _msg(
        content: ' ',
        deletedAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
    );
    await _openMenu(tester, 'تم حذف هذه الرسالة');

    // واتساب مش بيعرض منيو على رسالة محذوفة — ولا تحديد ولا رد ولا أي بند.
    await expectInMenu(tester, 'حذف للجميع', present: false);
    await expectInMenu(tester, 'حذف عندي', present: false);
    await expectInMenu(tester, 'تعديل', present: false);
    await expectInMenu(tester, 'احفظ الرسالة', present: false);
    await expectInMenu(tester, 'تحديد رسايل', present: false);
    await expectInMenu(tester, 'رد على الرسالة', present: false);
    expect(find.byType(ListTile), findsNothing,
        reason: 'مفيش قائمة أصلًا على رسالة محذوفة');
  });
}

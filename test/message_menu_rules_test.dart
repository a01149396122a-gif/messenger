// البنود اللي بتظهر في قائمة الرسالة لازم تقول الحقيقة: كل بند ظاهر لازم
// ينفّذ اللي اسمه بيقوله، ومفيش بند بيوعد بحاجة السيرفر بيرفضها.
//
// ده اللي كان بيحصل قبل الإصلاح: «تعديل» بيظهر على صورة، وعلى رسالة
// محذوفة، وعلى رسالة عمرها ساعتين — والسيرفر بيرفض التعديل بعد ١٥ دقيقة،
// و«انسخ النص» على صورة كان بيحط مسار التخزين في الحافظة.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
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

Future<FakeRepository> _open(WidgetTester tester, ChatMessage message) async {
  final chat = directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[message],
    },
  );
  await tester.pumpWidget(_app(repo, chat));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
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
  await tester.pumpAndSettle();
}

/// القائمة بتتسحب جواها لو البنود أطول من الشاشة.
Future<void> _tapItem(WidgetTester tester, String label) async {
  final Finder target = find.text(label);
  expect(target, findsOneWidget, reason: 'البند «$label» لازم يكون في القائمة');
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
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

    expect(find.text('تعديل'), findsNothing,
        reason: 'مفيش نص يتعدّل في رسالة صورة');
    expect(find.text('انسخ النص'), findsNothing,
        reason: 'النسخ كان بيحط مسار التخزين في الحافظة');
    expect(find.text('مشاركة'), findsNothing);
    // الباقي زي ما هو.
    expect(find.text('رد على الرسالة'), findsOneWidget);
    expect(find.text('تحويل'), findsOneWidget);
    expect(find.text('احفظ الرسالة'), findsOneWidget);
  });

  testWidgets('رسالة قديمة: مفيش تعديل، والحذف بقى «حذف عندي»',
      (tester) async {
    final repo = await _open(
      tester,
      _msg(age: const Duration(hours: 2)),
    );
    await _openMenu(tester, 'النص');

    expect(find.text('تعديل'), findsNothing,
        reason: 'نافذة التعديل ١٥ دقيقة والسيرفر بيرفض بعدها');
    // بعد نافذة الساعة: الحذف للجميع بيختفي، والحذف عندي بيفضل.
    expect(find.text('حذف للجميع'), findsNothing);
    expect(find.text('حذف عندي'), findsOneWidget);

    await _tapItem(tester, 'حذف عندي');
    // بعد مهلة التراجع، النداء لازم يروح للحذف عندي مش للحذف للجميع.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c == 'deleteMessage:m1'), isEmpty,
        reason: 'الحذف للجميع بعد النافذة مش مسموح');
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')).length, 1);
  });

  testWidgets('رسالة جديدة: الحذف للجميع لسه متاح', (tester) async {
    final repo = await _open(tester, _msg());
    await _openMenu(tester, 'النص');

    // الرسالة الجديدة: البندين موجودين زي واتساب.
    expect(find.text('حذف للجميع'), findsOneWidget);
    expect(find.text('حذف عندي'), findsOneWidget);
    await _tapItem(tester, 'حذف للجميع');
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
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
    await _openMenu(tester, 'رسالة محذوفة');

    // واتساب مش بيعرض منيو على رسالة محذوفة — ولا تحديد ولا رد ولا أي بند.
    expect(find.text('حذف للجميع'), findsNothing);
    expect(find.text('حذف عندي'), findsNothing);
    expect(find.text('تعديل'), findsNothing);
    expect(find.text('احفظ الرسالة'), findsNothing);
    expect(find.text('تحديد رسايل'), findsNothing);
    expect(find.text('رد على الرسالة'), findsNothing);
    expect(find.byType(ListTile), findsNothing,
        reason: 'مفيش قائمة أصلًا على رسالة محذوفة');
  });
}

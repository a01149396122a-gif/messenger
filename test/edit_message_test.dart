import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';

import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

/// تعديل رسالة: المسار الكامل اللي المستخدم بيشوفه — من الضغطة المطولة،
/// للحوار، للحفظ، وللفقاعة اللي بتتغيّر على الشاشة.
///
/// قبل كده مكانش فيه أي اختبار للمسار ده خالص: `_editMessage` في
/// `lib/features/chat/chat_screen.dart` وحوار `_EditMessageDialog` وعنصر
/// الطابور `kind: 'edit'` كلهم كانوا مكشوفين.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

/// بند في قائمة الرسالة: الكبسولة السريعة أيقونات بتلميح = اسم البند،
/// وباقي البنود في قايمة «⋮».
Future<void> tapMessageMenuItem(WidgetTester tester, String label) async {
  final Finder byTooltip = find.byTooltip(label);
  if (byTooltip.evaluate().isNotEmpty) {
    await tester.tap(byTooltip.first);
    await tester.pumpAndSettle();
    return;
  }
  // زرار «⋮» بتاع الكبسولة نفسه (فيه واحد تاني في هيدر الشات).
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

/// حقل النص جوه حوار التعديل (مش حقل الكتابة اللي تحت).
Finder dialogField() => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );

/// طابور حقيقي على تخزين SharedPreferences المزيّف — لازم يتنادى جوه
/// جسم الاختبار نفسه (الطابور بيحتفظ بـ Future في الزون اللي اتنادى فيه).
void resetOutbox() {
  Outbox.instance.useStoreForTest(OutboxPrefsStore('edit_outbox_test'));
}

FakeRepository repoWithMyMessage(String content) => FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          // الرسالة «طازة»: نافذة التعديل ١٥ دقيقة، والرسالة القديمة
          // مالهاش «تعديل» في القائمة أصلًا (زي السيرفر).
          ChatMessage(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'me',
            content: content,
            createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        ],
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    Outbox.instance.useStoreForTest(null);
  });

  testWidgets('تعديل رسالتي: الحوار بيفتح بالنص القديم والحفظ بيغيّر الفقاعة',
      (tester) async {
    final repo = repoWithMyMessage('النص القديم');
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('النص القديم'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تعديل');

    expect(find.text('تعديل الرسالة'), findsOneWidget);
    expect(
      tester.widget<TextField>(dialogField()).controller?.text,
      'النص القديم',
      reason: 'الحوار لازم يبدأ بالنص الحالي مش فاضي',
    );

    await tester.enterText(dialogField(), 'النص الجديد');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('editMessage:m1:النص الجديد'));
    expect(find.text('النص الجديد'), findsOneWidget);
    expect(find.text('النص القديم'), findsNothing);
    expect(find.text('تم تعديل'), findsOneWidget,
        reason: 'المستخدم لازم يشوف إن الرسالة اتعدلت');
  });

  testWidgets('الحفظ من غير تغيير مبيوصلش للسيرفر', (tester) async {
    final repo = repoWithMyMessage('زي ما هي');
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('زي ما هي'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تعديل');

    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('editMessage')), isEmpty);
    expect(find.text('زي ما هي'), findsOneWidget);
    expect(find.text('تم تعديل'), findsNothing);
  });

  testWidgets('مسح النص كله مش بيحذف الرسالة', (tester) async {
    final repo = repoWithMyMessage('مهم');
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('مهم'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تعديل');

    await tester.enterText(dialogField(), '   ');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('editMessage')), isEmpty,
        reason: 'رسالة فاضية مش تعديل — النص القديم بيفضل زي ما هو');
    expect(find.text('مهم'), findsOneWidget);
  });

  testWidgets('الإلغاء مبيغيّرش حاجة', (tester) async {
    final repo = repoWithMyMessage('متسيبها');
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('متسيبها'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تعديل');

    await tester.enterText(dialogField(), 'نص تاني خالص');
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('editMessage')), isEmpty);
    expect(find.text('متسيبها'), findsOneWidget);
  });

  testWidgets('رسالة الطرف التاني مفيش فيها «تعديل»', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm2', chatId: 'chat-1', seq: 1, content: 'كلامه هو'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلامه هو'));
    await tester.pumpAndSettle();

    // القائمة نفسها فتحت (الكبسولة السريعة).
    expect(find.byType(MessageActionsOverlay), findsOneWidget,
        reason: 'القائمة نفسها لازم تكون فتحت');
    // «تعديل» مش في البنود أصلًا على رسالة حد تاني — بنفتح القايمة
    // الكاملة من «⋮» ونتأكد إنه مش موجود.
    await tester.tap(find.descendant(
      of: find.byType(MessageActionsOverlay),
      matching: find.byIcon(Icons.more_vert),
    ).first);
    await tester.pumpAndSettle();
    expect(find.text('تعديل'), findsNothing,
        reason: 'مينفعش تعدّل كلام حد تاني');
  });

  testWidgets('تعديل والنت مقطوع: النص بيتغيّر ويتحفظ في الطابور',
      (tester) async {
    resetOutbox();
    final repo = repoWithMyMessage('قبل القطع');
    repo.editError = const SocketException('النت قطع');
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('قبل القطع'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تعديل');

    await tester.enterText(dialogField(), 'بعد القطع');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('editMessage:m1:بعد القطع'));
    expect(find.text('بعد القطع'), findsOneWidget,
        reason: 'التعديل بيبان على الشاشة حتى لو السيرفر ما وصلهوش');
    expect(find.textContaining('التعديل هيتحفظ ويتبعت'), findsOneWidget);

    final queued = await Outbox.instance.all();
    expect(queued.length, 1);
    expect(queued.single.kind, 'edit');
    expect(queued.single.messageId, 'm1');
    expect(queued.single.text, 'بعد القطع');
  });

  testWidgets('تعديل مرفوض من السيرفر: رسالة الخطأ بتظهر والنص مبيتغيّرش',
      (tester) async {
    final repo = repoWithMyMessage('نص سليم');
    // الرسالة اتحذفت من السيرفر وانا مش واصل: التعديل مستحيل ينجح.
    repo.editError = const PostgrestException(
      message: 'already deleted',
      code: 'P0001',
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('نص سليم'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تعديل');

    await tester.enterText(dialogField(), 'مش هيتحفظ');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('نص سليم'), findsOneWidget,
        reason: 'رفض السيرفر مش تعديل — الفقاعة تفضل بالنص القديم');
    expect(find.textContaining('الرسالة دي اتحذفت'), findsOneWidget);
  });
}

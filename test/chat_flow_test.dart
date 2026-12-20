import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// بيبني شاشة الشات الحقيقية على ريبو في الذاكرة.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // الكاش المحلي بيستخدم SharedPreferences — في الاختبار بنحط قيم فاضية
    // بدل ما البلجن يقع.
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('كتابة رسالة وإرسالها تنادي الريبو وتظهر على الشاشة', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'إزيك')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'رسالة جديدة');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('sendMessage:رسالة جديدة')), isTrue);
    expect(find.text('رسالة جديدة'), findsOneWidget);
  });

  testWidgets('الدوس المطول يفتح القائمة وفيها نسخ النص', (tester) async {
    // بنعترض قناة النظام ونسجّل اللي بيتحط في الكليبورد — أسرع وأثبت
    // من قراءة الكليبورد الحقيقي في بيئة الاختبار.
    final copied = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments;
        if (args is Map && args['text'] is String) {
          copied.add(args['text'] as String);
        }
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'انسخني')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('انسخني'));
    await tester.pumpAndSettle();

    expect(find.text('انسخ النص'), findsOneWidget);
    await tester.tap(find.text('انسخ النص'));
    await tester.pumpAndSettle();

    expect(copied, contains('انسخني'));
  });

  testWidgets('حفظ رسالة من القائمة يظهر في المحفوظات', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'احفظني')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('احفظني'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('احفظ الرسالة'));
    await tester.pumpAndSettle();

    expect(repo.starred.contains('m1'), isTrue);
  });

  testWidgets('البحث في الشات يرجّع النتيجة من الريبو', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'كلمة سر'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'حاجة تانية'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'كلمة');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('searchMessages:كلمة')), isTrue);
    // النص موجود في نتيجة البحث (وممكن يكون ظاهر كمان في الشات اللي وراها)
    expect(find.text('كلمة سر'), findsAtLeastNWidgets(1));
    expect(find.text('حاجة تانية'), findsOneWidget);
  });

  testWidgets('مسح المحادثة بينادي clear_chat وبيعلّم مقروء', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'هتتمسح')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امسح المحادثة عندي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();

    expect(repo.cleared.contains('chat-1'), isTrue);
    expect(repo.calls.any((c) => c.startsWith('markRead')), isTrue);
  });

  testWidgets('تغيير اسم المجموعة بينادي renameChat', (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': []});
    await tester.pumpWidget(chatApp(repo, groupChat()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اسم المجموعة'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'شلة تانية');
    await tester.pump();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.renamed['group-1'], 'شلة تانية');
  });

  testWidgets('الخروج من المجموعة بينادي leaveChat', (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': []});
    final chat = ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.member,
      seq: 2,
      members: groupChat().members,
    );
    await tester.pumpWidget(chatApp(repo, chat));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اخرج من المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اخرج'));
    await tester.pumpAndSettle();

    expect(repo.left.contains('group-1'), isTrue);
  });

  testWidgets('تحويل رسالة بينادي الإرسال في محادثة تانية', (tester) async {
    final repo = FakeRepository(
      chats: [directChat(), directChat(id: 'chat-2')],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'حوّلني')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('حوّلني'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حوّلها لمحادثة تانية'));
    await tester.pumpAndSettle();

    // المحادثة التانية بس اللي تظهر في القايمة (الأصلية مستبعدة)
    final target = find.widgetWithText(ListTile, 'سارة');
    expect(target, findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c == 'sendMessage:حوّلني'), isTrue);
  });
}

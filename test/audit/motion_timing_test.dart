// قياس حركة الأسطح: عدد الفريمات والزمن الفعلي لفتح قائمة الرسالة وشيت
// الإرفاق وقفلها. الأرقام من التشغيل، مش من قراءة الكود.
//
// القائمة بقت شريط أيقونات (تلميح كل أيقونة = اسم البند) + «⋮» للباقي،
// والمرفقات بقت شرائح جوه الكومبوزر مش بوتوم شيت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../message_menu_test_utils.dart';

Future<FakeRepository> _open(WidgetTester tester) async {
  final chat = directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: chat.id,
          seq: 1,
          senderId: 'friend',
          content: 'أهلاً',
          type: 'text',
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      ],
    },
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
  // سنيك-بار «مفيش نت» بيقعد فوق الكومبوزر ويغطي الشرائح — بنستناه يمشي.
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
  return repo;
}

/// بيعد الفريمات لحد ما الشجرة تهدى.
Future<int> _framesToSettle(WidgetTester tester, {int max = 200}) async {
  var frames = 0;
  while (tester.binding.hasScheduledFrame && frames < max) {
    await tester.pump(const Duration(milliseconds: 16));
    frames++;
  }
  return frames;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('زمن فتح قائمة الرسالة وشيت الإرفاق', (tester) async {
    await _open(tester);

    // ١) الضغط المطول → قائمة الرسالة.
    final gesture = await tester.startGesture(tester.getCenter(find.text('أهلاً')));
    var holdFrames = 0;
    // ضغط مستمر: ٤٠٠ms ثابتة (زي ما المستخدم بيعمل).
    while (holdFrames < 40) {
      await tester.pump(const Duration(milliseconds: 16));
      holdFrames++;
    }
    await gesture.up();
    final openFrames = await _framesToSettle(tester);
    // ignore: avoid_print
    print('MT|menu-open|frames=$openFrames|ms=${openFrames * 16}|hold=$holdFrames');
    // ignore: avoid_print
    print('MT|menu-open|pill=${find.text('❤️').evaluate().length}');
    expect(find.text('❤️'), findsWidgets, reason: 'كبسولة التفاعل مظهرتش');

    // ٢) شيت الإرفاق. «رد على الرسالة» أيقونة في الشريط — بتقفل القائمة
    // وتدخل وضع الرد، زي ما البند القديم كان بيعمل.
    await tapMessageMenuLabel(tester, 'رد على الرسالة');
    await tester.pumpAndSettle();
    final attachBefore = tester.binding.hasScheduledFrame;
    await tester.tap(find.byTooltip('مرفقات'));
    final sheetFrames = await _framesToSettle(tester);
    // ignore: avoid_print
    print('MT|sheet-open|frames=$sheetFrames|ms=${sheetFrames * 16}|pre=$attachBefore');
    // ignore: avoid_print
    print('MT|sheet-open|visible=${find.text('الصور ومقاطع الفيديو').evaluate().length}');
    expect(find.text('الصور ومقاطع الفيديو'), findsOneWidget, reason: 'شرائح المرفقات مظهرتش');

    // ٣) قفل الشيت (اختيار ملف).
    await tester.tap(find.text('مستند'));
    final closeFrames = await _framesToSettle(tester);
    // ignore: avoid_print
    print('MT|sheet-close|frames=$closeFrames|ms=${closeFrames * 16}');
    expect(find.text('الصور ومقاطع الفيديو'), findsNothing, reason: 'الشرائح فضلت مفتوحة');
    // نسيب توست المنتقي (مفيش بلاجن في التست) ينتهي قبل ما التست يقفل.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}

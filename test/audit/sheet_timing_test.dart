// الشيت: نفصل انتقال الشيت نفسه عن أي حاجة جواه بتفضل تجدول فريمات.
//
// المرفقات بقت شرائح جوه الكومبوزر (فريم ١٠٨) — المعرض / ملفات وصوت / كاميرا —
// مش بوتوم شيت. القياس بقى على ظهور الشرائح واختفاها.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

Future<void> _open(WidgetTester tester) async {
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
  // سنيك-بار «مفيش نت» بيقعد فوق الكومبوزر ويغطي الشرائح — بنستناه يمشي
  // زي ما المستخدم بيستنى.
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('انتقال الشيت مقابل اللي جواه', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('مرفقات'));
    // أول فريم بيرسم الشرائح.
    await tester.pump();
    double? lastTop;
    var settleFrame = -1;
    var stillScheduling = 0;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final sheet = find.text('الصور ومقاطع الفيديو');
      if (sheet.evaluate().isEmpty) continue;
      final top = tester.getTopLeft(sheet.first).dy;
      if (lastTop != null && (top - lastTop).abs() < 0.5 && settleFrame < 0) {
        settleFrame = i;
      }
      lastTop = top;
      if (settleFrame >= 0 && tester.binding.hasScheduledFrame) stillScheduling++;
    }
    // ignore: avoid_print
    print('SH|open|content-stable-frame=$settleFrame|ms=${settleFrame * 16}'
        '|frames-after-stable=$stillScheduling|lastTop=$lastTop');
    // ignore: avoid_print
    print('SH|after|hasScheduledFrame=${tester.binding.hasScheduledFrame}');
    expect(settleFrame, greaterThanOrEqualTo(0),
        reason: 'شرائح المرفقات مظهرتش بعد الضغط على «مرفقات»');
    expect(find.text('مستند'), findsOneWidget);
    expect(find.text('إرفاق'), findsNothing,
        reason: 'المرفقات بقت شرائح مش بوتوم شيت');
    // قفل الشيت وقياسه: اختيار «ملفات وصوت» بيقفل الشرائح.
    await tester.tap(find.text('مستند'));
    await tester.pump();
    var closeFrame = -1;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.text('الصور ومقاطع الفيديو').evaluate().isEmpty) {
        closeFrame = i;
        break;
      }
    }
    // ignore: avoid_print
    print('SH|close|gone-frame=$closeFrame|ms=${closeFrame * 16}');
    expect(closeFrame, greaterThanOrEqualTo(0),
        reason: 'الشرائح فضلت مفتوحة بعد اختيار «ملفات وصوت»');
    // نسيب توست المنتقي (مفيش بلاجن في التست) ينتهي قبل ما التست يقفل.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}

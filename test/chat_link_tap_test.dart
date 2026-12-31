import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/theme/app_theme.dart';

/// الروابط جوه الرسايل كانت نص عادي. الاختبارات دي بتثبّت الحاجتين اللي
/// ممكن التوصيل يكسرهم: إن اللينك بيفتح فعلًا، وإن الضغط المطوّل (قائمة
/// الرسالة) لسه بيوصل للفقاعة.
ChatMessage _msg(String content) => ChatMessage(
      id: 'm1',
      chatId: 'c1',
      seq: 1,
      senderId: 'sara',
      content: content,
      createdAt: DateTime(2026, 12, 30, 12, 0),
    );

Widget _bubble(
  ChatMessage message, {
  required VoidCallback onLongPress,
  required Future<void> Function(String) onOpenLink,
}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Center(
          child: GestureDetector(
            onLongPress: onLongPress,
            child: ChatTextBubble(
              message: message,
              mine: false,
              meta: const SizedBox(width: 34, height: 12),
              metaStyle: const TextStyle(fontSize: 11),
              metaWidth: (_) => 34,
              expanded: true,
              onToggleExpanded: () {},
              onOpenLink: onOpenLink,
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('الضغط على اللينك بيفتحه', (WidgetTester tester) async {
    String? opened;
    await tester.pumpWidget(_bubble(
      _msg('شوف ده https://example.com/a?b=1 وبعدين كلمني'),
      onLongPress: () {},
      onOpenLink: (String url) async => opened = url,
    ));
    await tester.pumpAndSettle();

    // النص بيتبني من أكتر من span (عادي + لينك)، فـ`find.textRange`
    // مابيلاقيش المدى. بنضغط على مكان اللينك نفسه في الرسم.
    const String url = 'https://example.com/a?b=1';
    final Finder rich = find.descendant(
      of: find.byType(ChatTextBubble),
      matching: find.byType(RichText),
    );
    final RenderParagraph para = tester.renderObject<RenderParagraph>(rich.last);
    // النص المعروض فيه فواصل صفرية العرض جوه اللينك (عشان اللف)، فمابنقارنش
    // بالـURL كامل؛ بنضغط على كلمة من جوه اللينك.
    final int at = para.text.toPlainText().indexOf('example');
    expect(at, isNonNegative, reason: 'اللينك موجود في نص الرسالة');
    final Offset caret =
        para.getOffsetForCaret(TextPosition(offset: at + 2), Rect.zero);
    await tester.tapAt(para.localToGlobal(caret) + const Offset(0, 4));
    await tester.pumpAndSettle();

    expect(opened, 'https://example.com/a?b=1');
  });

  testWidgets('الضغط المطوّل لسه بيفتح قائمة الرسالة',
      (WidgetTester tester) async {
    bool longPressed = false;
    String? opened;
    await tester.pumpWidget(_bubble(
      _msg('شوف ده https://example.com/a وبعدين كلمني'),
      onLongPress: () => longPressed = true,
      onOpenLink: (String url) async => opened = url,
    ));
    await tester.pumpAndSettle();

    await tester.longPress(find.byType(ChatTextBubble));
    await tester.pumpAndSettle();

    expect(longPressed, isTrue, reason: 'قائمة الضغط المطوّل اتكسرت');
    expect(opened, isNull, reason: 'الضغط المطوّل مش المفروض يفتح اللينك');
  });

  testWidgets('رسالة من غير لينك زي ما هي', (WidgetTester tester) async {
    await tester.pumpWidget(_bubble(
      _msg('تمام، نتقابل الساعة ٧'),
      onLongPress: () {},
      onOpenLink: (String url) async {},
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('نتقابل'), findsOneWidget);
  });
}

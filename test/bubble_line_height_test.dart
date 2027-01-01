// مراجعة بصرية ٢٩٦، البند ٣: ارتفاع سطر الرسالة.
//
// القياس: 83px على كثافة 3x = 27.7dp، ÷16 = 1.73 (الرقم الوحيد المقاس).
// المشكلة الحقيقية اللي كانت بتخلّيه يبان واسع: Flutter بيوزّع الفراغ الزايد
// فوق أول سطر وتحت آخر سطر. الحل: StrutStyle(forceStrutHeight) +
// TextHeightBehavior(applyHeightToFirstAscent/LastDescent: false).
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

const double _line = 16 * 1.73; // 27.68dp

Widget _bubble(String text) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 260,
              child: ChatTextBubble(
                message: ChatMessage(
                  id: 'm1',
                  chatId: 'c1',
                  seq: 1,
                  senderId: 'me',
                  content: text,
                  type: 'text',
                  createdAt: DateTime(2026, 12, 27, 10, 24),
                ),
                mine: true,
                meta: const Text('١٠:٢٤'),
                metaStyle: const TextStyle(fontSize: 11),
                metaWidth: (_) => 40,
                expanded: false,
                onToggleExpanded: () {},
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  test('ارتفاع سطر الرسالة = القياس 1.73', () {
    expect(ChatTypography.messageHeight, 1.73);
  });

  testWidgets('٣ سطور = ٣ × 27.68dp ومفيش فراغ زايد', (tester) async {
    // نص بثلاث سطور صريحة عشان مفيش لفّ يغيّر العدد.
    await tester.pumpWidget(_bubble('سطر أول\nسطر تاني\nسطر تالت'));
    await tester.pump();

    final Finder f = find.byWidgetPredicate(
        (Widget w) => w is Text && w.textSpan != null);
    final RenderBox box = tester.renderObject<RenderBox>(f);
    final Text text = tester.widget<Text>(f);

    // السطر ثابت: السترت مفروض على كل الرسالة.
    expect(text.strutStyle?.forceStrutHeight, isTrue,
        reason: 'من غير forceStrutHeight السطر بيقفز مع الإيموجي/اللاتيني');
    expect(text.strutStyle?.height, 1.73);
    expect(text.textHeightBehavior?.applyHeightToFirstAscent, isFalse);
    expect(text.textHeightBehavior?.applyHeightToLastDescent, isFalse);

    // ٣ سطور بالظبط: 83.04dp، وبسماحية صغيرة لحساب الـrounding.
    expect(box.size.height, closeTo(3 * _line, 1.0),
        reason: 'ارتفاع ٣ سطور ${box.size.height}dp بدل ${3 * _line}dp — '
            'فيه فراغ زايد فوق أو تحت');
    expect(box.size.height, lessThan(3 * _line + 1.0));
  });
}

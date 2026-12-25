import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/design/widgets/design_library.dart';

import 'design_harness.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:messenger/design/widgets/message_bubble.dart'
    show MessageStatus;

/// ألوان الشات بقت بتيجي من الباليت المختارة — نفس اللي `AppTheme.build`
/// بيسجّله في `ThemeExtension`، ومش من `AppChatColors.light/dark` القديمة
/// اللي كانت بتتحسب من بريست emerald ومبقى مفيش شاشة بتقرا منها.
AppChatColors chatColors() => PaletteStore.current.value.toChatColors();

void main() {
  testWidgets('الفقاعة بتاخد ألوانها وحشوتها من التوكنز', (tester) async {
    await pumpDesign(tester, const MessageBubble(text: 'أهلاً', time: '١٠:١٢'));

    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(MessageBubble),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = container.decoration! as BoxDecoration;
    final chat = chatColors();

    expect(decoration.color, chat.incomingBubble);
    expect(
      container.padding,
      const EdgeInsets.symmetric(horizontal: Space.u12, vertical: Space.u10),
    );
  });

  testWidgets('الصادرة بلون مختلف وبتتقرأ من اليمين للشمال صح', (tester) async {
    await pumpDesign(
      tester,
      const MessageBubble(text: 'رسالتي', isOutgoing: true, status: MessageStatus.read),
    );

    final decoration = tester
        .widget<Container>(
          find
              .descendant(
                of: find.byType(MessageBubble),
                matching: find.byType(Container),
              )
              .first,
        )
        .decoration! as BoxDecoration;

    expect(decoration.color, chatColors().outgoingBubble);

    // في RTL الصادرة بتبقى على الشمال (ناحية end).
    final align = tester.widget<Align>(
      find
          .descendant(of: find.byType(MessageBubble), matching: find.byType(Align))
          .first,
    );
    expect(align.alignment, AlignmentDirectional.centerEnd);
  });

  testWidgets('علامة القراءة بتترسم بالأيقونة واللون الصح', (tester) async {
    await pumpDesign(
      tester,
      const MessageBubble(text: 'تمام', isOutgoing: true, status: MessageStatus.read),
    );

    final tick = tester.widget<Icon>(
      find.descendant(
        of: find.byType(MessageBubble),
        matching: find.byIcon(Icons.done_all_rounded),
      ),
    );

    expect(tick.color, chatColors().statusRead);
    expect(tick.size, Sizes.tickIconInline);
  });

  testWidgets('العرض الأقصى 78% من السطر', (tester) async {
    await pumpDesign(
      tester,
      const Padding(
        padding: EdgeInsets.all(Space.u16),
        child: MessageBubble(text: 'نص طويل جدًا بيتكرر عشان نقيس العرض الأقصى للفقاعة'),
      ),
    );

    final bubble = tester.getSize(
      find
          .descendant(of: find.byType(MessageBubble), matching: find.byType(Container))
          .first,
    );
    expect(bubble.width, lessThanOrEqualTo(358 * Sizes.messageMaxWidthFraction));
  });

  testWidgets('المرفقات بتترسم: ملف وصوت وصورة', (tester) async {
    await pumpDesign(
      tester,
      const Column(
        children: <Widget>[
          MessageBubble(
            attachment: MessageAttachment(
              kind: MessageAttachmentKind.file,
              fileName: 'تقرير.pdf',
              fileSizeLabel: '2 MB',
            ),
          ),
          MessageBubble(
            attachment: MessageAttachment(
              kind: MessageAttachmentKind.voice,
              durationLabel: '0:12',
            ),
          ),
          MessageBubble(
            attachment: MessageAttachment(kind: MessageAttachmentKind.image),
          ),
        ],
      ),
    );

    expect(find.text('تقرير.pdf'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });

  testWidgets('الرد المقتبس بيبان باسم صاحبه ونصه', (tester) async {
    await pumpDesign(
      tester,
      const MessageBubble(
        text: 'رد',
        quote: MessageQuote(sender: 'منى', text: 'السؤال الأصلي'),
      ),
    );

    expect(find.text('منى'), findsOneWidget);
    expect(find.text('السؤال الأصلي'), findsOneWidget);
  });

  testWidgets('بتشتغل في الغامق', (tester) async {
    await pumpDesign(
      tester,
      const MessageBubble(text: 'في الوضع الغامق', time: '١٠:١٢'),
      dark: true,
    );

    final decoration = tester
        .widget<Container>(
          find
              .descendant(
                of: find.byType(MessageBubble),
                matching: find.byType(Container),
              )
              .first,
        )
        .decoration! as BoxDecoration;

    expect(decoration.color, chatColors().incomingBubble);
  });

  testWidgets('بتكبر مع تكبير الخط من غير ما تفقص', (tester) async {
    await pumpDesign(
      tester,
      const MessageBubble(
        text: 'رسالة طويلة شوية عشان نشوف التكبير',
        time: '١٠:١٢',
        status: MessageStatus.delivered,
      ),
      textScale: 1.6,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('رسالة طويلة شوية عشان نشوف التكبير'), findsOneWidget);
  });

  testWidgets('الاتجاه LTR بيلبس الذيل في الناحية الصح', (tester) async {
    await pumpDesign(
      tester,
      const MessageBubble(text: 'hi', isOutgoing: true),
      direction: TextDirection.ltr,
    );

    final align = tester.widget<Align>(
      find
          .descendant(of: find.byType(MessageBubble), matching: find.byType(Align))
          .first,
    );
    expect(align.alignment, AlignmentDirectional.centerEnd);
    expect(tester.takeException(), isNull);
  });
}

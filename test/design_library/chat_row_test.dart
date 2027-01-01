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
  testWidgets('الصف ارتفاعه ٧٢ والافاتار ٥٢', (tester) async {
    await pumpDesign(
      tester,
      ChatRow(name: 'منى', preview: 'آخر رسالة', time: '١٠:١٢', onTap: () {}),
    );

    expect(
      tester.getSize(find.byType(ChatRow)).height,
      greaterThanOrEqualTo(Space.u72),
    );
    expect(tester.getSize(find.byType(ClipOval)).width, Sizes.avatarMd);
    expect(tester.getSize(find.byType(ClipOval)).height, Sizes.avatarMd);
  });

  testWidgets('الاسم ١٦ semibold وآخر رسالة سطر واحد', (tester) async {
    await pumpDesign(
      tester,
      const ChatRow(name: 'منى عبد الرحمن', preview: 'رسالة طويلة جدًا المفروض تتقص في سطر واحد'),
    );

    final name = tester.widget<Text>(find.text('منى عبد الرحمن'));
    expect(name.style?.fontSize, 16);
    expect(name.style?.fontWeight, FontWeight.w600);

    final preview = tester.widget<Text>(find.textContaining('رسالة طويلة'));
    expect(preview.maxLines, 1);
    expect(preview.overflow, TextOverflow.ellipsis);
  });

  testWidgets('شارة غير المقروء بتظهر وبتتحول لـ٩٩+', (tester) async {
    await pumpDesign(
      tester,
      const ChatRow(name: 'أحمد', preview: 'تمام', unreadCount: 128),
    );

    expect(find.text('٩٩+'), findsOneWidget);
    expect(find.text('128'), findsNothing);
  });

  testWidgets('شارة المكتومة بلون هادي', (tester) async {
    await pumpDesign(
      tester,
      const ChatRow(name: 'أحمد', preview: 'تمام', unreadCount: 2, isMuted: true),
    );

    final badge = tester.widget<Container>(
      find.ancestor(of: find.text('٢'), matching: find.byType(Container)).first,
    );
    final decoration = badge.decoration! as BoxDecoration;
    final context = tester.element(find.byType(ChatRow));

    expect(decoration.color, context.colors.unreadBadgeMutedBg);
  });

  testWidgets('علامة القراءة بتاخد لون statusRead', (tester) async {
    await pumpDesign(
      tester,
      const ChatRow(name: 'منى', preview: 'اتبعتت', status: MessageStatus.read),
    );

    final tick = tester.widget<Icon>(find.byIcon(Icons.done_all_rounded));
    expect(tick.color, chatColors().statusRead);
  });

  testWidgets('الضغط بينده onTap، وفي الغامق بترسم', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      ChatRow(name: 'منى', preview: 'إيه الأخبار', onTap: () => taps++),
      dark: true,
    );

    await tester.tap(find.byType(ChatRow));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('بتكبر مع الخط من غير قص', (tester) async {
    await pumpDesign(
      tester,
      const ChatRow(
        name: 'منى عبد الرحمن السيد',
        preview: 'آخر رسالة طويلة عشان نشوف القص',
        time: '١٠:١٢',
        unreadCount: 5,
      ),
      textScale: 1.6,
    );

    expect(tester.takeException(), isNull);
  });
}

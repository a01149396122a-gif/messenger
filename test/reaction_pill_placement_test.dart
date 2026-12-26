import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';
import 'package:messenger/features/chat/widgets/message_context_overlay.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  testWidgets('كبسولة الريأكشن مش بتغطي الفقاعة المحددة', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // فقاعة في نص الشاشة، والصباع داس في نصّها (ده اللي كان بيخلي
    // الكبسولة تقعد فوق الفقاعة نفسها).
    const Rect bubble = Rect.fromLTWH(40, 300, 280, 60);
    const Offset press = Offset(180, 330);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MessageActionsOverlay(
          anchor: press,
          bubbleRect: bubble,
          barActions: <MessageContextAction>[
            const MessageContextAction(
                id: 'copy', label: 'نسخ', icon: Icons.copy),
          ],
          palette: const <String>['👍'],
          onAction: (_) {},
          onReact: (_) {},
          onOverflow: () {},
          onMoreEmoji: () {},
          overflowKey: GlobalKey(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final Rect pill = tester.getRect(find.text('👍'));
    // ignore: avoid_print
    print('bubble=$bubble pillEmoji=$pill');
    expect(pill.bottom < bubble.top || pill.top > bubble.bottom, isTrue,
        reason: 'الكبسولة واقعة جوه الفقاعة: $pill داخل $bubble');
  });

  testWidgets('لو مفيش مكان فوق الفقاعة الكبسولة تنزل تحتها', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // فقاعة لازقة في الهيدر — مفيش 48dp فوقها.
    const Rect bubble = Rect.fromLTWH(40, 30, 280, 60);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MessageActionsOverlay(
          anchor: const Offset(180, 60),
          bubbleRect: bubble,
          barActions: <MessageContextAction>[
            const MessageContextAction(
                id: 'copy', label: 'نسخ', icon: Icons.copy),
          ],
          palette: const <String>['👍'],
          onAction: (_) {},
          onReact: (_) {},
          onOverflow: () {},
          onMoreEmoji: () {},
          overflowKey: GlobalKey(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final Rect pill = tester.getRect(find.text('👍'));
    // ignore: avoid_print
    print('bubbleTop=$bubble pillEmoji=$pill');
    expect(pill.top > bubble.bottom, isTrue,
        reason: 'المفروض الكبسولة تنزل تحت الفقاعة: $pill مقابل $bubble');
  });
}

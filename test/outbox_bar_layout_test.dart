import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/inner_strip.dart';

/// شريط «مفيش نت / رفضها السيرفر» + «حاول تاني».
///
/// قبل تمريرة التصميم كانوا على طرفي الشاشة (المسافة بينهم ~1150px على
/// 1280) واتظبطوا كمجموعة متوسّطة. بعد توحيد الشرائط بقى كل صف **كارت
/// داخلي واحد**: الاستدارة 16، الحد 1px، شريط جانبي 3px، أفاتار 40،
/// سطر واحد، والوقت في الآخر — والزرار جوه الكارت بهدف لمس 48.
///
/// الاختبار ده بيقفل الحاجتين اللي كانوا بيكسروا قبل كده:
/// 1. الكارت متوسّط وبعرض الشاشة ناقص الهوامش (مش مفرود على الطرفين).
/// 2. السبب والزرار جوه الكارت، والزرار 48×48 على الأقل، ومفيش overflow.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: OutboxBar(
              failed: 1,
              pending: 2,
              onRetry: () {},
              onRetryPending: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final width in const <double>[1280, 412, 320]) {
    testWidgets('كارت واحد لكل صف — ${width.toInt()}', (tester) async {
      await pump(tester, width);
      expect(tester.takeException(), isNull);

      // صفّين: واحد للسيرفر وواحد للطابور.
      expect(find.byType(InnerStrip), findsNWidgets(2));

      final cards = <Rect>[
        for (var i = 0; i < 2; i++) tester.getRect(find.byType(InnerStrip).at(i)),
      ];
      for (final card in cards) {
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(width));
        // متوسّط، وبعرض الشاشة ناقص هوامش متساوية.
        expect((card.center.dx - width / 2).abs(), lessThan(1),
            reason: 'الكارت مش متوسّط (مركزه ${card.center.dx} من $width)');
        expect((width - card.width) / 2, lessThan(width / 4),
            reason: 'الكارت ضيّق أوي (${card.width} من $width)');
      }

      // السبب والزرار جوه حدود الكارت.
      final label = tester.getRect(find.text('رسالة السيرفر رفضها'));
      final button = tester.getRect(find.widgetWithText(TextButton, 'حاول تاني'));
      expect(cards.first.contains(label.center), isTrue,
          reason: 'نص السبب طالع بره الكارت');
      expect(cards.first.contains(button.center), isTrue,
          reason: 'الزرار طالع بره الكارت');
      expect(label.overlaps(button), isFalse);

      // هدف لمس 48 على الأقل.
      expect(button.height, greaterThanOrEqualTo(48));
      expect(button.width, greaterThanOrEqualTo(48));
    });
  }
}

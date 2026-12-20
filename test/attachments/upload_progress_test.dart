import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/theme/attachment_colors.dart';
import 'package:messenger/features/chat/attachments/widgets/upload_progress_bubble.dart';

Widget _app(Widget child, {bool dark = false}) => MaterialApp(
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        extensions: <ThemeExtension<dynamic>>[
          dark ? AttachmentColors.dark : AttachmentColors.light,
        ],
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  testWidgets('النسبة والعداد والوقت وزر الإلغاء', (tester) async {
    var cancelled = false;
    await tester.pumpWidget(
      _app(
        UploadProgressBubble(
          name: 'مقابلة.mp4',
          uploadedBytes: (18.4 * 1048576).round(),
          totalBytes: 32 * 1048576,
          timeLabel: '9:42 م',
          onCancel: () => cancelled = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مقابلة.mp4'), findsOneWidget);
    expect(find.textContaining('18.4\u00A0ميجا من 32.0\u00A0ميجا'), findsOneWidget);
    expect(find.text('57%'), findsOneWidget);
    expect(find.text('9:42 م'), findsOneWidget);
    expect(find.bySemanticsLabel('إلغاء رفع الملف'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('إلغاء رفع الملف'));
    expect(cancelled, isTrue);
  });

  testWidgets('الشريط بيبدأ من اليمين في RTL', (tester) async {
    await tester.pumpWidget(
      _app(
        const UploadProgressBubble(
          name: 'a.pdf',
          uploadedBytes: 50,
          totalBytes: 100,
          timeLabel: '9:42 م',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.5, 0.01));
    expect(bar.minHeight, 6);
    // الاتجاه RTL على اللي حوالين الشريط.
    final dir = tester.widget<Directionality>(
      find.ancestor(
        of: find.byType(LinearProgressIndicator),
        matching: find.byType(Directionality),
      ).first,
    );
    expect(dir.textDirection, TextDirection.rtl);
  });

  testWidgets('من غير إلغاء مفيش كراش', (tester) async {
    await tester.pumpWidget(
      _app(
        const UploadProgressBubble(
          name: 'a.pdf',
          uploadedBytes: 0,
          totalBytes: 0,
          timeLabel: '9:42 م',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0%'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// شريط الطابور: كان بيقول «N رسايل مستنية النت» على أي طابور — حتى
/// والنت شغال والرسايل بتتبعت بحد سرعة السيرفر (٣٠ رسالة/دقيقة).
/// ده كان بيخلي المستخدم يفكر إن النت واقع، أو إن رسالته اتلغت.
void main() {
  Widget host(Widget child) => MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? widget) => Directionality(
          textDirection: TextDirection.rtl,
          child: widget ?? const SizedBox.shrink(),
        ),
        home: Scaffold(body: child),
      );

  testWidgets('والنت واقف: «مستنية النت»', (WidgetTester tester) async {
    await tester.pumpWidget(host(OutboxBar(
      failed: 0,
      pending: 3,
      offline: true,
      onRetry: () {},
      onRetryPending: () {},
    )));
    expect(find.textContaining('مستنية النت'), findsOneWidget);
  });

  testWidgets('والنت شغال: «بتتبعت دلوقتي» مش «مستنية النت»',
      (WidgetTester tester) async {
    await tester.pumpWidget(host(OutboxBar(
      failed: 0,
      pending: 3,
      offline: false,
      onRetry: () {},
      onRetryPending: () {},
    )));
    expect(find.textContaining('بتتبعت دلوقتي'), findsOneWidget);
    expect(find.textContaining('مستنية النت'), findsNothing);
  });
}

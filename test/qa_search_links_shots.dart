import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';
import 'package:messenger/theme/app_theme.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 300);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: Scaffold(
      body: Align(
        alignment: AlignmentDirectional.topStart,
        child: ChatSearchFilters(
          type: 'link',
          days: null,
          senderId: null,
          senders: const <String, String>{},
          onType: (_) {},
          onDays: (_) {},
          onSender: (_) {},
          onShowAll: () {},
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shot: فلاتر البحث بالروابط', (WidgetTester tester) async {
    await _pump(tester);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/search_filters_links.png'));
  });
}

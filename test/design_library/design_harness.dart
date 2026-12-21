import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';

/// بترسم مكوّن جوه ثيم التطبيق الحقيقي، بالوضع اللي بنحدده وبـRTL
/// وبمقياس الخط اللي بنحدده — نفس الظروف اللي الشاشة بتشتغل فيها.
Future<void> pumpDesign(
  WidgetTester tester,
  Widget child, {
  bool dark = false,
  double textScale = 1,
  TextDirection direction = TextDirection.rtl,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Directionality(
        textDirection: direction,
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(body: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

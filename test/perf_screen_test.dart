import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/perf_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شاشة «أداء»: بتعرض آخر القياسات المخزّنة على الجهاز كنص.
///
/// الغرض منها إن المستخدم يقرا أرقام الفتح من غير كابل ولا logcat، فأقل
/// حاجة لازم تتأكد: القياسات المخزّنة بتظهر، والأسماء والأرقام بتوصل
/// زي ما هي، والترتيب الأحدث الأول.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('بتعرض آخر القياسات: الاسم والرقم والوقت', (WidgetTester tester) async {
    // المخزن بيضيف في الآخر (الأقدم الأول)، والشاشة بتعرض الأحدث الأول.
    final String raw = jsonEncode(<Map<String, Object>>[
      <String, Object>{
        'name': 'chat_cache_ready',
        'ms': 120,
        'at': '2026-12-25T19:00:00.000',
      },
      <String, Object>{
        'name': 'chat_first_frame',
        'ms': 812,
        'at': '2026-12-25T19:00:01.000',
      },
    ]);
    SharedPreferences.setMockInitialValues(<String, Object>{'perf_v1': raw});

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const PerfScreen(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('chat_first_frame — 812 ms — 19:00:01'), findsOneWidget);
    expect(find.text('chat_cache_ready — 120 ms — 19:00:00'), findsOneWidget);
    // الترتيب: الأحدث (812) فوق الأقدم (120).
    final double newer = tester.getTopLeft(find.textContaining('812 ms')).dy;
    final double older = tester.getTopLeft(find.textContaining('120 ms')).dy;
    expect(newer, lessThan(older), reason: 'الأحدث لازم يبقى فوق');
  });

  testWidgets('مفيش قياسات: رسالة واضحة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const PerfScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('مفيش قياسات'), findsOneWidget);
  });
}

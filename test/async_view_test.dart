// عطل: ٣٦ موضع بيعرضوا «مفيش نتايج» / «فاضي» في وقت التحميل أو بعد
// الخطأ — يعني معلومة غلط عن بيانات المستخدم. AsyncView بتخلي الحالة
// واحدة بس، بترتيب ثابت: خطأ > تحميل > فاضي > بيانات.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/design/widgets/async_view.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('الخطأ بيغلب التحميل والفاضي والبيانات', (tester) async {
    await tester.pumpWidget(_app(AsyncView(
      loading: true,
      errorMessage: 'مفيش نت — جرّب تاني لما الشبكة ترجع.',
      onRetry: () {},
      isEmpty: true,
      empty: const Text('فاضي'),
      child: const Text('بيانات'),
    )));

    expect(find.text('مفيش نت — جرّب تاني لما الشبكة ترجع.'), findsOneWidget);
    expect(find.text('فاضي'), findsNothing);
    expect(find.text('بيانات'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('جرّب تاني'), findsOneWidget);
  });

  testWidgets('التحميل بيغلب «فاضي» (مش «مفيش نتايج» وانت لسه بتدوّر)',
      (tester) async {
    await tester.pumpWidget(_app(AsyncView(
      loading: true,
      isEmpty: true,
      empty: const Text('مفيش نتايج'),
      child: const Text('بيانات'),
    )));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('مفيش نتايج'), findsNothing);
    expect(find.text('بيانات'), findsNothing);
  });

  testWidgets('الفاضي بيظهر لما التحميل يخلص والنتايج فاضية', (tester) async {
    await tester.pumpWidget(_app(AsyncView(
      loading: false,
      isEmpty: true,
      empty: const Text('مفيش نتايج'),
      child: const Text('بيانات'),
    )));

    expect(find.text('مفيش نتايج'), findsOneWidget);
    expect(find.text('بيانات'), findsNothing);
  });

  testWidgets('البيانات بتظهر لما مفيش خطأ ولا تحميل ولا فاضي', (tester) async {
    await tester.pumpWidget(_app(AsyncView(
      loading: false,
      child: const Text('بيانات'),
    )));

    expect(find.text('بيانات'), findsOneWidget);
  });

  testWidgets('من غير onRetry مفيش زرار «جرّب تاني»', (tester) async {
    await tester.pumpWidget(_app(const AsyncView(
      loading: false,
      errorMessage: 'حصل خطأ — جرّب تاني.',
      child: Text('بيانات'),
    )));

    expect(find.text('جرّب تاني'), findsNothing);
    expect(find.text('حصل خطأ — جرّب تاني.'), findsOneWidget);
  });
}

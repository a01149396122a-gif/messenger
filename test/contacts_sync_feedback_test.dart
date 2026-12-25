import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/data/contact_match_service.dart';

/// «زامن دلوقتي» لازم تنتهي بنتيجة — نجاح أو «مفيش جديد».
///
/// قبل الإصلاح: `if (!report.changed) return;` — مزامنة من غير تغيير كانت
/// بترجع ساكتة تمامًا، والمستخدم مش عارف حصل حاجة ولا لأ.
///
/// flutter test test/contacts_sync_feedback_test.dart

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('مزامنة من غير جديد بتقول «كله متزامن»',
      (WidgetTester tester) async {
    final ContactsStore store = ContactsStore();
    await store.setSyncEnabled(true);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(ContactsScreen(
      store: store,
      // دفتر الجهاز فاضي: مفيش جديد يتزامن.
      device: () async => const DeviceContactsResult(contacts: <DeviceContact>[], denied: false),
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('مزامنة دفتر الجهاز'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('زامن دلوقتي'));
    await tester.pumpAndSettle();

    expect(find.text('كله متزامن — مفيش جديد'), findsOneWidget,
        reason: 'مفيش ضغطة بتعدي من غير رد');
  });

  testWidgets('المزامنة مقفولة: الزرار بيقول السبب مش بيسكت',
      (WidgetTester tester) async {
    final ContactsStore store = ContactsStore();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(ContactsScreen(
      store: store,
      device: () async => const DeviceContactsResult(contacts: <DeviceContact>[], denied: false),
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('مزامنة دفتر الجهاز'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('زامن دلوقتي'));
    await tester.pumpAndSettle();

    expect(find.textContaining('فعّل'), findsOneWidget);
  });
}

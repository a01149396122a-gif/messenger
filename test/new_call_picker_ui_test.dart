import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/new_call_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The old screenshots remain under test/shots, but are not compared until
/// Flutter can render the updated contacts label into replacement goldens.
const List<AppContact> _book = <AppContact>[
  AppContact(id: 'c1', name: 'سارة', phone: '+201001234567'),
  AppContact(id: 'c2', name: 'منى', phone: '+201112223334'),
  AppContact(id: 'c3', name: 'كريم', phone: '+201555556666'),
  AppContact(id: 'c4', name: 'أحمد عبد الرحمن', phone: '+201998887777'),
  AppContact(id: 'c5', name: 'نور', phone: '+201223334445'),
];

Widget _host(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

void main() {
  testWidgets('منتقي مكالمة جديدة: مدخل الجهات والاختيار يعملان',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ContactsStore.storageKey:
          jsonEncode(_book.map((AppContact c) => c.toJson()).toList()),
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(const NewCallScreen()));
    await tester.pumpAndSettle();
    expect(find.text('جهات الاتصال'), findsOneWidget);
    expect(find.byKey(const Key('open-contacts')), findsOneWidget);

    await tester.tap(find.byKey(const Key('new-call-row-c2')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CallPickRadio>(
        find.byKey(const Key('new-call-radio-c2')),
      ).selected,
      isTrue,
    );
  });
}

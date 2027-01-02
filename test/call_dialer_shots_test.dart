@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_favourites_screen.dart';
import 'package:messenger/features/calls/call_ringtone_screen.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطات الشاشات الجديدة: لوحة الأرقام، المفضلة، ونغمة الرنين.
Widget _host(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Future<void> _shoot(
    WidgetTester tester, Widget child, String name) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(child));
  await tester.pumpAndSettle();
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('لوحة الأرقام', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _shoot(tester, const CallDialerScreen(), 'wa_dialer_412');
    await tester.tap(find.text('0'));
    await tester.tap(find.text('1'));
    await tester.tap(find.text('0'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/wa_dialer_typed_412.png'));
  });

  testWidgets('المفضلة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = CallFavouritesStore();
    await store.toggle(
        const FavouriteCall(peerId: 'sara', chatId: 'c1', name: 'سارة'));
    await store.toggle(
        const FavouriteCall(peerId: 'mona', chatId: 'c2', name: 'منى'));
    await _shoot(tester, CallFavouritesScreen(store: store), 'wa_favourites_412');
  });

  testWidgets('نغمة الرنين', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _shoot(tester, const CallRingtoneScreen(), 'wa_ringtone_412');
  });
}

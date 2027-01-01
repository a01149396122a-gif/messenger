import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_ringtone_screen.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _wrap(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(412, 915);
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
    home: home,
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shot: لوحة الأرقام بالمفضلة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = CallFavouritesStore();
    for (final f in <FavouriteCall>[
      const FavouriteCall(peerId: 'p1', chatId: 'c1', name: 'سارة'),
      const FavouriteCall(peerId: 'p2', chatId: 'c2', name: 'منى'),
      const FavouriteCall(peerId: 'p3', chatId: 'c3', name: 'خالد'),
    ]) {
      await store.toggle(f);
    }
    await _wrap(
      tester,
      CallDialerScreen(
        resolve: (_) async => null,
        favouritesStore: store,
        callFavourite: (_, __) async {},
        clipboard: () async => null,
      ),
    );
    await tester.tap(find.byKey(const Key('dial-key-0')));
    await tester.tap(find.byKey(const Key('dial-key-1')));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/dialer_favourites.png'));
  });

  testWidgets('shot: نغمة الرنين', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _wrap(tester, const CallRingtoneScreen());
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/call_ringtone.png'));
  });
}

// لوحة الأرقام: لصق من الحافظة، المفضلة فوق اللوحة، إضافة رقم للمفضلة،
// وربط نغمة الرنين بمسار المكالمة الحقيقي.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_ringtone_screen.dart';
import 'package:messenger/features/calls/call_sound_prefs.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

DialerTarget? _target(String number) => number.contains('111')
    ? null
    : const DialerTarget(chatId: 'chat-1', peerId: 'peer-1', name: 'سارة');

Future<({List<FavouriteCall> called, List<String> asked})> _pumpDialer(
  WidgetTester tester, {
  String? clipboard,
  List<FavouriteCall> favourites = const <FavouriteCall>[],
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final called = <FavouriteCall>[];
  final asked = <String>[];
  final store = CallFavouritesStore();
  for (final f in favourites) {
    await store.toggle(f);
  }
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: CallDialerScreen(
      resolve: (String number) async {
        asked.add(number);
        return _target(number);
      },
      favouritesStore: store,
      callFavourite: (BuildContext _, FavouriteCall f) async => called.add(f),
      clipboard: () async => clipboard,
    ),
  ));
  await tester.pumpAndSettle();
  return (called: called, asked: asked);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('K1 لوحة الأرقام بتكتب و0 المطول بيحط +',
      (WidgetTester tester) async {
    await _pumpDialer(tester);
    await tester.tap(find.byKey(const Key('dial-key-2')));
    await tester.tap(find.byKey(const Key('dial-key-0')));
    await tester.pumpAndSettle();
    expect(find.text('20'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('dial-key-0')));
    await tester.pumpAndSettle();
    expect(find.text('20+'), findsOneWidget);
  });

  testWidgets('K2 المسح بيشيل آخر رقم', (WidgetTester tester) async {
    await _pumpDialer(tester);
    await tester.tap(find.byKey(const Key('dial-key-2')));
    await tester.tap(find.byKey(const Key('dial-key-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('امسح'));
    await tester.pumpAndSettle();
    final display = tester.widget<Text>(find.byKey(const Key('dialpad-display')));
    expect(display.data, '2', reason: 'الرقم المعروض نقص واحد');
  });

  testWidgets('K3 اللصق بضغطة مطولة على الرقم',
      (WidgetTester tester) async {
    await _pumpDialer(tester, clipboard: 'اتصل بي على +20 100 123 4567');
    await tester.longPress(find.byKey(const Key('dialpad-display')));
    await tester.pumpAndSettle();
    expect(find.text('+201001234567'), findsOneWidget);
  });

  testWidgets('K4 حافظة مفيهاش رقم بتقول للمستخدم',
      (WidgetTester tester) async {
    await _pumpDialer(tester, clipboard: 'كلام من غير أرقام');
    await tester.longPress(find.byKey(const Key('dialpad-display')));
    await tester.pumpAndSettle();
    expect(find.text('مفيش رقم في الحافظة'), findsOneWidget);
  });

  testWidgets('K5 النجمة بتضيف الرقم للمفضلة', (WidgetTester tester) async {
    await _pumpDialer(tester);
    await tester.tap(find.byKey(const Key('dial-key-2')));
    await tester.tap(find.byKey(const Key('dial-key-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('أضف للمفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('اتضاف للمفضلة'), findsOneWidget);
    final store = CallFavouritesStore();
    final list = await store.load();
    expect(list.map((FavouriteCall f) => f.peerId), contains('peer-1'));
  });

  testWidgets('K6 رقم مش على التطبيق مابيتضافش', (WidgetTester tester) async {
    await _pumpDialer(tester);
    for (final key in <String>['1', '1', '1']) {
      await tester.tap(find.byKey(Key('dial-key-$key')));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('أضف للمفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش حد على رسايل بالرقم ده'), findsOneWidget);
    expect((await CallFavouritesStore().load()), isEmpty);
  });

  testWidgets('K7 المفضلة فوق اللوحة بتتصل بضغطة',
      (WidgetTester tester) async {
    final ctx = await _pumpDialer(tester, favourites: <FavouriteCall>[
      const FavouriteCall(peerId: 'peer-9', chatId: 'chat-9', name: 'منى'),
    ]);
    expect(find.byKey(const Key('dialer-favourite-peer-9')), findsOneWidget);
    await tester.tap(find.byKey(const Key('dialer-favourite-peer-9')));
    await tester.pumpAndSettle();
    expect(ctx.called.map((FavouriteCall f) => f.peerId), contains('peer-9'));
  });

  testWidgets('K8 اختيار «صامت» بيتحفظ والمسار بيقراه',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const MaterialApp(home: CallRingtoneScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('صامت'));
    await tester.pumpAndSettle();
    expect(await CallSoundPrefs().load(), CallRingtone.silent,
        reason: 'CallRinger بيقرا نفس المخزن');
  });
}

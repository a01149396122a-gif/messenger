import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/features/calls/call_sound_prefs.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لوحة الأرقام: شاشة جديدة بالكامل — أرقامها من `layout/0x7f0e1941.xml`.
Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  Future<DialerTarget?> Function(String)? resolve,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: CallDialerScreen(resolve: resolve),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('١٢ مفتاح: ٤ صفوف × ٣ أعمدة وكل مفتاح ٨٨dp',
      (WidgetTester tester) async {
    await _pump(tester);
    for (final String key in <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#']) {
      expect(find.text(key), findsOneWidget, reason: 'المفتاح $key');
    }
    final Rect one = tester.getRect(find.byKey(const Key('dial-key-1')));
    final Rect two = tester.getRect(find.byKey(const Key('dial-key-2')));
    final Rect four = tester.getRect(find.byKey(const Key('dial-key-4')));
    expect(one.height, closeTo(88, 1),
        reason: 'APK: DialpadButton ارتفاع 88dp');
    expect(one.center.dy, closeTo(two.center.dy, 1), reason: 'نفس الصف');
    expect(four.center.dy - one.center.dy, closeTo(88, 1), reason: 'صف تحت');
    // تلاتة في الصف: كل مفتاح تلت العرض.
    expect(one.width, closeTo(412 / 3, 2), reason: 'columnWeight=1');
  });

  testWidgets('الشاشة تفضل متوازنة من غير overflow على 720/812 وlandscape',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[
      Size(360, 720),
      Size(360, 812),
      Size(812, 360),
    ]) {
      await _pump(tester, size: size);
      expect(tester.takeException(), isNull,
          reason: 'overflow على ${size.width}×${size.height}');
      final Rect call = tester.getRect(find.bySemanticsLabel('اتصل'));
      expect(call.bottom, lessThanOrEqualTo(size.height),
          reason: 'زر الاتصال خرج من الشاشة على ${size.height}');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('الضغط بيضيف، والمسح بيشيل', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.pump();
    expect(find.text('12'), findsOneWidget);
    await tester.tap(find.byTooltip('امسح'));
    await tester.pump();
    expect(find.text('1'), findsWidgets);
    expect(find.text('12'), findsNothing);
  });

  testWidgets('الضغط المطول على «امسح» بيمسح الرقم كله', (WidgetTester tester) async {
    await _pump(tester);
    for (final String d in <String>['1', '2', '3', '4']) {
      await tester.tap(find.text(d));
    }
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
      '1234',
    );
    await tester.longPress(find.byTooltip('امسح'));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
      isEmpty,
      reason: 'الضغط المطول على المسح بيمسح الكل زي واتساب',
    );
  });

  testWidgets('الضغط المطول على 0 بيكتب +', (WidgetTester tester) async {
    await _pump(tester);
    await tester.longPress(find.text('0'));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
      '+',
      reason: 'الضغط المطول على 0 بيكتب + في الشاشة',
    );
  });

  testWidgets('زرار الاتصال بيسلّم الرقم للمُحلّل', (WidgetTester tester) async {
    String? asked;
    await _pump(tester, resolve: (String number) async {
      asked = number;
      return null;
    });
    await tester.tap(find.text('1'));
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('اتصل'));
    await tester.pumpAndSettle();
    // واتساب: السهم بيفتح اختيار المكالمة الأول، والاتصال بيتم من جوّه.
    await tester.tap(find.text('مكالمة صوتية'));
    await tester.pumpAndSettle();
    expect(asked, '15');
    // مفيش مطابقة: رسالة واضحة بدل ما الزرار يعمل حاجة في صمت.
    expect(find.text('مفيش حد على Kokly بالرقم ده'), findsOneWidget);
  });

  testWidgets('مخزن المفضلة بيفوّر ويشيل', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = CallFavouritesStore();
    const fav = FavouriteCall(peerId: 'sara', chatId: 'c1', name: 'سارة');
    expect(await store.load(), isEmpty);
    expect(await store.toggle(fav), isTrue);
    expect((await store.load()).single.peerId, 'sara');
    expect(await store.isFavourite('sara'), isTrue);
    expect(await store.toggle(fav), isFalse);
    expect(await store.load(), isEmpty);
  });

  testWidgets('نغمة الرنين: مدخلين والاختيار بيتحفظ', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = CallSoundPrefs();
    expect(await prefs.load(), CallRingtone.ring);
    await prefs.save(CallRingtone.silent);
    expect(await prefs.load(), CallRingtone.silent);
    await prefs.save(CallRingtone.ring);
    expect(await prefs.load(), CallRingtone.ring);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// عيوب لوحة الأرقام الستة (سكرين ٢٩ ديسمبر) — كل تست بيثبت عيب واحد
/// وبيقع لو العيب رجع.
Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: const CallDialerScreen(),
  ));
  await tester.pumpAndSettle();
}

void main() {
  // عيب ٧ + ١: صندوق الرقم كان ارتفاعه ثابت والمحتوى متغيّر → فيض وقص.
  testWidgets('مفيش فيض على ٣٢٠/٣٦٠/٤١٢ ولا مع تكبير الخط',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[
      Size(320, 640),
      Size(360, 720),
      Size(412, 915),
      Size(812, 360),
    ]) {
      for (final double scale in const <double>[1, 1.3]) {
        await _pump(tester, size: size, textScale: scale);
        expect(tester.takeException(), isNull,
            reason: 'فيض على ${size.width}×${size.height} بخط $scale');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
  });

  // عيب ١: لازم يكون فيه حقل رقم ظاهر فوق اللوحة، وجوّه الشاشة.
  testWidgets('حقل الرقم ظاهر فوق اللوحة وجوّه الشاشة',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[Size(320, 640), Size(360, 720)]) {
      await _pump(tester, size: size);
      final Rect display = tester.getRect(find.byKey(const Key('dialpad-display')));
      final Rect firstKey = tester.getRect(find.byKey(const Key('dial-key-1')));
      expect(display.height, greaterThan(0), reason: 'حقل الرقم مختفي');
      expect(display.top, greaterThanOrEqualTo(0),
          reason: 'حقل الرقم خارج الشاشة من فوق على ${size.height}');
      expect(display.bottom, lessThanOrEqualTo(firstKey.top + 1),
          reason: 'حقل الرقم مش فوق اللوحة على ${size.height}');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  // عيب ٢: مفيش دايرة ضغط دائمة على ٨ و#.
  testWidgets('مفاتيح ٨ و# من غير دايرة ضغط دائمة',
      (WidgetTester tester) async {
    await _pump(tester);
    for (final String digit in <String>['8', '#']) {
      await tester.tap(find.text(digit));
      await tester.pumpAndSettle();
      final InkWell key = tester.widget<InkWell>(
        find.ancestor(of: find.text(digit), matching: find.byType(InkWell)).first,
      );
      expect(key.overlayColor?.resolve(<WidgetState>{}), Colors.transparent,
          reason: 'المفتاح $digit بيسيب overlay مرسوم');
      expect(key.highlightColor, Colors.transparent,
          reason: 'المفتاح $digit بيسيب highlight ثابت');
    }
  });

  // عيب ٣: مفيش فراغ ميت بين آخر صف في اللوحة وزرار الاتصال.
  testWidgets('اللوحة ملزوقة في زرار الاتصال من غير فراغ ميت',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[Size(360, 720), Size(412, 915)]) {
      await _pump(tester, size: size);
      final Rect lastRow = tester.getRect(find.byKey(const Key('dial-key-0')));
      final Rect call = tester.getRect(find.bySemanticsLabel('اتصل'));
      expect(call.top - lastRow.bottom, lessThanOrEqualTo(32),
          reason: 'فراغ ${call.top - lastRow.bottom}dp قبل زرار الاتصال '
              'على ${size.height}');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  // عيب ٥: الزرار كان ثابت دايرة تليفون. واتساب: دايرة تليفون والرقم
  // فاضي، وسهم وانت بتكتب، والسهم بيفتح اختيار المكالمة قبل ما يتصل.
  testWidgets('زرار الاتصال بيتحول سهم ويفتح اختيار المكالمة',
      (WidgetTester tester) async {
    String? asked;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: CallDialerScreen(
        resolve: (String n) async {
          asked = n;
          return null;
        },
      ),
    ));
    await tester.pumpAndSettle();
    // فاضي: دايرة تليفون ومفيش سهم.
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing,
        reason: 'السهم ظاهر والرقم فاضي');
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    // فيه رقم: سهم بدل دايرة التليفون.
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget,
        reason: 'الزرار فضل دايرة تليفون بعد كتابة رقم');
    await tester.tap(find.bySemanticsLabel('اتصل'));
    await tester.pumpAndSettle();
    // السهم بيفتح الاختيار ومش بيتصل لوحده.
    expect(asked, isNull, reason: 'السهم اتصل على طول من غير اختيار');
    expect(find.text('مكالمة صوتية'), findsOneWidget,
        reason: 'مفيش اختيار مكالمة صوتية في الشيت');
    expect(find.text('مكالمة فيديو'), findsNothing,
        reason: 'زرار فيديو من غير مكالمات فيديو = زرار ميت');
    await tester.tap(find.text('مكالمة صوتية'));
    await tester.pumpAndSettle();
    expect(asked, '5', reason: 'الاختيار الصوتي ماوصلش الرقم للمُحلّل');
  });

  // عيب ٦: مفيش عنصر مقصوص على حرف الشاشة.
  testWidgets('كل مفاتيح اللوحة جوّه الشاشة من الشمال واليمين',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[Size(320, 640), Size(360, 720)]) {
      await _pump(tester, size: size);
      for (final String digit in <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#']) {
        final Rect key = tester.getRect(find.byKey(Key('dial-key-$digit')));
        expect(key.left, greaterThanOrEqualTo(-0.5),
            reason: 'المفتاح $digit مقصوص من الشمال على ${size.width}');
        expect(key.right, lessThanOrEqualTo(size.width + 0.5),
            reason: 'المفتاح $digit مقصوص من اليمين على ${size.width}');
      }
      final Rect call = tester.getRect(find.bySemanticsLabel('اتصل'));
      expect(call.right, lessThanOrEqualTo(size.width + 0.5),
          reason: 'زرار الاتصال مقصوص على ${size.width}');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}

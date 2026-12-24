import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/design/app_header.dart';

/// حارس تمركز اسم المحادثة في الهيدر.
///
/// الحالة اللي اتكسرت: شاشة المحادثة بتبعت `subtitle: ''` (نص فاضي) مش
/// `null`. الهيدر كان بيحسب `subtitle != null` = «فيه سطر حالة»، فبيحجز
/// سطر كامل تحت الاسم ويحاذي الـColumn لتحت — فالاسم طلع ٩٫٤dp فوق منتصف
/// الأفاتار (مقاس على 1080×2400). الإصلاح: الشرط على محتوى النص لا على
/// null بس. الاختبار بيقيس حبر الحروف نفسه، مش صندوق النص.

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
    'assets/fonts/cairo/Cairo-Medium.ttf',
    'assets/fonts/cairo/Cairo-SemiBold.ttf',
    'assets/fonts/cairo/Cairo-Bold.ttf',
  ]) {
    final File f = File(path);
    if (!f.existsSync()) continue;
    loader.addFont(Future<ByteData>.value(
      ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer),
    ));
  }
  await loader.load();
}

/// مدى حبر الحروف الفعلي جوه الـRenderParagraph.
Rect _glyphRect(WidgetTester tester, Finder text) {
  final RenderParagraph para =
      tester.renderObject<RenderParagraph>(find.byWidget(text.evaluate().first.widget));
  final String plain = para.text.toPlainText();
  final List<TextBox> boxes = para.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: plain.length),
  );
  final Offset origin = tester.getTopLeft(find.byWidget(text.evaluate().first.widget));
  double top = double.infinity;
  double bottom = -double.infinity;
  for (final TextBox b in boxes) {
    if (b.top < top) top = b.top;
    if (b.bottom > bottom) bottom = b.bottom;
  }
  return Rect.fromLTRB(origin.dx, origin.dy + top, origin.dx, origin.dy + bottom);
}

Future<void> _pump(WidgetTester tester, {required String? subtitle}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: Scaffold(
        body: Column(
          children: <Widget>[
            AppHeader(
              title: 'عمرو',
              subtitle: subtitle,
              onBack: () {},
              avatarWidget: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF3A4A42),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  Future<double> delta(WidgetTester tester, String? subtitle) async {
    await _pump(tester, subtitle: subtitle);
    final Rect hr = tester.getRect(find.byType(AppHeader).first);
    final Finder tf = find.descendant(
      of: find.byType(AppHeader),
      matching: find.text('عمرو'),
    );
    return _glyphRect(tester, tf.first).center.dy - hr.center.dy;
  }

  testWidgets('اسم المحادثة متمركز مع الأفاتار من غير سطر حالة', (WidgetTester tester) async {
    expect((await delta(tester, null)).abs(), lessThan(1.0));
  });

  testWidgets('سطر حالة فاضي بيتعامل كإنه مش موجود', (WidgetTester tester) async {
    expect((await delta(tester, '')).abs(), lessThan(1.0));
    expect((await delta(tester, '   ')).abs(), lessThan(1.0));
  });

  testWidgets('مع سطر حالة حقيقي الاسم فوق والسطر تحته', (WidgetTester tester) async {
    await _pump(tester, subtitle: 'متصل الآن');
    final Finder tf = find.descendant(
      of: find.byType(AppHeader),
      matching: find.text('عمرو'),
    );
    final Finder sf = find.descendant(
      of: find.byType(AppHeader),
      matching: find.text('متصل الآن'),
    );
    expect(tester.getRect(tf.first).bottom, lessThanOrEqualTo(tester.getRect(sf.first).top));
  });
}

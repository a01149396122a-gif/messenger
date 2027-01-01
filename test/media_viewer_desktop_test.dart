import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// عارض الصور على الديسكتوب: السحب بالماوس، أسهم الكيبورد، والأسهم على
/// الشاشة.
///
/// كان فيه مشكلتين: `PageView` بيسحب باللمس بس افتراضيًا (الماوس مش في
/// `dragDevices`)، والـ`InteractiveViewer` كان بيمسك السحب كله فما كانش
/// التقليب شغال حتى باللمس.

/// العارض بيعرض سبينر متحرك لحد ٢٠ ثانية زمن حقيقي (`_waiting` في
/// `media_viewer.dart`)، فـ`pumpAndSettle` مابيسكنش أبدًا. بنقدّم الزمن
/// بخطوة محدودة بدل ما نستنى سكون مش هيحصل.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer_desktop');
  });

  Future<void> pump(
    WidgetTester tester,
    int count, {
    int initial = 0,
    TextDirection direction = TextDirection.rtl,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final items = <MediaViewerItem>[
      for (var i = 0; i < count; i++)
        MediaViewerItem(path: '${dir.path}/p$i.jpg', senderName: 'سارة'),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: direction,
        child: MediaViewer(items: items, initialIndex: initial),
      ),
    ));
    await tester.pump();
  }

  /// سحب أفقي بجهاز محدد. [dx] موجب = يمين.
  Future<void> dragBy(
    WidgetTester tester,
    double dx, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
  }) async {
    final center = tester.getCenter(find.byType(PageView));
    final gesture = await tester.startGesture(center, kind: kind);
    const steps = 10;
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(Offset(dx / steps, 0));
      await tester.pump();
    }
    await gesture.up();
    await _settle(tester);
  }

  String counter(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data ?? '')
      .where((text) => text.contains('من'))
      .join('|');

  testWidgets('السحب بالماوس بيقلّب الصورة', (tester) async {
    await pump(tester, 3);
    expect(find.text('١ من ٣'), findsOneWidget);

    // RTL: المحتوى بيتحرّك مع المؤشر، فالسحب لليمين بيروح للصورة اللي بعدها.
    await dragBy(tester, 900);
    expect(counter(tester), '٢ من ٣');

    await dragBy(tester, 900);
    expect(counter(tester), '٣ من ٣');
  });

  testWidgets('السحب باللمس لسه شغال', (tester) async {
    await pump(tester, 3);
    await dragBy(tester, 900, kind: PointerDeviceKind.touch);
    expect(counter(tester), '٢ من ٣');
  });

  testWidgets('سهم الكيبورد بيقلّب (شمال = التالي في RTL)', (tester) async {
    await pump(tester, 3);
    expect(find.text('١ من ٣'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await _settle(tester);
    expect(counter(tester), '٢ من ٣');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await _settle(tester);
    expect(counter(tester), '٣ من ٣');

    // الرجوع: السهم اليمين.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _settle(tester);
    expect(counter(tester), '٢ من ٣');
  });

  testWidgets('في LTR الاتجاه بيتعكس: يمين = التالي', (tester) async {
    await pump(tester, 3, direction: TextDirection.ltr);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _settle(tester);
    expect(counter(tester), '٢ من ٣');
  });

  testWidgets('الأسهم على الشاشة بتظهر وبتنقّل', (tester) async {
    await pump(tester, 3);
    // عند أول صورة: مفيش «السابق»، وفيه «التالي».
    expect(find.byTooltip('التالي'), findsOneWidget);
    expect(find.byTooltip('السابق'), findsNothing);

    await tester.tap(find.byTooltip('التالي'));
    await _settle(tester);
    expect(counter(tester), '٢ من ٣');
    // في النص بقى فيه الاتنين.
    expect(find.byTooltip('السابق'), findsOneWidget);
    expect(find.byTooltip('التالي'), findsOneWidget);

    await tester.tap(find.byTooltip('السابق'));
    await _settle(tester);
    expect(counter(tester), '١ من ٣');
  });

  testWidgets('صورة واحدة: مفيش أسهم خالص', (tester) async {
    await pump(tester, 1);
    expect(find.byTooltip('التالي'), findsNothing);
    expect(find.byTooltip('السابق'), findsNothing);
  });

  testWidgets('التكبير بالدبل تاب لسه شغال', (tester) async {
    await pump(tester, 3);
    final viewer = find.byType(MediaViewer);
    final center = tester.getCenter(find.byType(PageView));
    // ضغطتين ورا بعض في نفس المكان = دبل تاب.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60)); // design-lint: ok
    await tester.tapAt(center);
    await _settle(tester);
    // مكبّرة: الـInteractiveViewer بقى موجود والمصفوفة أكبر من 1.
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(
      tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!
          .value
          .getMaxScaleOnAxis(),
      greaterThan(1.2),
    );
    expect(viewer, findsOneWidget);
  });
}

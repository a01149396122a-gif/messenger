import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/video_recorder_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// كاميرا الفيديو جوه التطبيق: زرار تبديل العدسة.
///
/// البلاغ (عبدالله): «الزر بتاع تبديل الكمرة مش شغال وبيختفي لما أدوس عليه».
/// هنا مفيش كاميرا حقيقية (التست مابيشغّلش بلجن)، فالتست بيثبت العقد
/// اللي في إيدنا: الزرار بيظهر لما فيه أكتر من عدسة، وبيفضل موجود بعد
/// الضغط — حتى لما الكاميرا نفسها ماتفتحش — ومفيش استثناء بيطلع للـUI.
const CameraDescription _back = CameraDescription(
  name: 'back',
  lensDirection: CameraLensDirection.back,
  sensorOrientation: 90,
);

const CameraDescription _front = CameraDescription(
  name: 'front',
  lensDirection: CameraLensDirection.front,
  sensorOrientation: 270,
);

Future<void> _pump(WidgetTester tester, List<CameraDescription> cameras) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: VideoRecorderScreen(cameras: cameras),
  ));
  // مش بنستخدم pumpAndSettle: مؤشر الانتظار بيلفّ على طول.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('عدستين: الزرار ظاهر وبيفضل ظاهر بعد الضغط', (tester) async {
    await _pump(tester, <CameraDescription>[_back, _front]);

    expect(find.byTooltip('تبديل الكاميرا'), findsOneWidget);

    await tester.tap(find.byTooltip('تبديل الكاميرا'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // الزرار لسه في مكانه، والصفحة ما وقعتش.
    expect(find.byTooltip('تبديل الكاميرا'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الضغط المتكرر مبيشيلش الزرار', (tester) async {
    await _pump(tester, <CameraDescription>[_back, _front]);

    for (var press = 0; press < 3; press++) {
      await tester.tap(find.byTooltip('تبديل الكاميرا'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byTooltip('تبديل الكاميرا'), findsOneWidget,
          reason: 'الضغطة ${press + 1} شالت الزرار');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('عدسة واحدة: مفيش زرار (زرار ميّت أسوأ من مفيش زرار)',
      (tester) async {
    await _pump(tester, <CameraDescription>[_back]);
    expect(find.byTooltip('تبديل الكاميرا'), findsNothing);
    expect(find.byTooltip('إغلاق'), findsOneWidget);
  });
}

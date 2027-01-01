import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/camera_controls.dart';
import 'package:messenger/theme/app_theme.dart';

/// أزرار معاينة الكاميرا.
///
/// البلاغ: «الزر بتاع تبديل الكاميرا مش شغال وبيختفي لما أدوس عليه».
/// التست بيثبت العقد اللي كان مكسور:
/// ١) الضغط على الزرار بينادي التبديل.
/// ٢) الزرار **بيفضل موجود** طول ما التبديل جاري.
/// ٣) بعد محاولة فاشلة الزرار لسه موجود، وبيشتغل تاني.
class _Harness extends StatefulWidget {
  const _Harness({
    super.key,
    required this.onSwitch,
    this.showSwitch = true,
    this.switchEnabled = true,
  });

  final VoidCallback onSwitch;
  final bool showSwitch;
  final bool switchEnabled;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  /// نفس اللي بيحصل في الحوار: الضغط بيدخل «بيبدّل»، وبيفضل فيها لحد ما
  /// المحاولة تخلص (نجحت أو فشلت). الزرار مش بيتشال في أي حالة.
  bool switching = false;
  int taps = 0;

  void finish() => setState(() => switching = false);

  void _press() {
    setState(() {
      switching = true;
      taps++;
    });
    widget.onSwitch();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Stack(
          children: <Widget>[
            const Positioned.fill(child: ColoredBox(color: Color(0xFF000000))),
            Positioned.fill(
              child: CameraOverlayButtons(
                showSwitch: widget.showSwitch,
                switching: switching,
                switchEnabled: widget.switchEnabled,
                onSwitch: _press,
                onClose: () {},
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const String _switchTooltip = 'تبديل الكاميرا';

Future<GlobalKey<_HarnessState>> _pump(
  WidgetTester tester, {
  bool showSwitch = true,
  bool switchEnabled = true,
}) async {
  final key = GlobalKey<_HarnessState>();
  await tester.pumpWidget(_Harness(
    key: key,
    onSwitch: () {},
    showSwitch: showSwitch,
    switchEnabled: switchEnabled,
  ));
  await tester.pumpAndSettle();
  return key;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('C1 الضغط بينادي التبديل والزرار بيفضل موجود', (
    WidgetTester tester,
  ) async {
    final key = await _pump(tester);
    expect(find.byTooltip(_switchTooltip), findsOneWidget);

    await tester.tap(find.byTooltip(_switchTooltip));
    await tester.pump();

    expect(key.currentState!.taps, 1, reason: 'الضغط وصل للتبديل');
    expect(
      find.byTooltip(_switchTooltip),
      findsOneWidget,
      reason: 'الزرار مبيختفيش لما تدوس عليه',
    );
    expect(
      find.byType(CircularProgressIndicator),
      findsOneWidget,
      reason: 'أثناء التبديل بيبان مؤشر انتظار في نفس الزرار',
    );
  });

  testWidgets('C2 الضغط التاني أثناء التبديل مابيتكررش', (
    WidgetTester tester,
  ) async {
    final key = await _pump(tester);
    await tester.tap(find.byTooltip(_switchTooltip));
    await tester.pump();
    await tester.tap(find.byTooltip(_switchTooltip), warnIfMissed: false);
    await tester.pump();
    expect(key.currentState!.taps, 1, reason: 'ضغطتين ورا بعض = تبديل واحد');
  });

  testWidgets('C3 بعد محاولة فاشلة الزرار لسه موجود وبيشتغل تاني', (
    WidgetTester tester,
  ) async {
    final key = await _pump(tester);
    await tester.tap(find.byTooltip(_switchTooltip));
    await tester.pump();
    // المحاولة خلصت بفشل: الحالة رجعت «مش بيبدّل» والزرار لسه في مكانه.
    key.currentState!.finish();
    await tester.pump();

    expect(find.byTooltip(_switchTooltip), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.byTooltip(_switchTooltip));
    await tester.pump();
    expect(key.currentState!.taps, 2, reason: 'الزرار شغال أكتر من مرة');
  });

  testWidgets('C4 جهاز بعدسة واحدة: مفيش زرار تبديل والإغلاق موجود', (
    WidgetTester tester,
  ) async {
    await _pump(tester, showSwitch: false);
    expect(find.byTooltip(_switchTooltip), findsNothing);
    expect(find.byTooltip('إغلاق'), findsOneWidget);
  });

  testWidgets('C5 أثناء التسجيل الزرار موجود بس مش بيستقبل ضغط', (
    WidgetTester tester,
  ) async {
    final key = await _pump(tester, switchEnabled: false);
    expect(find.byTooltip(_switchTooltip), findsOneWidget);
    await tester.tap(find.byTooltip(_switchTooltip), warnIfMissed: false);
    await tester.pump();
    expect(key.currentState!.taps, 0);
  });
}

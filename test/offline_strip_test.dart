import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/design/offline_strip.dart';

/// شريط «مفيش نت» (جدول ٢ صف ٤١): بيظهر لما الشبكة تقطع، وبيختفي لما ترجع.

Widget _host(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, widget) => Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('بيظهر لما الشبكة تقطع وبيختفي لما ترجع', (tester) async {
    addTearDown(() => NetworkStatus.instance.online.value = true);
    NetworkStatus.instance.online.value = true;

    await tester.pumpWidget(_host(
      const Column(
        children: <Widget>[
          OfflineStrip(),
          Expanded(child: SizedBox()),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    // مخفي: ارتفاعه صفر ومش بيتقري.
    expect(tester.getSize(find.byType(OfflineStrip)).height, 0);

    NetworkStatus.instance.online.value = false;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(OfflineStrip)).height, greaterThan(0));
    expect(find.textContaining('مفيش نت'), findsOneWidget);

    NetworkStatus.instance.online.value = true;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(OfflineStrip)).height, 0);
  });
}

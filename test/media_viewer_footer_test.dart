import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// الشريط السفلي للعارض: خلفيته في الـAPK `#80111b21` (سطح التطبيق بنص
/// شفافية) وحشوته السفلية 16dp — مش أسود ٦٥٪ و12dp.
void main() {
  const MediaViewerItem item = MediaViewerItem(path: 'chat-media/m1');

  testWidgets('خلفية الشريط السفلي = سطح التطبيق بنص شفافية + حشوة 16',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MediaViewer(
          items: <MediaViewerItem>[item],
          initialIndex: 0,
          resolveFile: (_) async => null,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final bar = tester
        .widgetList<Container>(find.byType(Container))
        .firstWhere((c) {
      final padding = c.padding;
      return padding is EdgeInsetsDirectional &&
          padding.bottom == 16 &&
          c.color != null;
    });

    expect(bar.color,
        AppTheme.dark().extension<AppColors>()!.surface.withValues(alpha: 0x80 / 255));
  });
}

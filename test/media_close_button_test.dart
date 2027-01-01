import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// 49: زر X في عارض الصور كان من غير tooltip ولا Semantics، ومقاسه أصغر
/// من 48×48.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('زر الإغلاق: 48×48 + tooltip + label', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Center(
          child: MediaViewerCloseButton(onPressed: () {}),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final size = tester.getSize(find.byType(IconButton));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));

    expect(find.byTooltip('إغلاق'), findsOneWidget);

    final semantics = tester.getSemantics(find.byType(MediaViewerCloseButton));
    expect(semantics.label, contains('إغلاق'));
    expect(semantics.hasFlag(SemanticsFlag.isButton), isTrue);
  });
}

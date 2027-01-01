// عطل ٢٥٥: شيتات الملصقات والإيموجي مش بتاخد viewInsets (الكيبورد بيغطيها)،
// لأنها مبنية على SafeArea عريانة بدل إطار الشيتات الموحّد RsBottomSheetFrame.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/rs_bottom_sheet_frame.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart'
    show showReactionEmojiPicker;
import 'package:messenger/theme/app_theme.dart';

Widget _host(void Function(BuildContext) onTap) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => onTap(context),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('منتقي الإيموجي بيفتح جوه الإطار الموحّد', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host((context) {
      showReactionEmojiPicker(context);
    }));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    expect(find.byType(RsBottomSheetFrame), findsOneWidget,
        reason: 'الشيت لازم يبقى جوه الإطار اللي بياخد viewInsets');
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('الكيبورد مفتوح: محتوى الشيت بيبعد عن الـviewInsets',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host((context) {
      showReactionEmojiPicker(context);
    }));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    final frame = find.byType(RsBottomSheetFrame);
    expect(frame, findsOneWidget);
    final Padding padding = tester.widget<Padding>(
      find.descendant(of: frame, matching: find.byType(Padding)).first,
    );
    expect(padding.padding, const EdgeInsets.only(bottom: 300),
        reason: 'الفراغ السفلي = ارتفاع الكيبورد، فالمحتوى ما يتغطاش');
  });

  test('شيت إدارة الملصقات كمان بيستخدم الإطار', () {
    final source = File('lib/features/chat/sticker_picker_sheet.dart')
        .readAsStringSync();
    expect(source.contains('RsBottomSheetFrame('), isTrue);
  });
}

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  // من غيرها `SharedPreferences` الحقيقي بيتنادى: `_chatMenuItems` بيقرا
  // مفضلات المحادثة، والقراءة بترمي في بيئة التست فالقائمة ما بتتبنيش.
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('قائمة ⋮ على ٣٢٠ بتتسحب بالماوس وآخر بند بيوصل', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (c, inner) =>
          Directionality(textDirection: TextDirection.rtl, child: inner!),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();

    final Finder last = find.text('انسخ رابط المحادثة');
    expect(last, findsOneWidget);
    final double before = tester.getRect(last).top;
    // البند الأخير لازم يبقى بره الشاشة قبل السحب — ده اللي كان بيحصل.
    expect(before, greaterThan(568 - 40));

    // سحب بالماوس (مش باللمس) على القائمة.
    final TestGesture drag = await tester.startGesture(
      const Offset(260, 400),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, -60));
    await tester.pump();
    await drag.moveBy(const Offset(0, -120));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 400));

    final double after = tester.getRect(last).top;
    // ignore: avoid_print
    print('before=$before after=$after');
    expect(after, lessThan(before - 100),
        reason: 'القائمة ما اتحركتش بالسحب: $before → $after');
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(568),
        reason: 'آخر بند لسه مقصوص: ${tester.getRect(last)}');
  });
}

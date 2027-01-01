import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// هيدر المحادثة على 320: الاسم لازم يظهر كامل مش «…We»، والأزرار
/// الثانوية تنتقل لقائمة الخيارات بدل ما تزحم العنوان.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('هيدر المحادثة على 320 ما بيقصّش الاسم', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: [directChat()]);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // العنوان مرسوم على سطر واحد من غير قص: عرضه أكبر من أي «…».
    final titleText = tester.widget<Text>(
      find.text(directChat().titleFor(repo.me.id)),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text(directChat().titleFor(repo.me.id)),
    );
    expect(titleText.overflow, TextOverflow.ellipsis);
    expect(paragraph.didExceedMaxLines, isFalse);

    // الأزرار الثانوية اختفت من الهيدر (بقت في القائمة).
    expect(find.byTooltip('دوّر في الشات'), findsNothing);
    expect(find.byTooltip('خيارات المحادثة'), findsOneWidget);
  });
}

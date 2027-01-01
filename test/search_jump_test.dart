import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// نتيجة بحث من الشيت لازم تنقل القايمة للرسالة نفسها، مش تقفل الشيت بس.
/// الرسالة المختارة بتتحط في `_bySeq` قبل التنقّل، وكان المسار السريع
/// بيعتمد على وجودها في الذاكرة بدل ما يتأكد إن الفقاعة مبنية — فالقايمة
/// كانت تفضل مكانها.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('اختيار نتيجة بحث بينقل القايمة للرسالة', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 60; i++)
            // رسالة واحدة قديمة بنص مميّز: البحث عنها بيرجّع نتيجة واحدة،
            // فالتنقّل ليها بيبان في مكان القايمة. (لو النص فيه رقم زي
            // «رسالة 5»، كلمة «5» بتطابق 50 و51 و59 كمان — نتايج كتير
            // وأحدثها قريب من آخر الشات فمكان القايمة ما بيتغيّرش.)
            message(
              id: 'm$i',
              chatId: 'chat-1',
              seq: i,
              content: i == 5 ? 'الاجتماع يوم الخميس' : 'رسالة $i',
            ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    final scrollable = tester.widget<Scrollable>(find.byType(Scrollable).first);
    final position = scrollable.controller!.position;
    expect(position.pixels, 0, reason: 'المفروض الشات يفتح على آخر رسالة');

    // على 390 البحث في قايمة ⋮ (الأيقونة المباشرة للشاشات العريضة).
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بحث في المحادثة').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(SearchMessagesSheet),
        matching: find.byType(TextField),
      ),
      'الخميس',
    );
    // الشيت بيستنى شوية قبل ما يبعت الطلب (debounce).
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('searchMessages:الخميس'));

    // نتيجة واحدة قديمة (seq 5) — القايمة لازم تسيب آخر الشات وتروح لها.
    final results = find.descendant(
      of: find.byType(SearchMessagesSheet),
      matching: find.byType(ListTile),
    );
    expect(results, findsOneWidget);
    await tester.tap(results);
    // الشيت بيقفل، والتنقّل بيستنى الفقاعة تتبني (فيه إعادة محاولة بمؤقت).
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byType(SearchMessagesSheet), findsNothing,
        reason: 'الشيت ما اتقفلش');
    expect(position.pixels, greaterThan(0),
        reason: 'القايمة فضلت عند آخر رسالة — التنقّل ماحصلش');
  });
}

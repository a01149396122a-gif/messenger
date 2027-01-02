import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';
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
    // بند القائمة عنده مفتاح ثابت (`chat_menu_search`) والنص اتغيّر من
    // «بحث في المحادثة» لـ«بحث» — بنمسك المفتاح مش الليبل.
    await tester.tap(find.byKey(const ValueKey<String>('chat_menu_search')));
    await tester.pumpAndSettle();
    // البحث بقى شريط في الهيدر (`ChatSearchBar`) مش الشيت القديم:
    // «بحث» في قائمة ⋮ بيدخل وضع البحث جوه المحادثة.
    await tester.enterText(
      find.descendant(
        of: find.byType(ChatSearchBar),
        matching: find.byType(TextField),
      ),
      'الخميس',
    );
    // الشريط بيستنى شوية قبل ما يبعت الطلب (debounce).
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('searchMessages:الخميس'));

    // النتيجة الوحيدة قديمة (seq 5). الشريط بينقّل لأول نتيجة لوحده
    // والسهمين بيمشوا بينها — المهم إن القايمة سابت آخر الشات.
    expect(find.byType(ChatSearchBar), findsOneWidget,
        reason: 'وضع البحث مفتحش');
    expect(find.byType(SearchMessagesSheet), findsNothing,
        reason: 'الشيت القديم اتفتح بدل شريط البحث');
    expect(position.pixels, greaterThan(0),
        reason: 'القايمة فضلت عند آخر رسالة — التنقّل للنتيجة ماحصلش');

    // قفل البحث بيلغي مؤقت التنقّل/الهايلايت — من غيره بيفضل معلّق بعد
    // ما الشجرة تتقفل و`!timersPending` بيفشّل التست من غير عيب منتج.
    await tester.tap(find.byTooltip('إغلاق البحث'));
    await tester.pumpAndSettle();
  });
}

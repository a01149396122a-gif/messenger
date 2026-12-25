import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// بند 53 في الشات: زر «النزول لآخر المحادثة» كان بيغطي آخر رسالة لأن
/// القايمة كان عندها بادنج سفلي ثابت (6px).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final size in const <Size>[Size(320, 640), Size(412, 800)]) {
    testWidgets('الـFAB مش بيغطي آخر رسالة — ${size.width.toInt()}',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: {
          'chat-1': <ChatMessage>[
            for (var i = 1; i <= 40; i++)
              message(
                id: 'm$i',
                chatId: 'chat-1',
                seq: i,
                content: 'رسالة رقم $i',
              ),
          ],
        },
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      ));
      await tester.pumpAndSettle();

      // نطلع فوق شوية عشان زر «النزول لآخر المحادثة» يظهر.
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();

      final fab = find.byKey(const ValueKey<String>('scroll-down-in'));
      expect(fab, findsOneWidget, reason: 'الـFAB ما ظهرش بعد السكرول');

      final fabRect = tester.getRect(fab);
      // كل نص جوّه القايمة لازم يكون برّه الـFAB (الفقاعات نفسها
      // مش ListTile، فبنقيس النصوص اللي جواها).
      // القايمة بتقص اللي بيخرج عن حدودها (Clip.hardEdge)، فاللي
      // المستخدم شايفه فعلًا هو تقاطع مستطيل النص مع مستطيل القايمة.
      final listRect = tester.getRect(find.byType(ListView).first);
      final texts = find.descendant(
        of: find.byType(ListView).first,
        matching: find.byType(Text),
      );
      expect(texts.evaluate(), isNotEmpty, reason: 'مفيش رسايل ظاهرة');
      for (final element in texts.evaluate()) {
        final rect =
            tester.getRect(find.byWidget(element.widget)).intersect(listRect);
        if (rect.width <= 0 || rect.height <= 0) continue;
        if (rect.overlaps(fabRect)) {
          fail('رسالة عند ${rect.top}..${rect.bottom} تحت الـFAB '
              '(${fabRect.top}..${fabRect.bottom})');
        }
      }
    });
  }
}

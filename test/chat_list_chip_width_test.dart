import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_lists_prefs.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// شرائح فلتر قايمة المحادثات لازم تبان كاملة على ٣٦٠dp.
///
/// القياس اللي جه من الشاشة الحقيقية على ٣٦٠dp: «الكل» ٥٩px، «غير مقروءة»
/// ٩٦px، «المفضلة» ٨٢px، و«المجموعات» ٢٣px بس. الأربعة الأولانيين
/// مقاسهم طبيعي والتالت مقطوع: كانوا في صف أفقي بيتسحب، وآخر شريحة
/// بتتقصّ عند حرف الشاشة. الشجرة (a11y) بتقول النص كامل، والصورة
/// بتقول مقطوع — فالتست بيقيس الاتنين: عرض الشريحة في الشجرة، وعرض
/// النص المطلوب فعليًا من غير أي ضغط.
///
/// الشرط: عرض كل شريحة ≥ عرض نصها، وكل شريحة جوه حدود الشاشة.
Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ChatListsPrefs.instance.reset();
  });

  // ٣٦٠dp هو العرض اللي القياس اتاخد عليه، و٤١٢dp هو عرض التليفون
  // الشائع اللي الصف المسحوب كان بيتفعّل عنده (maxWidth ≥ 280) فآخر
  // شريحة كانت تطلع بره الشاشة. الحالتين لازم يعدّوا.
  for (final double screenW in <double>[360, 412]) {
    testWidgets('كل شريحة فلتر بعرض نصها الكامل على ${screenW.toInt()}dp',
        (tester) async {
      tester.view.physicalSize = Size(screenW, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeRepository repo = FakeRepository(
        chats: <ChatSummary>[directChat(), groupChat()],
      );
      await tester.pumpWidget(_wrap(
        ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
      ));
      await tester.pumpAndSettle();

      // الشرائح الافتراضية. النص ممكن يبقى فيه عدّاد («غير مقروءة ٣»)،
      // فبنطابق بالاحتواء ونقيس النص اللي اتعرض فعلًا.
      for (final String label in <String>[
        'الكل',
        'غير مقروءة',
        'المفضلة',
        'المجموعات',
      ]) {
        final Finder textF = find.textContaining(label).first;
        expect(textF, findsOneWidget, reason: 'شريحة «$label» مش على الشاشة');

        final Finder chipF =
            find.ancestor(of: textF, matching: find.byType(ChoiceChip)).first;
        expect(chipF, findsOneWidget, reason: '«$label» مش جوه شريحة');

        final Text textWidget = tester.widget<Text>(textF);
        final String shown = textWidget.data ?? label;
        final TextPainter tp = TextPainter(
          text: TextSpan(text: shown, style: textWidget.style),
          textDirection: TextDirection.rtl,
          maxLines: 1,
        )..layout();
        final double need = tp.width;
        tp.dispose();

        final Size chipSize = tester.getSize(chipF);
        final Rect chipRect = tester.getRect(chipF);
        final double textW = tester.getSize(textF).width;

        expect(
          chipSize.width,
          greaterThanOrEqualTo(need - 0.5),
          reason: 'شريحة «$shown» عرضها ${chipSize.width} والنص محتاج $need',
        );
        expect(
          textW,
          greaterThanOrEqualTo(need - 0.5),
          reason: 'نص «$shown» اتقصّ: معروض $textW من $need',
        );
        expect(
          chipRect.right,
          lessThanOrEqualTo(screenW + 0.5),
          reason: 'شريحة «$shown» طالعة بره الشاشة: '
              'يمينها ${chipRect.right} من أصل $screenW',
        );
        expect(
          chipRect.left,
          greaterThanOrEqualTo(-0.5),
          reason: 'شريحة «$shown» طالعة شمال الشاشة: ${chipRect.left}',
        );
      }
    });
  }
}

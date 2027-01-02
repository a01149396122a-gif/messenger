import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_lists_prefs.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// شرائح فلتر قايمة المحادثات على ٣٦٠dp: **سطر واحد**، كل شريحة بعرض نصها،
/// والكل جوه الشاشة، والسهم ▾ محاذي للصف.
///
/// القياس اللي جه من الشاشة الحقيقية: «المجموعات» كانت ٢٣px بس من أصل
/// عرضها — آخر شريحة بتتقصّ عند حرف الشاشة. أول إصلاح لفّهم سطرين، وده
/// أسوأ: الشاشة الأولى بقت سطرين والسهم معلّق في الفراغ لوحده.
/// اللي واتساب بيعمله: سطر واحد، أربع شرائح كاملة، بحشو أقل.
///
/// فالتست بيسأل السؤال الصح: **كل الشرائح على نفس السطر**، مش بس «أوسع من
/// نصها».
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

  for (final double screenW in <double>[360, 412]) {
    testWidgets(
        'شرائح الفلتر سطر واحد كامل على ${screenW.toInt()}dp',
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

      final List<Rect> rects = <Rect>[];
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
        final Text textWidget = tester.widget<Text>(textF);
        final String shown = textWidget.data ?? label;
        final TextPainter tp = TextPainter(
          text: TextSpan(text: shown, style: textWidget.style),
          textDirection: TextDirection.rtl,
          maxLines: 1,
        )..layout();
        final double need = tp.width;
        tp.dispose();

        final Rect chipRect = tester.getRect(chipF);
        rects.add(chipRect);

        expect(
          chipRect.width,
          greaterThanOrEqualTo(need - 0.5),
          reason: 'شريحة «$shown» عرضها ${chipRect.width} والنص محتاج $need',
        );
        expect(
          tester.getSize(textF).width,
          greaterThanOrEqualTo(need - 0.5),
          reason: 'نص «$shown» اتقصّ',
        );
        expect(
          chipRect.right,
          lessThanOrEqualTo(screenW + 0.5),
          reason: 'شريحة «$shown» طالعة بره الشاشة (يمين ${chipRect.right})',
        );
        expect(
          chipRect.left,
          greaterThanOrEqualTo(-0.5),
          reason: 'شريحة «$shown» طالعة شمال الشاشة (${chipRect.left})',
        );
      }

      // سطر واحد: كل الشرائح بنفس أعلى الحدود (بفارق بكسل واحد للتقريب).
      final double top = rects.first.top;
      for (int i = 1; i < rects.length; i++) {
        expect(
          (rects[i].top - top).abs(),
          lessThanOrEqualTo(1.0),
          reason: 'الشرائح على أكتر من سطر: الأولى top=$top والتانية '
              'top=${rects[i].top} — واتساب سطر واحد',
        );
      }
    });
  }
}

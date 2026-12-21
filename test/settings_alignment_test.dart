import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// عنوان القسم وعنوان الصف لازم يبدأوا من نفس البكسل.
///
/// القياس على الصندوق مش كفاية: صندوق النص في RTL بيمتد على العرض المتاح
/// كله، فمقارنة الصناديق بتقول «متساوي» والحروف مزحلقة. والقياس على أول
/// حرف لوحده مش كفاية برضه: في فقرة عربية جوّه اتجاه لاتيني أول حرف
/// منطقي بيقعد في آخر السطر، فنصين بطولين مختلفين يدّوا رقمين مختلفين
/// وهما متحاذيين. فالقياس هنا على حد البداية (يمين في RTL) لكل فقرة.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  double startEdge(WidgetTester tester, String text) {
    final para = tester.renderObject<RenderParagraph>(find.text(text).first);
    final local = para.textDirection == TextDirection.rtl
        ? Offset(para.size.width, 0)
        : Offset.zero;
    return para.localToGlobal(local).dx;
  }

  for (final width in <double>[412, 320]) {
    testWidgets('عنوان القسم على نفس عمود عنوان الصف عند $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = FakeRepository();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        // الاتجاه زي التطبيق: عربي RTL. من غيره القياس بيقيس حاجة تانية.
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SettingsScreen(
            repository: repo,
            auth: AuthService(),
            me: repo.me,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      final header = startEdge(tester, 'التطبيق');
      final row = startEdge(tester, 'الحساب');
      expect(
        header,
        closeTo(row, 1),
        reason: 'عنوان القسم عند $header وعنوان الصف عند $row — '
            'الفرق ${(header - row).abs()}px',
      );
    });
  }
}

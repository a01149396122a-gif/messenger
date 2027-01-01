import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// بيدوس صف في تاب «الإعدادات» جوه معلومات المجموعة.
///
/// `ensureVisible` بتحط الصف عند الحد العلوي للـviewport بالظبط — يعني تحت
/// الشريط المثبّت — والضغطة ساعتها بتروح للشريط. التست يعدّي وهو مش داس
/// على حاجة خالص (حصل فعلًا مع صف «مغادرة المجموعة»: كان «معطّل» والتست
/// كان بيوكّد إن مفيش حوار، وهو أصلًا مش واصل للصف). بنزّق الصف لتحت
/// الشريط الأول، وبعدين ندوس.
Future<void> tapGroupSettingsRow(WidgetTester tester, String label) async {
  final Finder target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final double stripBottom = tester.getRect(find.byType(TabBar)).bottom;
  if (tester.getRect(target).top < stripBottom) {
    await tester.drag(target, const Offset(0, 140));
    await tester.pumpAndSettle();
  }
  await tester.tap(target);
  await tester.pumpAndSettle();
}

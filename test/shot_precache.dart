import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// تحميل صور الأصول اللي بتظهر في اللقطات قبل تصويرها.
///
/// [AppLogo] بيرسم `assets/brand/logo.png` بـ`Image.asset`، والتحميل
/// غير متزامن: من غير الاستدعاء ده اللقطة بتتصوّر قبل ما الصورة توصل،
/// فالجولدن بيطلع من غير اللوجو أو معاه حسب توقيت التشغيل — وده اللي
/// كان بيخلّي نفس الاختبار يعدي محليًا ويفشل على CI (وبالعكس).
Future<void> precacheShotImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/brand/logo.png'),
      tester.element(find.byType(MaterialApp)),
    );
  });
  await tester.pumpAndSettle();
}

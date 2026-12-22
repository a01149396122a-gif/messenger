import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// صورة اللوجو اللي AppLogo بيرسمها.
const String _logoAsset = 'assets/brand/logo.png';

/// المقاسات اللي اللوجو بيتعرض بيها: 26 شريط القايمة، 32 تسجيل الدخول،
/// 44 القفل، 56 الإعدادات، 64 الإقلاع.
const List<double> _logoSizes = <double>[26, 32, 44, 56, 64];

/// تحميل صور الأصول اللي بتظهر في اللقطات قبل تصويرها.
///
/// [AppLogo] بيرسم `assets/brand/logo.png` بـ`Image.asset`، والتحميل
/// غير متزامن: من غير الاستدعاء ده اللقطة بتتصوّر قبل ما الصورة توصل،
/// فالجولدن بيطلع من غير اللوجو أو معاه حسب توقيت التشغيل — وده اللي
/// كان بيخلّي نفس الاختبار يعدي محليًا ويفشل على CI (وبالعكس).
///
/// [settle] بيتقفل في اختبارات الحركة اللي بتقيس فريمات وسيطة: الانتظار
/// لحد ما الشجرة تستقر بيخلّي الحركة تخلص قبل ما نقيسها.
Future<void> precacheShotImages(
  WidgetTester tester, {
  bool settle = true,
}) async {
  final context = tester.element(find.byType(MaterialApp));
  final ratio = tester.view.devicePixelRatio;
  await tester.runAsync(() async {
    // نفس المشروع اللي الودجت بيطلبه: Image.asset مع cacheWidth بيلفّ
    // الصورة في ResizeImage، ومفتاح الكاش بيختلف عن AssetImage المجرد.
    for (final size in _logoSizes) {
      final pixels = (size * ratio).round();
      await precacheImage(
        ResizeImage.resizeIfNeeded(pixels, pixels, const AssetImage(_logoAsset)),
        context,
      );
    }
  });
  // إطار واحد على الأقل عشان الصورة تترسم، من غير ما نقدّم ساعة الاختبار.
  await tester.pump();
  if (settle) await tester.pumpAndSettle();
}

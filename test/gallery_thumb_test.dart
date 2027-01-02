// حارس بلاطة المعرض: الملصق مساره أصل مدمج، ولازم يترسم من الأصول مش من
// التخزين. العيب ده رجع قبل كده (تاب «ملصقات» بيقول «تعذّر التحميل»
// وإعادة المحاولة بتفشل لنفس السبب)، فمحتاج تست صغير يمنعه.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/gallery_thumb.dart';
import 'package:messenger/theme/app_theme.dart';

Future<void> _pump(WidgetTester tester, String? path) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 120,
          height: 120,
          child: GalleryThumb(path: path),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('مسار أصل مدمج (ملصق): بيترسم من الأصول مش من التخزين',
      (WidgetTester tester) async {
    await _pump(tester, 'assets/stickers/sample.webp');

    expect(find.byType(CachedMediaImage), findsNothing,
        reason: 'الملصق مش ملف على التخزين — CachedMediaImage بتفشل معاه دايمًا');

    final Image image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isNot(isA<NetworkImage>()));
    expect(image.image, isNot(isA<FileImage>()));
  });

  testWidgets('مسار شبكة/تخزين: بيمشي على CachedMediaImage',
      (WidgetTester tester) async {
    await _pump(tester, 'chat-1/photo.jpg');

    expect(find.byType(CachedMediaImage), findsOneWidget);
    expect(find.byType(Image), findsNothing,
        reason: 'مسار مش أصل ماينفعش يترسم بـImage من الأصول');
  });

  testWidgets('مفيش مسار: أيقونة بدل بلاطة فاضية',
      (WidgetTester tester) async {
    await _pump(tester, null);

    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    expect(find.byType(CachedMediaImage), findsNothing);
  });
}

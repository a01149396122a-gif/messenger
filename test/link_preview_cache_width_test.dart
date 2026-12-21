import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/models/privacy_settings.dart' show MediaNetwork;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/link_preview_service.dart';
import 'package:messenger/features/chat/link_preview_card.dart';

LinkPreviewService _serviceWithImage() => LinkPreviewService(
      loader: (String url) async => LinkPreview(
        url: url,
        title: 'عنوان تجريبي',
        siteName: 'example.com',
        image: 'https://example.com/cover.png',
      ),
    );

void main() {
  test('عرض فك الترميز بيتحسب من عرض الكارت × كثافة الشاشة', () {
    expect(previewThumbDecodeWidth(320, 1), 320);
    expect(previewThumbDecodeWidth(320, 2), 640);
    expect(previewThumbDecodeWidth(320, 3), 960);
  });

  test('فيه سقف وأرضية عشان الشاشات الشاذة', () {
    // شاشة ضيقة جدًا أو كثافة عالية جدًا: مفيش فك أكبر من ١٠٨٠.
    expect(previewThumbDecodeWidth(2000, 3), 1080);
    // عرض صغير جدًا: أرضية ٢٤٠ بكسل عشان الصورة ماتبقاش مشوّشة.
    expect(previewThumbDecodeWidth(40, 1), 240);
  });

  testWidgets('صورة كارت اللينك بتتفك بعرض الكارت مش بأبعادها الأصلية',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AutoDownloadSettings.instance.resetForTest();
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, MediaNetwork.values.toSet());
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: MessageLinkPreview(
                text: 'شوف https://example.com/page',
                service: _serviceWithImage(),
              ),
            ),
          ),
        ),
      ),
    );
    // بلوكات الشبكة بتفشل في التست، بس الـwidget نفسه بيتعمل بالـcacheWidth.
    await tester.pumpAndSettle();

    final Finder imageFinder = find.byType(Image);
    expect(imageFinder, findsWidgets);
    final Image image = tester.widget<Image>(imageFinder.first);
    // cacheWidth بيتحوّل لـResizeImage جوه الـprovider.
    expect(image.image, isA<ResizeImage>());
    final ResizeImage resized = image.image as ResizeImage;
    expect(resized.width, isNotNull);
    // العرض المفكوك محدود بحجم الكارت، ومش بأبعاد الصورة الأصلية (١٢٠٠+).
    expect(resized.width, greaterThanOrEqualTo(240));
    expect(resized.width, lessThanOrEqualTo(1080));
    expect(resized.width, lessThan(1200));
  });
}

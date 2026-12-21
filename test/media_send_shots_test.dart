import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/chat/media_send_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطات شيت «قبل الإرسال» في الوضعين على مقاس تليفون ٣٩٠×٨٤٤.
///
/// بيتشغل بـ: flutter test test/media_send_shots_test.dart --update-goldens
Future<void> _loadAppFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final iconFile = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  // خط عربي من الجهاز عشان النص يبان في اللقطة بدل مربعات فاضية. لو
  // مش موجود (CI) بنكمّل بخط الاختبار الافتراضي.
  for (final path in <String>[
    '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf',
    '/usr/share/fonts/truetype/noto/NotoSansArabic-Medium.ttf',
    '/usr/share/fonts/truetype/noto/NotoSansArabic-SemiBold.ttf',
  ]) {
    final f = File(path);
    if (!f.existsSync()) continue;
    final loader = FontLoader('Noto Sans Arabic')
      ..addFont(Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
    await loader.load();
  }
  if (iconFile.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(
        ByteData.view(iconFile.readAsBytesSync().buffer),
      ));
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required bool dark,
    required MediaSendProgress state,
    required MediaSendKind kind,
  }) async {
    ThemeModeService.instance.mode.value = dark ? ThemeMode.dark : ThemeMode.light;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // شاشة فاضية الأول: من غيرها الـNavigator بيفضل شايل الشيت القديم
    // والضغطة الجديدة بتروح عليه.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final progress = ValueNotifier<MediaSendProgress>(state);
    addTearDown(progress.dispose);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: (dark ? AppTheme.dark() : AppTheme.light()).copyWith(
        textTheme: (dark ? AppTheme.dark() : AppTheme.light())
            .textTheme
            .apply(fontFamily: 'Noto Sans Arabic'),
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showMediaSendSheet(
                context: context,
                kind: kind,
                progress: progress,
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/media_send_${name}_${dark ? 'dark' : 'light'}.png'),
    );
  }

  testWidgets('شيت الصورة', (tester) async {
    for (final dark in <bool>[true, false]) {
      await shoot(
        tester,
        'image',
        dark: dark,
        kind: MediaSendKind.image,
        state: const MediaSendProgress(
          originalBytes: 4823449,
          compressedBytes: 287744,
        ),
      );
    }
  });

  testWidgets('شيت الفيديو وهو بيضغط', (tester) async {
    for (final dark in <bool>[true, false]) {
      await shoot(
        tester,
        'video',
        dark: dark,
        kind: MediaSendKind.video,
        state: const MediaSendProgress(
          originalBytes: 62 * 1024 * 1024,
          busy: true,
          progress: 0.42,
        ),
      );
    }
  });
}

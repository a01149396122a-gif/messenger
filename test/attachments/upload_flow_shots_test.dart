import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/theme/attachment_colors.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/attachments/widgets/upload_progress_bubble.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطات: فقاعة الرفع والشيت بعد ما صغر.
/// flutter test test/attachments/upload_flow_shots_test.dart --update-goldens

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('/tmp/fonts/NotoSansArabic.ttf').existsSync();

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final file = File('$_sdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  // العربي كمان في عيلة Roboto: أي نص واخد ستايل من الثيم من غير عيلة
  // صريحة (زي أزرار TextButton) بيقع على Roboto، ومن غير كده بيطلع
  // مربعات في اللقطات.
  final arabicForRoboto = File('/tmp/fonts/NotoSansArabic.ttf');
  if (arabicForRoboto.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.view(arabicForRoboto.readAsBytesSync().buffer),
      ),
    );
  }
  await roboto.load();
  final notoFile = File('/tmp/fonts/NotoSansArabic.ttf');
  if (notoFile.existsSync()) {
    final noto = FontLoader('Noto Sans Arabic');
    noto.addFont(
      Future<ByteData>.value(ByteData.view(notoFile.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

List<StickerPack> _packs(int count) => <StickerPack>[
      StickerPack(
        id: 'p1',
        name: 'باكتي',
        stickers: <StickerItem>[
          for (var i = 0; i < count; i++)
            StickerItem(id: 's$i', path: 'chat/stickers/$i.webp'),
        ],
      ),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    required bool dark,
    Size size = const Size(390, 844),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final base = dark ? AppTheme.dark() : AppTheme.light();
    final theme = base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
      // ستايل الأزرار مجمّد من الثيم بلا عيلة خط، وفي الاختبار الخط
      // الافتراضي بيرسم مربعات — بنثبّت العيلة هنا للقطات بس.
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll<TextStyle?>(
            base.textTheme.labelLarge?.copyWith(
              fontFamily: 'Noto Sans Arabic',
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              backgroundColor: AttachmentColors.of(context).surfaceDialog,
              body: child,
            ),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // شبكة الملصقات بتحمّل صور من الشبكة، فـpumpAndSettle ما بيخلصش.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> shoot(WidgetTester tester, String name) =>
      expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));

  testWidgets('فقاعة الرفع في محادثة — نهاري', skip: !_fontsReady,
      (tester) async {
    await pump(
      tester,
      Column(
        children: <Widget>[
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: UploadProgressBubble(
              name: 'مقابلة-الشغل.mp4',
              uploadedBytes: (18.4 * 1048576).round(),
              totalBytes: 32 * 1048576,
              timeLabel: '9:42 م',
              onCancel: () {},
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
      dark: false,
    );
    await shoot(tester, 'upload_light');
  });

  testWidgets('فقاعة الرفع في محادثة — ليلي', skip: !_fontsReady,
      (tester) async {
    await pump(
      tester,
      Column(
        children: <Widget>[
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: UploadProgressBubble(
              name: 'مقابلة-الشغل.mp4',
              uploadedBytes: (18.4 * 1048576).round(),
              totalBytes: 32 * 1048576,
              timeLabel: '9:42 م',
              onCancel: () {},
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
      dark: true,
    );
    await shoot(tester, 'upload_dark');
  });

  testWidgets('منتقي الملصقات 4 ملصقات — نهاري', skip: !_fontsReady,
      (tester) async {
    await pump(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: StickerPickerSheet(
          key: const ValueKey<int>(4),
          store: StickerStore(),
          debugPacks: _packs(4),
        ),
      ),
      dark: false,
      settle: false,
    );
    await shoot(tester, 'stickers_4_light');
  });

  testWidgets('منتقي الملصقات 40 ملصقة — ليلي', skip: !_fontsReady,
      (tester) async {
    await pump(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: StickerPickerSheet(
          key: const ValueKey<int>(40),
          store: StickerStore(),
          debugPacks: _packs(40),
        ),
      ),
      dark: true,
      settle: false,
    );
    await shoot(tester, 'stickers_40_dark');
  });
}

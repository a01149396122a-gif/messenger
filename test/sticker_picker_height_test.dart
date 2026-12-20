import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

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

/// نفس خطوط التطبيق في الاختبار: بخط الاختبار الافتراضي الهيدر بيطفح
/// (الحروف أعرض)، والطفح مش عيب في الشيت.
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

StickerPack _pack(int stickers) => StickerPack(
      id: 'p1',
      name: 'باكتي',
      stickers: <StickerItem>[
        for (var i = 0; i < stickers; i++)
          StickerItem(id: 's$i', path: 'chat/stickers/$i.webp'),
      ],
    );

Future<double> _heightFor(WidgetTester tester, List<StickerPack>? packs) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light().copyWith(
        textTheme: AppTheme.light().textTheme.apply(
              fontFamily: 'Noto Sans Arabic',
            ),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: StickerPickerSheet(
              // مفتاح مختلف لكل حالة: نفس النوع في نفس المكان بيعيد
              // استخدام الـState، فـinitState ما بيتنفذش تاني.
              key: ValueKey<int>(packs == null || packs.isEmpty ? 0 : packs.first.stickers.length),
              store: StickerStore(),
              debugPacks: packs,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  return tester.getSize(find.byType(StickerPickerSheet)).height;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  testWidgets('الشيت بيصغر على قد المحتوى ومش بياخد نص الشاشة',
      skip: !_fontsReady, (tester) async {
    final empty = await _heightFor(tester, <StickerPack>[]);
    final four = await _heightFor(tester, <StickerPack>[_pack(4)]);
    final forty = await _heightFor(tester, <StickerPack>[_pack(40)]);

    // رسالة «مفيش ملصقات» + الهيدر بس.
    expect(empty, lessThan(220));
    // صف واحد: الهيدر + صف الملصقات، أقل بكتير من 55% من 844.
    expect(four, lessThan(empty + 140));
    expect(four, lessThan(844 * 0.4));
    // باكت كبير: السقف 340، والباقي بيتزحلق.
    expect(forty, 340);
    expect(forty, greaterThan(four));
  });
}

@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/design/widgets/design.dart';

/// لقطات المكوّنات: الأزرار بحالاتها والصفوف بالسهم.
/// بتتشغل بـ --update-goldens، وبتكتب تحت test/shots/kit/.
String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

Future<void> _loadFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final l = FontLoader('MaterialIcons');
    l.addFont(Future<ByteData>.value(
        ByteData.view(iconFile.readAsBytesSync().buffer)));
    await l.load();
  }
  final roboto = FontLoader('Roboto');
  for (final n in <String>['Regular', 'Medium', 'Bold']) {
    final f = File('$_sdkFonts/Roboto-$n.ttf');
    if (!f.existsSync()) continue;
    roboto.addFont(
        Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await roboto.load();
  final cairo = FontLoader(AppFonts.family);
  for (final n in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final f = File('assets/fonts/cairo/Cairo-$n.ttf');
    if (!f.existsSync()) continue;
    cairo.addFont(
        Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await cairo.load();
}

Widget _page() => Scaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            AppButton(label: 'إرسال', onPressed: () {}),
            const SizedBox(height: 12),
            AppButton(
              label: 'إرسال',
              icon: Icons.send_rounded,
              onPressed: () {},
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'إلغاء',
              variant: AppButtonVariant.outlined,
              onPressed: () {},
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'تخطي',
              variant: AppButtonVariant.text,
              onPressed: () {},
            ),
            const SizedBox(height: 12),
            const AppButton(label: 'مقفول', onPressed: null),
            const SizedBox(height: 12),
            const AppButton(label: 'بيبعت', loading: true),
            const SizedBox(height: 24),
            RsSection(
              header: 'الإعدادات',
              children: <Widget>[
                RsListTile(
                  leadingIcon: Icons.person_outline,
                  title: 'الحساب',
                  subtitle: 'الاسم والصورة',
                  showChevron: true,
                  onTap: () {},
                ),
                RsListTile(
                  leadingIcon: Icons.lock_outline,
                  title: 'الخصوصية',
                  showChevron: true,
                  onTap: () {},
                ),
                RsListTile(
                  leadingIcon: Icons.help_outline,
                  title: 'المساعدة',
                  showChevron: true,
                  onTap: () {},
                ),
              ],
            ),
          ],
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  for (final size in const <Size>[Size(390, 844), Size(412, 915)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('kit $tag', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        home: _page(),
      ));
      // مش pumpAndSettle: زرار «بيبعت» فيه CircularProgressIndicator
      // بيلف للأبد، فـpumpAndSettle بيستنى لانهائي ويفشل.
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/kit/kit_$tag.png'));

      // حالة الضغط: الصباع على زرار «إرسال» لسه ما اترفعش.
      final gesture = await tester.startGesture(
          tester.getCenter(find.text('إرسال').first));
      // أول pump بيبني الحالة الجديدة، واللي بعده بيمشي الحركة. من غير
      // الأول، الصورة بتطلع على t=0 (الضغط مش باين).
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 60));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/kit/pressed_$tag.png'));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
    });
  }
}

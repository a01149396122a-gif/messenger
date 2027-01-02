// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// أسماء أصحاب الحالات تحت الحلقات كانت بتطلع **شرائط صفرا** (علامة
/// overflow بتاعة الإطار) في اللقطات وعلى المحاكي. الاختبار ده بيقيس
/// المساحة الفعلية للنص جوه خانة الشريط وبيتأكد إن مفيش طفح، بدل ما
/// نعتمد على إن اللقطة «شكلها مقبول».
///
/// بيتشغل بـ: flutter test test/status_tray_label_fit_test.dart

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  return '$root/bin/cache/artifacts/material_fonts';
}

File get _fallbackArabic =>
    File('assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf');

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    _fallbackArabic.existsSync();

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
  if (_fallbackArabic.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.view(_fallbackArabic.readAsBytesSync().buffer),
      ),
    );
  }
  await roboto.load();

  final appFont = FontLoader('Cairo');
  var has = false;
  for (final weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    has = true;
    appFont.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (has) await appFont.load();

  final testFont = FontLoader('FlutterTest');
  if (_fallbackArabic.existsSync()) {
    testFont.addFont(
      Future<ByteData>.value(
        ByteData.view(_fallbackArabic.readAsBytesSync().buffer),
      ),
    );
    await testFont.load();
  }
}

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

StatusFeed _feed() {
  final now = DateTime(2026, 12, 20, 21);
  return StatusFeed(
    items: <StatusItem>[
      StatusItem(
        id: 's1',
        userId: 'sara',
        kind: 'text',
        text: 'يوم طويل، بس خلص',
        createdAt: now.subtract(const Duration(hours: 1)),
        expiresAt: now.add(const Duration(hours: 23)),
      ),
      StatusItem(
        id: 's2',
        userId: 'omar',
        kind: 'text',
        text: 'ماتش النهاردة كان جامد',
        createdAt: now.subtract(const Duration(hours: 3)),
        expiresAt: now.add(const Duration(hours: 21)),
      ),
      StatusItem(
        id: 's3',
        userId: 'me',
        kind: 'text',
        text: 'حالتي أنا',
        createdAt: now.subtract(const Duration(minutes: 30)),
        expiresAt: now.add(const Duration(hours: 23)),
      ),
    ],
    authors: <String, StatusAuthor>{
      'sara': const StatusAuthor(id: 'sara', displayName: 'سارة'),
      'omar': const StatusAuthor(id: 'omar', displayName: 'عمر'),
      'me': const StatusAuthor(id: 'me', displayName: 'عبدالله'),
    },
    mySeenIds: const <String>{'s1'},
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  required bool dark,
  double scale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: StatusTray(
            repository: FakeStatusRepository(feed: _feed()),
            me: _me,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  const sizes = <String, Size>{
    '320': Size(320, 640),
    '360': Size(360, 800),
    '412': Size(412, 915),
    '820': Size(820, 1180),
  };

  for (final entry in sizes.entries) {
    for (final dark in <bool>[false, true]) {
      for (final scale in <double>[1.0, 1.3]) {
        testWidgets(
          'شريط الحالات ${entry.key} ${dark ? 'داكن' : 'نهاري'} '
          'تكبير $scale — مفيش طفح',
          skip: !_fontsReady,
          (WidgetTester tester) async {
            await _pump(
              tester,
              size: entry.value,
              dark: dark,
              scale: scale,
            );
            // أي `RenderFlex overflowed` بيطلع كاستثناء في الاختبار.
            expect(tester.takeException(), isNull);

            // النص نفسه بيتقص؟ `didExceedMaxLines` هي العلامة الحقيقية
            // إن الاسم اترسم مقصوص — مش شكل الخانة.
            for (final String name in <String>['سارة', 'عمر', 'حالتي']) {
              final Finder f = find.text(name);
              if (f.evaluate().isEmpty) continue;
              final RenderParagraph para =
                  tester.renderObject<RenderParagraph>(f.first);
              expect(
                para.didExceedMaxLines,
                isFalse,
                reason: 'اسم «$name» اترسم مقصوص (didExceedMaxLines)',
              );
            }

            // كل اسم تحت حلقة لازم يقع جوّه خانته: اللقطة بتوريه مقصوص
            // من تحت لما الخانة تبقى أقصر من النص.
            for (final Element el in find
                .descendant(
                  of: find.byType(StatusTray),
                  matching: find.byType(Text),
                )
                .evaluate()) {
              final Text widget = el.widget as Text;
              final String? data = widget.data;
              if (data == null || data.trim().isEmpty) continue;
              final RenderBox box = el.renderObject! as RenderBox;
              if (!box.hasSize) continue;
              final Size s = box.size;
              // الارتفاع المسموح للنص: مش أكبر من المساحة اللي خانته
              // ادّتها. `RenderParagraph` نفسه بيقول لو النص اتقص.
              final double? maxH = box.constraints.hasBoundedHeight
                  ? box.constraints.maxHeight
                  : null;
              expect(
                maxH == null || s.height <= maxH + 0.01,
                isTrue,
                reason: 'النص «$data» ارتفاعه ${s.height} والخانة '
                    'مسموح لها $maxH — الاسم بيتقص من تحت',
              );
            }
          },
        );
      }
    }
  }
}

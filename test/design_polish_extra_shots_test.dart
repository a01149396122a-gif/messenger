import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/widgets/inner_strip.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'polish_fixtures.dart';

/// لقطتين إثبات لتمريرة التصميم:
///
/// 1. `polish_strips` — الأنواع الستة للشريط الداخلي بنفس السطح.
/// 2. `polish_motion_lock` — مفتاح قفل الحركة شغال، والقيم الفعلية
///    مطبوعة على اللقطة نفسها (مش مكتوبة باليد).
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

File get _fallbackArabic => File('/tmp/fonts/NotoSansArabic.ttf');

Future<void> _loadFonts() async {
  final icons = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons');
    loader.addFont(
      Future<ByteData>.value(ByteData.view(icons.readAsBytesSync().buffer)),
    );
    await loader.load();
  }
  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final f = File('$_sdkFonts/Roboto-$name.ttf');
    if (f.existsSync()) {
      roboto.addFont(
        Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)),
      );
    }
  }
  if (_fallbackArabic.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.view(_fallbackArabic.readAsBytesSync().buffer),
      ),
    );
  }
  await roboto.load();

  final cairo = FontLoader('Cairo');
  var has = false;
  for (final w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final f = File('assets/fonts/cairo/Cairo-$w.ttf');
    if (!f.existsSync()) continue;
    has = true;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)),
    );
  }
  if (has) await cairo.load();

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

Widget _app({required bool dark, required Widget home}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

InnerStripData _data(InnerStripKind kind) => InnerStripData(
      kind: kind,
      preview: switch (kind) {
        InnerStripKind.message => 'رسالة جديدة من سارة',
        InnerStripKind.signal => 'سارة بتكتب...',
        InnerStripKind.reaction => 'عمر عمل قلب على رسالتك',
        InnerStripKind.status => 'منى نزّلت حالة جديدة',
        InnerStripKind.queue => 'رسالة مستنية النت',
        InnerStripKind.update => 'نسخة جديدة جاهزة',
      },
      time: '10:24',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  testWidgets('polish_strips', (tester) async {
    tester.view.physicalSize = const Size(412, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        dark: false,
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.symmetric(vertical: Space.u16),
            children: <Widget>[
              for (final kind in InnerStripKind.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.u12),
                  child: InnerStrip(data: _data(kind)),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/polish/polish_strips.png'),
    );
  });

  testWidgets('polish_motion_lock', (tester) async {
    setMotionEnabled(false);
    addTearDown(() => setMotionEnabled(true));
    final m = activeMotion;

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        dark: true,
        home: Column(
          children: <Widget>[
            // القيم مقروءة من activeMotion نفسه، مش مكتوبة باليد.
            Container(
              width: double.infinity,
              color: Colors.black,
              padding: const EdgeInsets.all(Space.u8),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'MOTION LOCK = ${m.locked}',
                      style: const TextStyle(
                        fontFamily: 'Roboto',
                        color: Colors.white,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'fast=${m.fast.inMilliseconds}ms  normal=${m.normal.inMilliseconds}ms  '
                      'slow=${m.slow.inMilliseconds}ms  skeleton=${m.skeleton.inMilliseconds}ms',
                      style: const TextStyle(
                        fontFamily: 'Roboto',
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'curves linear: ${m.curves.every((c) => c == Curves.linear)}',
                      style: const TextStyle(
                        fontFamily: 'Roboto',
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ChatScreen(
                repository: polishChatRepo(),
                me: polishMe,
                chat: polishChatSummary(),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/polish/polish_motion_lock.png'),
    );
  });
}

@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// لقطات عارض الحالة (شاشة ١١ في المواصفة): الفاتح والغامق، وحالة شخص
/// تاني (شريط رد) وحالتي أنا (كبسولة المشاهدين).
///
/// بيتشغل بـ: flutter test test/status_viewer_shots_test.dart --update-goldens

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _fontsReady =>
    File('$_sdkFonts/MaterialIcons-Regular.otf').existsSync() &&
    File('assets/fonts/cairo/Cairo-Regular.ttf').existsSync();

Future<void> _loadAppFonts() async {
  final icons = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(
        ByteData.view(icons.readAsBytesSync().buffer),
      ));
    await loader.load();
  }
  final cairo = FontLoader('Cairo');
  for (final String weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (file.existsSync()) {
      cairo.addFont(Future<ByteData>.value(
        ByteData.view(file.readAsBytesSync().buffer),
      ));
    }
  }
  await cairo.load();
}

void main() {
  final now = DateTime(2026, 12, 21, 14, 30);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_fontsReady) await _loadAppFonts();
  });

  List<StatusGroup> groups() => <StatusGroup>[
        StatusGroup(
          author: fakeAuthor('b', 'باسم'),
          items: <StatusItem>[
            fakeTextStatus(
              id: 'b1',
              userId: 'b',
              text: 'الشغل بيخلص بدري النهارده، مين جاهز نقعد بعدها؟',
              createdAt: now.subtract(const Duration(hours: 2)),
            ),
            fakeTextStatus(
              id: 'b2',
              userId: 'b',
              text: 'التانية',
              createdAt: now.subtract(const Duration(hours: 1)),
            ),
          ],
          seenIds: <String>{},
        ),
        StatusGroup(
          author: fakeAuthor('me', 'أنا'),
          items: <StatusItem>[
            fakeTextStatus(
              id: 'm1',
              userId: 'me',
              text: 'حالتي النهارده',
              createdAt: now.subtract(const Duration(minutes: 30)),
            ),
          ],
          seenIds: <String>{},
        ),
      ];

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required bool dark,
    required int initialGroup,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: groups(),
          initialGroup: initialGroup,
          repository: FakeStatusRepository(),
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 5),
          imageDuration: const Duration(seconds: 5),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  for (final dark in <bool>[false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('عارض الحالة $suffix', skip: !_fontsReady, (tester) async {
      await shoot(tester, 'sv_$suffix', dark: dark, initialGroup: 0);
    });
    testWidgets('عارض حالتي $suffix', skip: !_fontsReady, (tester) async {
      await shoot(tester, 'sv_own_$suffix', dark: dark, initialGroup: 1);
    });
  }
}

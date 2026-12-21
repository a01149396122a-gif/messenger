import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/legal_document.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadAppFonts() async {
  const weights = <String>[
    'assets/fonts/IBMPlexSansArabic-400.ttf',
    'assets/fonts/IBMPlexSansArabic-500.ttf',
    'assets/fonts/IBMPlexSansArabic-600.ttf',
    'assets/fonts/IBMPlexSansArabic-700.ttf',
  ];
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final iconFile = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(Future<ByteData>.value(
      ByteData.view(iconFile.readAsBytesSync().buffer),
    ));
    await iconLoader.load();
  }
  final loader = FontLoader('IBMPlexSansArabic');
  for (final path in weights) {
    loader.addFont(Future<ByteData>.value(
      ByteData.view(File(path).readAsBytesSync().buffer),
    ));
  }
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> openSignup(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SignInScreen(auth: AuthService()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معنديش حساب — أعمل واحد'));
    await tester.pumpAndSettle();
  }

  testWidgets('من غير موافقة على الشروط مفيش إنشاء حساب', (tester) async {
    await openSignup(tester);
    await tester.tap(find.text('إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(find.text('لازم توافق على الشروط وسياسة الخصوصية الأول.'),
        findsOneWidget);
  });

  testWidgets('الشروط بتفتح الشيت وفيها علامة مسودة', (tester) async {
    await openSignup(tester);
    await tester.tap(find.text('الشروط'));
    await tester.pumpAndSettle();
    expect(find.text('شروط الاستخدام'), findsOneWidget);
    expect(find.text(legalDraftNotice), findsOneWidget);
    expect(find.text('إيه اللي بيتخزن'), findsOneWidget);
    // مفيش نص غريب بيسرّب من الشاشة اللي ورا الشيت.
    expect(find.text('1.1'), findsNothing);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('audit/terms_sheet.png'));
  });

  testWidgets('لقطة شاشة لإنشاء حساب مع الموافقة', (tester) async {
    await openSignup(tester);
    await tester.drag(find.byType(SingleChildScrollView).first,
        const Offset(0, -260));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('audit/signup_consent.png'));
  });

  testWidgets('الشيك بوكس بيتعلّم ويفضل مع الوضع', (tester) async {
    await openSignup(tester);
    final checkbox = find.byType(Checkbox);
    expect(tester.widget<Checkbox>(checkbox).value, isFalse);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(checkbox).value, isTrue);
  });
}

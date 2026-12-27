import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الخطوط موجودة؟ لو لأ، مقارنة الجولدن مالهاش معنى.
bool get _fontsReady =>
    File('assets/fonts/IBMPlexSansArabic-400.ttf').existsSync();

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
  // الخطوط مش متخزنة في الريبو: لو مش موجودة (زي بيئة CI النضيفة) بنكمّل
  // بالخط الافتراضي بدل ما الـsetUpAll يرمي ويسقط كل التستات.
  final available = weights.where((path) => File(path).existsSync()).toList();
  if (available.isEmpty) return;
  final loader = FontLoader('IBMPlexSansArabic');
  for (final path in available) {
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

  testWidgets('زرار الخروج في الديالوج مختلف عن إلغاء',
      (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: ProfileScreen(
          repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();
    // الخروج من شاشة الإعدادات، والديالوج نفسه في البروفايل.
    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    // الشاشة بقت أطول (لوجو فوق الإصدار)، فبننزل لحد ما الزرار يبان بدل
    // مسافة ثابتة بتفشل كل ما الإعدادات تزيد سطر.
    for (var i = 0;
        i < 4 && find.text('تسجيل الخروج').evaluate().isEmpty;
        i++) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    // الصف بيبان في الشجرة بس مركزه تحت حدود الشاشة، فبنقرّبه الأول
    // بدل ما نعتمد على عدد سحبات ثابت.
    await tester.ensureVisible(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();

    Color? colorOf(String label) => tester
        .widget<TextButton>(find.widgetWithText(TextButton, label))
        .style
        ?.foregroundColor
        ?.resolve(<WidgetState>{});

    // ديالوج الإعدادات بيقول «لا» / «اخرج» (ديالوج البروفايل بيقول
    // «إلغاء» / «خروج») — التست كان بيدوّر على صياغة البروفايل جوه
    // الإعدادات، فمكانش بيلاقيها.
    final cancel = colorOf('لا');
    final signOut = colorOf('اخرج');
    expect(signOut, isNotNull);
    // «لا» بياخد لون الثيم الافتراضي، و«اخرج» لون التحذير.
    expect(signOut, isNot(cancel));
    expect(signOut, settingsDanger(tester.element(find.text('اخرج'))));
  });

  testWidgets('كاش فاضي بيقول «مفيش حاجة متخزنة» مش «فاضي»',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: ProfileScreen(
          repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();
    // ديالوج الخروج اللي فيه سطر الكاش بتاع البروفايل نفسه (زرار
    // «تسجيل خروج» في آخر قايمة البروفايل). المسار القديم كان بيروح
    // للإعدادات ويفتح ديالوج الإعدادات اللي مفيهوش سطر الكاش.
    for (var i = 0;
        i < 6 && find.text('تسجيل خروج').evaluate().isEmpty;
        i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('تسجيل خروج'));
    await tester.pumpAndSettle();
    // السطر موجود مرتين: صف الكاش في البروفايل (تحت الديالوج) وسطر
    // الخيار جوه الديالوج. المهم اللي جوه الديالوج.
    expect(
        find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('مفيش حاجة متخزنة')),
        findsOneWidget);
    expect(find.text('فاضي'), findsNothing);

    await tester.pumpAndSettle();
    // مقارنة الصورة محتاجة خطوط التطبيق: بدونها كل نص بيترسم بشكل مختلف
    // والفرق بيطلع ٩٨٪ مش عيب تصميم. التأكيدات النصية فوق شغالة دايمًا.
    if (_fontsReady) {
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('audit/signout_dialog.png'));
    }
  });
}

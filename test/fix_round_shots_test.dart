@Tags(['golden'])
library;

// لقطات قبل/بعد لجولة الإصلاحات (٢٦ ديسمبر): نفس الملف بيتشغّل على الفرع
// القديم وعلى الفرع المعدّل، فالمقارنة بينهم عادلة.
//
//   flutter test test/tmp_fix_shots_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';
import 'shot_precache.dart';

String get _flutterRoot {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  return File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
}

Future<void> _loadFonts() async {
  final File icons = File(
    '$_flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader loader = FontLoader('MaterialIcons');
    loader.addFont(
      Future<ByteData>.value(ByteData.view(icons.readAsBytesSync().buffer)),
    );
    await loader.load();
  }
  // خطوط التطبيق المشحونة: من غير تحميلها الاختبار بيرسم كل نص مربعات.
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
    'assets/fonts/cairo/Cairo-Medium.ttf',
    'assets/fonts/cairo/Cairo-SemiBold.ttf',
    'assets/fonts/cairo/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (file.existsSync()) {
      cairo.addFont(
        Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
      );
    }
  }
  await cairo.load();
  final File naskh = File('assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf');
  if (naskh.existsSync()) {
    final FontLoader loader = FontLoader('NotoNaskhArabic');
    loader.addFont(
      Future<ByteData>.value(ByteData.view(naskh.readAsBytesSync().buffer)),
    );
    await loader.load();
  }
}

Future<FakeRepository> _pumpChatList(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final FakeRepository repo = _NoUserRepository(
    chats: <ChatSummary>[directChat(), groupChat()],
  );
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  for (int i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  await precacheShotImages(tester);
  await tester.pump(const Duration(milliseconds: 300));
  return repo;
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('fixshots/$name.png'),
  );
}

/// نفس الريبو بس البحث بيرجّع «مفيش حد» — عشان لقطة «مفيش حد بالاسم ده»
/// تبان من غير Enter (الفيك بيرجّع سارة لأي اسم).
class _NoUserRepository extends FakeRepository {
  _NoUserRepository({super.chats});

  @override
  Future<AppUser?> findByUsername(String username) async {
    calls.add('findByUsername:$username');
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final (String tag, Size size) in <(String, Size)>[
    ('chatlist_320x568', const Size(320, 568)),
    ('chatlist_360x640', const Size(360, 640)),
    ('chatlist_568x320', const Size(568, 320)),
    ('chatlist_390x844', const Size(390, 844)),
  ]) {
    testWidgets(tag, (WidgetTester tester) async {
      await _pumpChatList(tester, size);
      await _shoot(tester, tag);
    });
  }

  for (final (String tag, Size size) in <(String, Size)>[
    ('settings_320x568', const Size(320, 568)),
    ('settings_360x640', const Size(360, 640)),
    ('settings_568x320', const Size(568, 320)),
  ]) {
    testWidgets(tag, (WidgetTester tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final FakeRepository repo = FakeRepository();
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: SettingsScreen(
          repository: repo,
          auth: AuthService(),
          me: repo.me,
        ),
      ));
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await precacheShotImages(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await _shoot(tester, tag);
    });
  }

  testWidgets('menu_390x844', (WidgetTester tester) async {
    await _pumpChatList(tester, const Size(390, 844));
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await _shoot(tester, 'menu_390x844');
  });

  testWidgets('addperson_390x844', (WidgetTester tester) async {
    await _pumpChatList(tester, const Size(390, 844));
    await tester.tap(find.byKey(const Key('new_chat_fab')));
    await tester.pumpAndSettle();
    final Finder addPerson = find.text('باسم المستخدم');
    expect(addPerson, findsWidgets, reason: 'شيت «محادثة جديدة» مش مفتوح');
    await tester.tap(addPerson.first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ghostuser');
    // الكتابة بس: مفيش Enter. بعد وقفة البحث المفروض النتيجة تظهر لوحدها.
    for (int i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _shoot(tester, 'addperson_390x844');
  });
}
